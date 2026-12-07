#include "watch.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QProcess>
#include <QTimer>

#include <algorithm>
#include <csignal>
#include <cstdio>
#include <sys/prctl.h>

#include "backend.h"
#include "games.h"
#include "gpu.h"
#include "history.h"
#include "sampler.h"
#include "warnings.h"

namespace {

void print(const QByteArray &line) {
    // A closed pipe means nobody is listening any more.
    if (std::fwrite(line.constData(), 1, line.size(), stdout) != size_t(line.size()) || std::fflush(stdout) != 0)
        QCoreApplication::quit();
}

} // namespace

QVariantMap parseGpu(const QByteArray &line) {
    const QList<QByteArray> fields = line.split(',');
    bool number = false;
    if (fields.size() < 5)
        return {};
    const double usage = fields[0].trimmed().toDouble(&number);
    if (!number)
        return {};
    QVariantMap result{{"gpu", usage},
                       {"gpuTemperature", fields[1].trimmed().toDouble()},
                       {"vramUsed", fields[2].trimmed().toDouble() * 1048576},
                       {"vramTotal", fields[3].trimmed().toDouble() * 1048576},
                       {"gpuWatts", fields[4].trimmed().toDouble()}};
    // The app asks for more. "[N/A]" becomes -1.
    const char *extra[] = {"gpuWattsLimit", "gpuFan", "gpuClock", "gpuMemoryClock", "gpuEncoder", "gpuDecoder"};
    for (int i = 0; i < 6 && 5 + i < fields.size(); ++i) {
        const double value = fields[5 + i].trimmed().toDouble(&number);
        result.insert(extra[i], number ? value : -1.0);
    }
    if (fields.size() > 11)
        result.insert("gpuName", QString::fromUtf8(fields[11].trimmed()));
    return result;
}

QByteArray watchLine(const QVariantMap &stats, const Backend *backend) {
    QJsonObject line = QJsonObject::fromVariantMap(stats);
    if (backend) {
        QJsonArray apps;
        const QVector<Row> &rows = const_cast<Backend *>(backend)->processes()->rows();
        for (int i = 0; i < std::min<int>(5, rows.size()); ++i)
            apps << QJsonObject{{"name", rows[i].name}, {"icon", rows[i].icon}, {"cpu", rows[i].cpu},
                                {"memory", double(rows[i].memory)}, {"count", rows[i].count}};
        line.insert("apps", apps);
    }
    return QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n';
}

int watch(int argc, char *argv[]) {
    // Goes when whatever started it goes, even if that was killed.
    prctl(PR_SET_PDEATHSIG, SIGTERM);
    QCoreApplication app(argc, argv);
    app.setApplicationName("gomatask");

    if (app.arguments().contains("--apps")) {
        Backend::Options options;
        options.perAppGpu = false;
        Backend backend(options);
        QObject::connect(&backend, &Backend::updated, &app,
                         [&backend] { print(watchLine(backend.stats(), &backend)); });
        return app.exec();
    }

    Sampler sampler;
    QVariantMap gpu;

    // One long-running nvidia-smi, rather than starting it every two seconds.
    QProcess monitor;
    monitor.setChildProcessModifier([] { prctl(PR_SET_PDEATHSIG, SIGKILL); });
    QObject::connect(&monitor, &QProcess::readyReadStandardOutput, &app, [&] {
        while (monitor.canReadLine())
            gpu = parseGpu(monitor.readLine());
    });
    // Without NVIDIA's tool, AMD and Intel cards are read from /sys.
    bool nvidia = true;
    QObject::connect(&monitor, &QProcess::finished, &app, [&] {
        gpu.clear();
        nvidia = false;
    });
    QObject::connect(&monitor, &QProcess::errorOccurred, &app, [&](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            nvidia = false;
    });
    monitor.start("nvidia-smi", {"--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw",
                                 "--format=csv,noheader,nounits", "-l", "2"});

    // Looking at every process costs more, so warnings are checked less often.
    const QString settings = Backend::defaultSettings();
    const AppInfo names;
    Sampler processes;
    warnings::Tracker tracker;
    QVariantList hogs;
    QElapsedTimer scanned;
    const QString records = history::directory();
    history::Recorder recorder(records);
    games::Sessions sessions;
    history::prune(records, QDate::currentDate());
    auto scan = [&] {
        const double seconds = scanned.isValid() ? scanned.restart() / 1000.0 : 0;
        if (!scanned.isValid())
            scanned.start();
        const QVector<Proc> all = processes.sample(seconds).processes;
        const warnings::Limits limits = warnings::Limits::load(settings);
        QProcess clients;
        clients.start("hyprctl", {"clients", "-j"});
        const QByteArray open = clients.waitForFinished(1000) ? clients.readAllStandardOutput() : QByteArray();
        QHash<int, QString> windows;
        for (const QJsonValue &client : QJsonDocument::fromJson(open).array())
            windows.insert(client["pid"].toInt(), client["class"].toString());
        const QVector<warnings::Usage> apps = warnings::usage(all, names, windows);
        hogs = tracker.update(apps, seconds, limits);
        const games::State game = games::detect(open, all);
        if (game.fullscreen && limits.quietGames)
            hogs.clear();
        warnings::write(warnings::sharedFile(), hogs);

        if (seconds <= 0 || !QSettings(settings, QSettings::IniFormat).value("history", true).toBool())
            return;
        const Totals t = processes.totals();
        const QVariantMap totals{
            {"cpu", t.cpu}, {"cpuTemperature", t.cpuTemperature},
            {"memory", t.memoryTotal ? 100.0 * t.memoryUsed / t.memoryTotal : 0},
            {"gpu", gpu.value("gpu").toDouble()}, {"gpuTemperature", gpu.value("gpuTemperature").toDouble()}};
        const QDateTime now = QDateTime::currentDateTime();
        // History is only worth keeping where GomaTask is there to show it.
        const bool keep = QFileInfo::exists(QDir::homePath() + "/.local/bin/gomatask")
            || QFileInfo::exists("/usr/bin/gomatask");
        if (keep)
            recorder.add(now, totals, apps);
        const QVariantMap session = sessions.add(now, game, totals);
        if (!session.isEmpty()) {
            if (keep)
                games::save(records, session);
            QProcess::startDetached("omarchy-notification-send",
                {"GomaBar", QCoreApplication::translate("watch", "%1: %2 min. CPU up to %3 °C, GPU up to %4 °C.")
                    .arg(session.value("name").toString())
                    .arg(qRound(session.value("seconds").toDouble() / 60))
                    .arg(qRound(session.value("cpuHottest").toDouble()))
                    .arg(qRound(session.value("gpuHottest").toDouble()))});
        }
    };
    scan();
    QTimer scanTimer;
    QObject::connect(&scanTimer, &QTimer::timeout, &app, scan);
    scanTimer.start(10000);
    QTimer daily;
    QObject::connect(&daily, &QTimer::timeout, &app, [&] { history::prune(records, QDate::currentDate()); });
    daily.start(3600000);

    QElapsedTimer since;
    since.start();
    auto read = [&] {
        const Totals t = sampler.sample(since.restart() / 1000.0, false).totals;
        if (!nvidia)
            gpu = sensors::gpu();
        QVariantMap stats{{"cpu", t.cpu}, {"cpuTemperature", t.cpuTemperature},
                          {"memoryUsed", double(t.memoryUsed)}, {"memoryTotal", double(t.memoryTotal)},
                          {"diskRead", t.diskRead}, {"diskWrite", t.diskWrite},
                          {"netDown", t.netDown}, {"netUp", t.netUp}, {"hasGpu", !gpu.isEmpty()}};
        stats.insert(gpu);
        stats.insert(sensors::battery());
        // Read every time, so a change takes effect at once.
        const warnings::Limits limits = warnings::Limits::load(settings);
        stats.insert("warnings", warnings::wanted(hogs, limits));
        stats.insert("limits", limits.map());
        print(watchLine(stats));
    };
    sampler.sample(0, false);
    QTimer timer;
    QObject::connect(&timer, &QTimer::timeout, &app, read);
    timer.start(2000);
    QTimer::singleShot(500, &app, read);

    const int result = app.exec();
    recorder.flush();
    monitor.kill();
    monitor.waitForFinished(500);
    return result;
}

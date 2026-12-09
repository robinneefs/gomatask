// Draws GomaTask's screens for its listing, fed an invented computer.
// gomatask_shots WORK THEME_DIRECTORY OUT scene...
//
// With SHOTS_SIZES="480x900,1280x800" it draws every scene at each size instead,
// and says what is broken about the layout there (see tools/app-screenshots/sweep.sh).

#include <QGuiApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>

#include "../../tests/layout_check.h"
#include "appinfo.h"
#include "backend.h"
#include "theme.h"
#include "translator.h"
#include "units.h"
#include "warnings.h"

namespace {

void wait(int milliseconds) {
    QElapsedTimer timer;
    timer.start();
    while (timer.elapsed() < milliseconds)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
}

Snapshot snapshot(const QJsonArray &processes, const QJsonObject &reading) {
    Snapshot result;
    const QJsonObject t = reading["totals"].toObject();
    Totals &totals = result.totals;
    totals.cpu = t["cpu"].toDouble();
    totals.cpuTemperature = t["cpuTemperature"].toDouble();
    totals.cpuGHz = t["cpuGHz"].toDouble();
    totals.memoryUsed = qint64(t["memoryUsed"].toDouble());
    totals.memoryTotal = qint64(t["memoryTotal"].toDouble());
    totals.swapUsed = qint64(t["swapUsed"].toDouble());
    totals.diskRead = t["diskRead"].toDouble();
    totals.diskWrite = t["diskWrite"].toDouble();
    totals.netDown = t["netDown"].toDouble();
    totals.netUp = t["netUp"].toDouble();
    totals.uptime = t["uptime"].toDouble();
    result.hardware = reading["hardware"].toObject().toVariantMap();
    const double busy = totals.cpu / 31;
    for (const QJsonValue &value : processes) {
        Proc p;
        p.pid = value["pid"].toInt();
        p.ppid = value["ppid"].toInt();
        p.name = value["name"].toString();
        p.exe = value["exe"].toString();
        p.command = value["command"].toString();
        p.threads = value["threads"].toInt();
        p.cpu = value["cpu"].toDouble() * busy;
        p.memory = qint64(value["memory"].toDouble());
        p.disk = value["disk"].toDouble();
        p.started = quint64(value["started"].toDouble());
        p.uid = uint(value["uid"].toInt());
        p.state = 'S';
        result.processes << p;
    }
    return result;
}

} // namespace

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    const QString work = argv[1], themes = argv[2], out = argv[3];
    app.setApplicationName("gomatask");
    QQuickStyle::setStyle("Material");

    QFile file(work + "/data.json");
    if (!file.open(QIODevice::ReadOnly))
        return 1;
    const QJsonObject data = QJsonDocument::fromJson(file.readAll()).object();
    const QJsonArray processes = data["processes"].toArray(), readings = data["readings"].toArray();

    // Nothing is left pointing at the real machine.
    Backend::Options options;
    options.proc = options.sys = work + "/empty";
    options.nvidiaSmi = work + "/nvidia-smi";
    options.hyprctl = work + "/hyprctl";
    options.pkexec.clear();
    options.sysfsGpu = false;
    options.interval = 0;
    options.settings = work + "/settings.ini";
    options.shared = work + "/warnings.json";
    options.records = work + "/records";
    options.hypr = work + "/hypr";

    Translator translator;
    app.installTranslator(&translator);
    Theme theme(themes, nullptr, work + "/hyprctl", work + "/no-events");
    Backend backend(options);
    // The awkward computer of a layout check brings its own services.
    Units::Options unitOptions;
    if (QFile::exists(work + "/specs/lscpu")) {
        specs::Sources &s = unitOptions.specs;
        const QString root = work + "/specs/";
        s.proc = root + "proc"; s.sys = root + "sys"; s.etc = root + "etc"; s.smbios = root + "smbios";
        s.lscpu = root + "lscpu"; s.lspci = root + "lspci"; s.lsusb = root + "lsusb"; s.lsblk = root + "lsblk";
        s.nvidiaSmi = root + "nvidia-smi"; s.hyprctl = root + "hyprctl"; s.pkexec = root + "pkexec";
    }
    if (QFile::exists(work + "/systemctl")) {
        unitOptions.systemctl = work + "/systemctl";
        unitOptions.userAutostart = work + "/autostart";
        unitOptions.systemAutostart = "/nowhere";
    }
    Units units(unitOptions);

    backend.refresh(); // starts the stand-in tools
    wait(800);
    for (const QJsonValue &reading : readings) {
        backend.apply(snapshot(processes, reading.toObject()));
        wait(25);
    }

    const QStringList sizes = qEnvironmentVariable("SHOTS_SIZES").split(',', Qt::SkipEmptyParts);
    if (!sizes.isEmpty()) { // a warning, so the banner takes its room too
        QVariantList hogs;
        for (const Row &row : backend.processes()->rows())
            if (row.name == "Blender" || row.name == "Firefox")
                hogs << QVariantMap{{"key", row.id}, {"process", row.name}, {"kind", "memory"}, {"value", 1e11}, {"seconds", 5400}};
        warnings::write(options.shared, hogs);
    }

    QQmlApplicationEngine engine;
    engine.addImageProvider("icon", new IconProvider);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("units", &units);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    window->resize(1280, 800);

    auto child = [window](const char *name) { return window->findChild<QObject *>(name); };
    int step = 0;
    for (int i = 4; i < argc; ++i) {
        const QString scene = argv[i];
        const bool dialog = scene == "lookup" || scene == "settings" || scene == "help" || scene == "runner";
        const bool drawer = scene == "drawer";
        if (scene == "specs") {
            units.readModules();
            wait(1500);
        }
        window->setProperty("view", scene == "processes" || dialog || drawer ? QString() : scene);
        backend.setTab(window->property("view").toString());
        for (int k = 0; k < 3; ++k) {
            backend.apply(snapshot(processes, readings[readings.size() - 3 + k].toObject()));
            wait(150);
        }
        if (scene == "processes" || drawer) {
            for (const Row &row : backend.processes()->rows())
                if (row.name == "Firefox")
                    backend.select(row.id);
        }
        QObject *open = dialog ? child(qPrintable(scene)) : nullptr;
        if (open) {
            QMetaObject::invokeMethod(open, "open");
            wait(400);
        }
        if (scene == "lookup") {
            child("findQuery")->setProperty("text", "3000");
            QVariantList results{QVariantMap{{"pid", 4182}, {"key", "x"}, {"name", "node"}, {"icon", ""}, {"what", "TCP 3000 · listening"}},
                                 QVariantMap{{"pid", 5530}, {"key", "y"}, {"name", "Firefox"}, {"icon", "firefox"}, {"what", "TCP 3000 · connected"}}};
            open->setProperty("answer", QVariantMap{{"results", results}, {"message", ""}, {"more", false}});
        }
        wait(900);
        if (sizes.isEmpty())
            window->grabWindow().save(out + '/' + scene + ".png");
        for (const QString &size : sizes) {
            window->setMinimumSize(QSize(1, 1));
            window->resize(size.section('x', 0, 0).toInt(), size.section('x', 1).toInt());
            wait(350);
            if (drawer) { // a change of width puts it away
                window->setProperty("drawer", true);
                wait(350);
            }
            window->grabWindow().save(out + '/' + scene + '-' + size + ".png");
            auto *content = open ? open->property("contentItem").value<QQuickItem *>() : nullptr;
            for (const QString &fault : layout::faults(window, content ? content->parentItem() : nullptr))
                printf("%s %s: %s\n", qPrintable(scene), qPrintable(size), qPrintable(fault));
            fflush(stdout);
        }
        if (open) {
            QMetaObject::invokeMethod(open, "close");
            wait(400);
        }
        ++step;
    }
    return step > 0 ? 0 : 1;
}

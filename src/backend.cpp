#include "backend.h"

#include <QCoreApplication>
#include <QClipboard>
#include <QDir>
#include <QGuiApplication>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QSignalBlocker>
#include <QStandardPaths>
#include <QStorageInfo>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <pwd.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <unistd.h>

#include "finder.h"
#include "games.h"
#include "gpu.h"
#include "grouping.h"
#include "watch.h"

namespace {

constexpr int kHistory = 150; // five minutes at one sample every two seconds

void push(QVariantList &list, double value) {
    // A fresh copy of what stays, not removeFirst(): these lists are shared with
    // what is on screen, and Qt then keeps the room freed at the front and adds
    // to it with every reading, so memory grew for as long as the app was open.
    if (list.size() >= kHistory)
        list = list.sliced(list.size() - kHistory + 1);
    list << value;
}

// Ending one of these takes the desktop, or its sound, with it.
bool critical(const QString &name) {
    static const QStringList names{"Hyprland", "systemd", "quickshell", "uwsm", "dbus-broker", "dbus-broker-launch",
                                   "dbus-daemon", "Xwayland", "pipewire", "wireplumber", "sddm", "login"};
    return names.contains(name);
}

QString priority(int pid) {
    errno = 0;
    const int nice = ::getpriority(PRIO_PROCESS, pid);
    return errno != 0 || nice == 0 ? "normal" : nice < 0 ? "high" : "low";
}

QString userName(uint uid) {
    const passwd *entry = getpwuid(uid);
    return entry ? QString::fromLocal8Bit(entry->pw_name) : QString::number(uid);
}

} // namespace

Backend::Backend(const Options &options, QObject *parent)
    : QObject(parent), m_options(options), m_sampler(options.proc, options.sys),
      m_idle(options.proc, options.sys), m_idleHardware(options.proc, options.sys) {
    m_pool.setMaxThreadCount(1);
    if (!m_options.settings.isEmpty()) {
        const QSettings saved(m_options.settings, QSettings::IniFormat);
        m_compact = saved.value("compact", m_compact).toBool();
        m_view = saved.value("show", m_view).toString();
        m_sortKey = saved.value("sort", m_sortKey).toString();
        m_descending = saved.value("descending", m_descending).toBool();
        m_recording = saved.value("history", m_recording).toBool();
        setSpan(saved.value("span", m_span).toInt());
    }
    m_limits = warnings::Limits::load(m_options.settings);

    // One nvidia-smi of each kind stays running and reports as it goes;
    // starting it for every reading cost more than the whole app.
    for (QProcess *process : {&m_gpuQuery, &m_gpuMonitor})
        process->setChildProcessModifier([] { prctl(PR_SET_PDEATHSIG, SIGKILL); });
    connect(&m_gpuQuery, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_gpuQuery.canReadLine())
            m_gpu = parseGpu(m_gpuQuery.readLine().trimmed());
        m_nvidia = !m_gpu.isEmpty();
    });
    connect(&m_gpuQuery, &QProcess::finished, this, [this](int code) {
        // Gone with nothing to show means there is no NVIDIA card to read.
        if (code != 0)
            m_gpu.clear();
        m_nvidia = !m_gpu.isEmpty();
    });
    connect(&m_gpuQuery, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            m_nvidia = false;
    });
    m_pmonQuiet.setSingleShot(true);
    m_pmonQuiet.setInterval(300);
    connect(&m_pmonQuiet, &QTimer::timeout, this, &Backend::readPmon);
    connect(&m_gpuMonitor, &QProcess::readyReadStandardOutput, this, [this] {
        m_pmon += m_gpuMonitor.readAllStandardOutput();
        m_pmonQuiet.start();
    });
    connect(&m_gpuMonitor, &QProcess::finished, this, &Backend::readPmon);
    connect(&m_windowQuery, &QProcess::finished, this, [this] {
        const QJsonArray clients = QJsonDocument::fromJson(m_windowQuery.readAllStandardOutput()).array();
        m_windows.clear();
        for (const QJsonValue &client : clients)
            m_windows.insert(client["pid"].toInt(), client["class"].toString());
    });

    connect(&m_timer, &QTimer::timeout, this, &Backend::refresh);
    if (m_options.interval > 0) {
        refresh();
        // The first sample has no rates yet, so the second comes quickly.
        QTimer::singleShot(600, this, &Backend::refresh);
        m_timer.start(m_options.interval);
    }
}

Backend::~Backend() {
    for (QProcess *process : {&m_gpuQuery, &m_gpuMonitor, &m_windowQuery}) {
        process->disconnect(this);
        if (process->state() != QProcess::NotRunning) {
            process->kill();
            process->waitForFinished(500);
        }
    }
    m_pool.waitForDone();
}

void Backend::queryTools() {
    auto start = [](QProcess &process, const QString &program, const QStringList &arguments) {
        if (!program.isEmpty() && process.state() == QProcess::NotRunning)
            process.start(program, arguments);
    };
    if (m_nvidia)
        start(m_gpuQuery, m_options.nvidiaSmi,
          {"--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,"
           "power.limit,fan.speed,clocks.gr,clocks.mem,utilization.encoder,utilization.decoder,name",
           "--format=csv,noheader,nounits", "-l", "2"});
    // Who is using the card is only shown on the list and the GPU tab.
    if (m_nvidia && !m_hidden && m_options.perAppGpu && (m_tab.isEmpty() || m_tab == "gpu"))
        start(m_gpuMonitor, m_options.nvidiaSmi, {"pmon", "-d", "4", "-s", "um"});
    else if (m_gpuMonitor.state() != QProcess::NotRunning)
        m_gpuMonitor.kill();
    start(m_windowQuery, m_options.hyprctl, {"clients", "-j"});
}

void Backend::readPmon() {
    const QByteArray sample = m_pmon;
    m_pmon.clear();
    if (sample.trimmed().isEmpty())
        return;
    if (sample.startsWith('#'))
        m_pmonHeader.clear();
    for (const QByteArray &line : sample.split('\n'))
        if (line.startsWith('#') && !m_pmonHeader.contains(line))
            m_pmonHeader += line + '\n';
    m_gpuProcesses = parsePmon(m_pmonHeader + sample);
}

void Backend::stopMonitors() {
    for (QProcess *process : {&m_gpuQuery, &m_gpuMonitor}) {
        if (process->state() == QProcess::NotRunning)
            continue;
        // Stopped on purpose, so its end says nothing about the card.
        const QSignalBlocker quiet(process);
        process->kill();
        process->waitForFinished(500);
    }
    m_pmonQuiet.stop();
    m_pmon.clear();
}

QHash<int, QPair<double, qint64>> Backend::parsePmon(const QByteArray &output) {
    QHash<int, QPair<double, qint64>> result;
    int pid = -1, sm = -1, fb = -1;
    for (const QByteArray &line : output.split('\n')) {
        QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.value(0) == "#") {
            // The column order differs between driver versions.
            parts.removeFirst();
            if (parts.contains("pid")) {
                pid = parts.indexOf("pid");
                sm = parts.indexOf("sm");
                fb = parts.indexOf("fb");
            }
            continue;
        }
        if (pid < 0 || sm < 0 || parts.size() <= std::max({pid, sm, fb}))
            continue;
        auto &entry = result[parts[pid].toInt()];
        entry.first += parts[sm].toDouble(); // "-" reads as 0
        if (fb >= 0)
            entry.second += parts[fb].toLongLong() * 1048576;
    }
    return result;
}

void Backend::setHidden(bool hidden) {
    if (hidden == m_hidden)
        return;
    m_hidden = hidden;
    // Neither the warnings nor the idle counters should span the gap.
    m_tracked.invalidate();
    if (hidden) {
        m_gpuMonitor.kill();
        m_idle.sample(0, false);
        m_idleHardware.sample(0);
        m_idleSince.start();
    }
    emit hiddenChanged();
    if (!hidden && m_options.interval > 0 && !m_paused) {
        refresh();
        QTimer::singleShot(600, this, &Backend::refresh);
    }
}

// A fraction of a full reading: no process is looked at, and nothing on
// screen is told.
void Backend::tick() {
    const double seconds = m_idleSince.restart() / 1000.0;
    if (!m_nvidia && m_options.sysfsGpu)
        m_gpu = sensors::gpu(m_options.sys);
    keepTotals(m_idle.sample(seconds, false).totals);
    keepHardware(m_idleHardware.sample(seconds));
}

void Backend::refresh() {
    if (m_paused || m_sampling)
        return;
    if (m_hidden) {
        tick();
        return;
    }
    m_sampling = true;
    queryTools();
    const double seconds = m_since.isValid() ? m_since.restart() / 1000.0 : 0;
    if (!m_since.isValid())
        m_since.start();
    m_pool.start([this, seconds] {
        const Snapshot snapshot = m_sampler.sample(seconds);
        QMetaObject::invokeMethod(this, [this, snapshot] {
            m_sampling = false;
            if (!m_paused)
                apply(snapshot);
        });
    });
}

// AMD and Intel: the card from /sys, and who uses it from each process's open
// files. Other users' files can't be read, so only your own apps show.
void Backend::readOtherGpu(double seconds) {
    m_gpu = sensors::gpu(m_options.sys);
    m_gpuProcesses.clear();
    if (m_gpu.isEmpty())
        return;
    QHash<int, quint64> times;
    double total = 0;
    for (const Proc &p : std::as_const(m_snapshot.processes)) {
        if (p.uid != getuid())
            continue;
        const sensors::Use use = sensors::process(p.pid, m_options.proc);
        if (!use.nanoseconds && !use.memory)
            continue;
        times.insert(p.pid, use.nanoseconds);
        double share = 0;
        if (seconds > 0 && m_gpuTime.contains(p.pid) && use.nanoseconds >= m_gpuTime.value(p.pid))
            share = std::min(100.0, (use.nanoseconds - m_gpuTime.value(p.pid)) / (seconds * 1e7));
        total += share;
        m_gpuProcesses.insert(p.pid, {share, use.memory});
    }
    m_gpuTime = times;
    // Where the driver doesn't say how busy the card is, its users add up to it.
    if (m_gpu.value("gpu").toDouble() < 0)
        m_gpu.insert("gpu", std::min(100.0, total));
}

void Backend::apply(const Snapshot &snapshot) {
    m_snapshot = snapshot;
    if (!m_nvidia && m_options.sysfsGpu)
        readOtherGpu(m_gpuSince.isValid() ? m_gpuSince.restart() / 1000.0 : (m_gpuSince.start(), 0));
    rebuild();
    watchForHogs();

    const Totals &t = m_snapshot.totals;
    const QStorageInfo root = QStorageInfo::root();
    m_stats = {{"cpu", t.cpu}, {"cpuTemperature", t.cpuTemperature}, {"cpuGHz", t.cpuGHz},
               {"memoryUsed", double(t.memoryUsed)}, {"memoryTotal", double(t.memoryTotal)},
               {"swapUsed", double(t.swapUsed)}, {"diskRead", t.diskRead}, {"diskWrite", t.diskWrite},
               {"diskFull", root.bytesTotal() > 0 ? 100.0 * (1.0 - double(root.bytesAvailable()) / root.bytesTotal()) : 0},
               {"netDown", t.netDown}, {"netUp", t.netUp}, {"uptime", t.uptime},
               {"hasGpu", !m_gpu.isEmpty()}};
    m_stats.insert(m_gpu);
    if (m_options.sysfsGpu)
        m_stats.insert(sensors::battery(m_options.sys));
    // For the Processes tab, whatever the list is filtered to.
    int windows = 0;
    const Row *busiest = nullptr;
    for (const Row &row : std::as_const(m_all)) {
        windows += row.app ? 1 : 0;
        if (!busiest || row.cpu > busiest->cpu)
            busiest = &row;
    }
    m_stats.insert("processes", int(m_snapshot.processes.size()));
    m_stats.insert("windows", windows);
    m_stats.insert("busiest", busiest ? busiest->name : QString());
    readHardware();
    if (m_snapshot.hardware.contains("volumes")) {
        for (const QVariant &entry : m_hardware.value("volumes").toList()) {
            const QVariantMap volume = entry.toMap();
            if (volume.value("path") == "/" && volume.value("total").toDouble() > 0)
                m_stats.insert("diskFull", 100 * volume.value("used").toDouble() / volume.value("total").toDouble());
        }
    }

    keepTotals(t);
    ++m_readings;
    emit updated();
    emit selectedChanged();
}

// Readings that aren't there yet are left out, not drawn as nothing.
void Backend::keepTotals(const Totals &t) {
    const QList<QPair<QString, double>> series{
        {"cpu", t.cpu},
        {"memory", t.memoryTotal ? 100.0 * t.memoryUsed / t.memoryTotal : 0},
        {"gpu", m_gpu.value("gpu").toDouble()},
        {"disk", t.diskRead + t.diskWrite},
        {"network", t.netDown + t.netUp}};
    for (const auto &[key, value] : series) {
        QVariantList list = m_history.value(key).toList();
        const bool rate = key == "cpu" || key == "disk" || key == "network";
        if (!(rate && m_readings == 0) && !(key == "gpu" && m_gpu.isEmpty()))
            push(list, value);
        m_history.insert(key, list);
    }
}

// Turns the snapshot into one row per app.
void Backend::rebuild() {
    const QVector<Proc> &all = m_snapshot.processes;
    const int self = int(QCoreApplication::applicationPid());

    // The tools this app runs to take its readings would flicker in and out.
    QVector<Proc> processes;
    for (const Proc &p : all)
        if (p.ppid != self)
            processes << p;
    m_snapshot.processes = processes;

    m_all.clear();
    m_members.clear();
    QHash<QString, QVariantList> histories;
    for (const Group &g : group(m_snapshot.processes)) {
        const Proc &root = m_snapshot.processes[g.root];
        Row row;
        row.id = QString::number(root.pid) + ':' + QString::number(root.started);
        row.pid = root.pid;
        row.uid = root.uid;
        row.process = root.name;
        row.user = userName(root.uid);
        row.command = root.command;
        row.started = root.started;
        row.count = g.members.size();
        QString windowClass;
        for (int i : g.members) {
            const Proc &p = m_snapshot.processes[i];
            row.cpu += p.cpu;
            row.memory += p.memory;
            row.threads += p.threads;
            if (p.disk >= 0)
                row.disk = std::max(row.disk, 0.0) + p.disk;
            const auto gpu = m_gpuProcesses.value(p.pid);
            row.gpu += gpu.first;
            row.vram += gpu.second;
            row.suspended = row.suspended || p.state == 'T';
            if (windowClass.isEmpty())
                windowClass = m_windows.value(p.pid);
        }
        row.app = !windowClass.isEmpty();

        AppInfo::Entry entry = m_apps.find(root.name);
        if (entry.name.isEmpty() && row.app)
            entry = m_apps.find(windowClass);
        row.name = entry.name.isEmpty() ? m_apps.title(root.name) : entry.name;
        row.icon = entry.icon;
        // Where the thing being run is: a script before its interpreter.
        row.location = root.script.startsWith('/') ? root.script : root.exe;

        QVariantList history = m_cpuHistory.value(row.id);
        push(history, row.cpu);
        histories.insert(row.id, history);
        m_members.insert(row.id, g.members);
        m_all << row;
    }
    m_cpuHistory = histories;
    show();
}

// Filters and sorts the rows into the list.
void Backend::show() {
    QVector<Row> rows;
    const QString needle = m_filter.trimmed();
    for (const Row &row : m_all) {
        if ((m_view == "apps" && !row.app) || (m_view == "background" && row.app))
            continue;
        if (!needle.isEmpty()) {
            bool match = row.name.contains(needle, Qt::CaseInsensitive);
            for (int i : m_members.value(row.id)) {
                const Proc &p = m_snapshot.processes[i];
                match = match || p.name.contains(needle, Qt::CaseInsensitive)
                    || p.command.contains(needle, Qt::CaseInsensitive) || QString::number(p.pid) == needle;
            }
            if (!match)
                continue;
        }
        rows << row;
    }

    const auto less = [this](const Row &a, const Row &b) {
        if (m_sortKey == "name")
            return a.name.compare(b.name, Qt::CaseInsensitive) < 0;
        if (m_sortKey == "memory")
            return a.memory < b.memory;
        if (m_sortKey == "gpu")
            return a.gpu != b.gpu ? a.gpu < b.gpu : a.vram < b.vram;
        if (m_sortKey == "disk")
            return a.disk < b.disk;
        if (m_sortKey == "pid")
            return a.pid < b.pid;
        if (m_sortKey == "user")
            return a.user.compare(b.user, Qt::CaseInsensitive) < 0;
        if (m_sortKey == "threads")
            return a.threads < b.threads;
        if (m_sortKey == "vram")
            return a.vram < b.vram;
        // Idle apps all read 0%, so memory orders them.
        return qRound(a.cpu * 10) != qRound(b.cpu * 10) ? a.cpu < b.cpu : a.memory < b.memory;
    };
    std::stable_sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
        return m_descending ? less(b, a) : less(a, b);
    });

    // While the pointer is over the list, rows stay put under it.
    if (m_holdOrder) {
        QHash<QString, int> place;
        for (int i = 0; i < m_model.rows().size(); ++i)
            place.insert(m_model.rows()[i].id, i);
        std::stable_sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            return place.value(a.id, INT_MAX) < place.value(b.id, INT_MAX);
        });
    }
    m_model.sync(rows);

    if (!m_wanted.isEmpty() && m_model.indexOf(m_wanted) >= 0) {
        m_selected = m_wanted;
        m_picked = true;
        m_wanted.clear();
        emit selectedChanged();
        emit revealed();
    }
    if (!m_picked || m_model.indexOf(m_selected) < 0) {
        m_picked = false;
        const QString top = m_model.count() ? m_model.rows().first().id : QString();
        if (top != m_selected) {
            m_selected = top;
            emit selectedChanged();
        }
    }
}

const Row *Backend::selectedRow() const {
    const int at = m_model.indexOf(m_selected);
    return at < 0 ? nullptr : &m_model.rows()[at];
}

QVariantMap Backend::selected() const {
    const Row *row = selectedRow();
    if (!row)
        return {};
    QVector<int> members = m_members.value(row->id);
    std::sort(members.begin(), members.end(), [this](int a, int b) {
        const Proc &x = m_snapshot.processes[a], &y = m_snapshot.processes[b];
        return x.cpu != y.cpu ? x.cpu > y.cpu : x.memory > y.memory;
    });
    QVariantList children;
    for (int i : members) {
        const Proc &p = m_snapshot.processes[i];
        children << QVariantMap{{"pid", p.pid}, {"name", p.name}, {"command", p.command}, {"cpu", p.cpu},
                                {"memory", double(p.memory)}};
    }
    static const double ticks = sysconf(_SC_CLK_TCK);
    return {{"id", row->id}, {"name", row->name}, {"icon", row->icon}, {"command", row->command},
            {"pid", row->pid}, {"user", userName(row->uid)}, {"threads", row->threads},
            {"running", std::max(0.0, m_snapshot.totals.uptime - row->started / ticks)},
            {"memory", double(row->memory)}, {"vram", double(row->vram)}, {"suspended", row->suspended},
            {"own", row->uid == getuid()}, {"self", row->pid == QCoreApplication::applicationPid()},
            {"history", m_cpuHistory.value(row->id)}, {"children", children}, {"location", row->location},
            {"priority", priority(row->pid)}};
}

QVariantMap Backend::target(int pid) const {
    const Row *row = selectedRow();
    if (!row)
        return {};
    QVariantList pids;
    QString name = row->name;
    bool dangerous = false;
    for (int i : m_members.value(row->id)) {
        const Proc &p = m_snapshot.processes[i];
        if (pid && p.pid != pid)
            continue;
        if (pid)
            name = p.name;
        dangerous = dangerous || critical(p.name);
        pids << QVariantMap{{"pid", p.pid}, {"started", QString::number(p.started)}};
    }
    if (pids.isEmpty())
        return {};
    return {{"name", name}, {"processes", pids}, {"count", pids.size()}, {"critical", dangerous},
            {"own", row->uid == getuid()}, {"root", pid ? pid : row->pid}};
}

void Backend::send(const QVariantMap &target, const QString &action) {
    int signal = 0;
    if (action == "end")
        signal = SIGTERM;
    else if (action == "kill")
        signal = SIGKILL;
    else if (action == "suspend")
        signal = SIGSTOP;
    else if (action == "resume")
        signal = SIGCONT;
    else
        return;

    bool denied = false;
    QStringList others; // another user's, so they need a password
    for (const QVariant &entry : target.value("processes").toList()) {
        const QVariantMap process = entry.toMap();
        const int pid = process.value("pid").toInt();
        // Never init, a process group (zero or negative), or this app.
        if (pid <= 1 || pid == QCoreApplication::applicationPid())
            continue;
        // The number may belong to a different program by now.
        if (Sampler::startTime(pid) != process.value("started").toString().toULongLong())
            continue;
        if (::kill(pid, signal) != 0) {
            if (errno == EPERM)
                others << QString::number(pid);
            denied = denied || errno == EPERM;
            continue;
        }
        // A suspended process can't act on a request to quit until it runs.
        if (signal == SIGTERM)
            ::kill(pid, SIGCONT);
    }
    setError(denied && m_options.pkexec.isEmpty()
                 ? tr("%1 belongs to another user, so it needs administrator rights.").arg(target.value("name").toString())
                 : QString());
    if (!others.isEmpty() && !m_options.pkexec.isEmpty()) {
        sendAsAdministrator(others, signal == SIGKILL ? "KILL" : signal == SIGSTOP ? "STOP"
                                    : signal == SIGCONT ? "CONT" : "TERM",
                            target.value("name").toString());
    }
    if (m_options.interval > 0)
        QTimer::singleShot(400, this, &Backend::refresh);
}

// The system's own dialog asks for the password; this app never sees it.
void Backend::sendAsAdministrator(const QStringList &pids, const char *signal, const QString &name) {
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, name](int code) {
        // 126 is a dismissed password prompt, which needs no complaint.
        if (code != 0 && code != 126)
            setError(tr("Couldn't change %1.").arg(name));
        process->deleteLater();
        if (m_options.interval > 0)
            refresh();
    });
    process->start(m_options.pkexec, QStringList{"/usr/bin/kill", "-s", signal, "--"} + pids);
}

void Backend::select(const QString &id) {
    m_picked = true;
    if (id == m_selected)
        return;
    m_selected = id;
    setError({});
    emit selectedChanged();
}

void Backend::selectOffset(int offset) {
    if (!m_model.count())
        return;
    const int at = std::clamp(m_model.indexOf(m_selected) + offset, 0, m_model.count() - 1);
    select(m_model.rows()[at].id);
}

void Backend::setFilter(const QString &filter) {
    if (filter == m_filter)
        return;
    m_filter = filter;
    const bool hold = m_holdOrder;
    m_holdOrder = false;
    show();
    m_holdOrder = hold;
    emit viewChanged();
}

void Backend::setView(const QString &view) {
    if (view == m_view)
        return;
    m_view = view;
    remember("show", view);
    show();
    emit viewChanged();
}

void Backend::sortBy(const QString &key) {
    if (key == m_sortKey) {
        m_descending = !m_descending;
    } else {
        m_sortKey = key;
        m_descending = key != "name" && key != "user" && key != "pid";
    }
    remember("sort", m_sortKey);
    remember("descending", m_descending);
    // Asking for an order overrides holding the old one.
    const bool hold = m_holdOrder;
    m_holdOrder = false;
    show();
    m_holdOrder = hold;
    emit viewChanged();
}

void Backend::setPaused(bool paused) {
    if (paused == m_paused)
        return;
    m_paused = paused;
    emit pausedChanged();
    if (paused)
        stopMonitors();
    if (!paused) {
        m_since.invalidate();
        refresh();
    }
}

void Backend::setHoldOrder(bool hold) {
    if (hold == m_holdOrder)
        return;
    m_holdOrder = hold;
    if (!hold)
        show();
    emit holdOrderChanged();
}

// What the background reader saw is preferred: it has been watching for longer
// than a window just opened. Without it the app watches for itself.
void Backend::watchForHogs() {
    QVector<warnings::Usage> apps;
    for (const Row &row : m_all)
        apps << warnings::Usage{row.id, row.process, row.name, row.cpu, row.memory};
    const double seconds = m_tracked.isValid() ? m_tracked.restart() / 1000.0 : 0;
    if (!m_tracked.isValid())
        m_tracked.start();
    const QVariantList own = m_tracker.update(apps, seconds, m_limits);
    const warnings::Limits saved = warnings::Limits::load(m_options.settings);
    // GomaBar changes the same settings.
    if (!m_options.settings.isEmpty() && !(saved == m_limits)) {
        m_limits = saved;
        emit limitsChanged();
    }
    QVariantList shared;
    m_found = warnings::read(m_options.shared, &shared) ? shared : own;

    // Only apps still running, under the names the list shows.
    QVariantList hogs;
    for (const QVariant &entry : warnings::wanted(m_found, m_limits)) {
        QVariantMap hog = entry.toMap();
        for (const Row &row : m_all) {
            if (row.id == hog.value("key").toString()) {
                hog.insert("name", row.name);
                hogs << hog;
                break;
            }
        }
    }
    if (hogs != m_hogs) {
        m_hogs = hogs;
        emit hogsChanged();
    }
}

// The snapshot's parts, with their last two minutes and the apps that use most.
void Backend::keepHardware(const QVariantMap &hardware) {
    QVariantMap history;
    auto keep = [&](const QString &key, double value) {
        QVariantList list = m_hardwareHistory.value(key).toList();
        const bool card = key == "vram" || key == "watts" || key == "gpuTemperature";
        if (card ? !m_gpu.isEmpty() : m_readings > 0)
            push(list, value);
        history.insert(key, list);
    };
    for (const QVariant &entry : hardware.value("threads").toList()) {
        const QVariantMap thread = entry.toMap();
        keep("thread " + thread.value("index").toString(), thread.value("usage").toDouble());
    }
    for (const QVariant &entry : hardware.value("disks").toList()) {
        const QVariantMap disk = entry.toMap();
        keep("read " + disk.value("name").toString(), disk.value("read").toDouble());
        keep("write " + disk.value("name").toString(), disk.value("write").toDouble());
    }
    for (const QVariant &entry : hardware.value("networks").toList()) {
        const QVariantMap network = entry.toMap();
        keep("down " + network.value("name").toString(), network.value("down").toDouble());
        keep("up " + network.value("name").toString(), network.value("up").toDouble());
    }
    keep("vram", m_gpu.value("vramUsed").toDouble());
    keep("watts", m_gpu.value("gpuWatts").toDouble());
    keep("gpuTemperature", m_gpu.value("gpuTemperature").toDouble());
    m_hardwareHistory = history;
}

void Backend::readHardware() {
    m_hardware = m_snapshot.hardware;
    keepHardware(m_hardware);
    m_hardware.insert("history", m_hardwareHistory);
    // A reading may bring its own, as the screenshot tool's stand-in machine does.
    if (!m_hardware.contains("volumes"))
        m_hardware.insert("volumes", Hardware::volumes());

    auto top = [this](auto Row::*field) {
        QVector<Row> rows = m_all;
        std::stable_sort(rows.begin(), rows.end(), [field](const Row &a, const Row &b) { return a.*field > b.*field; });
        QVariantList result;
        for (int i = 0; i < std::min<int>(8, rows.size()) && rows[i].*field > 0; ++i)
            result << QVariantMap{{"key", rows[i].id}, {"name", rows[i].name}, {"icon", rows[i].icon},
                                  {"value", double(rows[i].*field)}};
        return result;
    };
    m_hardware.insert("topCpu", top(&Row::cpu));
    m_hardware.insert("topMemory", top(&Row::memory));
    m_hardware.insert("topVram", top(&Row::vram));
}

QVariantMap Backend::limits() const {
    return m_limits.map();
}

void Backend::setLimits(const warnings::Limits &limits) {
    m_limits = limits;
    m_limits.save(m_options.settings);
    emit limitsChanged();
    const QVariantList hogs = warnings::wanted(m_hogs, m_limits);
    if (hogs != m_hogs) {
        m_hogs = hogs;
        emit hogsChanged();
    }
}

void Backend::setLimit(const QString &name, int value) {
    warnings::Limits limits = m_limits;
    limits.set(name, value);
    setLimits(limits);
}

void Backend::ignore(const QString &process) {
    warnings::Limits limits = m_limits;
    if (!process.isEmpty() && !limits.ignored.contains(process))
        limits.ignored << process;
    setLimits(limits);
}

void Backend::unignore(const QString &process) {
    warnings::Limits limits = m_limits;
    limits.ignored.removeAll(process);
    setLimits(limits);
}

void Backend::reveal(const QString &id) {
    m_wanted = id;
    const bool hold = m_holdOrder;
    m_holdOrder = false;
    m_filter.clear();
    m_view = "all";
    show();
    m_holdOrder = hold;
    emit viewChanged();
}

QString Backend::defaultSettings() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/gomatask/settings.ini";
}

void Backend::setCompact(bool compact) {
    if (compact == m_compact)
        return;
    m_compact = compact;
    remember("compact", compact);
    emit compactChanged();
}

void Backend::remember(const QString &key, const QVariant &value) {
    if (!m_options.settings.isEmpty())
        QSettings(m_options.settings, QSettings::IniFormat).setValue(key, value);
}

void Backend::setTab(const QString &tab) {
    if (tab == m_tab)
        return;
    m_tab = tab; // not kept: the app always opens on the processes
    emit tabChanged();
    // Starts or stops the per-app GPU figures at once.
    if (m_options.interval > 0 && !m_paused)
        queryTools();
}

void Backend::setShortcut(bool on) {
    const bool changed = shortcut::set(m_options.hypr, on);
    setError(changed ? QString() : tr("The Hyprland config couldn't be changed."));
    if (changed && !m_options.hyprctl.isEmpty())
        QProcess::startDetached(m_options.hyprctl, {"reload"});
    emit shortcutChanged();
}

void Backend::setSpan(int span) {
    if ((span != 30 && span != 60 && span != 150) || span == m_span)
        return;
    m_span = span;
    remember("span", span);
    emit spanChanged();
}

double Backend::chartScale(const QString &key, double fallback) const {
    if (m_scales.contains(key))
        return m_scales.value(key);
    if (m_options.settings.isEmpty())
        return fallback;
    return QSettings(m_options.settings, QSettings::IniFormat).value("scales/" + key, fallback).toDouble();
}

void Backend::setChartScale(const QString &key, double value) {
    m_scales.insert(key, value);
    remember("scales/" + key, value);
}

void Backend::copy(const QString &text, const QString &name) {
    if (auto *clipboard = qobject_cast<QGuiApplication *>(QCoreApplication::instance()) ? QGuiApplication::clipboard() : nullptr)
        clipboard->setText(text);
    emit copied(name.isEmpty() ? text : name);
}

void Backend::setRecording(bool recording) {
    if (recording == m_recording)
        return;
    m_recording = recording;
    remember("history", recording);
    emit recordingChanged();
}

QVariantMap Backend::historyRange(int minutes) const {
    return history::load(m_options.records, QDateTime::currentDateTime(), std::clamp(minutes, 1, 10080), 300);
}

QVariantList Backend::gameSessions() const {
    return games::load(m_options.records, 5);
}

void Backend::clearHistory() {
    if (!m_options.records.isEmpty())
        history::clear(m_options.records);
}

double Backend::memoryOf(const QString &program) const {
    double total = 0;
    for (const Row &row : m_all)
        if (row.process == program)
            total += row.memory;
    return total;
}

void Backend::runAsAdministrator(const QStringList &command, const QString &name) {
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, name](int code) {
        if (code != 0 && code != 126)
            setError(tr("Couldn't change %1.").arg(name));
        process->deleteLater();
        if (m_options.interval > 0)
            refresh();
    });
    process->start(m_options.pkexec, command);
}

// Linux keeps a priority for each thread. Lowering is free; raising is the
// administrator's to allow. Apps put some threads of their own further down,
// and those are left where they are: Low never raises anything, and High and
// Normal move only what is at the app's general level or where we put it.
void Backend::setPriority(const QVariantMap &target, const QString &level) {
    const int nice = level == "high" ? -5 : level == "low" ? 10 : level == "normal" ? 0 : -100;
    if (nice == -100)
        return;
    auto current = [](uint thread, int fallback) {
        errno = 0;
        const int value = ::getpriority(PRIO_PROCESS, thread);
        return errno == 0 ? value : fallback;
    };
    // Where the app as a whole stands: its first process.
    const int general = current(target.value("root").toUInt(), 0);

    QStringList refused;
    for (const QVariant &entry : target.value("processes").toList()) {
        const QVariantMap process = entry.toMap();
        const int pid = process.value("pid").toInt();
        if (pid <= 1 || Sampler::startTime(pid) != process.value("started").toString().toULongLong())
            continue;
        for (const QString &thread : QDir("/proc/" + QString::number(pid) + "/task").entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const int now = current(thread.toUInt(), nice);
            const bool usual = now == general || now == 10 || now == -5;
            const bool move = level == "low" ? now < nice
                : level == "high" ? now > nice && (usual || now <= 0)
                : now != nice && usual;
            if (move && ::setpriority(PRIO_PROCESS, thread.toUInt(), nice) != 0 && (errno == EPERM || errno == EACCES))
                refused << thread;
        }
    }
    const QString name = target.value("name").toString();
    setError(!refused.isEmpty() && m_options.pkexec.isEmpty() ? tr("Couldn't change %1.").arg(name) : QString());
    if (!refused.isEmpty() && !m_options.pkexec.isEmpty())
        runAsAdministrator(QStringList{"/usr/bin/renice", "-n", QString::number(nice), "-p"} + refused, name);
    emit selectedChanged();
    if (m_options.interval > 0)
        QTimer::singleShot(400, this, &Backend::refresh);
}

QString Backend::run(const QString &command, bool terminal) {
    const QString line = command.trimmed();
    if (line.isEmpty())
        return tr("Type a command first.");
    // Catches a misspelt name, which would otherwise fail without a word.
    const QString first = line.section(' ', 0, 0);
    QProcess check;
    check.start("sh", {"-c", "command -v -- \"$1\" >/dev/null", "sh", first});
    if (!first.contains('=') && !first.startsWith('(') && check.waitForFinished(2000) && check.exitCode() != 0)
        return tr("There is no program called %1.").arg(first);

    QStringList arguments = terminal
        ? QStringList{"xdg-terminal-exec", "sh", "-c", "eval \"$1\"; exec \"${SHELL:-sh}\"", "sh", line}
        : QStringList{"sh", "-c", line};
    // Its own scope, where uwsm is there, so it outlives this app.
    if (!QStandardPaths::findExecutable("uwsm-app").isEmpty())
        arguments = QStringList{"uwsm-app", "--"} + arguments;
    const QString program = arguments.takeFirst();
    return QProcess::startDetached(program, arguments, QDir::homePath()) ? QString() : tr("It could not be started.");
}

QVariantList Backend::describe(const QHash<int, QStringList> &holders) const {
    QHash<int, const Row *> rows;
    for (const Row &row : m_all)
        for (int i : m_members.value(row.id))
            rows.insert(m_snapshot.processes[i].pid, &row);
    QList<int> pids = holders.keys();
    std::sort(pids.begin(), pids.end());
    QVariantList results;
    for (int pid : std::as_const(pids)) {
        const Row *row = rows.value(pid);
        QString name = row ? row->name : QString();
        for (const Proc &p : m_snapshot.processes)
            if (name.isEmpty() && p.pid == pid)
                name = p.name;
        const QStringList &what = holders[pid];
        results << QVariantMap{{"pid", pid}, {"key", row ? row->id : QString()}, {"name", name},
                               {"icon", row ? row->icon : QString()},
                               {"what", what.size() > 1 ? what.first() + "  " + tr("+%1 more").arg(what.size() - 1) : what.value(0)}};
    }
    return results;
}

QVariantMap Backend::find(const QString &text) const {
    const finder::Query query = finder::parse(text);
    if (!query.valid())
        return {{"results", QVariantList()}, {"message", tr("That is neither a port nor a file that exists.")}, {"more", false}};
    const QVariantList results = describe(finder::holders(query, m_options.proc));
    // Other users' processes can't be looked into without a password.
    const bool unclaimed = query.port ? !finder::sockets(query.port, m_options.proc).isEmpty() : true;
    const bool more = !m_options.pkexec.isEmpty() && unclaimed && (query.port ? results.isEmpty() : true);
    QString message;
    if (results.isEmpty())
        message = query.port && unclaimed ? tr("In use, but not by any of your programs.")
                : query.port ? tr("Nothing is using port %1.").arg(query.port)
                             : tr("None of your programs are using it.");
    return {{"results", results}, {"message", message}, {"more", more}};
}

void Backend::findAsAdministrator(const QString &text) {
    const finder::Query query = finder::parse(text);
    const QStringList arguments = finder::findArguments(query, m_options.proc);
    if (arguments.isEmpty() || m_options.pkexec.isEmpty()) {
        emit found(find(text));
        return;
    }
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, query, text](int code) {
        process->deleteLater();
        // 126 is a dismissed password prompt. find also exits with 1 when a
        // process ends while it looks, so what it did print still counts.
        if (code == 126 || code == 127) {
            emit found(find(text));
            return;
        }
        const QVariantList results = describe(finder::parseFound(process->readAllStandardOutput(), query, m_options.proc));
        emit found({{"results", results}, {"message", results.isEmpty() ? tr("Nothing is using it.") : QString()},
                    {"more", false}});
    });
    process->start(m_options.pkexec, QStringList{"/usr/bin/find"} + arguments);
}

void Backend::openLocation(const QString &path) {
    const QFileInfo info(path);
    if (info.exists())
        QProcess::startDetached("xdg-open", {info.isDir() ? path : info.absolutePath()});
    else
        setError(tr("That file is no longer there."));
}

void Backend::setError(const QString &error) {
    if (error == m_error)
        return;
    m_error = error;
    emit errorChanged();
}

#include "sampler.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <algorithm>
#include <unistd.h>

namespace {

QByteArray read(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// The fields of a stat line after the command, which may itself hold spaces
// and parentheses. Field 0 here is the state.
QList<QByteArray> statFields(const QByteArray &stat) {
    const qsizetype end = stat.lastIndexOf(')');
    return end < 0 ? QList<QByteArray>() : stat.mid(end + 2).trimmed().split(' ');
}

QString baseName(const QString &path) {
    return path.mid(path.lastIndexOf('/') + 1);
}

// Interpreters say nothing about what is running; the script does.
bool interpreter(const QString &name) {
    return name == "bash" || name == "sh" || name == "node" || name == "electron" || name == "java"
        || name == "ruby" || name.startsWith("python") || name.startsWith("node-");
}

// "index.js" says nothing; the package or folder it sits in does.
QString scriptName(const QString &path) {
    const QString file = baseName(path);
    static const QStringList vague{"index", "main", "cli", "server", "app", "run", "__main__", "start", "worker"};
    if (!vague.contains(file.section('.', 0, 0)))
        return file;
    QStringList folders = path.split('/', Qt::SkipEmptyParts);
    folders.removeLast();
    const qsizetype modules = folders.lastIndexOf("node_modules");
    if (modules >= 0 && modules + 1 < folders.size()) {
        QString package = folders[modules + 1];
        if (package.startsWith('@') && modules + 2 < folders.size())
            package += '/' + folders[modules + 2];
        return package + " (" + file + ')';
    }
    static const QStringList plain{"src", "dist", "bin", "lib", "build", "out", "."};
    while (!folders.isEmpty() && plain.contains(folders.last()))
        folders.removeLast();
    return folders.isEmpty() ? file : folders.last() + '/' + file;
}

} // namespace

Sampler::Sampler(const QString &proc, const QString &sys) : m_proc(proc), m_sys(sys), m_hardware(proc, sys) {}

quint64 Sampler::startTime(int pid, const QString &proc) {
    const QList<QByteArray> fields = statFields(read(proc + '/' + QString::number(pid) + "/stat"));
    return fields.size() > 19 ? fields[19].toULongLong() : 0;
}

Snapshot Sampler::sample(double seconds, bool processes) {
    Snapshot snapshot;
    quint64 elapsed = 0;
    readTotals(snapshot.totals, seconds, &elapsed);
    m_totals = snapshot.totals;

    if (!processes)
        return snapshot;
    snapshot.hardware = m_hardware.sample(seconds);

    static const qint64 pageSize = sysconf(_SC_PAGESIZE);
    QHash<int, Previous> seen;
    const QStringList entries = QDir(m_proc).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &entry : entries) {
        bool number = false;
        const int pid = entry.toInt(&number);
        if (!number)
            continue;
        const QString directory = m_proc + '/' + entry;
        const QByteArray stat = read(directory + "/stat");
        const QList<QByteArray> fields = statFields(stat);
        if (fields.size() < 20)
            continue;

        Proc p;
        p.pid = pid;
        p.state = fields[0].isEmpty() ? '?' : fields[0][0];
        p.ppid = fields[1].toInt();
        if (pid == 2 || p.ppid == 2 || p.state == 'Z')
            continue;
        const quint64 ticks = fields[11].toULongLong() + fields[12].toULongLong();
        p.threads = fields[17].toInt();
        p.started = fields[19].toULongLong();
        p.uid = QFileInfo(directory).ownerId();

        const QList<QByteArray> statm = read(directory + "/statm").split(' ');
        if (statm.size() > 2)
            p.memory = std::max<qint64>(0, statm[1].toLongLong() - statm[2].toLongLong()) * pageSize;

        p.exe = QFile::symLinkTarget(directory + "/exe");
        if (p.exe.endsWith(" (deleted)"))
            p.exe.chop(10);

        QByteArray raw = read(directory + "/cmdline");
        while (raw.endsWith('\0'))
            raw.chop(1);
        QStringList arguments;
        for (const QByteArray &argument : raw.split('\0'))
            arguments << QString::fromUtf8(argument);
        // Chromium and friends rewrite their arguments into one long string.
        if (arguments.size() == 1 && arguments[0].contains(" --"))
            arguments = arguments[0].split(' ', Qt::SkipEmptyParts);
        p.command = arguments.join(' ').simplified();

        const qsizetype open = stat.indexOf('(');
        const QString comm = QString::fromUtf8(stat.mid(open + 1, stat.lastIndexOf(')') - open - 1));
        // The kernel cuts comm at 15 characters; the program's own file name
        // says the rest.
        p.name = comm;
        for (const QString &candidate : {baseName(p.exe), arguments.isEmpty() ? QString() : baseName(arguments[0])}) {
            if (comm.size() >= 15 && candidate.startsWith(comm)) {
                p.name = candidate;
                break;
            }
        }
        if (interpreter(p.name) || p.name == "MainThread") {
            for (int i = 1; i < arguments.size(); ++i) {
                if (arguments[i].startsWith('-') || arguments[i].isEmpty()) {
                    // What follows -c or -e is code, not a file name.
                    if (arguments[i] == "-c" || arguments[i] == "-e")
                        break;
                    continue;
                }
                const QString script = baseName(arguments[i]);
                if (!script.isEmpty() && script != "." && !script.contains(' ')) {
                    p.name = scriptName(arguments[i]);
                    p.script = arguments[i];
                }
                break;
            }
        }

        const QByteArray io = read(directory + "/io");
        qint64 bytes = -1;
        if (!io.isEmpty()) {
            bytes = 0;
            for (const QByteArray &line : io.split('\n'))
                if (line.startsWith("read_bytes:") || line.startsWith("write_bytes:"))
                    bytes += line.mid(line.indexOf(':') + 1).trimmed().toLongLong();
        }

        const Previous before = m_previous.value(pid);
        const bool same = before.started == p.started;
        if (same && elapsed > 0 && ticks >= before.ticks)
            p.cpu = 100.0 * double(ticks - before.ticks) / double(elapsed);
        if (bytes >= 0) {
            p.disk = same && before.bytes >= 0 && seconds > 0
                ? std::max<qint64>(0, bytes - before.bytes) / seconds : 0;
        }
        seen.insert(pid, {p.started, ticks, bytes});
        snapshot.processes << p;
    }
    m_previous = seen;
    return snapshot;
}

void Sampler::readTotals(Totals &totals, double seconds, quint64 *elapsedTicks) {
    const QList<QByteArray> cpu = read(m_proc + "/stat").split('\n').value(0).simplified().split(' ');
    if (cpu.size() > 8) {
        quint64 total = 0;
        for (int i = 1; i <= 8; ++i)
            total += cpu[i].toULongLong();
        const quint64 idle = cpu[4].toULongLong() + cpu[5].toULongLong();
        if (m_cpuTotal && total > m_cpuTotal) {
            *elapsedTicks = total - m_cpuTotal;
            totals.cpu = std::clamp(100.0 * (1.0 - double(qint64(idle - m_cpuIdle)) / double(*elapsedTicks)), 0.0, 100.0);
        }
        m_cpuTotal = total;
        m_cpuIdle = idle;
    }

    QHash<QByteArray, qint64> memory;
    for (const QByteArray &line : read(m_proc + "/meminfo").split('\n')) {
        const QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.size() > 1)
            memory.insert(parts[0].chopped(1), parts[1].toLongLong() * 1024);
    }
    totals.memoryTotal = memory.value("MemTotal");
    totals.memoryUsed = totals.memoryTotal - memory.value("MemAvailable");
    totals.swapUsed = memory.value("SwapTotal") - memory.value("SwapFree");

    totals.uptime = read(m_proc + "/uptime").split(' ').value(0).toDouble();

    // Whole physical disks only, so partitions and mapped devices don't count
    // the same bytes twice.
    qint64 diskRead = 0, diskWrite = 0;
    for (const QByteArray &line : read(m_proc + "/diskstats").split('\n')) {
        const QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.size() > 9 && QFileInfo::exists(m_sys + "/block/" + QString::fromLatin1(parts[2]) + "/device")) {
            diskRead += parts[5].toLongLong() * 512;
            diskWrite += parts[9].toLongLong() * 512;
        }
    }
    // Physical network cards only, so tunnels and bridges don't count twice.
    qint64 down = 0, up = 0;
    for (const QByteArray &line : read(m_proc + "/net/dev").split('\n')) {
        const qsizetype colon = line.indexOf(':');
        if (colon < 0)
            continue;
        const QString interface = QString::fromLatin1(line.left(colon).trimmed());
        const QList<QByteArray> parts = line.mid(colon + 1).simplified().split(' ');
        if (parts.size() > 8 && QFileInfo::exists(m_sys + "/class/net/" + interface + "/device")) {
            down += parts[0].toLongLong();
            up += parts[8].toLongLong();
        }
    }
    auto rate = [seconds](qint64 now, qint64 &before) {
        const double result = before >= 0 && seconds > 0 ? std::max<qint64>(0, now - before) / seconds : 0;
        before = now;
        return result;
    };
    totals.diskRead = rate(diskRead, m_diskRead);
    totals.diskWrite = rate(diskWrite, m_diskWrite);
    totals.netDown = rate(down, m_netDown);
    totals.netUp = rate(up, m_netUp);

    const QDir hwmon(m_sys + "/class/hwmon");
    for (const QString &entry : hwmon.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString directory = hwmon.filePath(entry);
        const QByteArray name = read(directory + "/name").trimmed();
        // temp1 is the whole package on Intel and AMD alike.
        if (name == "coretemp" || name == "k10temp" || name == "zenpower") {
            totals.cpuTemperature = read(directory + "/temp1_input").trimmed().toDouble() / 1000.0;
            break;
        }
    }

    // The fastest core is the one that says how hard the chip is boosting.
    double fastest = 0;
    const QDir cpus(m_sys + "/devices/system/cpu");
    for (const QString &entry : cpus.entryList({"cpu[0-9]*"}, QDir::Dirs))
        fastest = std::max(fastest, read(cpus.filePath(entry) + "/cpufreq/scaling_cur_freq").trimmed().toDouble());
    if (fastest > 0)
        totals.cpuGHz = fastest / 1e6;
}

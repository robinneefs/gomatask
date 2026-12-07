#include "hardware.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QNetworkInterface>
#include <QSet>
#include <QStorageInfo>

#include <algorithm>

namespace {

QByteArray read(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// "0-15" or "0,2,4-7", as the kernel lists processors.
QSet<int> cpuList(const QByteArray &list) {
    QSet<int> result;
    for (const QByteArray &part : list.trimmed().split(',')) {
        if (part.isEmpty())
            continue;
        const QList<QByteArray> range = part.split('-');
        for (int i = range.first().toInt(); i <= range.last().toInt(); ++i)
            result << i;
    }
    return result;
}

double rate(quint64 now, quint64 before, double seconds) {
    return seconds > 0 && now >= before ? (now - before) / seconds : 0;
}

} // namespace

Hardware::Hardware(const QString &proc, const QString &sys) : m_proc(proc), m_sys(sys) {
    for (const QByteArray &line : read(m_proc + "/cpuinfo").split('\n')) {
        if (line.startsWith("model name")) {
            m_model = QString::fromUtf8(line.mid(line.indexOf(':') + 1)).simplified();
            break;
        }
    }
}

QVariantMap Hardware::sample(double seconds) {
    const QList<QByteArray> load = read(m_proc + "/loadavg").split(' ');
    return {{"model", m_model},
            {"threads", threads()},
            {"load", load.size() > 2 ? QString::fromLatin1(load.mid(0, 3).join(' ')) : QString()},
            {"memory", memory()},
            {"disks", disks(seconds)},
            {"networks", networks(seconds)}};
}

QVariantList Hardware::threads() {
    // Intel's hybrid chips list their efficiency cores here.
    const QSet<int> efficiency = cpuList(read(m_sys + "/devices/cpu_atom/cpus"));
    QVariantList result;
    for (const QByteArray &line : read(m_proc + "/stat").split('\n')) {
        const QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.size() < 9 || !parts[0].startsWith("cpu") || parts[0].size() < 4)
            continue;
        const int index = parts[0].mid(3).toInt();
        quint64 total = 0;
        for (int i = 1; i <= 8; ++i)
            total += parts[i].toULongLong();
        const quint64 idle = parts[4].toULongLong() + parts[5].toULongLong();
        const QString key = QString::fromLatin1(parts[0]);
        const bool known = m_previous.contains(key);
        const Counter before = m_previous.value(key);
        double usage = 0;
        if (known && total > before.first)
            usage = std::clamp(100.0 * (1.0 - double(qint64(idle - before.second)) / double(total - before.first)), 0.0, 100.0);
        m_previous.insert(key, {total, idle});
        result << QVariantMap{{"index", index}, {"usage", usage}, {"efficiency", efficiency.contains(index)}};
    }
    return result;
}

QVariantMap Hardware::memory() const {
    QHash<QByteArray, double> values;
    for (const QByteArray &line : read(m_proc + "/meminfo").split('\n')) {
        const QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.size() > 1)
            values.insert(parts[0].chopped(1), parts[1].toDouble() * 1024);
    }
    const double total = values.value("MemTotal");
    const double available = values.value("MemAvailable");
    return {{"total", total},
            {"used", total - available},
            {"available", available},
            {"free", values.value("MemFree")},
            // Given back as soon as something else needs it.
            {"cached", values.value("Cached") + values.value("SReclaimable") + values.value("Buffers")},
            {"shared", values.value("Shmem")},
            {"swapTotal", values.value("SwapTotal")},
            {"swapUsed", values.value("SwapTotal") - values.value("SwapFree")}};
}

QVariantList Hardware::disks(double seconds) {
    QVariantList result;
    for (const QByteArray &line : read(m_proc + "/diskstats").split('\n')) {
        const QList<QByteArray> parts = line.simplified().split(' ');
        if (parts.size() < 10)
            continue;
        const QString name = QString::fromLatin1(parts[2]);
        const QString directory = m_sys + "/block/" + name;
        // Physical drives only.
        if (!QFileInfo::exists(directory + "/device"))
            continue;
        const quint64 readBytes = parts[5].toULongLong() * 512, written = parts[9].toULongLong() * 512;
        const QString key = "disk " + name;
        const bool known = m_previous.contains(key);
        const Counter before = m_previous.value(key);
        m_previous.insert(key, {readBytes, written});

        double temperature = -1;
        const QDir device(directory + "/device");
        for (const QString &entry : device.entryList({"hwmon*"}, QDir::Dirs)) {
            const QByteArray value = read(device.filePath(entry) + "/temp1_input").trimmed();
            if (!value.isEmpty())
                temperature = value.toDouble() / 1000.0;
        }
        result << QVariantMap{{"name", name},
                              {"model", QString::fromUtf8(read(directory + "/device/model")).simplified()},
                              {"size", read(directory + "/size").trimmed().toDouble() * 512},
                              {"temperature", temperature},
                              {"read", known ? rate(readBytes, before.first, seconds) : 0},
                              {"write", known ? rate(written, before.second, seconds) : 0}};
    }
    return result;
}

QVariantList Hardware::networks(double seconds) {
    QVariantList result;
    for (const QByteArray &line : read(m_proc + "/net/dev").split('\n')) {
        const qsizetype colon = line.indexOf(':');
        if (colon < 0)
            continue;
        const QString name = QString::fromLatin1(line.left(colon).trimmed());
        const QList<QByteArray> parts = line.mid(colon + 1).simplified().split(' ');
        const QString directory = m_sys + "/class/net/" + name;
        const bool physical = QFileInfo::exists(directory + "/device");
        // Containers make many of these, and loopback goes nowhere.
        if (parts.size() < 9 || name == "lo" || name.startsWith("veth") || name.startsWith("br-"))
            continue;
        const quint64 down = parts[0].toULongLong(), up = parts[8].toULongLong();
        const QString key = "net " + name;
        const bool known = m_previous.contains(key);
        const Counter before = m_previous.value(key);
        m_previous.insert(key, {down, up});

        QString address;
        for (const QNetworkAddressEntry &entry : QNetworkInterface::interfaceFromName(name).addressEntries()) {
            if (entry.ip().protocol() == QAbstractSocket::IPv4Protocol) {
                address = entry.ip().toString();
                break;
            }
        }
        // Virtual links are worth showing only while they have an address.
        if (!physical && address.isEmpty())
            continue;
        const QByteArray state = read(directory + "/operstate").trimmed();
        result << QVariantMap{{"name", name},
                              {"physical", physical},
                              {"connected", state == "up" || (!physical && !address.isEmpty())},
                              {"address", address},
                              {"speed", read(directory + "/speed").trimmed().toInt()}, // Mb/s, or 0
                              {"down", known ? rate(down, before.first, seconds) : 0},
                              {"up", known ? rate(up, before.second, seconds) : 0},
                              {"received", double(down)},
                              {"sent", double(up)}};
    }
    return result;
}

QVariantList Hardware::volumes() {
    QVariantList result;
    QSet<QByteArray> seen;
    for (const QStorageInfo &volume : QStorageInfo::mountedVolumes()) {
        // Btrfs mounts one device in several places; the first says it all.
        if (!volume.isValid() || !volume.device().startsWith("/dev/") || volume.bytesTotal() <= 0
            || volume.device().startsWith("/dev/loop") || seen.contains(volume.device()))
            continue;
        seen << volume.device();
        result << QVariantMap{{"path", volume.rootPath()},
                              {"type", QString::fromLatin1(volume.fileSystemType())},
                              {"total", double(volume.bytesTotal())},
                              {"used", double(volume.bytesTotal() - volume.bytesAvailable())}};
    }
    return result;
}

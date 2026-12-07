#include "gpu.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>

#include <algorithm>

namespace sensors {
namespace {

QByteArray read(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().trimmed() : QByteArray();
}

double number(const QString &path, double scale = 1, double missing = -1) {
    bool ok = false;
    const double value = read(path).toDouble(&ok);
    return ok ? value / scale : missing;
}

} // namespace

QVariantMap gpu(const QString &sys) {
    static const QRegularExpression name("^card[0-9]+$");
    QString card;
    bool amd = false;
    const QDir drm(sys + "/class/drm");
    for (const QString &entry : drm.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (!name.match(entry).hasMatch())
            continue;
        const QByteArray vendor = read(drm.filePath(entry) + "/device/vendor");
        // A separate AMD card is the one doing the work, so it goes first.
        if (vendor == "0x1002" && !amd) {
            card = drm.filePath(entry);
            amd = true;
        } else if (vendor == "0x8086" && card.isEmpty()) {
            card = drm.filePath(entry);
        }
    }
    if (card.isEmpty())
        return {};
    const QString device = card + "/device";

    QString hwmon;
    const QDir monitors(device + "/hwmon");
    const QStringList found = monitors.entryList({"hwmon*"}, QDir::Dirs);
    if (!found.isEmpty())
        hwmon = monitors.filePath(found.first());

    double watts = number(hwmon + "/power1_average", 1e6);
    if (watts < 0)
        watts = number(hwmon + "/power1_input", 1e6);
    const double pwm = number(hwmon + "/pwm1");

    double clock = -1;
    if (amd) {
        // The active level is starred: "1: 1800Mhz *".
        for (const QByteArray &line : read(device + "/pp_dpm_sclk").split('\n'))
            if (line.endsWith('*'))
                clock = QString::fromLatin1(line).section(':', 1).trimmed().section('M', 0, 0).toDouble();
    } else {
        clock = number(card + "/gt_cur_freq_mhz");
        if (clock < 0)
            clock = number(device + "/tile0/gt0/freq0/cur_freq");
    }

    return {{"gpu", number(device + "/gpu_busy_percent")},
            {"gpuTemperature", number(hwmon + "/temp1_input", 1000)},
            {"vramUsed", number(device + "/mem_info_vram_used", 1, 0)},
            {"vramTotal", number(device + "/mem_info_vram_total", 1, 0)},
            {"gpuWatts", watts},
            {"gpuWattsLimit", number(hwmon + "/power1_cap", 1e6)},
            {"gpuFan", pwm >= 0 ? pwm * 100 / 255 : -1},
            {"gpuClock", clock},
            {"gpuMemoryClock", -1},
            {"gpuEncoder", -1},
            {"gpuDecoder", -1},
            {"gpuName", amd ? QString("AMD Radeon graphics") : QString("Intel graphics")}};
}

QVariantMap battery(const QString &sys) {
    const QDir supplies(sys + "/class/power_supply");
    for (const QString &entry : supplies.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString directory = supplies.filePath(entry);
        if (read(directory + "/type") != "Battery" || read(directory + "/scope") == "Device")
            continue;
        const double percent = number(directory + "/capacity");
        if (percent < 0)
            continue;
        double watts = number(directory + "/power_now", 1e6);
        if (watts < 0) {
            const double current = number(directory + "/current_now", 1e6);
            const double voltage = number(directory + "/voltage_now", 1e6);
            watts = current >= 0 && voltage >= 0 ? current * voltage : -1;
        }
        return {{"battery", percent},
                {"batteryStatus", QString::fromLatin1(read(directory + "/status"))},
                {"batteryWatts", watts}};
    }
    return {};
}

Use process(int pid, const QString &proc) {
    Use use;
    const QString base = proc + '/' + QString::number(pid);
    QSet<QByteArray> clients;
    const QDir fds(base + "/fd");
    for (const QString &fd : fds.entryList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot)) {
        // Looking at the link first is far cheaper than reading every entry.
        if (!QFile::symLinkTarget(fds.filePath(fd)).startsWith("/dev/dri/"))
            continue;
        QByteArray client;
        quint64 time = 0;
        qint64 memory = 0;
        for (const QByteArray &line : read(base + "/fdinfo/" + fd).split('\n')) {
            const QByteArray value = line.mid(line.indexOf(':') + 1).trimmed();
            if (line.startsWith("drm-client-id:"))
                client = value;
            else if (line.startsWith("drm-engine-") && value.endsWith(" ns"))
                time += value.chopped(3).toULongLong();
            else if (line.startsWith("drm-memory-vram:") || line.startsWith("drm-total-vram0:"))
                memory = std::max(memory, qint64(value.split(' ').first().toLongLong() * 1024));
        }
        if (client.isEmpty() || clients.contains(client))
            continue;
        clients << client;
        use.nanoseconds += time;
        use.memory += memory;
    }
    return use;
}

} // namespace sensors

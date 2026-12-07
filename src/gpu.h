#pragma once

#include <QHash>
#include <QString>
#include <QVariantMap>

// Graphics cards without nvidia-smi (AMD and Intel), and the battery, all from
// what the kernel puts in /sys and /proc.
namespace sensors {

// The same keys as nvidia-smi's reading, or an empty map when there is no AMD
// or Intel card. "gpu" is -1 where the driver doesn't say how busy it is, as
// Intel's don't.
QVariantMap gpu(const QString &sys = "/sys");

// "battery" (percent), "batteryStatus" and "batteryWatts" for the machine's
// own battery; empty on a desktop. Mice and headsets don't count.
QVariantMap battery(const QString &sys = "/sys");

// Time on the graphics engines and video memory held, from the DRM entries
// among a process's open files. Several descriptors of one client count once.
struct Use {
    quint64 nanoseconds = 0;
    qint64 memory = 0;
};
Use process(int pid, const QString &proc = "/proc");

} // namespace sensors

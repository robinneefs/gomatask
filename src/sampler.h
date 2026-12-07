#pragma once

#include <QHash>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <QVector>

#include "hardware.h"

// One process, as read from /proc.
struct Proc {
    int pid = 0;
    int ppid = 0;
    quint64 started = 0; // clock ticks after boot; tells a reused pid apart
    char state = '?';
    int threads = 0;
    uint uid = 0;
    QString name;
    QString exe;
    QString command;
    QString script; // what an interpreter is running, when that is a file
    double cpu = 0;    // percent of the whole machine
    qint64 memory = 0; // resident and not shared, bytes
    double disk = -1;  // bytes per second; -1 when this user may not read it
};

struct Totals {
    double cpu = 0;
    double cpuTemperature = -1;
    double cpuGHz = -1;
    qint64 memoryUsed = 0;
    qint64 memoryTotal = 0;
    qint64 swapUsed = 0;
    double diskRead = 0;
    double diskWrite = 0;
    double netDown = 0;
    double netUp = 0;
    double uptime = 0;
};

struct Snapshot {
    Totals totals;
    QVector<Proc> processes; // kernel threads left out
    QVariantMap hardware;    // see Hardware::sample
};

// Reads /proc and /sys, and turns the counters into rates between two calls.
// It is used from one thread at a time.
class Sampler {
public:
    explicit Sampler(const QString &proc = "/proc", const QString &sys = "/sys");

    // seconds is the time since the previous call.
    // Without processes only the totals are read, which is far cheaper.
    Snapshot sample(double seconds, bool processes = true);
    const Totals &totals() const { return m_totals; } // of the last sample

    // The start time of a live process, or 0 when it is gone.
    static quint64 startTime(int pid, const QString &proc = "/proc");

private:
    struct Previous {
        quint64 started = 0;
        quint64 ticks = 0;
        qint64 bytes = -1;
    };

    void readTotals(Totals &totals, double seconds, quint64 *elapsedTicks);

    QString m_proc;
    QString m_sys;
    Totals m_totals;
    Hardware m_hardware;
    QHash<int, Previous> m_previous;
    quint64 m_cpuTotal = 0;
    quint64 m_cpuIdle = 0;
    qint64 m_diskRead = -1;
    qint64 m_diskWrite = -1;
    qint64 m_netDown = -1;
    qint64 m_netUp = -1;
};

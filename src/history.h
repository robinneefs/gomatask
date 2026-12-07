#pragma once

#include <QDateTime>
#include <QHash>
#include <QString>
#include <QVariantMap>
#include <QVector>

#include "warnings.h"

// A line a minute about the machine and its busiest apps, kept on this computer
// for a week, so a slowdown can be looked into after it is over.
namespace history {

QString directory(); // ~/.local/state/gomatask

class Recorder {
public:
    explicit Recorder(const QString &directory) : m_directory(directory) {}

    // Called with each look at the machine. totals holds "cpu", "memory",
    // "gpu" (percentages) and "cpuTemperature", "gpuTemperature".
    void add(const QDateTime &now, const QVariantMap &totals, const QVector<warnings::Usage> &apps);
    // Writes the minute in progress; add() does this when the minute turns.
    void flush();

private:
    struct App {
        double cpu = 0;
        qint64 memory = 0;
    };

    QString m_directory;
    qint64 m_minute = 0;
    int m_samples = 0;
    QHash<QString, double> m_totals;
    double m_cpuPeak = 0;
    QHash<QString, App> m_apps;
};

// The last `minutes` of records, averaged into at most `buckets` points. Each
// has "time" (seconds), the totals, "cpuPeak", and "apps" ({name, cpu,
// memory}, busiest first). Times without records have no point.
QVariantMap load(const QString &directory, const QDateTime &now, int minutes, int buckets);

// Removes records older than a week.
void prune(const QString &directory, const QDate &today);
void clear(const QString &directory);

} // namespace history

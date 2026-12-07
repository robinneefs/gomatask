#pragma once

#include <QHash>
#include <QString>
#include <QVariantMap>
#include <QVector>

// The machine part by part, for the detailed views.
class Hardware {
public:
    explicit Hardware(const QString &proc = "/proc", const QString &sys = "/sys");

    // seconds is the time since the previous call. Returns "model", "threads"
    // (list of {index, usage, efficiency}), "load", "memory", "disks" and
    // "networks".
    QVariantMap sample(double seconds);

    // Mounted file systems on real devices, once each.
    static QVariantList volumes();

private:
    struct Counter {
        quint64 first = 0;
        quint64 second = 0;
    };

    QVariantList threads();
    QVariantMap memory() const;
    QVariantList disks(double seconds);
    QVariantList networks(double seconds);

    QString m_proc;
    QString m_sys;
    QString m_model;
    QHash<QString, Counter> m_previous;
};

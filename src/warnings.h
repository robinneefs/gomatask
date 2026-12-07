#pragma once

#include <QHash>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVector>

#include "appinfo.h"
#include "sampler.h"

// Apps that keep using too much of the machine.
namespace warnings {

struct Limits {
    bool enabled = true;
    int cpu = 25;    // percent of the whole processor
    int memory = 8;  // GB
    int minutes = 3; // how long it has to last
    bool quietGames = true; // say nothing while a game fills the screen
    QStringList ignored; // process names

    static Limits load(const QString &settings);
    void save(const QString &settings) const;
    // name: "enabled", "cpu", "memory", "minutes" or "quietGames", kept in range.
    void set(const QString &name, int value);
    QVariantMap map() const;
    bool operator==(const Limits &other) const;
};

// What the tracker needs to know about one app.
struct Usage {
    QString key; // pid and start time of its first process
    QString process;
    QString name;
    double cpu = 0;
    qint64 memory = 0;
};

class Tracker {
public:
    // seconds is the time since the previous call. Returns the apps over a
    // limit for long enough, as maps with key, process, name, kind ("cpu" or
    // "memory"), value and seconds.
    QVariantList update(const QVector<Usage> &apps, double seconds, const Limits &limits);

private:
    struct Streak {
        double lasted = 0;
        bool missed = false;
        void add(bool over, double seconds);
    };
    struct State {
        Streak cpu, memory;
    };
    QHash<QString, State> m_states;
};

// The apps in a sample, named as the list names them.
// windows maps a pid to its window class, which names apps whose program name
// doesn't.
QVector<Usage> usage(const QVector<Proc> &processes, const AppInfo &apps, const QHash<int, QString> &windows = {});

// Without the apps the user said to leave alone.
QVariantList wanted(const QVariantList &hogs, const Limits &limits);

// The background reader leaves what it found here, so the app knows at once
// how long something has been going on. read() returns false when the file is
// missing or old.
QString sharedFile();
void write(const QString &path, const QVariantList &hogs);
bool read(const QString &path, QVariantList *hogs);

} // namespace warnings

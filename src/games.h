#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QString>
#include <QVariantMap>
#include <QVector>

#include "sampler.h"

// Noticing that a game is running, so warnings can hold their tongue and the
// session can be summed up afterwards.
namespace games {

struct State {
    QString name;            // a running game's window title, or empty
    bool fullscreen = false; // it fills its screen right now
};

// clients is `hyprctl clients -j`. A game is a window Steam or Proton started,
// one inside gamescope, or one that says it shows a game.
State detect(const QByteArray &clients, const QVector<Proc> &processes);

class Sessions {
public:
    // Called with each look. When a game has ended after five minutes or more,
    // returns its summary: name, time, seconds, cpu, gpu, cpuHottest and
    // gpuHottest. Otherwise an empty map.
    QVariantMap add(const QDateTime &now, const State &state, const QVariantMap &totals);

private:
    QVariantMap finish();

    QString m_name;
    QDateTime m_start, m_last;
    int m_samples = 0;
    double m_cpu = 0, m_gpu = 0, m_cpuHottest = 0, m_gpuHottest = 0;
};

void save(const QString &directory, const QVariantMap &session);
// Newest first.
QVariantList load(const QString &directory, int count);

} // namespace games

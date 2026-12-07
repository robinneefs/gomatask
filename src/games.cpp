#include "games.h"

#include <QDir>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <algorithm>

namespace games {

State detect(const QByteArray &clients, const QVector<Proc> &processes) {
    QHash<int, const Proc *> byPid;
    for (const Proc &p : processes)
        byPid.insert(p.pid, &p);

    State result;
    for (const QJsonValue &client : QJsonDocument::fromJson(clients).array()) {
        const QString windowClass = client["class"].toString();
        bool game = windowClass.startsWith("steam_app_") || windowClass == "gamescope"
            || client["contentType"].toString() == "game";
        // Steam starts every game under its "reaper"; Steam's own windows
        // aren't under it.
        int pid = client["pid"].toInt();
        for (int depth = 0; !game && depth < 20 && byPid.contains(pid); ++depth) {
            const Proc *p = byPid.value(pid);
            game = p->name == "gamescope" || (p->name == "reaper" && p->command.contains("SteamLaunch"));
            pid = p->ppid;
        }
        if (!game)
            continue;
        const bool fullscreen = client["fullscreen"].toInt() > 0;
        if (result.name.isEmpty() || fullscreen) {
            result.name = client["title"].toString().left(60).simplified();
            if (result.name.isEmpty())
                result.name = windowClass;
            result.fullscreen = fullscreen;
        }
    }
    return result;
}

QVariantMap Sessions::finish() {
    QVariantMap result;
    const qint64 seconds = m_start.secsTo(m_last);
    if (m_samples && seconds >= 300)
        result = {{"name", m_name}, {"time", double(m_start.toSecsSinceEpoch())}, {"seconds", double(seconds)},
                  {"cpu", m_cpu / m_samples}, {"gpu", m_gpu / m_samples},
                  {"cpuHottest", m_cpuHottest}, {"gpuHottest", m_gpuHottest}};
    m_name.clear();
    m_samples = 0;
    m_cpu = m_gpu = m_cpuHottest = m_gpuHottest = 0;
    return result;
}

QVariantMap Sessions::add(const QDateTime &now, const State &state, const QVariantMap &totals) {
    QVariantMap ended;
    // A window can vanish for a moment while a game changes its settings.
    if (!m_name.isEmpty() && state.name.isEmpty() && m_last.secsTo(now) > 45)
        ended = finish();
    if (state.name.isEmpty())
        return ended;
    if (m_name.isEmpty())
        m_start = now;
    // Titles change with levels and menus; the first one names the session.
    if (m_name.isEmpty())
        m_name = state.name;
    m_last = now;
    ++m_samples;
    m_cpu += totals.value("cpu").toDouble();
    m_gpu += totals.value("gpu").toDouble();
    m_cpuHottest = std::max(m_cpuHottest, totals.value("cpuTemperature").toDouble());
    m_gpuHottest = std::max(m_gpuHottest, totals.value("gpuTemperature").toDouble());
    return ended;
}

void save(const QString &directory, const QVariantMap &session) {
    if (directory.isEmpty() || session.isEmpty())
        return;
    QDir().mkpath(directory);
    QFile file(directory + "/sessions.jsonl");
    if (file.open(QIODevice::WriteOnly | QIODevice::Append)) {
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        file.write(QJsonDocument(QJsonObject::fromVariantMap(session)).toJson(QJsonDocument::Compact) + '\n');
    }
}

QVariantList load(const QString &directory, int count) {
    QVariantList result;
    QFile file(directory + "/sessions.jsonl");
    if (!file.open(QIODevice::ReadOnly))
        return result;
    while (!file.atEnd()) {
        const QJsonObject line = QJsonDocument::fromJson(file.readLine(4000)).object();
        if (!line.isEmpty())
            result.prepend(line.toVariantMap());
        if (result.size() > count)
            result.removeLast();
    }
    return result;
}

} // namespace games

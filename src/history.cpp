#include "history.h"

#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

#include <algorithm>

namespace history {
namespace {

const QStringList kTotals{"cpu", "memory", "gpu", "cpuTemperature", "gpuTemperature"};

QString fileFor(const QString &directory, const QDate &date) {
    return directory + "/history-" + date.toString(Qt::ISODate) + ".jsonl";
}

} // namespace

QString directory() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + "/gomatask";
}

void Recorder::add(const QDateTime &now, const QVariantMap &totals, const QVector<warnings::Usage> &apps) {
    const qint64 minute = now.toSecsSinceEpoch() / 60;
    if (minute != m_minute)
        flush();
    m_minute = minute;
    ++m_samples;
    for (const QString &key : kTotals)
        m_totals[key] += totals.value(key).toDouble();
    m_cpuPeak = std::max(m_cpuPeak, totals.value("cpu").toDouble());
    QHash<QString, App> now_;
    for (const warnings::Usage &app : apps) {
        // Several windows of one program count together.
        App &entry = now_[app.name];
        entry.cpu += app.cpu;
        entry.memory += app.memory;
    }
    for (auto it = now_.constBegin(); it != now_.constEnd(); ++it) {
        App &entry = m_apps[it.key()];
        entry.cpu += it->cpu;
        entry.memory = std::max(entry.memory, it->memory);
    }
}

void Recorder::flush() {
    if (!m_samples || m_directory.isEmpty())
        return;
    QJsonObject line{{"time", m_minute * 60}};
    for (const QString &key : kTotals)
        line.insert(key, std::round(m_totals.value(key) / m_samples * 10) / 10);
    line.insert("cpuPeak", std::round(m_cpuPeak * 10) / 10);

    QVector<QPair<QString, App>> sorted;
    for (auto it = m_apps.constBegin(); it != m_apps.constEnd(); ++it)
        sorted << qMakePair(it.key(), App{it->cpu / m_samples, it->memory});
    // The busiest five, and the three biggest if they aren't among them.
    QStringList chosen;
    auto take = [&](auto less, int count) {
        std::stable_sort(sorted.begin(), sorted.end(), less);
        for (int i = 0; i < std::min<int>(count, sorted.size()); ++i)
            if (!chosen.contains(sorted[i].first))
                chosen << sorted[i].first;
    };
    take([](const auto &a, const auto &b) { return a.second.cpu > b.second.cpu; }, 5);
    take([](const auto &a, const auto &b) { return a.second.memory > b.second.memory; }, 3);
    QJsonArray apps;
    for (const QString &name : std::as_const(chosen)) {
        const App &app = m_apps[name];
        apps << QJsonObject{{"name", name}, {"cpu", std::round(app.cpu / m_samples * 10) / 10}, {"memory", double(app.memory)}};
    }
    line.insert("apps", apps);

    QDir().mkpath(m_directory);
    QFile file(fileFor(m_directory, QDateTime::fromSecsSinceEpoch(m_minute * 60).date()));
    if (file.open(QIODevice::WriteOnly | QIODevice::Append)) {
        // What ran on this machine is nobody else's business.
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        file.write(QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n');
    }
    m_samples = 0;
    m_totals.clear();
    m_cpuPeak = 0;
    m_apps.clear();
}

QVariantMap load(const QString &directory, const QDateTime &now, int minutes, int buckets) {
    const qint64 to = now.toSecsSinceEpoch(), from = to - qint64(minutes) * 60;
    const double width = std::max(60.0, double(to - from) / std::max(1, buckets));

    struct Bucket {
        int count = 0;
        QHash<QString, double> totals;
        double peak = 0;
        QHash<QString, QPair<double, qint64>> apps;
    };
    QMap<int, Bucket> filled;
    for (QDate date = QDateTime::fromSecsSinceEpoch(from).date(); date <= now.date(); date = date.addDays(1)) {
        QFile file(fileFor(directory, date));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        while (!file.atEnd()) {
            const QJsonObject line = QJsonDocument::fromJson(file.readLine(20000)).object();
            const qint64 time = line["time"].toInteger();
            if (time < from || time > to)
                continue;
            Bucket &bucket = filled[int((time - from) / width)];
            ++bucket.count;
            for (const QString &key : kTotals)
                bucket.totals[key] += line[key].toDouble();
            bucket.peak = std::max(bucket.peak, line["cpuPeak"].toDouble());
            for (const QJsonValue &value : line["apps"].toArray()) {
                auto &app = bucket.apps[value["name"].toString()];
                app.first += value["cpu"].toDouble();
                app.second = std::max(app.second, qint64(value["memory"].toDouble()));
            }
        }
    }

    QVariantList points;
    for (auto it = filled.constBegin(); it != filled.constEnd(); ++it) {
        QVariantMap point{{"time", double(from) + (it.key() + 0.5) * width}, {"cpuPeak", it->peak}};
        for (const QString &key : kTotals)
            point.insert(key, it->totals.value(key) / it->count);
        QVector<QPair<QString, QPair<double, qint64>>> apps;
        for (auto app = it->apps.constBegin(); app != it->apps.constEnd(); ++app)
            apps << qMakePair(app.key(), qMakePair(app->first / it->count, app->second));
        std::sort(apps.begin(), apps.end(), [](const auto &a, const auto &b) {
            return a.second.first != b.second.first ? a.second.first > b.second.first : a.second.second > b.second.second;
        });
        QVariantList list;
        for (int i = 0; i < std::min<int>(8, apps.size()); ++i)
            list << QVariantMap{{"name", apps[i].first}, {"cpu", apps[i].second.first}, {"memory", double(apps[i].second.second)}};
        point.insert("apps", list);
        points << point;
    }
    return {{"from", double(from)}, {"to", double(to)}, {"width", width}, {"points", points}};
}

void prune(const QString &directory, const QDate &today) {
    const QString oldest = "history-" + today.addDays(-7).toString(Qt::ISODate);
    for (const QString &name : QDir(directory).entryList({"history-*.jsonl"}, QDir::Files))
        if (name < oldest)
            QFile::remove(directory + '/' + name);
}

void clear(const QString &directory) {
    for (const QString &name : QDir(directory).entryList({"history-*.jsonl", "sessions.jsonl"}, QDir::Files))
        QFile::remove(directory + '/' + name);
}

} // namespace history

#include "warnings.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>

#include <algorithm>

#include "grouping.h"

namespace warnings {

Limits Limits::load(const QString &settings) {
    Limits limits;
    if (settings.isEmpty())
        return limits;
    const QSettings file(settings, QSettings::IniFormat);
    limits.enabled = file.value("warnings/enabled", limits.enabled).toBool();
    limits.cpu = std::clamp(file.value("warnings/cpu", limits.cpu).toInt(), 1, 100);
    limits.memory = std::clamp(file.value("warnings/memory", limits.memory).toInt(), 1, 1024);
    limits.minutes = std::clamp(file.value("warnings/minutes", limits.minutes).toInt(), 0, 120);
    limits.ignored = file.value("warnings/ignored").toStringList();
    limits.quietGames = file.value("warnings/quietGames", limits.quietGames).toBool();
    return limits;
}

void Limits::set(const QString &name, int value) {
    if (name == "enabled")
        enabled = value != 0;
    else if (name == "cpu")
        cpu = std::clamp(value, 1, 100);
    else if (name == "memory")
        memory = std::clamp(value, 1, 1024);
    else if (name == "minutes")
        minutes = std::clamp(value, 0, 120);
    else if (name == "quietGames")
        quietGames = value != 0;
}

QVariantMap Limits::map() const {
    return {{"enabled", enabled}, {"cpu", cpu}, {"memory", memory}, {"minutes", minutes},
            {"ignored", ignored}, {"quietGames", quietGames}};
}

bool Limits::operator==(const Limits &other) const {
    return map() == other.map();
}

void Limits::save(const QString &settings) const {
    if (settings.isEmpty())
        return;
    QSettings file(settings, QSettings::IniFormat);
    file.setValue("warnings/enabled", enabled);
    file.setValue("warnings/cpu", cpu);
    file.setValue("warnings/memory", memory);
    file.setValue("warnings/minutes", minutes);
    file.setValue("warnings/ignored", ignored);
    file.setValue("warnings/quietGames", quietGames);
}

void Tracker::Streak::add(bool over, double seconds) {
    if (over) {
        lasted += seconds;
        missed = false;
    } else if (lasted > 0 && !missed) {
        // One quiet moment doesn't end it.
        lasted += seconds;
        missed = true;
    } else {
        lasted = 0;
        missed = false;
    }
}

QVariantList Tracker::update(const QVector<Usage> &apps, double seconds, const Limits &limits) {
    // A long gap, such as sleep, is not time spent hogging.
    seconds = std::clamp(seconds, 0.0, 30.0);
    QHash<QString, State> states;
    QVariantList cpu, memory;
    for (const Usage &app : apps) {
        State state = m_states.value(app.key);
        state.cpu.add(app.cpu >= limits.cpu, seconds);
        state.memory.add(app.memory >= qint64(limits.memory) * 1073741824, seconds);
        states.insert(app.key, state);

        auto report = [&](const Streak &streak, const QString &kind, double value, QVariantList &into) {
            if (!limits.enabled || streak.missed || streak.lasted <= 0 || streak.lasted < limits.minutes * 60)
                return false;
            into << QVariantMap{{"key", app.key}, {"process", app.process}, {"name", app.name},
                                {"kind", kind}, {"value", value}, {"seconds", streak.lasted}};
            return true;
        };
        if (app.process == "gomatask")
            continue;
        if (!report(state.cpu, "cpu", app.cpu, cpu))
            report(state.memory, "memory", double(app.memory), memory);
    }
    m_states = states;
    return wanted(cpu + memory, limits);
}

QVector<Usage> usage(const QVector<Proc> &processes, const AppInfo &apps, const QHash<int, QString> &windows) {
    QVector<Usage> result;
    for (const Group &g : group(processes)) {
        const Proc &root = processes[g.root];
        Usage app;
        app.key = QString::number(root.pid) + ':' + QString::number(root.started);
        app.process = root.name;
        app.name = apps.title(root.name);
        for (int i : g.members) {
            const QString windowClass = windows.value(processes[i].pid);
            if (apps.find(root.name).name.isEmpty() && !windowClass.isEmpty() && !apps.find(windowClass).name.isEmpty()) {
                app.name = apps.find(windowClass).name;
                break;
            }
        }
        for (int i : g.members) {
            app.cpu += processes[i].cpu;
            app.memory += processes[i].memory;
        }
        result << app;
    }
    return result;
}

QVariantList wanted(const QVariantList &hogs, const Limits &limits) {
    QVariantList result;
    if (!limits.enabled)
        return result;
    for (const QVariant &hog : hogs)
        if (!limits.ignored.contains(hog.toMap().value("process").toString()))
            result << hog;
    return result;
}

QString sharedFile() {
    return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/gomatask-warnings.json";
}

void write(const QString &path, const QVariantList &hogs) {
    if (path.isEmpty())
        return;
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.write(QJsonDocument(QJsonArray::fromVariantList(hogs)).toJson(QJsonDocument::Compact));
    file.commit();
}

bool read(const QString &path, QVariantList *hogs) {
    if (path.isEmpty() || QFileInfo(path).lastModified().secsTo(QDateTime::currentDateTime()) > 30)
        return false;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    *hogs = QJsonDocument::fromJson(file.read(100000)).array().toVariantList();
    return true;
}

} // namespace warnings

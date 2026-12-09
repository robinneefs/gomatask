#include "units.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

#include <algorithm>

namespace {

// The keys of a desktop file's main section.
QHash<QString, QString> desktopKeys(const QString &path) {
    QHash<QString, QString> keys;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return keys;
    bool main = false;
    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line.startsWith('['))
            main = line == "[Desktop Entry]";
        else if (main && line.contains('='))
            keys.insert(line.section('=', 0, 0).trimmed(), line.section('=', 1).trimmed());
    }
    return keys;
}

QString program(const QString &command) {
    const QStringList words = QProcess::splitCommand(command);
    for (const QString &word : words) {
        // Launchers sit in front of what is really started.
        const QString name = word.mid(word.lastIndexOf('/') + 1);
        if (name != "env" && name != "uwsm-app" && name != "--" && !name.startsWith('-') && !name.contains('='))
            return name;
    }
    return {};
}

} // namespace

Units::Units(const Options &options, QObject *parent) : QObject(parent), m_options(options) {
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    if (m_options.userAutostart.isEmpty())
        m_options.userAutostart = config + "/autostart";
    if (m_options.hyprland.isEmpty())
        m_options.hyprland = config + "/hypr/autostart.lua";
    m_pool.setMaxThreadCount(1);
}

Units::~Units() {
    m_pool.waitForDone();
}

bool Units::critical(const QString &name) {
    static const QRegularExpression pattern(
        "^(pipewire|wireplumber|omarchy|xdg-desktop-portal|dbus|gnome-keyring|systemd-|greetd|NetworkManager|polkit|"
        "wayland-wm|uwsm|at-spi|user@|getty)",
        QRegularExpression::CaseInsensitiveOption);
    return pattern.match(name).hasMatch();
}

QVariantList Units::autostart(const QString &userFolder, const QString &systemFolder) {
    QMap<QString, QString> files; // file name to the path that counts
    for (const QString &folder : {systemFolder, userFolder})
        for (const QFileInfo &info : QDir(folder).entryInfoList({"*.desktop"}, QDir::Files))
            files.insert(info.fileName(), info.filePath());

    QVariantList result;
    for (auto it = files.constBegin(); it != files.constEnd(); ++it) {
        QHash<QString, QString> keys = desktopKeys(it.value());
        // A short override may only say Hidden; the rest comes from the system.
        if (!keys.contains("Exec") && QFileInfo::exists(systemFolder + '/' + it.key())) {
            const auto base = desktopKeys(systemFolder + '/' + it.key());
            for (auto key = base.constBegin(); key != base.constEnd(); ++key)
                if (!keys.contains(key.key()))
                    keys.insert(key.key(), key.value());
        }
        // Entries meant for other desktops never start here.
        const QStringList only = keys.value("OnlyShowIn").split(';', Qt::SkipEmptyParts);
        if ((!only.isEmpty() && !only.contains("Hyprland"))
            || keys.value("NotShowIn").split(';').contains("Hyprland") || keys.value("Exec").isEmpty())
            continue;
        result << QVariantMap{{"id", "app:" + it.key()},
                              {"name", keys.value("Name", it.key())},
                              {"detail", keys.value("Comment", keys.value("Exec"))},
                              {"kind", "app"},
                              {"program", program(keys.value("Exec"))},
                              {"enabled", keys.value("Hidden") != "true"},
                              {"changeable", true},
                              {"critical", critical(it.key())}};
    }
    return result;
}

bool Units::setAutostart(const QString &userFolder, const QString &systemFolder, const QString &file, bool enabled) {
    // A file name only, never a path out of the folder.
    if (file.contains('/') || !file.endsWith(".desktop"))
        return false;
    const QString mine = userFolder + '/' + file, theirs = systemFolder + '/' + file;
    auto contents = [](const QString &path) {
        QFile source(path);
        return source.open(QIODevice::ReadOnly) ? source.readAll() : QByteArray();
    };
    const QByteArray current = contents(QFileInfo::exists(mine) ? mine : theirs);
    if (current.isEmpty())
        return false;

    QList<QByteArray> lines = current.split('\n');
    lines.removeIf([](const QByteArray &line) { return line.trimmed().startsWith("Hidden="); });
    if (!enabled) {
        const qsizetype header = lines.indexOf("[Desktop Entry]");
        if (header < 0)
            return false;
        lines.insert(header + 1, "Hidden=true");
    }
    const QByteArray next = lines.join('\n');
    // An override that no longer differs would only hide later updates.
    if (enabled && next == contents(theirs))
        return QFile::remove(mine) || !QFileInfo::exists(mine);
    QDir().mkpath(userFolder);
    QSaveFile out(mine);
    return out.open(QIODevice::WriteOnly) && out.write(next) == next.size() && out.commit();
}

QHash<QString, QHash<QString, QString>> Units::parseShow(const QByteArray &output) {
    QHash<QString, QHash<QString, QString>> result;
    for (const QString &block : QString::fromUtf8(output).split("\n\n", Qt::SkipEmptyParts)) {
        QHash<QString, QString> keys;
        for (const QString &line : block.split('\n', Qt::SkipEmptyParts))
            keys.insert(line.section('=', 0, 0), line.section('=', 1));
        if (keys.contains("Id"))
            result.insert(keys.value("Id"), keys);
    }
    return result;
}

QByteArray Units::run(const QStringList &arguments) const {
    QProcess process;
    process.start(m_options.systemctl, arguments);
    return process.waitForFinished(10000) && process.exitCode() == 0 ? process.readAllStandardOutput() : QByteArray();
}

QVariantList Units::readServices() const {
    QVariantList result;
    for (const QString &scope : {QString("user"), QString("system")}) {
        const QStringList base{"--" + scope, "--no-pager"};
        const QJsonArray units = QJsonDocument::fromJson(
            run(base + QStringList{"list-units", "--type=service", "--all", "--output=json"})).array();
        QHash<QString, QString> files; // unit to enabled, disabled, static…
        for (const QJsonValue &file : QJsonDocument::fromJson(
                 run(base + QStringList{"list-unit-files", "--type=service", "--output=json"})).array())
            files.insert(file["unit_file"].toString(), file["state"].toString());

        QStringList names;
        for (const QJsonValue &unit : units)
            if (unit["load"].toString() == "loaded")
                names << unit["unit"].toString();
        const auto details = names.isEmpty() ? QHash<QString, QHash<QString, QString>>()
            : parseShow(run(base + QStringList{"show", "--property=Id,MemoryCurrent", "--"} + names));

        for (const QJsonValue &unit : units) {
            const QString name = unit["unit"].toString();
            if (unit["load"].toString() != "loaded" || !name.endsWith(".service"))
                continue;
            bool ok = false;
            const double memory = details.value(name).value("MemoryCurrent").toDouble(&ok);
            result << QVariantMap{{"unit", name},
                                  {"name", name.chopped(8)},
                                  {"detail", unit["description"].toString()},
                                  {"scope", scope},
                                  {"active", unit["active"].toString()},
                                  {"state", unit["sub"].toString()},
                                  {"enabled", files.value(name)},
                                  // "[not set]" while stopped.
                                  {"memory", ok && memory < 1e15 ? memory : 0},
                                  {"critical", critical(name)}};
        }
    }
    // Failed first, then running, then the rest, by name.
    std::stable_sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        auto rank = [](const QVariantMap &m) {
            return m.value("active") == "failed" ? 0 : m.value("state") == "running" ? 1 : 2;
        };
        const QVariantMap x = a.toMap(), y = b.toMap();
        return rank(x) != rank(y) ? rank(x) < rank(y)
            : x.value("name").toString().compare(y.value("name").toString(), Qt::CaseInsensitive) < 0;
    });
    return result;
}

QVariantList Units::readStartup() const {
    QVariantList result = autostart(m_options.userAutostart, m_options.systemAutostart);

    const QJsonArray files = QJsonDocument::fromJson(
        run({"--user", "--no-pager", "list-unit-files", "--type=service", "--output=json"})).array();
    QStringList names;
    for (const QJsonValue &file : files) {
        const QString state = file["state"].toString();
        const QString name = file["unit_file"].toString();
        // Others are started by something else, so there is nothing to switch.
        if ((state == "enabled" || state == "disabled") && !name.contains('@'))
            names << name;
    }
    const auto details = names.isEmpty() ? QHash<QString, QHash<QString, QString>>()
        : parseShow(run(QStringList{"--user", "--no-pager", "show",
                                    "--property=Id,Description,ActiveState,MemoryCurrent,UnitFileState", "--"} + names));
    for (const QString &name : std::as_const(names)) {
        const auto keys = details.value(name);
        bool ok = false;
        const double memory = keys.value("MemoryCurrent").toDouble(&ok);
        result << QVariantMap{{"id", "service:" + name},
                              {"name", name.chopped(8)},
                              {"detail", keys.value("Description")},
                              {"kind", "service"},
                              {"enabled", keys.value("UnitFileState") == "enabled"},
                              {"changeable", true},
                              {"running", keys.value("ActiveState") == "active"},
                              {"memory", ok && memory < 1e15 ? memory : 0},
                              {"critical", critical(name)}};
    }

    // The user's own Hyprland lines are shown but not rewritten.
    QFile hyprland(m_options.hyprland);
    if (hyprland.open(QIODevice::ReadOnly)) {
        static const QRegularExpression launch("^\\s*(?:o\\.launch_on_start|hl\\.exec_cmd)\\(\"((?:[^\"\\\\]|\\\\.)*)\"");
        while (!hyprland.atEnd()) {
            const QRegularExpressionMatch match = launch.match(QString::fromUtf8(hyprland.readLine()));
            if (match.hasMatch())
                result << QVariantMap{{"id", "hyprland:" + match.captured(1)},
                                      {"name", program(match.captured(1))},
                                      {"detail", match.captured(1)},
                                      {"kind", "hyprland"},
                                      {"program", program(match.captured(1))},
                                      {"enabled", true},
                                      {"changeable", false},
                                      {"critical", false}};
        }
    }
    // What is switched on first.
    std::stable_sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        if (x.value("enabled").toBool() != y.value("enabled").toBool())
            return x.value("enabled").toBool();
        return x.value("name").toString().compare(y.value("name").toString(), Qt::CaseInsensitive) < 0;
    });
    return result;
}

void Units::refreshStartup() {
    m_pool.start([this] {
        const QVariantList list = readStartup();
        QMetaObject::invokeMethod(this, [this, list] {
            if (list != m_startup) {
                m_startup = list;
                emit startupChanged();
            }
        });
    });
}

void Units::refreshServices() {
    m_pool.start([this] {
        const QVariantList list = readServices();
        QMetaObject::invokeMethod(this, [this, list] {
            if (list != m_services) {
                m_services = list;
                emit servicesChanged();
            }
        });
    });
}

void Units::refreshSpecs() {
    m_pool.start([this] {
        const QVariantList list = specs::read(m_options.specs);
        QMetaObject::invokeMethod(this, [this, list] {
            // The modules, once read, are lines of the memory's own card.
            QVariantList all;
            for (const QVariant &entry : list) {
                QVariantMap section = entry.toMap();
                if (!m_modules.isEmpty() && section.value("id") == "memory")
                    section["rows"] = section.value("rows").toList() + m_modules.value("rows").toList();
                all << section;
            }
            if (all != m_specs) {
                m_specs = all;
                emit specsChanged();
            }
        });
    });
}

void Units::readModules() {
    if (m_modulesBusy)
        return;
    m_modulesBusy = true;
    emit modulesBusyChanged();
    // Waits as long as the password prompt does, so it is no thread of the pool.
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process] {
        m_modulesBusy = false;
        if (process->exitCode() == 0)
            m_modules = specs::modules(process->readAllStandardOutput());
        emit modulesBusyChanged();
        refreshSpecs();
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        m_modulesBusy = false;
        emit modulesBusyChanged();
        process->deleteLater();
    });
    const QStringList command = specs::modulesCommand(m_options.specs);
    process->start(command.first(), command.mid(1));
}

QString Units::specsText(const QString &id, bool secrets) const {
    if (id.isEmpty())
        return specs::text(m_specs, secrets);
    for (const QVariant &section : m_specs)
        if (section.toMap().value("id") == id)
            return specs::text(section.toMap(), secrets);
    return {};
}

void Units::setStartup(const QString &id, bool enabled) {
    setError({});
    const QString kind = id.section(':', 0, 0), name = id.section(':', 1);
    if (kind == "app") {
        if (!setAutostart(m_options.userAutostart, m_options.systemAutostart, name, enabled))
            setError(tr("Couldn't change %1.").arg(name));
        refreshStartup();
    } else if (kind == "service") {
        act("user", name, enabled ? "enable" : "disable");
    }
}

void Units::act(const QString &scope, const QString &unit, const QString &action) {
    static const QRegularExpression valid("^[A-Za-z0-9:_.@\\\\-]+\\.service$");
    static const QStringList actions{"start", "stop", "restart", "enable", "disable"};
    if ((scope != "user" && scope != "system") || !actions.contains(action) || !valid.match(unit).hasMatch())
        return;
    setError({});
    // For a system service systemctl asks the desktop for the password itself.
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, unit](int code) {
        if (code != 0)
            setError(QString::fromUtf8(process->readAllStandardError()).section('\n', 0, 0).left(200));
        process->deleteLater();
        refreshServices();
        refreshStartup();
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            setError(tr("systemctl couldn't be started."));
            process->deleteLater();
        }
    });
    process->start(m_options.systemctl, {"--" + scope, action, "--", unit});
}

void Units::setError(const QString &error) {
    if (error == m_error)
        return;
    m_error = error;
    emit errorChanged();
}

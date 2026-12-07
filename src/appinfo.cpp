#include "appinfo.h"

#include <QDir>
#include <QFile>
#include <QIcon>
#include <QStandardPaths>

AppInfo::AppInfo(const QStringList &directories) {
    const QStringList folders = directories.isEmpty()
        ? QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation) : directories;
    // Earlier folders win: the user's own entries come first.
    for (const QString &folder : folders) {
        for (const QFileInfo &info : QDir(folder).entryInfoList({"*.desktop"}, QDir::Files)) {
            QFile file(info.filePath());
            if (!file.open(QIODevice::ReadOnly))
                continue;
            Entry entry;
            QString wmClass, program;
            bool main = false, hidden = false;
            while (!file.atEnd()) {
                const QString line = QString::fromUtf8(file.readLine()).trimmed();
                if (line.startsWith('[')) {
                    main = line == "[Desktop Entry]";
                    continue;
                }
                if (!main)
                    continue;
                const qsizetype equals = line.indexOf('=');
                const QString key = line.left(equals), value = line.mid(equals + 1);
                if (key == "Name")
                    entry.name = value;
                else if (key == "Icon")
                    entry.icon = value;
                else if (key == "StartupWMClass")
                    wmClass = value.toLower();
                else if (key == "NoDisplay")
                    hidden = value == "true";
                else if (key == "Exec") {
                    program = value.section(' ', 0, 0).remove('"');
                    program = program.mid(program.lastIndexOf('/') + 1).toLower();
                }
            }
            if (entry.name.isEmpty())
                continue;
            const QString id = info.completeBaseName().toLower();
            if (!m_ids.contains(id))
                m_ids.insert(id, entry);
            if (!wmClass.isEmpty() && !m_ids.contains(wmClass))
                m_ids.insert(wmClass, entry);
            // Launchers start other things, so their name says nothing.
            static const QStringList launchers{"env", "sh", "bash", "gtk-launch", "xdg-open", "uwsm-app",
                                               "xdg-terminal-exec", "flatpak"};
            if (!hidden && !program.isEmpty() && !launchers.contains(program) && !program.startsWith("omarchy")
                && !m_programs.contains(program))
                m_programs.insert(program, entry);
        }
    }
}

AppInfo::Entry AppInfo::find(const QString &key) const {
    const QString lower = key.toLower();
    const auto id = m_ids.constFind(lower);
    return id != m_ids.constEnd() ? *id : m_programs.value(lower);
}

QString AppInfo::title(const QString &process) const {
    // Parts of the desktop whose program names say little.
    static const QHash<QString, QString> known{
        {"quickshell", "Omarchy Shell"},
        {"Hyprland", "Hyprland (window manager)"},
        {"owe-render", "Wallpaper engine"},
        {"owed", "Wallpaper service"},
        {"pipewire", "PipeWire (audio)"},
        {"pipewire-pulse", "PipeWire PulseAudio"},
        {"wireplumber", "WirePlumber (audio)"},
        {"Xwayland", "Xwayland (X11 apps)"},
        {"dbus-broker", "D-Bus (messaging)"},
        {"dbus-broker-launch", "D-Bus launcher"},
        {"systemd", "systemd"},
        {"fcitx5", "Fcitx (input method)"},
        {"tailscaled", "Tailscale"},
        {"NetworkManager", "NetworkManager"},
        {"bluetoothd", "Bluetooth"},
        {"wl-paste", "Clipboard watcher"},
        {"hypridle", "Idle timer"},
        {"xdg-desktop-portal", "Desktop portal"},
        {"xdg-desktop-portal-gtk", "Desktop portal (GTK)"},
        {"xdg-desktop-portal-hyprland", "Desktop portal (Hyprland)"}};
    const auto found = known.constFind(process);
    if (found != known.constEnd())
        return *found;
    const QString name = find(process).name;
    return name.isEmpty() ? process : name;
}

QPixmap IconProvider::requestPixmap(const QString &id, QSize *size, const QSize &requested) {
    const QSize wanted = requested.isValid() ? requested : QSize(32, 32);
    const QIcon icon = id.startsWith('/') ? QIcon(id) : QIcon::fromTheme(id);
    const QPixmap pixmap = icon.pixmap(wanted);
    if (size)
        *size = pixmap.size();
    return pixmap;
}

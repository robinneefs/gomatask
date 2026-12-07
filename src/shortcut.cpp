#include "shortcut.h"

#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>

namespace shortcut {

namespace {

const QByteArray kLine = "pcall(require, \"hypr.gomatask\") -- GomaTask's Ctrl+Alt+Delete";

const QByteArray kBinding = R"lua(-- Written by GomaTask: Ctrl+Alt+Delete opens it on the process list, in place of
-- Omarchy's "Close all windows". Switch it off in GomaTask's settings.
local function installed(path)
  local file = io.open(path)
  return file ~= nil and file:close()
end

if installed((os.getenv("HOME") or "") .. "/.local/bin/gomatask") or installed("/usr/bin/gomatask") then
  o.rebind("CTRL + ALT + DELETE", "Task manager",
    "gomatask processes; omarchy-launch-or-focus '^gomatask$' 'uwsm-app -- gomatask --processes'")
end
)lua";

QByteArray read(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// Through a link to the real file, so a config kept elsewhere stays linked.
bool write(const QString &path, const QByteArray &contents) {
    const QString real = QFileInfo(path).canonicalFilePath();
    QSaveFile file(real.isEmpty() ? path : real);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size() && file.commit();
}

} // namespace

QString directory() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/hypr";
}

bool available(const QString &directory) {
    return !directory.isEmpty() && QFileInfo::exists(directory + "/hyprland.lua");
}

bool enabled(const QString &directory) {
    return available(directory) && QFileInfo::exists(directory + "/gomatask.lua")
        && read(directory + "/hyprland.lua").split('\n').contains(kLine);
}

bool set(const QString &directory, bool on) {
    if (!available(directory))
        return false;
    const QString main = directory + "/hyprland.lua";
    QByteArray config = read(main);
    if (config.isEmpty())
        return false;
    QList<QByteArray> lines = config.split('\n');
    const bool had = lines.removeAll(kLine) > 0;
    config = lines.join('\n');
    if (on) {
        // Last, so it wins over anything else bound to the same keys.
        if (!config.endsWith('\n'))
            config += '\n';
        config += kLine + '\n';
        if (!write(directory + "/gomatask.lua", kBinding) || !write(main, config))
            return false;
    } else {
        if (had && !write(main, config))
            return false;
        QFile::remove(directory + "/gomatask.lua");
    }
    return true;
}

} // namespace shortcut

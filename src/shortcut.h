#pragma once

#include <QString>

// Ctrl+Alt+Delete opening the task manager. It lives in a file of its own in
// the Hyprland config, hypr/gomatask.lua, loaded by one line in hyprland.lua,
// so switching it off leaves everything else as it was.
namespace shortcut {

QString directory(); // ~/.config/hypr
bool available(const QString &directory); // is there a Lua config to add to
bool enabled(const QString &directory);
// False when the config couldn't be changed. Hyprland needs a reload after.
bool set(const QString &directory, bool on);

} // namespace shortcut

#pragma once

#include <QString>
#include <QVariantList>

// Every part of the computer, for the Hardware tab: what the kernel and the
// usual tools say, as sections of name and value lines that can be copied.
namespace specs {

// Where things are read from; the tests point these at stand-ins.
struct Sources {
    QString proc = "/proc";
    QString sys = "/sys";
    QString etc = "/etc";
    QString lscpu = "lscpu";
    QString lspci = "lspci";
    QString lsusb = "lsusb";
    QString lsblk = "lsblk";
    QString nvidiaSmi = "nvidia-smi";
    QString hyprctl = "hyprctl";
    QString pkexec = "pkexec"; // for the memory modules, which only root can read
    QString smbios = "/sys/firmware/dmi/entries";
};

// Sections: {id, title, rows}, each row {name, value, secret}. A secret is a
// serial number, an address or a name that is better not pasted in public.
QVariantList read(const Sources &sources);

// The memory modules, which only root can read: the command that asks for the
// user's password and prints one line of hex for each, and what to make of it.
// The section, or nothing when they couldn't be read.
QStringList modulesCommand(const Sources &sources);
QVariantMap modules(const QByteArray &output);
// One SMBIOS "memory device" entry; {} for anything else.
QVariantMap parseModule(const QByteArray &entry);

QString text(const QVariantList &sections, bool secrets);
QString text(const QVariantMap &section, bool secrets);

} // namespace specs

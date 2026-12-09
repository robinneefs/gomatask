#include "specs.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRegularExpression>

namespace specs {
namespace {

using Row = QVariantMap;

Row row(const QString &name, const QString &value, bool secret = false) {
    return Row{{"name", name}, {"value", value}, {"secret", secret}};
}

class Section {
public:
    Section(const QString &id, const QString &title) : m_id(id), m_title(title) {}
    // Nothing is shown for what the machine doesn't say.
    void add(const QString &name, const QString &value, bool secret = false) {
        if (!value.trimmed().isEmpty())
            m_rows << row(name, value.trimmed(), secret);
    }
    QVariantMap done() const { return {{"id", m_id}, {"title", m_title}, {"rows", m_rows}}; }
    bool empty() const { return m_rows.isEmpty(); }

private:
    QString m_id, m_title;
    QVariantList m_rows;
};

QString file(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.read(65536)).trimmed() : QString();
}

QByteArray run(const QString &program, const QStringList &arguments = {}) {
    if (program.isEmpty())
        return {};
    QProcess process;
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert("LC_ALL", "C");
    process.setProcessEnvironment(environment);
    process.start(program, arguments);
    if (!process.waitForFinished(8000) || process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0) {
        process.kill();
        return {};
    }
    return process.readAllStandardOutput();
}

// 1,000,000,000 bytes to a drive's "1 TB" and "500 GB", as it is sold.
QString decimal(double bytes) {
    auto trim = [](double v) { return QString::number(v, 'f', 1).remove(QRegularExpression("\\.0$")); };
    if (bytes >= 1e12)
        return trim(bytes / 1e12) + " TB";
    if (bytes >= 1e9)
        return trim(bytes / 1e9) + " GB";
    return trim(bytes / 1e6) + " MB";
}

QString binary(double kib) {
    const double gib = kib / 1048576;
    return gib >= 1 ? QString::number(gib, 'f', 1) + " GB" : QString::number(kib / 1024, 'f', 0) + " MB";
}

QHash<QString, QString> colonPairs(const QByteArray &output) {
    QHash<QString, QString> pairs;
    for (const QString &line : QString::fromUtf8(output).split('\n')) {
        const int at = line.indexOf(':');
        if (at > 0 && !pairs.contains(line.left(at).trimmed()))
            pairs.insert(line.left(at).trimmed(), line.mid(at + 1).trimmed());
    }
    return pairs;
}

// `lspci -vmm -k`: blocks of "Key:\tvalue" lines.
QList<QHash<QString, QString>> blocks(const QByteArray &output) {
    QList<QHash<QString, QString>> result;
    for (const QString &block : QString::fromUtf8(output).split("\n\n", Qt::SkipEmptyParts)) {
        QHash<QString, QString> keys;
        for (const QString &line : block.split('\n')) {
            const int at = line.indexOf(':');
            if (at > 0)
                keys.insert(line.left(at).trimmed(), line.mid(at + 1).trimmed());
        }
        if (keys.contains("Slot"))
            result << keys;
    }
    return result;
}

Section system(const Sources &s) {
    Section section("system", QObject::tr("SYSTEM"));
    const QString dmi = s.sys + "/class/dmi/id/";
    auto join = [&](std::initializer_list<const char *> names) {
        QStringList parts;
        for (const char *name : names) {
            const QString value = file(dmi + name);
            if (!value.isEmpty() && !value.contains("To Be Filled", Qt::CaseInsensitive) && value != "Default string" && value != "x.x" && value != "N/A"
                && value != "None" && !parts.contains(value))
                parts << value;
        }
        return parts.join(' ');
    };
    section.add(QObject::tr("Computer"), join({"sys_vendor", "product_name", "product_version"}));
    section.add(QObject::tr("Motherboard"), join({"board_vendor", "board_name", "board_version"}));
    section.add(QObject::tr("BIOS"), join({"bios_vendor", "bios_version"}) + (file(dmi + "bios_date").isEmpty()
                                                                                   ? QString()
                                                                                   : " (" + file(dmi + "bios_date") + ")"));
    section.add(QObject::tr("Start-up"), QFileInfo::exists(s.sys + "/firmware/efi") ? "UEFI" : "BIOS");
    // Root's to read, so these are usually missing.
    section.add(QObject::tr("Computer serial"), file(dmi + "product_serial"), true);
    section.add(QObject::tr("Motherboard serial"), file(dmi + "board_serial"), true);
    return section;
}

Section software(const Sources &s) {
    Section section("software", QObject::tr("SOFTWARE"));
    for (const QString &line : file(s.etc + "/os-release").split('\n'))
        if (line.startsWith("PRETTY_NAME="))
            section.add(QObject::tr("System"), line.mid(12).remove('"'));
    section.add(QObject::tr("Kernel"), file(s.proc + "/sys/kernel/osrelease"));
    const QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    section.add(QObject::tr("Desktop"), environment.value("XDG_CURRENT_DESKTOP"));
    section.add(QObject::tr("Session"), environment.value("XDG_SESSION_TYPE"));
    section.add(QObject::tr("Computer name"), file(s.proc + "/sys/kernel/hostname"), true);
    return section;
}

Section processor(const Sources &s) {
    Section section("cpu", QObject::tr("PROCESSOR"));
    const auto cpu = colonPairs(run(s.lscpu));
    section.add(QObject::tr("Name"), cpu.value("Model name"));
    section.add(QObject::tr("Maker"), cpu.value("Vendor ID"));
    section.add(QObject::tr("Architecture"), cpu.value("Architecture"));
    if (cpu.contains("CPU family"))
        section.add(QObject::tr("Family, model, stepping"),
                    cpu.value("CPU family") + ", " + cpu.value("Model") + ", " + cpu.value("Stepping"));
    section.add(QObject::tr("Sockets"), cpu.value("Socket(s)"));
    section.add(QObject::tr("Cores per socket"), cpu.value("Core(s) per socket"));
    section.add(QObject::tr("Threads per core"), cpu.value("Thread(s) per core"));
    section.add(QObject::tr("Threads"), cpu.value("CPU(s)"));
    auto mhz = [](const QString &value) { return value.isEmpty() ? QString() : QString::number(value.toDouble(), 'f', 0) + " MHz"; };
    section.add(QObject::tr("Highest clock"), mhz(cpu.value("CPU max MHz")));
    section.add(QObject::tr("Lowest clock"), mhz(cpu.value("CPU min MHz")));
    section.add(QObject::tr("L1d cache"), cpu.value("L1d cache"));
    section.add(QObject::tr("L1i cache"), cpu.value("L1i cache"));
    section.add(QObject::tr("L2 cache"), cpu.value("L2 cache"));
    section.add(QObject::tr("L3 cache"), cpu.value("L3 cache"));
    const QString base = s.sys + "/devices/system/cpu/cpu0/cpufreq/";
    section.add(QObject::tr("Frequency driver"), file(base + "scaling_driver"));
    section.add(QObject::tr("Governor"), file(base + "scaling_governor"));
    section.add(QObject::tr("Virtualisation"), cpu.value("Virtualization"));
    section.add(QObject::tr("Features"), cpu.value("Flags"));
    return section;
}

Section memory(const Sources &s) {
    Section section("memory", QObject::tr("MEMORY"));
    const auto info = colonPairs(file(s.proc + "/meminfo").toUtf8());
    auto kib = [&](const char *key) { return info.value(key).section(' ', 0, 0).toDouble(); };
    if (kib("MemTotal") > 0)
        section.add(QObject::tr("Usable"), binary(kib("MemTotal")));
    if (kib("SwapTotal") > 0)
        section.add(QObject::tr("Swap"), binary(kib("SwapTotal")));
    return section;
}

Section graphics(const Sources &s, const QList<QHash<QString, QString>> &pci) {
    Section section("graphics", QObject::tr("GRAPHICS"));
    int n = 0;
    for (const auto &device : pci) {
        const QString kind = device.value("Class");
        if (!kind.contains("VGA") && !kind.contains("3D") && !kind.contains("Display"))
            continue;
        const QString label = ++n > 1 ? QObject::tr("Card %1").arg(n) : QObject::tr("Card");
        section.add(label, device.value("Vendor") + " " + device.value("Device"));
        section.add(label + " " + QObject::tr("driver"), device.value("Driver"));
        section.add(label + " " + QObject::tr("slot"), device.value("Slot"));
    }
    const QStringList card = QString::fromUtf8(run(s.nvidiaSmi, {"--query-gpu=name,driver_version,memory.total,vbios_version,"
                                                                 "pcie.link.gen.current,pcie.link.width.current,power.limit",
                                                                 "--format=csv,noheader,nounits"}))
                                 .split('\n').value(0).split(',');
    if (card.size() >= 7) {
        section.add(QObject::tr("NVIDIA driver"), card[1]);
        section.add(QObject::tr("Video memory"), binary(card[2].toDouble() * 1024));
        section.add(QObject::tr("Video BIOS"), card[3]);
        section.add(QObject::tr("PCIe link"), QObject::tr("generation %1, x%2").arg(card[4].trimmed(), card[5].trimmed()));
        section.add(QObject::tr("Power limit"), card[6].trimmed() + " W");
    }
    return section;
}

Section displays(const Sources &s) {
    Section section("displays", QObject::tr("DISPLAYS"));
    for (const QJsonValue &value : QJsonDocument::fromJson(run(s.hyprctl, {"monitors", "-j"})).array()) {
        const QJsonObject monitor = value.toObject();
        const QString name = monitor["name"].toString();
        section.add(name, QObject::tr("%1 %2 · %3×%4 at %5 Hz · scale %6")
                              .arg(monitor["make"].toString(), monitor["model"].toString())
                              .arg(monitor["width"].toInt()).arg(monitor["height"].toInt())
                              .arg(monitor["refreshRate"].toDouble(), 0, 'f', 0).arg(monitor["scale"].toDouble()));
        section.add(name + " " + QObject::tr("serial"), monitor["serial"].toString(), true);
    }
    return section;
}

Section storage(const Sources &s) {
    Section section("storage", QObject::tr("STORAGE"));
    const QJsonArray disks = QJsonDocument::fromJson(
        run(s.lsblk, {"-d", "-b", "-J", "-o", "NAME,MODEL,SIZE,ROTA,TRAN,SERIAL,REV,TYPE"})).object()["blockdevices"].toArray();
    for (const QJsonValue &value : disks) {
        const QJsonObject disk = value.toObject();
        const QString name = disk["name"].toString();
        if (disk["type"].toString() != "disk" || name.startsWith("zram"))
            continue;
        const QString tran = disk["tran"].toString();
        const bool rotating = disk["rota"].toVariant().toString() == "1" || disk["rota"].toVariant().toString() == "true";
        const QString kind = tran == "nvme" ? QString("NVMe") : (rotating ? QString("HDD") : QString("SSD"))
                                                                    + (tran.isEmpty() ? QString() : " · " + tran.toUpper());
        QStringList parts{disk["model"].toString().trimmed(), decimal(disk["size"].toVariant().toDouble()), kind};
        const QString revision = disk["rev"].toString().trimmed();
        if (!revision.isEmpty())
            parts << QObject::tr("firmware %1").arg(revision);
        parts.removeAll({});
        section.add("/dev/" + name, parts.join(" · "));
        section.add("/dev/" + name + " " + QObject::tr("serial"), disk["serial"].toString(), true);
    }
    return section;
}

Section network(const Sources &s) {
    Section section("network", QObject::tr("NETWORK"));
    const QDir links(s.sys + "/class/net");
    for (const QString &name : links.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        const QString path = links.filePath(name);
        if (!QFileInfo::exists(path + "/device")) // virtual ones are left out
            continue;
        const QString speed = file(path + "/speed");
        const QString driver = QFileInfo(path + "/device/driver").isSymLink() ? QFileInfo(QFileInfo(path + "/device/driver").symLinkTarget()).fileName()
                                                                              : QString();
        QStringList parts{QFileInfo::exists(path + "/wireless") ? QObject::tr("Wi-Fi") : QObject::tr("Ethernet"), driver,
                          speed.toInt() > 0 ? speed + " Mb/s" : QString(), file(path + "/operstate")};
        parts.removeAll({});
        section.add(name, parts.join(" · "));
        section.add(name + " " + QObject::tr("address"), file(path + "/address"), true);
    }
    return section;
}

Section audio(const Sources &s) {
    Section section("audio", QObject::tr("AUDIO"));
    static const QRegularExpression card("^\\s*(\\d+)\\s+\\[(\\S+)\\s*\\]:\\s+(.+)$");
    for (const QString &line : file(s.proc + "/asound/cards").split('\n')) {
        const auto match = card.match(line);
        if (match.hasMatch())
            section.add(QObject::tr("Card %1").arg(match.captured(1)), match.captured(3).simplified());
    }
    return section;
}

Section usb(const Sources &s) {
    Section section("usb", QObject::tr("USB"));
    static const QRegularExpression line("^Bus (\\d+) Device (\\d+): ID (\\S+) ?(.*)$");
    for (const QString &text : QString::fromUtf8(run(s.lsusb)).split('\n')) {
        const auto match = line.match(text);
        if (match.hasMatch() && !match.captured(4).contains("root hub"))
            section.add(match.captured(3), match.captured(4));
    }
    return section;
}

Section other(const QList<QHash<QString, QString>> &pci) {
    Section section("pci", QObject::tr("OTHER DEVICES"));
    for (const auto &device : pci) {
        const QString kind = device.value("Class");
        if (kind.contains("VGA") || kind.contains("3D") || kind.contains("Display") || kind.contains("Host bridge")
            || kind.contains("PCI bridge") || kind.contains("ISA bridge"))
            continue;
        section.add(kind, device.value("Vendor") + " " + device.value("Device") + " · " + device.value("Slot")
                              + (device.value("Driver").isEmpty() ? QString() : " · " + device.value("Driver")));
    }
    return section;
}

Section battery(const Sources &s) {
    Section section("battery", QObject::tr("BATTERY"));
    const QDir supplies(s.sys + "/class/power_supply");
    for (const QString &name : supplies.entryList({"BAT*"}, QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        const QString path = supplies.filePath(name) + "/";
        section.add(QObject::tr("Battery"), (file(path + "manufacturer") + " " + file(path + "model_name")).trimmed());
        section.add(QObject::tr("Technology"), file(path + "technology"));
        const double full = file(path + "energy_full").toDouble() > 0 ? file(path + "energy_full").toDouble() : file(path + "charge_full").toDouble();
        const double design = file(path + "energy_full_design").toDouble() > 0 ? file(path + "energy_full_design").toDouble()
                                                                                : file(path + "charge_full_design").toDouble();
        if (design > 0 && full > 0)
            section.add(QObject::tr("Health"), QObject::tr("%1% of new").arg(100 * full / design, 0, 'f', 0));
        section.add(QObject::tr("Charge cycles"), file(path + "cycle_count"));
        section.add(QObject::tr("Battery serial"), file(path + "serial_number"), true);
    }
    return section;
}

} // namespace

QVariantList read(const Sources &s) {
    const auto pci = blocks(run(s.lspci, {"-vmm", "-k"}));
    QVariantList result;
    for (const Section &section : {system(s), software(s), processor(s), memory(s), graphics(s, pci), displays(s), storage(s),
                                   network(s), audio(s), battery(s), usb(s), other(pci)})
        if (!section.empty())
            result << section.done();
    return result;
}

QVariantMap parseModule(const QByteArray &entry) {
    if (entry.size() < 0x15 || uchar(entry[0]) != 17)
        return {};
    auto u8 = [&](int at) { return at < entry.size() ? int(uchar(entry[at])) : 0; };
    auto u16 = [&](int at) { return u8(at) | u8(at + 1) << 8; };
    const int length = u8(1);
    if (length > entry.size())
        return {};
    // The text strings follow the fixed part, each ended by a zero.
    const QList<QByteArray> strings = entry.mid(length).split('\0');
    auto text = [&](int at) {
        const int index = u8(at);
        return index > 0 && index <= strings.size() ? QString::fromLatin1(strings[index - 1]).trimmed() : QString();
    };
    auto empty = [](QString value) {
        return value.compare("Not Specified", Qt::CaseInsensitive) == 0 || value.compare("Unknown", Qt::CaseInsensitive) == 0
            || value.startsWith("Unknown") || value == "0000" || value.isEmpty() ? QString() : value;
    };

    double megabytes = u16(12);
    if (megabytes == 0x7FFF && length >= 0x20)
        megabytes = double(quint32(u16(28) | u16(30) << 16) & 0x7FFFFFFFu);
    else if (int(megabytes) & 0x8000)
        megabytes = (int(megabytes) & 0x7FFF) / 1024.0;
    QVariantMap module{{"slot", text(16)}, {"empty", megabytes == 0}};
    if (megabytes == 0)
        return module;

    static const QHash<int, QString> types{{0x12, "DDR"}, {0x13, "DDR2"}, {0x18, "DDR3"}, {0x1A, "DDR4"}, {0x1B, "LPDDR"},
                                           {0x1C, "LPDDR2"}, {0x1D, "LPDDR3"}, {0x1E, "LPDDR4"}, {0x22, "DDR5"}, {0x23, "LPDDR5"}};
    const int rated = u16(21), configured = length >= 0x22 ? u16(32) : 0;
    QStringList parts{megabytes >= 1024 ? QString::number(megabytes / 1024, 'f', megabytes / 1024 == int(megabytes / 1024) ? 0 : 1) + " GB"
                                        : QString::number(megabytes, 'f', 0) + " MB",
                      types.value(u8(18))};
    if (rated > 0)
        parts << QString::number(rated) + " MT/s" + (configured > 0 && configured != rated ? QString(" (running at %1)").arg(configured) : QString());
    parts << (u8(14) == 0xD ? QString("SODIMM") : u8(14) == 9 ? QString("DIMM") : QString());
    if (length >= 0x1B)
        parts << empty(text(23)) << empty(text(26));
    parts.removeAll({});
    module["value"] = parts.join(" · ");
    module["serial"] = length >= 0x19 ? empty(text(24)) : QString();
    return module;
}

QStringList modulesCommand(const Sources &s) {
    return {s.pkexec, "sh", "-c", "for f in \"$1\"/17-*/raw; do od -An -v -tx1 -w1024 \"$f\" | tr -d ' \\n'; echo; done", "sh", s.smbios};
}

QVariantMap modules(const QByteArray &output) {
    Section section("modules", "modules"); // only its lines are used
    for (const QByteArray &line : output.split('\n')) {
        const QVariantMap module = parseModule(QByteArray::fromHex(line.trimmed()));
        if (module.isEmpty())
            continue;
        const QString slot = module["slot"].toString().isEmpty() ? QObject::tr("Slot") : module["slot"].toString();
        section.add(slot, module["empty"].toBool() ? QObject::tr("Empty") : module["value"].toString());
        section.add(slot + " " + QObject::tr("serial"), module["serial"].toString(), true);
    }
    return section.empty() ? QVariantMap() : section.done();
}

QString text(const QVariantMap &section, bool secrets) {
    QString result = "== " + section["title"].toString() + " ==\n";
    for (const QVariant &entry : section["rows"].toList()) {
        const QVariantMap line = entry.toMap();
        if (secrets || !line["secret"].toBool())
            result += line["name"].toString() + ": " + line["value"].toString() + "\n";
    }
    return result;
}

QString text(const QVariantList &sections, bool secrets) {
    QStringList parts;
    for (const QVariant &section : sections)
        parts << text(section.toMap(), secrets);
    return parts.join('\n');
}

} // namespace specs

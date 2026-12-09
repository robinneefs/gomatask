#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QClipboard>
#include <QTcpServer>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QtTest>

#include <unistd.h>

#include "layout_check.h"
#include "specs.h"
#include "backend.h"
#include "grouping.h"
#include "theme.h"
#include "games.h"
#include "gpu.h"
#include <sys/resource.h>

#include "finder.h"
#include "translator.h"
#include "units.h"
#include "warnings.h"
#include "watch.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

// A computer made of files and tools that answer as the real ones do: a Ryzen
// with an NVIDIA card, two drives, a wired link, and two memory slots in the
// firmware's own format.
specs::Sources invented(const QString &root) {
    auto tool = [&](const QString &name, const QByteArray &output) {
        const QString path = root + "/bin-" + name;
        write(path, "#!/bin/sh\ncat <<'EOF'\n" + output + "\nEOF\n");
        QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        return path;
    };
    auto put = [&](const QString &path, const QByteArray &text) {
        QDir().mkpath(QFileInfo(root + "/" + path).absolutePath());
        write(root + "/" + path, text);
    };
    specs::Sources s;
    s.proc = root + "/proc";
    s.sys = root + "/sys";
    s.etc = root + "/etc";
    s.smbios = root + "/smbios";
    put("proc/meminfo", "MemTotal:       32768000 kB\nSwapTotal:      16777216 kB\n");
    put("proc/sys/kernel/osrelease", "7.3.6-test\n");
    put("proc/sys/kernel/hostname", "secret-box\n");
    put("proc/asound/cards", " 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n                      HDA Intel PCH at 0xfb000000 irq 160\n");
    put("etc/os-release", "NAME=\"Arch\"\nPRETTY_NAME=\"Arch Linux\"\n");
    put("sys/class/dmi/id/sys_vendor", "ASUS\n");
    put("sys/class/dmi/id/product_name", "System Product Name\n");
    put("sys/class/dmi/id/board_vendor", "ASUSTeK COMPUTER INC.\n");
    put("sys/class/dmi/id/board_name", "ROG STRIX X670E-F\n");
    put("sys/class/dmi/id/bios_version", "1.2\n");
    put("sys/class/dmi/id/bios_date", "01/02/2025\n");
    put("sys/class/dmi/id/board_serial", "BOARD-12345\n");
    put("sys/class/net/enp5s0/address", "aa:bb:cc:dd:ee:ff\n");
    put("sys/class/net/enp5s0/speed", "2500\n");
    put("sys/class/net/enp5s0/operstate", "up\n");
    QDir().mkpath(root + "/sys/class/net/enp5s0/device");
    QDir().mkpath(root + "/sys/class/net/lo");
    put("sys/devices/system/cpu/cpu0/cpufreq/scaling_governor", "powersave\n");
    s.lscpu = tool("lscpu", "Architecture:  x86_64\nModel name:  AMD Ryzen 7 7800X3D 8-Core Processor\nVendor ID:  AuthenticAMD\n"
                            "CPU(s):  16\nThread(s) per core:  2\nCore(s) per socket:  8\nSocket(s):  1\nCPU max MHz:  5050.0000\n"
                            "L2 cache:  8 MiB (8 instances)\nFlags:  fpu vme avx2 avx512f");
    s.lspci = tool("lspci", "Slot:\t01:00.0\nClass:\tVGA compatible controller\nVendor:\tNVIDIA Corporation\nDevice:\tAD104 [GeForce RTX 4070]\n"
                            "Driver:\tnvidia\n\nSlot:\t00:00.0\nClass:\tHost bridge\nVendor:\tAMD\nDevice:\tRoot Complex\n\n"
                            "Slot:\t05:00.0\nClass:\tEthernet controller\nVendor:\tIntel\nDevice:\tI225-V\nDriver:\tigc");
    s.lsusb = tool("lsusb", "Bus 001 Device 002: ID 046d:c52b Logitech, Inc. Unifying Receiver\n"
                            "Bus 001 Device 001: ID 1d6b:0002 Linux Foundation 2.0 root hub");
    s.lsblk = tool("lsblk", R"({"blockdevices":[
        {"name":"nvme0n1","model":"Samsung SSD 980 1TB","size":1000204886016,"rota":false,"tran":"nvme","serial":"S1","rev":"1B4QFXO7","type":"disk"},
        {"name":"sda","model":"WDC WD40EZRZ","size":4000787030016,"rota":true,"tran":"sata","serial":"WD-9","rev":"80.0","type":"disk"},
        {"name":"zram0","model":null,"size":8589934592,"rota":false,"tran":null,"serial":null,"rev":null,"type":"disk"}]})");
    s.nvidiaSmi = tool("nvidia-smi", "NVIDIA GeForce RTX 4070, 580.1, 12282, 95.04.2F.00.AB, 4, 16, 285.00");
    s.hyprctl = tool("hyprctl", R"([{"name":"DP-1","make":"Dell","model":"U2723QE","serial":"SN9","width":3840,"height":2160,"refreshRate":59.99,"scale":1.5}])");
    // The firmware's entries, and a stand-in for pkexec that just runs the command.
    QDir().mkpath(root + "/smbios/17-0");
    QDir().mkpath(root + "/smbios/17-1");
    auto entry = [](int megabytes, const QByteArray &strings) {
        QByteArray bytes(0x28, '\0');
        bytes[0] = 17; bytes[1] = 0x28;
        bytes[12] = char(megabytes & 255); bytes[13] = char(megabytes >> 8);
        bytes[14] = 9; bytes[16] = 1; bytes[17] = 2; bytes[18] = 0x22;
        bytes[21] = char(6000 & 255); bytes[22] = char(6000 >> 8);
        bytes[23] = 3; bytes[24] = 4; bytes[26] = 5;
        bytes[32] = char(5600 & 255); bytes[33] = char(5600 >> 8);
        return bytes + strings;
    };
    put("smbios/17-0/raw", entry(16384, QByteArray("DIMM_A1|BANK 0|Corsair|SERIAL-AAA|CMK32GX5M2B6000C30||").replace('|', '\0')));
    put("smbios/17-1/raw", entry(0, QByteArray("DIMM_B1|BANK 1|Not Specified|Not Specified|Not Specified||").replace('|', '\0')));
    s.pkexec = root + "/pkexec";
    write(s.pkexec, "#!/bin/sh\nexec \"$@\"\n");
    QFile::setPermissions(s.pkexec, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return s;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

// A backend that reads nothing by itself and runs no tools.
Backend::Options offline() {
    Backend::Options options;
    options.nvidiaSmi.clear();
    options.hyprctl.clear();
    options.interval = 0;
    options.settings.clear();
    options.shared.clear();
    options.records.clear();
    options.pkexec.clear();
    options.hypr.clear();
    options.sysfsGpu = false;
    return options;
}

// Two made-up programs owned by this user, with pids no real process has.
Snapshot sample(double alpha, double beta) {
    Snapshot snapshot;
    int pid = 100000000;
    for (const auto &[name, cpu] : {QPair<QString, double>{"alpha-gt", alpha}, {"beta-gt", beta}}) {
        Proc p;
        p.pid = ++pid;
        p.ppid = 1;
        p.started = 1;
        p.uid = getuid();
        p.name = name;
        p.cpu = cpu;
        snapshot.processes << p;
    }
    return snapshot;
}

// A computer that is awkward to lay out: many drives with long names, many
// threads, long addresses and big numbers.
Snapshot awkward() {
    Snapshot snapshot = sample(100, 99.9);
    snapshot.processes[0].name = "a-program-with-a-remarkably-long-name-indeed";
    snapshot.processes[0].memory = qint64(1) << 40;
    Totals &totals = snapshot.totals;
    totals.cpu = 100;
    totals.cpuTemperature = 100;
    totals.cpuGHz = 5.55;
    totals.memoryUsed = totals.memoryTotal = qint64(1) << 40;
    totals.diskRead = totals.diskWrite = totals.netDown = totals.netUp = 5e9;

    QVariantList threads, disks, volumes;
    for (int i = 0; i < 28; ++i)
        threads << QVariantMap{{"index", i}, {"efficiency", i >= 16}, {"usage", 100}};
    for (const char *name : {"nvme0n1", "nvme1n1", "sda", "sdb", "sdc"})
        disks << QVariantMap{{"name", name}, {"model", "Samsung SSD 970 EVO Plus 1TB"}, {"size", 1e12},
                             {"temperature", 44}, {"read", 5e9}, {"write", 5e9}};
    for (const char *path : {"/", "/run/media/somebody/Main Drive NVME 1TB"})
        volumes << QVariantMap{{"path", path}, {"type", "btrfs"}, {"total", 1.9e12}, {"used", 1.8e12}};
    const QVariantMap link{{"name", "tailscale0"}, {"physical", true}, {"connected", true},
                           {"address", "fd7a:115c:a1e0:ab12:4843:cd96:6258:1234"}, {"speed", 10000},
                           {"down", 5e9}, {"up", 5e9}, {"received", 1.8e13}, {"sent", 1.8e13}};
    snapshot.hardware = QVariantMap{{"model", "AMD Ryzen 9 7950X3D 16-Core Processor"}, {"load", "28.41 27.03 26.76"},
        {"threads", threads}, {"disks", disks}, {"volumes", volumes}, {"networks", QVariantList{link}},
        {"memory", QVariantMap{{"total", 1.1e12}, {"used", 1.099e12}, {"available", 1e9}, {"cached", 5e8},
                               {"swapTotal", 1.6e10}, {"swapUsed", 1.6e10}}}};
    return snapshot;
}

// Units that find nothing and can change nothing.
Units::Options noUnits() {
    Units::Options options;
    options.systemctl = "/bin/false";
    options.userAutostart = "/nowhere/user";
    options.systemAutostart = "/nowhere/system";
    options.hyprland = "/nowhere/autostart.lua";
    return options;
}

} // namespace

class GomaTaskTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }

    void switchesTheShortcutWithoutTouchingTheRest() {
        QTemporaryDir dir, kept;
        QVERIFY(!shortcut::available(dir.path()));
        const QByteArray mine = "require(\"hypr.bindings\")\n-- mine\n";
        QVERIFY(write(kept.filePath("hyprland.lua"), mine));
        QVERIFY(QFile::link(kept.filePath("hyprland.lua"), dir.filePath("hyprland.lua")));
        QVERIFY(shortcut::available(dir.path()) && !shortcut::enabled(dir.path()));

        QVERIFY(shortcut::set(dir.path(), true));
        QVERIFY(shortcut::set(dir.path(), true));
        QVERIFY(shortcut::enabled(dir.path()));
        QFile config(kept.filePath("hyprland.lua"));
        QVERIFY(config.open(QIODevice::ReadOnly));
        const QByteArray on = config.readAll();
        QVERIFY(on.startsWith(mine));
        QCOMPARE(on.count("hypr.gomatask"), 1);
        config.close();
        QVERIFY(QFileInfo(dir.filePath("hyprland.lua")).isSymLink());

        QVERIFY(shortcut::set(dir.path(), false));
        QVERIFY(!shortcut::enabled(dir.path()));
        QVERIFY(config.open(QIODevice::ReadOnly));
        QCOMPARE(config.readAll(), mine);
        QVERIFY(!QFileInfo::exists(dir.filePath("gomatask.lua")));
    }

    void readsTheGraphicsToolsAsTheyReport() {
        QTemporaryDir dir;
        const QString fake = dir.filePath("nvidia-smi");
        QVERIFY(write(fake, "#!/bin/sh\n"
                            "if [ \"$1\" = pmon ]; then\n"
                            "  echo '# gpu pid type sm mem enc dec fb command'\n"
                            "  echo \"0 $PPID G 7 1 - - 100 x\"\n"
                            "  sleep 1; echo \"0 $PPID G 9 1 - - 200 x\"\n"
                            "else\n"
                            "  echo '12, 50, 1024, 12282, 48.1'; sleep 1; echo '34, 51, 2048, 12282, 60'\n"
                            "fi\n"
                            "exec sleep 30\n"));
        QVERIFY(QFile::setPermissions(fake, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        Backend::Options options = offline();
        options.nvidiaSmi = fake;
        options.interval = 200;
        Backend backend(options);
        QTRY_COMPARE_WITH_TIMEOUT(backend.stats().value("gpu").toDouble(), 12.0, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(backend.stats().value("gpu").toDouble(), 34.0, 5000);
        // Pausing stops the tools without deciding there is no card.
        backend.setPaused(true);
        backend.setPaused(false);
        QTRY_COMPARE_WITH_TIMEOUT(backend.stats().value("gpu").toDouble(), 12.0, 5000);
    }

    void readsOnlyTheTotalsWhileHidden() {
        Backend::Options options = offline();
        Backend backend(options);
        QSignalSpy updates(&backend, &Backend::updated);
        backend.refresh();
        QTRY_VERIFY(updates.size() > 0);
        const int told = updates.size();
        const int points = backend.history().value("cpu").toList().size();
        backend.setHidden(true);
        backend.refresh();
        backend.refresh();
        // The graphs go on; nothing on screen is told.
        QCOMPARE(backend.history().value("cpu").toList().size(), points + 2);
        QCOMPARE(updates.size(), told);
        backend.setHidden(false);
        backend.refresh();
        QTRY_VERIFY(updates.size() > told);
    }

    void remembersGraphChoicesAndCopies() {
        QTemporaryDir dir;
        Backend::Options options = offline();
        options.settings = dir.filePath("settings.ini");
        {
            Backend backend(options);
            QCOMPARE(backend.span(), 60);
            QCOMPARE(backend.chartScale("down eth0", 100), 100.0);
            backend.setChartScale("down eth0", 0);
            backend.setSpan(150);
            backend.setSpan(7); // not one of the choices
            QSignalSpy copies(&backend, &Backend::copied);
            backend.copy("12.5 GB");
            QCOMPARE(copies.size(), 1);
            QCOMPARE(QGuiApplication::clipboard()->text(), QString("12.5 GB"));
        }
        Backend again(options);
        QCOMPARE(again.span(), 150);
        QCOMPARE(again.chartScale("down eth0", 100), 0.0);
    }

    void sharesWarningSettingsWithTheBar() {
        QTemporaryDir dir;
        const QString settings = dir.filePath("settings.ini");
        warnings::Limits limits = warnings::Limits::load(settings);
        limits.set("cpu", 500);
        limits.set("memory", 0);
        limits.set("enabled", 0);
        limits.set("nonsense", 3);
        QCOMPARE(limits.cpu, 100);
        QCOMPARE(limits.memory, 1);
        QVERIFY(!limits.enabled);
        QCOMPARE(limits.map().value("cpu").toInt(), 100);

        // An open app picks up what the bar saved.
        Backend::Options options = offline();
        options.settings = settings;
        Backend backend(options);
        QVERIFY(backend.limits().value("enabled").toBool());
        limits.save(settings);
        backend.refresh();
        QTRY_VERIFY(!backend.limits().value("enabled").toBool());
        QCOMPARE(backend.limits().value("cpu").toInt(), 100);
    }

    void lowNeverAsksForAPassword() {
        // An app with a helper it has already put further down than "low".
        QProcess app, background;
        app.start("sleep", {"30"});
        background.start("nice", {"-n", "19", "sleep", "30"});
        QVERIFY(app.waitForStarted() && background.waitForStarted());
        const int main = app.processId(), helper = background.processId();
        QTRY_COMPARE(::getpriority(PRIO_PROCESS, helper), 19);

        QTemporaryDir dir;
        const QString asked = dir.filePath("asked"), fake = dir.filePath("pkexec");
        QVERIFY(write(fake, "#!/bin/sh\nprintf '%s ' \"$@\" > '" + asked.toUtf8() + "'\n"));
        QVERIFY(QFile::setPermissions(fake, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        Backend::Options options = offline();
        options.pkexec = fake;
        Backend backend(options);
        auto entry = [](int pid) {
            return QVariantMap{{"pid", pid}, {"started", QString::number(Sampler::startTime(pid))}};
        };
        const QVariantMap target{{"name", "sleep"}, {"root", main}, {"processes", QVariantList{entry(main), entry(helper)}}};

        backend.setPriority(target, "low");
        QCOMPARE(::getpriority(PRIO_PROCESS, main), 10);
        QCOMPARE(::getpriority(PRIO_PROCESS, helper), 19);
        QTest::qWait(300);
        QVERIFY(!QFile::exists(asked));

        // Back to normal asks, and only about what we lowered.
        backend.setPriority(target, "normal");
        if (::getpriority(PRIO_PROCESS, main) != 0) {
            QTRY_VERIFY(QFileInfo(asked).size() > 0);
            QFile file(asked);
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(file.readAll().trimmed(), QByteArray("/usr/bin/renice -n 0 -p ") + QByteArray::number(main));
        }
        QCOMPARE(::getpriority(PRIO_PROCESS, helper), 19);
        for (QProcess *process : {&app, &background}) {
            process->kill();
            process->waitForFinished();
        }
    }

    void findsWhoHoldsAPortOrAFile() {
        QCOMPARE(finder::parse(":3000").port, 3000);
        QCOMPARE(finder::parse("70000").port, 0);
        QVERIFY(!finder::parse("no/such/thing").valid());

        QTemporaryDir dir;
        const QString path = dir.filePath("held [1]*.txt");
        QVERIFY(write(path, "x"));
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        QProcess child;
        child.start("sh", {"-c", "exec 3<\"$1\"; exec sleep 30", "sh", path});
        QVERIFY(child.waitForStarted());
        const int pid = child.processId();

        // The child holds the file; the search never lists this test itself.
        QTRY_VERIFY(finder::holders(finder::parse(path)).contains(pid));
        QVERIFY(finder::holders(finder::parse(dir.path())).contains(pid));
        QVERIFY(finder::sockets(server.serverPort()).values().join(' ').contains("listening"));

        // The administrator's search matches the same, odd names included.
        QProcess find;
        find.start("find", finder::findArguments(finder::parse(path)));
        QVERIFY(find.waitForFinished(10000));
        QVERIFY(finder::parseFound(find.readAllStandardOutput(), finder::parse(path)).contains(pid));
        child.kill();
        child.waitForFinished();
    }

    void lowersPriorityAndRunsCommands() {
        QProcess child;
        child.start("sleep", {"30"});
        QVERIFY(child.waitForStarted());
        const int pid = child.processId();
        Backend backend(offline());
        const QVariantMap target{{"name", "sleep"}, {"root", pid}, {"processes", QVariantList{QVariantMap{
            {"pid", pid}, {"started", QString::number(Sampler::startTime(pid))}}}}};
        backend.setPriority(target, "low");
        QCOMPARE(::getpriority(PRIO_PROCESS, pid), 10);
        QVERIFY(backend.error().isEmpty());
        // Raising it again is the administrator's to allow.
        QTemporaryDir dir;
        const QString asked = dir.filePath("asked"), fake = dir.filePath("pkexec");
        QVERIFY(write(fake, "#!/bin/sh\nprintf '%s ' \"$@\" > '" + asked.toUtf8() + "'\n"));
        QVERIFY(QFile::setPermissions(fake, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        Backend::Options options = offline();
        options.pkexec = fake;
        Backend privileged(options);
        privileged.setPriority(target, "normal");
        if (::getpriority(PRIO_PROCESS, pid) != 0) { // some systems allow it
            QTRY_VERIFY(QFileInfo(asked).size() > 0);
            QFile file(asked);
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(file.readAll().trimmed(), QByteArray("/usr/bin/renice -n 0 -p ") + QByteArray::number(pid));
        }
        child.kill();
        child.waitForFinished();

        QVERIFY(!backend.run("", false).isEmpty());
        QVERIFY(backend.run("no-such-program-here", false).contains("no-such-program-here"));
        const QString made = dir.filePath("made by run");
        QCOMPARE(backend.run("touch '" + made + "'", false), QString());
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(made), 10000);
    }

    void groupsHelpersButNotTerminalCommands() {
        auto proc = [](int pid, int ppid, const QString &name, const QString &exe) {
            Proc p;
            p.pid = pid;
            p.ppid = ppid;
            p.name = name;
            p.exe = exe;
            return p;
        };
        const QVector<Proc> processes{
            proc(10, 1, "brave", "/opt/brave/brave"),
            proc(11, 10, "brave", "/opt/brave/brave"),
            proc(12, 11, "chrome_crashpad", "/opt/brave/chrome_crashpad"),
            proc(20, 1, "foot", "/usr/bin/foot"),
            proc(21, 20, "bash", "/usr/bin/bash"),
            proc(22, 21, "ffmpeg", "/usr/bin/ffmpeg"),
            proc(30, 1, "server.py", "/usr/bin/python3"),
            proc(31, 30, "other.py", "/usr/bin/python3"),
        };
        QHash<int, int> sizes;
        for (const Group &g : group(processes))
            sizes.insert(processes[g.root].pid, g.members.size());
        QCOMPARE(sizes, (QHash<int, int>{{10, 3}, {20, 1}, {21, 1}, {22, 1}, {30, 1}, {31, 1}}));
    }

    void samplerReadsAProcessAndItsRates() {
        QTemporaryDir proc, sys;
        QVERIFY(QDir(proc.path()).mkpath("42"));
        auto stat = [&](int ticks, int total) {
            QVERIFY(write(proc.filePath("stat"), "cpu " + QByteArray::number(total) + " 0 0 0 0 0 0 0 0 0\n"));
            QVERIFY(write(proc.filePath("42/stat"), "42 (a (odd) name) S 1 1 1 0 -1 0 0 0 0 0 " + QByteArray::number(ticks)
                                                        + " 0 0 0 20 0 3 0 500 0 0\n"));
        };
        QVERIFY(write(proc.filePath("42/cmdline"), QByteArray("/usr/bin/python3\0/home/x/job.py\0", 32)));
        QVERIFY(write(proc.filePath("meminfo"), "MemTotal: 1000 kB\nMemAvailable: 400 kB\n"));

        Sampler sampler(proc.path(), sys.path());
        stat(100, 1000);
        sampler.sample(0);
        stat(150, 1200);
        const Snapshot snapshot = sampler.sample(2);
        QCOMPARE(snapshot.processes.size(), 1);
        const Proc &p = snapshot.processes.first();
        QCOMPARE(p.name, QString("a (odd) name"));
        QCOMPARE(p.threads, 3);
        QCOMPARE(p.started, quint64(500));
        QCOMPARE(p.cpu, 25.0);
        QCOMPARE(snapshot.totals.memoryUsed, qint64(600 * 1024));
    }

    void readsPerProcessGpuUse() {
        const auto result = Backend::parsePmon("# gpu pid type sm mem enc dec fb command\n"
                                               "# Idx # C/G % % % % MB name\n"
                                               " 0 1722 G 8 3 - - 164 Hyprland\n"
                                               " 0 99 G - - - - 3 Xwayland\n");
        QCOMPARE(result.value(1722), (QPair<double, qint64>(8, 164 * 1048576)));
        QCOMPARE(result.value(99).first, 0.0);
    }

    void watchPrintsOneJsonLine() {
        QVERIFY(parseGpu("[N/A], 1, 2, 3, 4").isEmpty());
        QCOMPARE(parseGpu("12, 50, 1024, 12282, 48.1").value("vramUsed").toDouble(), 1024.0 * 1048576);

        Backend backend(offline());
        backend.apply(sample(50, 10));
        const QByteArray line = watchLine(backend.stats(), &backend);
        QCOMPARE(line.count('\n'), 1);
        const QJsonObject object = QJsonDocument::fromJson(line).object();
        QCOMPARE(object["apps"].toArray().size(), 2);
        QCOMPARE(object["apps"].toArray().first()["name"].toString(), QString("alpha-gt"));
    }

    void readsEachThreadAndDrive() {
        QTemporaryDir proc, sys;
        QVERIFY(QDir(sys.path()).mkpath("devices/cpu_atom"));
        QVERIFY(QDir(sys.path()).mkpath("block/sda/device"));
        QVERIFY(write(sys.filePath("devices/cpu_atom/cpus"), "1-1\n"));
        auto counters = [&](int busy, int sectors) {
            const QByteArray b = QByteArray::number(busy);
            QVERIFY(write(proc.filePath("stat"), "cpu 0 0 0 0 0 0 0 0\ncpu0 " + b + " 0 0 100 0 0 0 0\ncpu1 0 0 0 "
                                                     + QByteArray::number(100 + busy) + " 0 0 0 0\n"));
            QVERIFY(write(proc.filePath("diskstats"), "8 0 sda 1 0 " + QByteArray::number(sectors) + " 0 1 0 0 0\n"
                                                      "8 1 sda1 1 0 999999 0 1 0 0 0\n"));
        };
        Hardware hardware(proc.path(), sys.path());
        counters(100, 0);
        hardware.sample(0);
        counters(200, 2000);
        const QVariantMap now = hardware.sample(2);
        const QVariantList threads = now.value("threads").toList();
        QCOMPARE(threads.size(), 2);
        QCOMPARE(threads[0].toMap().value("usage").toDouble(), 100.0);
        QCOMPARE(threads[1].toMap().value("usage").toDouble(), 0.0);
        QVERIFY(threads[1].toMap().value("efficiency").toBool());
        QCOMPARE(now.value("disks").toList().size(), 1);
        QCOMPARE(now.value("disks").toList()[0].toMap().value("read").toDouble(), 512000.0);

        const QVariantMap gpu = parseGpu("5, 40, 100, 200, 30, 285, [N/A], 210, 405, 0, 0, Some Card");
        QCOMPARE(gpu.value("gpuWattsLimit").toDouble(), 285.0);
        QCOMPARE(gpu.value("gpuFan").toDouble(), -1.0);
        QCOMPARE(gpu.value("gpuName").toString(), QString("Some Card"));
    }

    void recordsAMinuteAndReadsItBack() {
        QTemporaryDir dir;
        history::Recorder recorder(dir.path());
        const QDateTime start = QDateTime::currentDateTime().addSecs(-600);
        const QDateTime minute = QDateTime::fromSecsSinceEpoch(start.toSecsSinceEpoch() / 60 * 60);
        recorder.add(minute, {{"cpu", 20}}, {{"1:1", "render", "Render", 40, 100}});
        recorder.add(minute.addSecs(10), {{"cpu", 40}}, {{"1:1", "render", "Render", 20, 300}});
        recorder.flush();
        const QVariantList points = history::load(dir.path(), QDateTime::currentDateTime(), 60, 300).value("points").toList();
        QCOMPARE(points.size(), 1);
        const QVariantMap point = points.first().toMap();
        QCOMPARE(point.value("cpu").toDouble(), 30.0);
        QCOMPARE(point.value("cpuPeak").toDouble(), 40.0);
        const QVariantMap app = point.value("apps").toList().first().toMap();
        QCOMPARE(app.value("cpu").toDouble(), 30.0);
        QCOMPARE(app.value("memory").toDouble(), 300.0);

        history::prune(dir.path(), QDate::currentDate().addDays(30));
        QVERIFY(history::load(dir.path(), QDateTime::currentDateTime(), 60, 300).value("points").toList().isEmpty());
    }

    void noticesGamesAndSumsThemUp() {
        Proc reaper;
        reaper.pid = 10;
        reaper.name = "reaper";
        reaper.command = "reaper SteamLaunch AppId=1";
        Proc game;
        game.pid = 11;
        game.ppid = 10;
        game.name = "game";
        const games::State state = games::detect(R"([{"pid": 11, "class": "x", "title": "Fight", "fullscreen": 2},
                                                     {"pid": 99, "class": "steam", "title": "Steam", "fullscreen": 2}])",
                                                 {reaper, game});
        QCOMPARE(state.name, QString("Fight"));
        QVERIFY(state.fullscreen);

        games::Sessions sessions;
        const QDateTime start = QDateTime::fromSecsSinceEpoch(1000000);
        QVERIFY(sessions.add(start, state, {{"gpuTemperature", 60}}).isEmpty());
        QVERIFY(sessions.add(start.addSecs(400), state, {{"gpuTemperature", 75}}).isEmpty());
        const QVariantMap ended = sessions.add(start.addSecs(500), {}, {});
        QCOMPARE(ended.value("seconds").toDouble(), 400.0);
        QCOMPARE(ended.value("gpuHottest").toDouble(), 75.0);
    }

    void switchesAutostartWithoutTouchingTheSystemFile() {
        QTemporaryDir user, system;
        const QByteArray entry = "[Desktop Entry]\nName=Printer\nExec=env X=1 /usr/bin/printer --tray\n";
        QVERIFY(write(system.filePath("print.desktop"), entry));
        QVERIFY(write(system.filePath("gnome.desktop"), "[Desktop Entry]\nName=No\nExec=no\nOnlyShowIn=GNOME;\n"));
        auto list = [&] { return Units::autostart(user.path(), system.path()); };
        QCOMPARE(list().size(), 1);
        QCOMPARE(list().first().toMap().value("program").toString(), QString("printer"));

        QVERIFY(Units::setAutostart(user.path(), system.path(), "print.desktop", false));
        QVERIFY(!list().first().toMap().value("enabled").toBool());
        QFile untouched(system.filePath("print.desktop"));
        QVERIFY(untouched.open(QIODevice::ReadOnly));
        QCOMPARE(untouched.readAll(), entry);

        // Back on, the override is removed rather than left to go stale.
        QVERIFY(Units::setAutostart(user.path(), system.path(), "print.desktop", true));
        QVERIFY(!QFile::exists(user.filePath("print.desktop")));
        QVERIFY(!Units::setAutostart(user.path(), system.path(), "../x.desktop", false));

        QCOMPARE(Units::parseShow("Id=a.service\nMemoryCurrent=5\n\nId=b.service\n").value("a.service").value("MemoryCurrent"), QString("5"));
        QVERIFY(Units::critical("pipewire.service"));
        QVERIFY(!Units::critical("printer.service"));
    }

    void readsAmdIntelAndBatteries() {
        QTemporaryDir sys;
        QVERIFY(sensors::gpu(sys.path()).isEmpty());
        auto put = [&](const QString &path, const QByteArray &value) {
            QVERIFY(QDir(sys.path()).mkpath(QFileInfo(path).path()));
            QVERIFY(write(sys.filePath(path), value));
        };
        put("class/drm/card0/device/vendor", "0x8086\n");
        put("class/drm/card0/gt_cur_freq_mhz", "700\n");
        QCOMPARE(sensors::gpu(sys.path()).value("gpu").toDouble(), -1.0);
        QCOMPARE(sensors::gpu(sys.path()).value("gpuClock").toDouble(), 700.0);

        put("class/drm/card1/device/vendor", "0x1002\n");
        put("class/drm/card1/device/gpu_busy_percent", "42\n");
        put("class/drm/card1/device/hwmon/hwmon3/temp1_input", "61000\n");
        put("class/drm/card1/device/hwmon/hwmon3/power1_average", "120000000\n");
        put("class/drm/card1/device/pp_dpm_sclk", "0: 500Mhz\n1: 1800Mhz *\n");
        const QVariantMap amd = sensors::gpu(sys.path());
        QCOMPARE(amd.value("gpu").toDouble(), 42.0);
        QCOMPARE(amd.value("gpuTemperature").toDouble(), 61.0);
        QCOMPARE(amd.value("gpuWatts").toDouble(), 120.0);
        QCOMPARE(amd.value("gpuClock").toDouble(), 1800.0);

        // A mouse's battery isn't the laptop's.
        put("class/power_supply/hidpp/type", "Battery\n");
        put("class/power_supply/hidpp/scope", "Device\n");
        put("class/power_supply/hidpp/capacity", "5\n");
        QVERIFY(sensors::battery(sys.path()).isEmpty());
        put("class/power_supply/BAT0/type", "Battery\n");
        put("class/power_supply/BAT0/capacity", "80\n");
        put("class/power_supply/BAT0/current_now", "2000000\n");
        put("class/power_supply/BAT0/voltage_now", "10000000\n");
        QCOMPARE(sensors::battery(sys.path()).value("battery").toDouble(), 80.0);
        QCOMPARE(sensors::battery(sys.path()).value("batteryWatts").toDouble(), 20.0);

        QTemporaryDir proc;
        QVERIFY(QDir(proc.path()).mkpath("7/fd"));
        QVERIFY(QDir(proc.path()).mkpath("7/fdinfo"));
        for (const char *fd : {"3", "4"}) {
            QVERIFY(QFile::link("/dev/dri/renderD128", proc.filePath(QString("7/fd/") + fd)));
            QVERIFY(write(proc.filePath(QString("7/fdinfo/") + fd),
                          "drm-client-id:\t9\ndrm-engine-gfx:\t500 ns\ndrm-memory-vram:\t10 KiB\n"));
        }
        const sensors::Use use = sensors::process(7, proc.path());
        QCOMPARE(use.nanoseconds, quint64(500));
        QCOMPARE(use.memory, qint64(10240));
    }

    void asksForAPasswordForOtherUsersProcesses() {
        // As root there is nobody whose processes are off limits, and this
        // test must never signal anything for real.
        if (getuid() == 0)
            QSKIP("needs an ordinary user");
        int other = 0;
        for (const QString &entry : QDir("/proc").entryList(QDir::Dirs)) {
            const int pid = entry.toInt();
            if (pid > 2 && QFileInfo("/proc/" + entry).ownerId() == 0) {
                other = pid;
                break;
            }
        }
        if (!other)
            QSKIP("no process of another user to see");
        QTemporaryDir dir;
        const QString fake = dir.filePath("pkexec");
        QVERIFY(write(fake, "#!/bin/sh\necho \"$@\" > '" + dir.path().toUtf8() + "/asked'\n"));
        QFile::setPermissions(fake, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        Backend::Options options = offline();
        options.pkexec = fake;
        Backend backend(options);
        // CONT changes nothing even if it did arrive.
        backend.send({{"name", "other"}, {"processes", QVariantList{QVariantMap{
                         {"pid", other}, {"started", QString::number(Sampler::startTime(other))}}}}}, "resume");
        QTRY_VERIFY(QFile::exists(dir.filePath("asked")) && lines(dir.filePath("asked")) == 1);
        QFile asked(dir.filePath("asked"));
        QVERIFY(asked.open(QIODevice::ReadOnly));
        QCOMPARE(asked.readAll().trimmed(), "/usr/bin/kill -s CONT -- " + QByteArray::number(other));
    }

    void warnsOnlyWhenSomethingLasts() {
        warnings::Limits limits;
        limits.minutes = 1;
        warnings::Tracker tracker;
        auto step = [&](double cpu) {
            return tracker.update({{"1:1", "render", "Render", cpu, 0}}, 20, limits);
        };
        QVERIFY(step(60).isEmpty());
        QVERIFY(step(60).isEmpty());
        QCOMPARE(step(60).size(), 1);
        // One quiet moment hides it without forgetting; two end it.
        QVERIFY(step(1).isEmpty());
        QCOMPARE(step(60).first().toMap().value("kind").toString(), QString("cpu"));
        QVERIFY(step(1).isEmpty());
        QVERIFY(step(1).isEmpty());
        QVERIFY(step(60).isEmpty());

        limits.minutes = 0;
        QCOMPARE(tracker.update({{"2:2", "big", "Big", 0, qint64(9) << 30}}, 10, limits).size(), 1);
        limits.ignored = {"big"};
        QVERIFY(tracker.update({{"2:2", "big", "Big", 0, qint64(9) << 30}}, 10, limits).isEmpty());
    }

    void showsAndIgnoresWhatTheReaderFound() {
        QTemporaryDir dir;
        Backend::Options options = offline();
        options.settings = dir.filePath("settings.ini");
        options.shared = dir.filePath("warnings.json");
        warnings::write(options.shared, {QVariantMap{{"key", "100000002:1"}, {"process", "beta-gt"}, {"kind", "cpu"},
                                                     {"value", 40}, {"seconds", 400}},
                                         QVariantMap{{"key", "5:5"}, {"process", "gone"}}});
        Backend backend(options);
        backend.setFilter("alpha");
        backend.apply(sample(50, 10));
        QCOMPARE(backend.hogs().size(), 1);
        QCOMPARE(backend.hogs().first().toMap().value("name").toString(), QString("beta-gt"));

        backend.reveal("100000002:1");
        QCOMPARE(backend.filter(), QString());
        QCOMPARE(backend.selectedId(), QString("100000002:1"));

        backend.ignore("beta-gt");
        QVERIFY(backend.hogs().isEmpty());
        QCOMPARE(warnings::Limits::load(options.settings).ignored, QStringList{"beta-gt"});
    }

    void remembersWhereYouWereExceptTheTab() {
        QTemporaryDir dir;
        Backend::Options options = offline();
        options.settings = dir.filePath("settings.ini");
        {
            Backend backend(options);
            backend.setTab("gpu");
            backend.setView("apps");
            backend.sortBy("memory");
            backend.sortBy("memory");
        }
        Backend again(options);
        QCOMPARE(again.tab(), QString()); // always opens on the processes
        QCOMPARE(again.view(), QString("apps"));
        QCOMPARE(again.sortKey(), QString("memory"));
        QVERIFY(!again.descending());
    }

    void namesWhatItCan() {
        const AppInfo apps({QStringLiteral("/nowhere")});
        QCOMPARE(apps.title("owe-render"), QString("Wallpaper engine"));
        QCOMPARE(apps.title("something"), QString("something"));
    }

    void remembersTheCompactLayout() {
        QTemporaryDir dir;
        Backend::Options options = offline();
        options.settings = dir.filePath("settings.ini");
        QVERIFY(Backend(options).compact());
        Backend(options).setCompact(false);
        QVERIFY(!Backend(options).compact());
    }

    void filtersSortsAndHoldsTheOrder() {
        Backend backend(offline());
        backend.apply(sample(50, 10));
        const ProcessModel *model = backend.processes();
        QCOMPARE(model->count(), 2);
        QCOMPARE(model->rows()[0].name, QString("alpha-gt"));

        backend.setHoldOrder(true);
        backend.apply(sample(1, 90));
        QCOMPARE(model->rows()[0].name, QString("alpha-gt"));
        backend.setHoldOrder(false);
        QCOMPARE(model->rows()[0].name, QString("beta-gt"));

        backend.sortBy("name");
        QCOMPARE(model->rows()[0].name, QString("alpha-gt"));
        backend.setFilter("beta");
        QCOMPARE(model->count(), 1);
        QCOMPARE(backend.selected().value("name").toString(), QString("beta-gt"));
    }

    void endsARealProcessButNotAReusedPid() {
        QProcess child;
        child.start("sleep", {"30"});
        QVERIFY(child.waitForStarted());
        const int pid = int(child.processId());
        Backend backend(offline());
        auto target = [&](quint64 started) {
            return QVariantMap{{"name", "sleep"}, {"processes", QVariantList{QVariantMap{{"pid", pid}, {"started", QString::number(started)}}}}};
        };

        backend.send(target(Sampler::startTime(pid) + 1), "kill");
        QVERIFY(!child.waitForFinished(300));
        backend.send(target(Sampler::startTime(pid)), "suspend");
        backend.send(target(Sampler::startTime(pid)), "end");
        QVERIFY(child.waitForFinished(3000));
        QCOMPARE(child.exitStatus(), QProcess::CrashExit);
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsAndAnswersTheKeyboard() {
        // A temp language and theme, so the test never depends on the desktop's.
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(offline());
        backend.apply(sample(50, 10));

        Units units(noUnits());
        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("units", &units);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        const QString first = backend.selectedId();
        QTest::keyClick(window, Qt::Key_Down);
        QVERIFY(backend.selectedId() != first);
        // Pausing has a button and no key.
        QTest::keyClick(window, Qt::Key_Space);
        QVERIFY(!backend.paused());

        // Ending asks first, and Escape changes nothing.
        auto *confirm = window->findChild<QObject *>("confirm");
        QTest::keyClick(window, Qt::Key_Delete);
        QTRY_VERIFY(confirm->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!confirm->property("visible").toBool());

        QTest::keyClick(window, '/');
        for (const char c : QByteArray("alpha"))
            QTest::keyClick(window, c);
        QCOMPARE(backend.processes()->count(), 1);
        QTest::keyClick(window, Qt::Key_Escape);
        QCOMPARE(backend.processes()->count(), 2);

        // Settings: Space flips the layout while it is open, and nothing else.
        auto *settings = window->findChild<QObject *>("settings");
        QTest::keyClick(window, Qt::Key_Comma, Qt::ControlModifier);
        QTRY_VERIFY(settings->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Space);
        QVERIFY(!backend.compact());
        QVERIFY(!backend.paused());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!settings->property("visible").toBool());

        // A right click on the second row selects it and opens its menu, which
        // asks before ending anything.
        auto *menu = window->findChild<QObject *>("rowMenu");
        auto *list = item(window->contentItem(), "list");
        QVERIFY(menu && list);
        const QString second = backend.processes()->rows()[1].id;
        QQuickItem *row = nullptr;
        QVERIFY(QMetaObject::invokeMethod(list, "itemAtIndex", Q_RETURN_ARG(QQuickItem *, row), Q_ARG(int, 1)));
        QVERIFY(row);
        QTest::mouseClick(window, Qt::RightButton, {}, row->mapToScene(QPointF(60, row->height() / 2)).toPoint());
        QTRY_VERIFY(menu->property("opened").toBool());
        QCOMPARE(backend.selectedId(), second);
        QVERIFY(backend.holdOrder());
        QVERIFY(QMetaObject::invokeMethod(window->findChild<QObject *>("menuEnd"), "triggered"));
        QVERIFY(QMetaObject::invokeMethod(menu, "close"));
        QTRY_VERIFY(confirm->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!confirm->property("visible").toBool());

        // Every tab opens without a warning, and Delete does nothing while the
        // list is out of sight.
        const QStringList tabs{"", "cpu", "memory", "gpu", "disk", "network", "history", "startup", "services"};
        for (int i = 0; i < tabs.size(); ++i) {
            QTest::keyClick(window, Qt::Key(Qt::Key_1 + i), Qt::ControlModifier);
            QTest::qWait(50);
            QCOMPARE(window->property("view").toString(), tabs[i]);
        }
        QTest::keyClick(window, Qt::Key_Delete);
        QTest::qWait(50);
        QVERIFY(!confirm->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QCOMPARE(window->property("view").toString(), QString());

        auto click = [&](const QString &name) {
            auto *tab = item(window->contentItem(), name);
            QVERIFY(tab);
            QTest::mouseClick(window, Qt::LeftButton, {}, tab->mapToScene(QPointF(tab->width() / 2, tab->height() / 2)).toPoint());
        };
        click("tab-overview");
        QCOMPARE(window->property("view").toString(), QString("overview"));
        click("tab-memory");
        // The graphs on a hardware tab say their scale and can change it.
        window->setProperty("view", "memory");
        QTRY_VERIFY(item(window->contentItem(), "scaleChip") && item(window->contentItem(), "scaleChip")->isVisible());
        // Pause is offered only where it changes something.
        auto *pause = item(window->contentItem(), "pauseButton");
        QVERIFY(pause && (pause->isVisible() || backend.paused()));
        const bool wasPaused = backend.paused();
        backend.setPaused(false);
        window->setProperty("view", "history");
        QTRY_VERIFY(!pause->isVisible());
        window->setProperty("view", "memory");
        QTRY_VERIFY(pause->isVisible());
        backend.setPaused(wasPaused);
        QCOMPARE(window->property("view").toString(), QString("memory"));
        click("tab-processes");
        QCOMPARE(window->property("view").toString(), QString());

        // A right click on a second app moves the menu to it, with no click between.
        {
            auto *rows = item(window->contentItem(), "list");
            auto *menu = window->findChild<QObject *>("rowMenu");
            QVERIFY(rows && menu && rows->property("count").toInt() >= 2);
            const int height = window->property("rowHeight").toInt();
            const QPoint first = rows->mapToScene(QPointF(80, height * 0.5)).toPoint();
            auto named = [menu] { return menu->property("info").toMap().value("name").toString(); };
            QTest::mouseClick(window, Qt::RightButton, {}, first);
            QTRY_VERIFY(menu->property("visible").toBool());
            const QString one = named();
            // Clear of the menu, which a test's pointer opens in the corner.
            QTest::mouseClick(window, Qt::RightButton, {}, rows->mapToScene(QPointF(500, height * 1.5 + 2)).toPoint());
            QTest::qWait(300);
            QTRY_VERIFY(menu->property("visible").toBool() && named() != one);
            QMetaObject::invokeMethod(menu, "close");
            QTRY_VERIFY(!menu->property("visible").toBool());
        }

        // Narrow, a click on an app slides its details out; again, or Esc, puts them away.
        {
            const QSize before = window->size();
            window->resize(760, 700);
            QTRY_VERIFY(!window->property("wide").toBool());
            auto *rows = item(window->contentItem(), "list");
            auto *drawer = item(window->contentItem(), "drawer");
            QVERIFY(rows && drawer && !drawer->isVisible());
            const QPoint first = rows->mapToScene(QPointF(80, 12)).toPoint();
            QTest::qWait(50);
            QTest::mouseClick(window, Qt::LeftButton, {}, first);
            QTRY_VERIFY(window->property("drawer").toBool() && drawer->isVisible());
            QTest::qWait(400);
            QTest::mouseClick(window, Qt::LeftButton, {}, first);
            QTRY_VERIFY(!window->property("drawer").toBool());
            QTest::qWait(400);
            QTest::mouseClick(window, Qt::LeftButton, {}, first);
            QTRY_VERIFY(window->property("drawer").toBool());
            QTest::keyClick(window, Qt::Key_Escape);
            QTRY_VERIFY(!drawer->isVisible());
            window->resize(before);
        }

        auto *help = window->findChild<QObject *>("help");
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        // A Material popup animates out: `opened` drops at once, `visible` after.
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

    void readsTheHardwareInDetail() {
        QTemporaryDir dir;
        const specs::Sources sources = invented(dir.path());
        const QVariantList sections = specs::read(sources);
        QMap<QString, QVariantMap> byId;
        for (const QVariant &section : sections)
            byId.insert(section.toMap().value("id").toString(), section.toMap());
        auto value = [&](const QString &id, const QString &name) {
            for (const QVariant &row : byId.value(id).value("rows").toList())
                if (row.toMap().value("name") == name)
                    return row.toMap().value("value").toString();
            return QString("(none)");
        };
        QCOMPARE(value("cpu", "Name"), QString("AMD Ryzen 7 7800X3D 8-Core Processor"));
        QCOMPARE(value("cpu", "Highest clock"), QString("5050 MHz"));
        QCOMPARE(value("cpu", "Governor"), QString("powersave"));
        QCOMPARE(value("system", "Motherboard"), QString("ASUSTeK COMPUTER INC. ROG STRIX X670E-F"));
        QCOMPARE(value("memory", "Usable"), QString("31.3 GB"));
        QCOMPARE(value("graphics", "Card"), QString("NVIDIA Corporation AD104 [GeForce RTX 4070]"));
        QCOMPARE(value("graphics", "Video memory"), QString("12.0 GB"));
        QVERIFY(value("displays", "DP-1").contains("3840×2160 at 60 Hz"));
        QCOMPARE(value("storage", "/dev/nvme0n1"), QString("Samsung SSD 980 1TB · 1 TB · NVMe · firmware 1B4QFXO7"));
        QVERIFY(value("storage", "/dev/sda").contains("HDD · SATA"));
        QCOMPARE(value("storage", "/dev/zram0"), QString("(none)")); // compressed memory is no drive
        QCOMPARE(value("network", "enp5s0"), QString("Ethernet · 2500 Mb/s · up"));
        QCOMPARE(value("network", "lo"), QString("(none)"));      // nor is a virtual link
        QCOMPARE(value("audio", "Card 0"), QString("HDA-Intel - HDA Intel PCH"));
        QCOMPARE(value("usb", "046d:c52b"), QString("Logitech, Inc. Unifying Receiver"));
        QCOMPARE(byId.value("usb").value("rows").toList().size(), 1); // not the root hub
        QVERIFY(byId.contains("pci") && !byId.contains("battery"));

        // What is better not pasted in public is marked, and left out of the text.
        const QString plain = specs::text(sections, false), everything = specs::text(sections, true);
        for (const char *secret : {"BOARD-12345", "aa:bb:cc:dd:ee:ff", "SN9", "S1", "secret-box"}) {
            QVERIFY2(!plain.contains(secret), secret);
            QVERIFY2(everything.contains(secret), secret);
        }
        QVERIFY(plain.startsWith("== SYSTEM =="));
        QVERIFY(plain.contains("Name: AMD Ryzen 7 7800X3D"));
    }

    void readsTheMemoryModulesWithAPassword() {
        QTemporaryDir dir;
        const specs::Sources sources = invented(dir.path());
        const QVariantMap first = specs::parseModule(QByteArray::fromHex(QByteArray("11280000")) + QByteArray(0x24, '\0'));
        QVERIFY(first.isEmpty() || first.contains("slot")); // short and odd entries don't crash it
        QVERIFY(specs::parseModule("garbage").isEmpty());

        Units units(noUnits());
        Units::Options options = noUnits();
        options.specs = sources;
        Units withSpecs(options);
        QSignalSpy changed(&withSpecs, &Units::specsChanged);
        withSpecs.refreshSpecs();
        QTRY_VERIFY(!withSpecs.specs().isEmpty());
        QVERIFY(!withSpecs.modulesRead());
        withSpecs.readModules();
        QTRY_VERIFY(withSpecs.modulesRead());
        // Lines of the memory's own card.
        const QString text = withSpecs.specsText("memory", true);
        QVERIFY(text.contains("Usable: "));
        QVERIFY2(text.contains("DIMM_A1: 16 GB · DDR5 · 6000 MT/s (running at 5600) · DIMM · Corsair · CMK32GX5M2B6000C30"), qPrintable(text));
        QVERIFY(text.contains("DIMM_B1: Empty"));
        QVERIFY(text.contains("SERIAL-AAA"));
        QVERIFY(!withSpecs.specsText("memory", false).contains("SERIAL-AAA"));

        // Without the password nothing is claimed.
        options.specs.pkexec = "/bin/false";
        Units refused(options);
        refused.readModules();
        QTRY_VERIFY(!refused.modulesBusy());
        QVERIFY(!refused.modulesRead());
    }

    // The graphs show the last 150 readings, and must hold no more than that
    // however long the app stays open.
    void keepsNoMoreThanTheGraphsShow() {
        Backend backend(offline());
        for (int i = 0; i < 3000; ++i)
            backend.apply(awkward());
        backend.select(backend.processes()->rows().first().id);
        for (const QVariantList &list : {backend.history().value("cpu").toList(),
                                         backend.selected().value("history").toList(),
                                         backend.hardware().value("history").toMap().value("thread 0").toList()}) {
            QCOMPARE(list.size(), 150);
            QVERIFY2(list.capacity() <= 400, qPrintable(QString("room for %1").arg(list.capacity())));
        }
    }

    // Tiled, a window can be any width. tools/app-screenshots/sweep.sh looks at
    // many more sizes, with pictures.
    void nothingOverlapsAtAnyWidth() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(offline());
        for (int i = 0; i < 3; ++i)
            backend.apply(awkward());
        QTemporaryDir machine;
        Units::Options unitOptions = noUnits();
        unitOptions.specs = invented(machine.path());
        Units units(unitOptions);
        units.refreshSpecs();
        QTRY_VERIFY(!units.specs().isEmpty());
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("units", &units);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));

        QStringList faults;
        for (const bool compact : {true, false}) {
            backend.setCompact(compact);
            for (const char *view : {"overview", "", "cpu", "memory", "disk", "network", "history", "startup", "services", "specs"}) {
                window->setProperty("view", view);
                backend.setTab(view);
                backend.apply(awkward());
                for (const QSize size : {QSize(360, 480), QSize(480, 900), QSize(700, 600), QSize(960, 700),
                                         QSize(1100, 800), QSize(1900, 1000)}) {
                    window->resize(size);
                    QTest::qWait(60);
                    for (const QString &fault : layout::faults(window))
                        faults << QString("%1 %2 %3x%4: %5").arg(compact ? "compact" : "roomy", *view ? view : "processes")
                                      .arg(size.width()).arg(size.height()).arg(fault);
                }
            }
        }
        QVERIFY2(faults.isEmpty(), qPrintable(faults.mid(0, 20).join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }
};

QTEST_MAIN(GomaTaskTests)
#include "gomatask_tests.moc"

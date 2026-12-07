// gomabar — the bar widget's reader. It is the only background reader there is:
// the GomaTask app reads for itself while its window is open and runs nothing after.

#include <QCoreApplication>

#include <cstdio>
#include <cstring>

#include "backend.h"
#include "warnings.h"
#include "watch.h"

int main(int argc, char *argv[]) {
    if (argc > 1 && std::strcmp(argv[1], "watch") == 0)
        return watch(argc, argv);
    // The warning settings, which GomaTask shares.
    const bool ignore = argc == 3 && std::strcmp(argv[1], "ignore") == 0;
    const bool unignore = argc == 3 && std::strcmp(argv[1], "unignore") == 0;
    const bool set = argc == 4 && std::strcmp(argv[1], "set") == 0;
    if (ignore || unignore || set) {
        QCoreApplication app(argc, argv);
        const QString settings = Backend::defaultSettings();
        warnings::Limits limits = warnings::Limits::load(settings);
        const QString name = QString::fromLocal8Bit(argv[2]);
        if (set) {
            bool number = false;
            const int value = QByteArray(argv[3]).toInt(&number);
            if (!number)
                return 2;
            limits.set(name, value);
        } else {
            limits.ignored.removeAll(name);
            if (ignore && !name.isEmpty())
                limits.ignored << name;
        }
        limits.save(settings);
        return 0;
    }
    std::fputs("usage: gomabar watch [--apps] | set <limit> <number> | ignore <program> | unignore <program>\n", stderr);
    return 2;
}

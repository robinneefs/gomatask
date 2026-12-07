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
    // Stops warnings about a program.
    if (argc == 3 && std::strcmp(argv[1], "ignore") == 0) {
        QCoreApplication app(argc, argv);
        const QString settings = Backend::defaultSettings();
        warnings::Limits limits = warnings::Limits::load(settings);
        const QString process = QString::fromLocal8Bit(argv[2]);
        if (!limits.ignored.contains(process)) {
            limits.ignored << process;
            limits.save(settings);
        }
        return 0;
    }
    std::fputs("usage: gomabar watch [--apps] | gomabar ignore <program>\n", stderr);
    return 2;
}

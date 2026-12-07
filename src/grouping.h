#pragma once

#include <QVector>

#include "sampler.h"

// The processes that make up one app: the one that started it and its helpers.
struct Group {
    int root = 0; // index into the processes given to group()
    QVector<int> members;
};

// A child joins an ancestor that runs the same program, or one from the same
// application folder. Anything else, such as a command run in a terminal,
// stays on its own, so ending it leaves the terminal alone.
QVector<Group> group(const QVector<Proc> &processes);

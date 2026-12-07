#include "grouping.h"

#include <QHash>

namespace {

QString folder(const QString &path) {
    return path.left(path.lastIndexOf('/'));
}

// Folders that hold unrelated programs side by side.
bool sharedFolder(const QString &path) {
    return path.isEmpty() || path.endsWith("/bin") || path.endsWith("/sbin") || path == "/usr/lib"
        || path == "/usr/libexec";
}

bool related(const Proc &child, const Proc &ancestor) {
    if (child.uid != ancestor.uid || ancestor.pid == 1 || ancestor.name == "systemd")
        return false;
    if (child.name == ancestor.name)
        return true;
    if (!child.exe.isEmpty() && child.exe == ancestor.exe) {
        // Two different scripts under one interpreter are two things.
        return child.exe.mid(child.exe.lastIndexOf('/') + 1) == child.name;
    }
    return !child.exe.isEmpty() && folder(child.exe) == folder(ancestor.exe) && !sharedFolder(folder(child.exe));
}

} // namespace

QVector<Group> group(const QVector<Proc> &processes) {
    QHash<int, int> byPid;
    for (int i = 0; i < processes.size(); ++i)
        byPid.insert(processes[i].pid, i);

    QVector<int> roots(processes.size());
    for (int i = 0; i < processes.size(); ++i) {
        int root = i;
        int at = i;
        // A launcher script may sit between a program and its helpers, so the
        // search goes past ancestors that don't match.
        for (int depth = 0; depth < 32; ++depth) {
            const auto parent = byPid.constFind(processes[at].ppid);
            if (parent == byPid.constEnd())
                break;
            at = *parent;
            if (related(processes[i], processes[at]))
                root = at;
        }
        roots[i] = root;
    }

    QVector<Group> groups;
    QHash<int, int> groupOfRoot;
    for (int i = 0; i < processes.size(); ++i) {
        int root = roots[i];
        for (int depth = 0; depth < 32 && roots[root] != root; ++depth)
            root = roots[root];
        auto found = groupOfRoot.constFind(root);
        if (found == groupOfRoot.constEnd()) {
            found = groupOfRoot.insert(root, groups.size());
            groups.append(Group{root, {}});
        }
        groups[*found].members << i;
    }
    return groups;
}

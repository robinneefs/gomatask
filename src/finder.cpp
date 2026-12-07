#include "finder.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>

#include <unistd.h>

namespace finder {

namespace {

QString link(const QString &path) {
    char target[4096];
    const ssize_t size = ::readlink(QFile::encodeName(path).constData(), target, sizeof target);
    return size > 0 ? QFile::decodeName(QByteArray(target, size)) : QString();
}

bool within(const QString &target, const QString &path) {
    // A deleted file is still held open, and reads as "… (deleted)".
    return target == path || target == path + " (deleted)"
        || target.startsWith(path.endsWith('/') ? path : path + '/');
}

void add(QHash<int, QStringList> &found, int pid, const QString &what) {
    QStringList &list = found[pid];
    if (!list.contains(what) && list.size() < 20)
        list << what;
}

} // namespace

Query parse(const QString &text) {
    Query query;
    QString value = text.trimmed();
    static const QRegularExpression digits("^:?([0-9]{1,5})$");
    const QRegularExpressionMatch match = digits.match(value);
    if (match.hasMatch()) {
        const int port = match.captured(1).toInt();
        query.port = port <= 65535 ? port : 0;
        return query;
    }
    if (value == "~" || value.startsWith("~/"))
        value = QDir::homePath() + value.mid(1);
    if (value.startsWith('/'))
        query.path = QFileInfo(value).canonicalFilePath();
    return query;
}

QHash<QString, QString> sockets(int port, const QString &proc) {
    QHash<QString, QString> result;
    for (const char *table : {"tcp", "tcp6", "udp", "udp6"}) {
        QFile file(proc + "/net/" + table);
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString protocol = QString(table).left(3).toUpper();
        for (const QByteArray &line : file.readAll().split('\n')) {
            const QList<QByteArray> fields = line.simplified().split(' ');
            if (fields.size() < 10)
                continue;
            bool number = false;
            if (fields[1].mid(fields[1].lastIndexOf(':') + 1).toInt(&number, 16) != port || !number)
                continue;
            if (fields[9] == "0")
                continue; // closing, and nobody's any more
            const bool listening = protocol == "TCP" ? fields[3] == "0A" : fields[3] == "07";
            result.insert("socket:[" + QString::fromLatin1(fields[9]) + ']',
                          protocol + ' ' + QString::number(port) + (listening ? " · listening" : " · connected"));
        }
    }
    return result;
}

QHash<int, QStringList> holders(const Query &query, const QString &proc) {
    QHash<int, QStringList> found;
    if (!query.valid())
        return found;
    const QHash<QString, QString> wanted = query.port ? sockets(query.port, proc) : QHash<QString, QString>();
    if (query.port && wanted.isEmpty())
        return found;

    for (const QString &name : QDir(proc).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        bool number = false;
        const int pid = name.toInt(&number);
        if (!number || pid == ::getpid())
            continue;
        const QString base = proc + '/' + name;
        auto consider = [&](const QString &target) {
            if (target.isEmpty())
                return;
            if (query.port) {
                if (wanted.contains(target))
                    add(found, pid, wanted.value(target));
            } else if (within(target, query.path)) {
                add(found, pid, target);
            }
        };
        const QDir files(base + "/fd");
        for (const QString &fd : files.entryList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot))
            consider(link(files.filePath(fd)));
        if (query.port)
            continue;
        consider(link(base + "/cwd"));
        consider(link(base + "/exe"));
        // Libraries and mapped files have no descriptor.
        QFile maps(base + "/maps");
        if (!maps.open(QIODevice::ReadOnly))
            continue;
        for (const QByteArray &line : maps.readAll().split('\n')) {
            const qsizetype at = line.indexOf('/');
            if (at >= 0)
                consider(QFile::decodeName(line.mid(at)));
        }
    }
    return found;
}

QStringList findArguments(const Query &query, const QString &proc) {
    QStringList targets;
    if (query.port) {
        for (const QString &socket : sockets(query.port, proc).keys())
            targets << QString(socket).replace('[', "\\[").replace(']', "\\]");
    } else if (query.valid()) {
        QString escaped = query.path;
        escaped.replace(QRegularExpression(R"(([\\*?\[\]]))"), R"(\\1)");
        targets << escaped << (escaped.endsWith('/') ? escaped : escaped + '/') + '*';
    }
    if (targets.isEmpty())
        return {};
    QStringList arguments{proc, "-mindepth", "2", "-maxdepth", "3",
                          "(", "-path", proc + "/[0-9]*/fd/*", "-o", "-name", "cwd", "-o", "-name", "exe", ")", "("};
    for (int i = 0; i < targets.size(); ++i) {
        if (i)
            arguments << "-o";
        arguments << "-lname" << targets[i];
    }
    arguments << ")" << "-printf" << "%p\\t%l\\n";
    return arguments;
}

QHash<int, QStringList> parseFound(const QByteArray &output, const Query &query, const QString &proc) {
    QHash<int, QStringList> found;
    const QHash<QString, QString> wanted = query.port ? sockets(query.port, proc) : QHash<QString, QString>();
    for (const QByteArray &line : output.split('\n')) {
        const qsizetype tab = line.indexOf('\t');
        if (tab < 0 || !line.startsWith(QFile::encodeName(proc + '/')))
            continue;
        const int pid = line.mid(proc.size() + 1, tab).split('/').value(0).toInt();
        const QString target = QFile::decodeName(line.mid(tab + 1));
        if (pid > 0)
            add(found, pid, query.port ? wanted.value(target, QString::number(query.port)) : target);
    }
    return found;
}

} // namespace finder

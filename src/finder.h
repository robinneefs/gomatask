#pragma once

#include <QByteArray>
#include <QHash>
#include <QString>
#include <QStringList>
#include <QVector>

// Which processes hold a network port, or a file or folder, from /proc.
namespace finder {

struct Query {
    int port = 0;  // 1 to 65535, or 0 when a path is asked about
    QString path;  // canonical
    bool valid() const { return port > 0 || !path.isEmpty(); }
};

// "3000", ":3000", or a path, which may start with ~. Invalid when neither.
Query parse(const QString &text);

// What a /proc link has to point at to count: socket inodes for a port, each
// with what the socket is doing.
QHash<QString, QString> sockets(int port, const QString &proc = "/proc");

// pid to what it holds, for the processes this user may look into.
QHash<int, QStringList> holders(const Query &query, const QString &proc = "/proc");

// The same search for find(1), to be run with administrator rights, and its
// output ("link<TAB>target" lines) turned into the same answer. Empty when
// there is nothing to look for.
QStringList findArguments(const Query &query, const QString &proc = "/proc");
QHash<int, QStringList> parseFound(const QByteArray &output, const Query &query, const QString &proc = "/proc");

} // namespace finder

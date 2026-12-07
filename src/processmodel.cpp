#include "processmodel.h"

#include <QSet>

QVariant ProcessModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Row &row = m_rows[index.row()];
    switch (role) {
    case Id: return row.id;
    case Name: return row.name;
    case Icon: return row.icon;
    case Cpu: return row.cpu;
    case Memory: return double(row.memory);
    case Gpu: return row.gpu;
    case Disk: return row.disk;
    case Count: return row.count;
    case Suspended: return row.suspended;
    case Pid: return row.pid;
    case User: return row.user;
    case Threads: return row.threads;
    case Vram: return double(row.vram);
    }
    return {};
}

QHash<int, QByteArray> ProcessModel::roleNames() const {
    return {{Id, "rowId"}, {Name, "name"}, {Icon, "icon"}, {Cpu, "cpu"}, {Memory, "memory"},
            {Gpu, "gpu"}, {Disk, "disk"}, {Count, "processes"}, {Suspended, "suspended"},
            {Pid, "pid"}, {User, "user"}, {Threads, "threads"}, {Vram, "vram"}};
}

int ProcessModel::indexOf(const QString &id) const {
    for (int i = 0; i < m_rows.size(); ++i)
        if (m_rows[i].id == id)
            return i;
    return -1;
}

void ProcessModel::sync(const QVector<Row> &rows) {
    const int before = m_rows.size();
    QSet<QString> wanted;
    for (const Row &row : rows)
        wanted.insert(row.id);
    for (int i = m_rows.size() - 1; i >= 0; --i) {
        if (!wanted.contains(m_rows[i].id)) {
            beginRemoveRows({}, i, i);
            m_rows.removeAt(i);
            endRemoveRows();
        }
    }
    for (int i = 0; i < rows.size(); ++i) {
        const int at = indexOf(rows[i].id);
        if (at < 0) {
            beginInsertRows({}, i, i);
            m_rows.insert(i, rows[i]);
            endInsertRows();
            continue;
        }
        if (at != i) {
            beginMoveRows({}, at, at, {}, i);
            m_rows.move(at, i);
            endMoveRows();
        }
        m_rows[i] = rows[i];
    }
    if (!m_rows.isEmpty())
        emit dataChanged(index(0), index(m_rows.size() - 1));
    if (m_rows.size() != before)
        emit countChanged();
}

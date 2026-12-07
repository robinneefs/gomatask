#pragma once

#include <QAbstractListModel>
#include <QVector>

// One line of the list: an app and the processes in it.
struct Row {
    QString id; // pid and start time of the app's first process
    QString name;
    QString icon;
    QString command;
    QString location; // the program or script's file
    int pid = 0;
    uint uid = 0;
    QString user;
    QString process; // the first process's own name
    double cpu = 0;
    qint64 memory = 0;
    double gpu = 0;
    qint64 vram = 0;
    double disk = -1;
    int count = 1;
    int threads = 0;
    quint64 started = 0;
    bool app = false; // has a window
    bool suspended = false;
};

// Updates in place, so the view keeps its scroll position as rows change.
class ProcessModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    enum Roles { Id = Qt::UserRole + 1, Name, Icon, Cpu, Memory, Gpu, Disk, Count, Suspended, Pid, User, Threads, Vram };

    using QAbstractListModel::QAbstractListModel;

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_rows.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_rows.size(); }
    const QVector<Row> &rows() const { return m_rows; }
    int indexOf(const QString &id) const;
    void sync(const QVector<Row> &rows);

signals:
    void countChanged();

private:
    QVector<Row> m_rows;
};

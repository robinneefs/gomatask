#pragma once

#include <QHash>
#include <QQuickImageProvider>
#include <QString>
#include <QStringList>

// Names and icons from the installed .desktop files, looked up by window class
// or program name.
class AppInfo {
public:
    struct Entry {
        QString name;
        QString icon;
    };

    explicit AppInfo(const QStringList &directories = {});
    Entry find(const QString &key) const;
    // What to call a program: its desktop entry's name, a plain description of
    // a few that have none, or else its own name.
    QString title(const QString &process) const;

private:
    QHash<QString, Entry> m_ids;
    QHash<QString, Entry> m_programs;
};

// image://icon/<theme icon name or absolute path>
class IconProvider : public QQuickImageProvider {
public:
    IconProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requested) override;
};

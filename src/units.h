#pragma once

#include <QObject>
#include <QThreadPool>
#include <QVariantList>

#include "specs.h"

// What starts at login, and the services running behind the desktop.
class Units : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList startup READ startup NOTIFY startupChanged)
    Q_PROPERTY(QVariantList services READ services NOTIFY servicesChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(QVariantList specs READ specs NOTIFY specsChanged)
    Q_PROPERTY(bool modulesRead READ modulesRead NOTIFY specsChanged)
    Q_PROPERTY(bool modulesBusy READ modulesBusy NOTIFY modulesBusyChanged)

public:
    struct Options {
        QString systemctl = "systemctl";
        QString userAutostart;   // ~/.config/autostart when empty
        QString systemAutostart = "/etc/xdg/autostart";
        QString hyprland;        // ~/.config/hypr/autostart.lua when empty
        specs::Sources specs;    // where the Hardware tab reads from
    };

    explicit Units(QObject *parent = nullptr) : Units(Options(), parent) {}
    explicit Units(const Options &options, QObject *parent = nullptr);
    ~Units() override;

    // Each entry: id, name, detail, kind ("app", "service" or "hyprland"),
    // program, enabled, changeable, running, memory and critical.
    QVariantList startup() const { return m_startup; }
    // Each: unit, name, detail, scope ("user" or "system"), active, state,
    // enabled, memory and critical.
    QVariantList services() const { return m_services; }
    QString error() const { return m_error; }
    // Every part of the computer, as sections of name and value lines.
    QVariantList specs() const { return m_specs; }
    bool modulesRead() const { return !m_modules.isEmpty(); }
    bool modulesBusy() const { return m_modulesBusy; }
    Q_INVOKABLE void refreshSpecs();
    // Asks for the user's password: only root can read the memory modules.
    Q_INVOKABLE void readModules();
    // The sections as plain text, for the clipboard. A section's id, or "" for all.
    Q_INVOKABLE QString specsText(const QString &id, bool secrets) const;

    Q_INVOKABLE void refreshStartup();
    Q_INVOKABLE void refreshServices();
    Q_INVOKABLE void setStartup(const QString &id, bool enabled);
    // action: "start", "stop" or "restart".
    Q_INVOKABLE void act(const QString &scope, const QString &unit, const QString &action);

    // The desktop's own parts; changing them is asked about first.
    static bool critical(const QString &name);
    // XDG autostart entries: the user's folder overrides the system's.
    static QVariantList autostart(const QString &userFolder, const QString &systemFolder);
    static bool setAutostart(const QString &userFolder, const QString &systemFolder, const QString &file, bool enabled);
    static QHash<QString, QHash<QString, QString>> parseShow(const QByteArray &output);

signals:
    void startupChanged();
    void servicesChanged();
    void errorChanged();
    void specsChanged();
    void modulesBusyChanged();

private:
    QByteArray run(const QStringList &arguments) const;
    QVariantList readStartup() const;
    QVariantList readServices() const;
    void setError(const QString &error);

    Options m_options;
    QThreadPool m_pool;
    QVariantList m_startup;
    QVariantList m_services;
    QVariantList m_specs;
    QVariantMap m_modules;
    bool m_modulesBusy = false;
    QString m_error;
};

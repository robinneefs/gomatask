// gomatask — see what is slowing the machine down, and stop it.

#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <cstring>

#include "appinfo.h"
#include "backend.h"
#include "theme.h"
#include "translator.h"
#include "units.h"
#include "warnings.h"
#include "watch.h"

namespace {

QString socketPath() {
    return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/gomatask.sock";
}

// Hands a row id to a window that is already open.
int select(int argc, char *argv[]) {
    QCoreApplication app(argc, argv);
    QLocalSocket socket;
    socket.connectToServer(socketPath());
    if (!socket.waitForConnected(500))
        return 1;
    socket.write(QByteArray(argv[2]) + '\n');
    return socket.waitForBytesWritten(500) ? 0 : 1;
}

// Stops warnings about a program, for the bar widget.
int ignore(int argc, char *argv[]) {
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

} // namespace

int main(int argc, char *argv[]) {
    // The bar widget's readings need no window or display.
    if (argc > 1 && std::strcmp(argv[1], "watch") == 0)
        return watch(argc, argv);
    if (argc == 3 && std::strcmp(argv[1], "select") == 0)
        return select(argc, argv);
    if (argc == 3 && std::strcmp(argv[1], "ignore") == 0)
        return ignore(argc, argv);

    QGuiApplication app(argc, argv);
    app.setApplicationName("gomatask");
    app.setApplicationVersion("0.1.0");

    // Matches the window to gomatask.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("gomatask");
    app.setWindowIcon(QIcon::fromTheme("gomatask", QIcon(":/gomatask.svg")));

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;
    Units units;

    QQmlApplicationEngine engine;
    engine.addImageProvider("icon", new IconProvider);
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("units", &units);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    const qsizetype at = app.arguments().indexOf("--select");
    if (at > 0)
        backend.reveal(app.arguments().value(at + 1));

    // The bar widget's warnings point an open window at an app. A first window
    // keeps the socket; a second one leaves it alone.
    QLocalServer server;
    QLocalSocket probe;
    probe.connectToServer(socketPath());
    if (!probe.waitForConnected(100)) {
        QLocalServer::removeServer(socketPath());
        server.listen(socketPath());
    }
    QObject::connect(&server, &QLocalServer::newConnection, &app, [&server, &backend] {
        QLocalSocket *socket = server.nextPendingConnection();
        QObject::connect(socket, &QLocalSocket::readyRead, socket, [socket, &backend] {
            if (socket->canReadLine()) {
                backend.reveal(QString::fromLatin1(socket->readLine(64).trimmed()));
                socket->disconnectFromServer();
            }
        });
        QObject::connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
    });

    // `omarchy agent look app` runs the app offscreen with these set, to see
    // the window without a display: size it to OMARCHY_LOOK_SIZE when given,
    // press the keys in OMARCHY_LOOK_KEYS through the window's Shortcuts,
    // save it once it has settled, and quit.
    if (const QString shot = qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("OMARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("OMARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("OMARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("OMARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}

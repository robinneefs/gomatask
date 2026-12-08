// gomatask — see what is slowing the machine down, and stop it.

#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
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
#include "shortcut.h"
#include "theme.h"
#include "translator.h"
#include "units.h"
#include "warnings.h"

namespace {

QString socketPath() {
    return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/gomatask.sock";
}

// Hands a message to a window that is already open: a row id, or "processes".
int tell(int argc, char *argv[], const char *message) {
    QCoreApplication app(argc, argv);
    QLocalSocket socket;
    socket.connectToServer(socketPath());
    if (!socket.waitForConnected(500))
        return 1;
    socket.write(QByteArray(message) + '\n');
    return socket.waitForBytesWritten(500) ? 0 : 1;
}

// Tells the backend when nobody can see the window: minimized, on a workspace
// that isn't shown, or covered by a fullscreen one.
class Visibility : public QObject {
public:
    Visibility(QWindow *window, Backend *backend) : QObject(window), m_window(window), m_backend(backend) {}

    bool eventFilter(QObject *, QEvent *event) override {
        if (event->type() == QEvent::Expose || event->type() == QEvent::Hide || event->type() == QEvent::Show)
            QTimer::singleShot(0, this, [this] {
                m_backend->setHidden(!m_window->isExposed());
            });
        return false;
    }

private:
    QWindow *m_window;
    Backend *m_backend;
};

} // namespace

int main(int argc, char *argv[]) {
    if (argc == 3 && std::strcmp(argv[1], "select") == 0)
        return tell(argc, argv, argv[2]);
    // `gomatask shortcut on|off`, so removing the app can take it along.
    if (argc == 3 && std::strcmp(argv[1], "shortcut") == 0) {
        QCoreApplication app(argc, argv);
        const bool on = std::strcmp(argv[2], "on") == 0;
        if (!on && std::strcmp(argv[2], "off") != 0)
            return 2;
        if (!on && !shortcut::enabled(shortcut::directory()))
            return 0;
        if (!shortcut::set(shortcut::directory(), on))
            return 1;
        QProcess::execute("hyprctl", {"reload"});
        return 0;
    }
    // For a shortcut that should always land on the list.
    if (argc == 2 && std::strcmp(argv[1], "processes") == 0)
        return tell(argc, argv, "processes");

    QGuiApplication app(argc, argv);
    app.setApplicationName("gomatask");
    app.setApplicationVersion("0.1.0");

    // Matches the window to gomatask.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("gomatask");
    app.setWindowIcon(QIcon::fromTheme("gomatask-symbolic", QIcon(":/gomatask-symbolic.svg")));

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

    if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
        window->installEventFilter(new Visibility(window, &backend));

    // The list, whichever tab was open last.
    auto showList = [&engine] { engine.rootObjects().constFirst()->setProperty("view", QString()); };
    const qsizetype at = app.arguments().indexOf("--select");
    if (at > 0 || app.arguments().contains("--processes"))
        showList();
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
    QObject::connect(&server, &QLocalServer::newConnection, &app, [&server, &backend, showList] {
        QLocalSocket *socket = server.nextPendingConnection();
        QObject::connect(socket, &QLocalSocket::readyRead, socket, [socket, &backend, showList] {
            if (socket->canReadLine()) {
                const QString message = QString::fromLatin1(socket->readLine(64).trimmed());
                showList();
                if (message != "processes")
                    backend.reveal(message);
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

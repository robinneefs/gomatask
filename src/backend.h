#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QProcess>
#include <QThreadPool>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

#include "appinfo.h"
#include "history.h"
#include "processmodel.h"
#include "sampler.h"
#include "shortcut.h"
#include "warnings.h"

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(ProcessModel *processes READ processes CONSTANT)
    Q_PROPERTY(QVariantMap stats READ stats NOTIFY updated)
    Q_PROPERTY(QVariantMap history READ history NOTIFY updated)
    Q_PROPERTY(QVariantMap hardware READ hardware NOTIFY updated)
    Q_PROPERTY(QVariantMap selected READ selected NOTIFY selectedChanged)
    Q_PROPERTY(QString selectedId READ selectedId WRITE select NOTIFY selectedChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY viewChanged)
    Q_PROPERTY(QString view READ view WRITE setView NOTIFY viewChanged)
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY viewChanged)
    Q_PROPERTY(bool descending READ descending NOTIFY viewChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    // Nobody can see the window: only what the graphs need is read.
    Q_PROPERTY(bool hidden READ hidden WRITE setHidden NOTIFY hiddenChanged)
    // How many readings the graphs show: 30, 60 or 150, two seconds apart.
    Q_PROPERTY(int span READ span WRITE setSpan NOTIFY spanChanged)
    Q_PROPERTY(bool holdOrder READ holdOrder WRITE setHoldOrder NOTIFY holdOrderChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(bool compact READ compact WRITE setCompact NOTIFY compactChanged)
    // The one space used at every edge, between cards and inside them.
    Q_PROPERTY(int pad READ pad NOTIFY compactChanged)
    Q_PROPERTY(QString tab READ tab WRITE setTab NOTIFY tabChanged)
    Q_PROPERTY(bool recording READ recording WRITE setRecording NOTIFY recordingChanged)
    Q_PROPERTY(bool shortcutAvailable READ shortcutAvailable CONSTANT)
    Q_PROPERTY(bool shortcut READ shortcut WRITE setShortcut NOTIFY shortcutChanged)
    Q_PROPERTY(QVariantList hogs READ hogs NOTIFY hogsChanged)
    Q_PROPERTY(QVariantMap limits READ limits NOTIFY limitsChanged)

public:
    static QString defaultSettings();

    struct Options {
        QString proc = "/proc";
        QString sys = "/sys";
        QString nvidiaSmi = "nvidia-smi";
        QString hyprctl = "hyprctl";
        QString pkexec = "pkexec"; // for processes of other users
        bool sysfsGpu = true;      // read AMD and Intel cards when nvidia-smi can't
        bool perAppGpu = true;     // NVIDIA's per-process figures, where a tab shows them
        int interval = 2000; // 0: sample only when refresh() is called
        QString settings = defaultSettings(); // empty: nothing is remembered
        QString shared = warnings::sharedFile(); // what the background reader found
        QString records = history::directory(); // empty: no history
        QString hypr = shortcut::directory();   // empty: no shortcut to offer
    };

    explicit Backend(QObject *parent = nullptr) : Backend(Options(), parent) {}
    explicit Backend(const Options &options, QObject *parent = nullptr);
    ~Backend() override;

    ProcessModel *processes() { return &m_model; }
    QVariantMap stats() const { return m_stats; }
    QVariantMap history() const { return m_history; }
    QVariantMap hardware() const { return m_hardware; }
    QVariantMap selected() const;
    QString selectedId() const { return m_selected; }
    QString filter() const { return m_filter; }
    QString view() const { return m_view; }
    QString sortKey() const { return m_sortKey; }
    bool descending() const { return m_descending; }
    bool paused() const { return m_paused; }
    bool hidden() const { return m_hidden; }
    int span() const { return m_span; }
    void setSpan(int span);
    // A graph's chosen top, remembered by name; 0 follows the readings.
    Q_INVOKABLE double chartScale(const QString &key, double fallback) const;
    Q_INVOKABLE void setChartScale(const QString &key, double value);
    // The toast says what was copied: the text itself, or a name for a long one.
    Q_INVOKABLE void copy(const QString &text, const QString &name = QString());
    void setHidden(bool hidden);
    bool holdOrder() const { return m_holdOrder; }
    QString error() const { return m_error; }
    bool compact() const { return m_compact; }
    int pad() const { return m_compact ? 12 : 16; }
    QString tab() const { return m_tab; }
    void setTab(const QString &tab);
    bool recording() const { return m_recording; }
    bool shortcutAvailable() const { return shortcut::available(m_options.hypr); }
    bool shortcut() const { return shortcut::enabled(m_options.hypr); }
    void setShortcut(bool on);
    void setRecording(bool recording);
    Q_INVOKABLE QVariantMap historyRange(int minutes) const;
    Q_INVOKABLE QVariantList gameSessions() const;
    Q_INVOKABLE void clearHistory();
    // What the programs of this name hold, or 0 when none runs.
    Q_INVOKABLE double memoryOf(const QString &program) const;
    // Shows the folder a program is in.
    Q_INVOKABLE void openLocation(const QString &path);
    void setCompact(bool compact);
    QVariantList hogs() const { return m_hogs; }
    QVariantMap limits() const;

    // name: "enabled", "cpu", "memory" or "minutes".
    Q_INVOKABLE void setLimit(const QString &name, int value);
    Q_INVOKABLE void ignore(const QString &process);
    Q_INVOKABLE void unignore(const QString &process);
    // Selects an app by its row id, clearing whatever hides it. An app not
    // listed yet is selected when it turns up.
    Q_INVOKABLE void reveal(const QString &id);

    void select(const QString &id);
    void setFilter(const QString &filter);
    void setView(const QString &view);
    void setPaused(bool paused);
    void setHoldOrder(bool hold);

    // Samples now, without waiting for the timer.
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void sortBy(const QString &key);
    Q_INVOKABLE void selectOffset(int offset);
    Q_INVOKABLE int selectedIndex() const { return m_model.indexOf(m_selected); }
    // What an action would act on, fixed at the moment of asking: the list can
    // reorder while a question is on screen. Pass pid 0 for the whole app.
    Q_INVOKABLE QVariantMap target(int pid = 0) const;
    // action: "end", "kill", "suspend" or "resume".
    Q_INVOKABLE void send(const QVariantMap &target, const QString &action);
    // level: "high", "normal" or "low", for every thread of the target. What
    // an ordinary user may not do is asked of the administrator.
    Q_INVOKABLE void setPriority(const QVariantMap &target, const QString &level);
    // Starts a command apart from this app. Returns why it couldn't, or "".
    Q_INVOKABLE QString run(const QString &command, bool terminal);
    // What holds a port or a path: {results: [{pid, key, name, icon, what}],
    // message, more}. "more" when the administrator may see further.
    Q_INVOKABLE QVariantMap find(const QString &text) const;
    // The same with administrator rights; answers with found().
    Q_INVOKABLE void findAsAdministrator(const QString &text);

    // The sample the list is built from; tests hand in their own.
    void apply(const Snapshot &snapshot);
    static QHash<int, QPair<double, qint64>> parsePmon(const QByteArray &output);

signals:
    void updated();
    void selectedChanged();
    void viewChanged();
    void pausedChanged();
    void hiddenChanged();
    void spanChanged();
    void copied(const QString &text);
    void holdOrderChanged();
    void errorChanged();
    void compactChanged();
    void tabChanged();
    void recordingChanged();
    void shortcutChanged();
    void hogsChanged();
    void limitsChanged();
    void revealed(); // an app asked for by reveal() is now selected
    void found(const QVariantMap &result);

private:
    void rebuild();
    void show();
    void queryTools();
    void stopMonitors();
    void readPmon();
    void readOtherGpu(double seconds);
    void setError(const QString &error);
    void sendAsAdministrator(const QStringList &pids, const char *signal, const QString &name);
    void runAsAdministrator(const QStringList &command, const QString &name);
    QVariantList describe(const QHash<int, QStringList> &holders) const;
    void setLimits(const warnings::Limits &limits);
    void watchForHogs();
    void readHardware();
    void keepHardware(const QVariantMap &hardware);
    void keepTotals(const Totals &totals);
    void tick(); // while hidden
    void remember(const QString &key, const QVariant &value);
    const Row *selectedRow() const;

    Options m_options;
    Sampler m_sampler;
    AppInfo m_apps;
    ProcessModel m_model;
    QThreadPool m_pool;
    QTimer m_timer;
    QElapsedTimer m_since;
    bool m_sampling = false;

    Snapshot m_snapshot;
    QVector<Row> m_all;
    QHash<QString, QVector<int>> m_members; // row id to snapshot indexes
    QHash<QString, QVariantList> m_cpuHistory;
    QHash<int, QPair<double, qint64>> m_gpuProcesses;
    QHash<int, QString> m_windows; // pid to window class
    QVariantMap m_gpu;
    QVariantMap m_stats;
    QVariantMap m_history;
    QVariantMap m_hardware;
    QVariantMap m_hardwareHistory;

    QProcess m_gpuQuery;
    QProcess m_gpuMonitor;
    QProcess m_windowQuery;
    bool m_nvidia = true;
    QByteArray m_pmon;       // the sample being received
    QByteArray m_pmonHeader; // which the tool prints only at first
    QTimer m_pmonQuiet;      // a pause marks the end of a sample
    QHash<int, quint64> m_gpuTime; // per process, without NVIDIA
    QElapsedTimer m_gpuSince;

    QString m_selected;
    bool m_picked = false; // until then the selection follows the top row
    QString m_filter;
    QString m_view = "all";
    QString m_sortKey = "cpu";
    bool m_descending = true;
    bool m_paused = false;
    bool m_hidden = false;
    int m_span = 60;
    int m_readings = 0; // the first has no rates yet
    QHash<QString, double> m_scales;
    Sampler m_idle;          // its own counters, so the full readings aren't upset
    Hardware m_idleHardware;
    QElapsedTimer m_idleSince;
    bool m_holdOrder = false;
    QString m_error;
    bool m_compact = true;
    QString m_tab; // "" for the processes
    bool m_recording = true;
    warnings::Limits m_limits;
    warnings::Tracker m_tracker;
    QElapsedTimer m_tracked;
    QVariantList m_found; // by this app or the background reader, unfiltered
    QVariantList m_hogs;
    QString m_wanted; // to be selected once listed
};

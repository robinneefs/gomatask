#pragma once

#include <QByteArray>
#include <QVariantMap>

class Backend;

// `gomatask watch`: one line of JSON every two seconds, for the bar widget.
// With --apps the line also lists the busiest apps, which costs a scan of every
// process, so the widget asks for it only while its popup is open.
int watch(int argc, char *argv[]);

// The line for a reading: the totals, and the apps when a backend is given.
QByteArray watchLine(const QVariantMap &stats, const Backend *backend = nullptr);

// One line of nvidia-smi's answer, or an empty map when it isn't one.
QVariantMap parseGpu(const QByteArray &line);

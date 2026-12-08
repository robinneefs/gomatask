#pragma once

// What is broken about a window's layout at its present size: words running into
// other words, things sticking out of the row or card that holds them, and words
// squeezed down to nothing. Shared by the tests and tools/app-screenshots.

#include <QQuickItem>
#include <QQuickWindow>
#include <QStringList>
#include <cmath>

namespace layout {

struct Words {
    QRectF rect;
    QString text;
    bool drawer;
};

inline QString name(const QQuickItem *item) {
    QString type = item->metaObject()->className();
    type = type.section("_QMLTYPE", 0, 0).section("_QML_", 0, 0);
    return type.startsWith("QQuick") ? type.mid(6) : type;
}

// The nearest ancestors of the app's own types, to say where something is.
inline QString where(const QQuickItem *item) {
    QStringList path;
    for (const QQuickItem *at = item->parentItem(); at && path.size() < 3; at = at->parentItem())
        if (!QString(at->metaObject()->className()).startsWith("QQuick"))
            path.prepend(name(at));
    return path.join('/');
}

// Where the letters themselves are drawn, which is not the item's box.
inline QRectF painted(const QQuickItem *item) {
    const double width = item->property("contentWidth").toDouble();
    const double height = item->property("contentHeight").toDouble();
    const double left = item->property("leftPadding").toDouble();
    const double right = item->property("rightPadding").toDouble();
    const double top = item->property("topPadding").toDouble();
    const double bottom = item->property("bottomPadding").toDouble();
    const int across = item->property("effectiveHorizontalAlignment").toInt();
    const int down = item->property("verticalAlignment").toInt();
    double x = left, y = top;
    if (across == Qt::AlignRight)
        x = item->width() - right - width;
    else if (across == Qt::AlignHCenter)
        x = (item->width() + left - right - width) / 2;
    if (down == Qt::AlignBottom)
        y = item->height() - bottom - height;
    else if (down == Qt::AlignVCenter)
        y = (item->height() + top - bottom - height) / 2;
    return item->mapRectToScene(QRectF(x, y, width, height));
}

inline void walk(QQuickItem *item, QRectF clip, bool drawer, QList<Words> &words, QStringList &faults) {
    if (!item->isVisible() || item->opacity() <= 0.01)
        return;
    const QString type = item->metaObject()->className();
    // Scroll bars and bubbles lie over things on purpose.
    if (type.contains("ScrollBar") || type.contains("ToolTip"))
        return;
    drawer = drawer || item->objectName() == "drawer";

    if (item->inherits("QQuickText")) {
        const QString text = item->property("text").toString();
        if (!text.isEmpty()) {
            const QRectF rect = painted(item) & clip;
            if (item->property("truncated").toBool() && item->property("contentWidth").toDouble() < 24)
                faults << QString("squeezed away: \"%1\" in %2").arg(text, where(item));
            if (!rect.isEmpty())
                words << Words{rect, text, drawer};
        }
    }

    // A layout that has run out of room pushes its children past its edges.
    if (item->inherits("QQuickLayout") || type.startsWith("QQuickRow") || type.startsWith("QQuickColumn")) {
        for (const QQuickItem *child : item->childItems()) {
            if (!child->isVisible() || child->width() <= 0 || child->height() <= 0)
                continue;
            const double over = std::max(child->x() + child->width() - item->width(), -child->x());
            const double under = child->y() + child->height() - item->height();
            if (over > 1.5)
                faults << QString("too wide by %1: %2 in %3").arg(std::lround(over)).arg(name(child), where(child));
            if (under > 2.5) // a large reading in a card's title line sits 2 over
                faults << QString("too tall by %1: %2 in %3").arg(std::lround(under)).arg(name(child), where(child));
        }
    }

    if (item->clip())
        clip &= item->mapRectToScene(QRectF(0, 0, item->width(), item->height()));
    for (QQuickItem *child : item->childItems())
        walk(child, clip, drawer, words, faults);
}

// Given a dialog's own item, only that is looked at: it covers the rest.
inline QStringList faults(QQuickWindow *window, QQuickItem *only = nullptr) {
    QStringList result;
    QList<Words> words;
    const QRectF all(0, 0, window->width(), window->height());
    if (only && !all.adjusted(-1, -1, 1, 1).contains(only->mapRectToScene(QRectF(0, 0, only->width(), only->height()))))
        result << QString("dialog does not fit the window");
    walk(only ? only : window->contentItem(), all, false, words, result);
    for (int i = 0; i < words.size(); ++i) {
        for (int j = i + 1; j < words.size(); ++j) {
            // The slid-out panel covers the list on purpose.
            if (words[i].drawer != words[j].drawer)
                continue;
            // A line's box has air above and below the letters.
            const QRectF both = words[i].rect.adjusted(0.5, 2.5, -0.5, -2.5) & words[j].rect.adjusted(0.5, 2.5, -0.5, -2.5);
            if (both.width() > 1 && both.height() > 1)
                result << QString("words overlap: \"%1\" and \"%2\"").arg(words[i].text, words[j].text);
        }
    }
    result.removeDuplicates();
    return result;
}

} // namespace layout

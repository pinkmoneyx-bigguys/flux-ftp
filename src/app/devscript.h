#pragma once

#include <QJSValue>
#include <QObject>
#include <QPointF>
#include <QVariant>

class QQmlApplicationEngine;
class QQuickItem;
class QQuickWindow;

// A test scenario (FLUXFTP_SCRIPT=<file.js>): real mouse and keyboard events for the window, and pictures of
// it. Runs in the context of Main.qml: its ids and the object `dev` are in reach.
class DevScript final : public QObject
{
    Q_OBJECT

public:
    static void run(QQmlApplicationEngine *engine, QQuickWindow *window, const QString &file);

    Q_INVOKABLE void wait(int ms);
    // Waits until the function returns true
    Q_INVOKABLE bool until(const QJSValue &condition, int ms = 8000);
    Q_INVOKABLE QQuickItem *find(const QString &objectName, int index = 0) const;
    Q_INVOKABLE bool has(const QString &objectName) const;
    Q_INVOKABLE QPointF at(QQuickItem *item, double fx = 0.5, double fy = 0.5) const;
    Q_INVOKABLE void move(QPointF to, int ms = 0);
    Q_INVOKABLE void press(QPointF at, int button = 1, int modifiers = 0);
    Q_INVOKABLE void release(QPointF at, int button = 1, int modifiers = 0);
    Q_INVOKABLE void click(QPointF at, int button = 1, int modifiers = 0);
    Q_INVOKABLE void doubleClick(QPointF at);
    Q_INVOKABLE void key(int key, int modifiers = 0, const QString &text = {});
    Q_INVOKABLE void type(const QString &text);
    Q_INVOKABLE QString env(const QString &name) const;
    Q_INVOKABLE void shot(const QString &name);
    Q_INVOKABLE void say(const QVariant &text);
    // Frame rate and the longest gap between frames during `ms`
    Q_INVOKABLE QString frames(int ms);

private:
    explicit DevScript(QQuickWindow *window);
    QQuickWindow *m_window;
    QPointF m_mouse;
    Qt::MouseButtons m_buttons;
};

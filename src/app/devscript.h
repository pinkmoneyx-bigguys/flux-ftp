#pragma once

#include <QJSValue>
#include <QObject>
#include <QPointF>
#include <QVariant>

class QQmlApplicationEngine;
class QQuickItem;
class QQuickWindow;

// Сценарий проверки (FLUXFTP_SCRIPT=<файл.js>): настоящие события мыши и клавиатуры в окно и снимки.
// Выполняется в контексте Main.qml: видны его id и объект `dev`.
class DevScript final : public QObject
{
    Q_OBJECT

public:
    static void run(QQmlApplicationEngine *engine, QQuickWindow *window, const QString &file);

    Q_INVOKABLE void wait(int ms);
    // Ждёт, пока выражение-функция не вернёт true
    Q_INVOKABLE bool until(const QJSValue &condition, int ms = 8000);
    Q_INVOKABLE QQuickItem *find(const QString &objectName, int index = 0) const;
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
    // Частота кадров: число кадров и самый долгий промежуток за время ms
    Q_INVOKABLE QString frames(int ms);

private:
    explicit DevScript(QQuickWindow *window);
    QQuickWindow *m_window;
    QPointF m_mouse;
    Qt::MouseButtons m_buttons;
};

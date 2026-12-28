#include "devscript.h"

#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QJSValue>
#include <QJsonDocument>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>

#include <qpa/qwindowsysteminterface.h>

#include <cstdio>

using namespace Qt::Literals::StringLiterals;

DevScript::DevScript(QQuickWindow *window)
    : QObject(window)
    , m_window(window)
{
}

void DevScript::run(QQmlApplicationEngine *engine, QQuickWindow *window, const QString &file)
{
    qputenv("QT_FORCE_STDERR_LOGGING", "1");
    auto *dev = new DevScript(window);
    QTimer::singleShot(400, dev, [=]
    {
        QWindowSystemInterface::handleFocusWindowChanged<QWindowSystemInterface::SynchronousDelivery>(window);
        dev->say(u"shown %1, visible %2"_s.arg(window->isExposed()).arg(window->isVisible()));
        QFile source(file);
        if (!source.open(QIODevice::ReadOnly))
            return QCoreApplication::exit(2);
        auto *context = new QQmlContext(QQmlEngine::contextForObject(window), dev);
        context->setContextProperty(u"dev"_s, dev);
        for (const char *name : {"Session", "Theme", "Transfers", "Updater", "UiSettings", "Core", "Options", "Languages", "Desktop"})
            context->setContextProperty(QString::fromLatin1(name), engine->singletonInstance<QObject *>("FluxFtp", name));
        QQmlExpression script(context, window, QString::fromUtf8(source.readAll()));
        script.evaluate();
        if (script.hasError())
            dev->say(u"ERROR "_s + script.error().toString());
        QCoreApplication::exit(script.hasError() ? 3 : 0);
    });
}

void DevScript::wait(int ms)
{
    QEventLoop loop;
    QTimer::singleShot(ms, &loop, &QEventLoop::quit);
    loop.exec();
}

bool DevScript::until(const QJSValue &condition, int ms)
{
    QElapsedTimer timer;
    timer.start();
    while (timer.elapsed() < ms)
    {
        const QJSValue v = condition.call();
        if (v.isError())
        {
            say(u"ERROR "_s + v.toString());
            return false;
        }
        if (v.toBool())
            return true;
        wait(20);
    }
    say(u"TIMED OUT "_s + condition.toString());
    return false;
}

QQuickItem *DevScript::find(const QString &objectName, int index) const
{
    QList<QQuickItem *> queue {m_window->contentItem()};
    while (!queue.isEmpty())
    {
        QQuickItem *item = queue.takeFirst();
        if (!item->isVisible())
            continue;
        if (item->objectName() == objectName && index-- == 0)
            return item;
        queue.append(item->childItems());
    }
    const_cast<DevScript *>(this)->say(u"NO ITEM "_s + objectName);
    return nullptr;
}

bool DevScript::has(const QString &objectName) const
{
    QList<QQuickItem *> queue {m_window->contentItem()};
    while (!queue.isEmpty())
    {
        QQuickItem *item = queue.takeFirst();
        if (!item->isVisible())
            continue;
        if (item->objectName() == objectName)
            return true;
        queue.append(item->childItems());
    }
    return false;
}

QPointF DevScript::at(QQuickItem *item, double fx, double fy) const
{
    return item ? item->mapToScene({item->width() * fx, item->height() * fy}) : QPointF();
}

void DevScript::move(QPointF to, int ms)
{
    const QPointF from = m_mouse;
    const int steps = std::max(1, ms / 12);
    for (int i = 1; i <= steps; ++i)
    {
        const double t = double(i) / steps;
        m_mouse = from + (to - from) * (t * t * (3 - 2 * t));
        QWindowSystemInterface::handleMouseEvent<QWindowSystemInterface::SynchronousDelivery>(m_window, m_mouse, m_window->mapToGlobal(m_mouse), m_buttons, Qt::NoButton, QEvent::MouseMove);
        if (ms)
            wait(12);
    }
}

void DevScript::press(QPointF at, int button, int modifiers)
{
    move(at);
    m_buttons |= Qt::MouseButton(button);
    QWindowSystemInterface::handleMouseEvent<QWindowSystemInterface::SynchronousDelivery>(m_window, at, m_window->mapToGlobal(at), m_buttons, Qt::MouseButton(button), QEvent::MouseButtonPress, Qt::KeyboardModifiers(modifiers));
}

void DevScript::release(QPointF at, int button, int modifiers)
{
    m_buttons &= ~Qt::MouseButtons(button);
    QWindowSystemInterface::handleMouseEvent<QWindowSystemInterface::SynchronousDelivery>(m_window, at, m_window->mapToGlobal(at), m_buttons, Qt::MouseButton(button), QEvent::MouseButtonRelease, Qt::KeyboardModifiers(modifiers));
}

void DevScript::click(QPointF at, int button, int modifiers)
{
    press(at, button, modifiers);
    wait(30);
    release(at, button, modifiers);
    wait(30);
}

void DevScript::doubleClick(QPointF at)
{
    click(at);
    click(at);
}

void DevScript::key(int key, int modifiers, const QString &text)
{
    for (const QEvent::Type type : {QEvent::KeyPress, QEvent::KeyRelease})
        QWindowSystemInterface::handleKeyEvent<QWindowSystemInterface::SynchronousDelivery>(m_window, type, key, Qt::KeyboardModifiers(modifiers), text);
    wait(20);
}

void DevScript::type(const QString &text)
{
    for (const QChar c : text)
        key(c.isLetterOrNumber() ? c.toUpper().unicode() : c.unicode(), 0, c);
}

QString DevScript::env(const QString &name) const
{
    return qEnvironmentVariable(name.toUtf8().constData());
}

void DevScript::shot(const QString &name)
{
    m_window->grabWindow().save(qEnvironmentVariable("FLUXFTP_SHOTS") + u'/' + name + u".png"_s);
}

void DevScript::say(const QVariant &text)
{
    QVariant v = text;
    if (v.metaType() == QMetaType::fromType<QJSValue>())
        v = v.value<QJSValue>().toVariant();
    const QString line = v.typeId() == QMetaType::QString ? v.toString() : QString::fromUtf8(QJsonDocument::fromVariant(QVariantList {v}).toJson(QJsonDocument::Compact));
    std::fprintf(stderr, "> %s\n", qUtf8Printable(line));
    std::fflush(stderr);
}

QString DevScript::frames(int ms)
{
    int count = 0;
    qint64 worst = 0;
    QElapsedTimer gap;
    gap.start();
    const auto c = connect(m_window, &QQuickWindow::afterAnimating, this, [&]
    {
        worst = std::max(worst, gap.restart());
        ++count;
    });
    wait(ms);
    disconnect(c);
    return u"%1 fps, worst frame %2 ms"_s.arg(count * 1000 / ms).arg(worst);
}

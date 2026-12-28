#pragma once

#include <QHash>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QVariantList>
#include <QtQmlIntegration/qqmlintegration.h>

#include <functional>

class QJSEngine;
class QQmlEngine;

// The bridge to the Rust core (core/include/flux_ftp.h): commands, their answers, and events, all on the
// interface thread. Messages of the core come as an English template with arguments and are translated here.
class Core final : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(Core)
    QML_ELEMENT
    QML_SINGLETON

public:
    using Reply = std::function<void(const QJsonValue &result, const QJsonObject &error)>;

    static Core *instance();
    static Core *create(QQmlEngine *, QJSEngine *);
    // Ends all connections and saves the queue; nothing comes from the core after this
    static void shutdown();
    // A core message ({t, a} or a plain string) in the language of the interface
    static QString text(const QJsonValue &message);

    // The answer comes on the interface thread if `context` is still alive. `error` is empty when all went well.
    void request(const QString &command, const QJsonObject &args, QObject *context, Reply reply);
    // callback(result, error): error is null or {kind, message, fingerprint}
    Q_INVOKABLE void call(const QString &command, const QVariantMap &args = {}, const QJSValue &callback = {});
    // A new number for a job that can be stopped or that reports its progress
    Q_INVOKABLE int newTask() { return ++m_lastTask; }

signals:
    void transfers(const QJsonObject &queue);
    void log(const QVariantList &lines);
    void phase(int tab, const QString &name);
    // an SSH server asks something while signing in: {id, title, text, prompts: [{text, shown}]}
    void question(const QVariantMap &question);
    void task(int id, int done, const QString &name);
    void found(int id, const QVariantList &items);
    // a file opened from a server was saved
    void edited(const QVariantMap &copy);

private:
    Core();
    void onEvent(const QByteArray &name, const QByteArray &json);

    struct Pending
    {
        QPointer<QObject> context;
        Reply reply;
    };
    QHash<quint64, Pending> m_pending;
    quint64 m_nextId = 1;
    int m_lastTask = 0;
};

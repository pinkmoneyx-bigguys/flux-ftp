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

// Мост к ядру на Rust (core/include/flux_ftp.h): вызовы команд, ответы и события в потоке интерфейса.
// Здесь же мелочи Windows, которые нужны QML: места на диске, открыть файл, показать в Проводнике.
class Core final : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(Core)
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString computerName READ computerName CONSTANT FINAL)

public:
    using Reply = std::function<void(const QJsonValue &result, const QJsonObject &error)>;

    static Core *instance();
    static Core *create(QQmlEngine *, QJSEngine *);
    // Закрывает соединения; после этого ядро больше ничего не присылает
    static void shutdown();

    // Ответ придёт в поток интерфейса, если `context` ещё жив. error пуст, когда всё получилось.
    void request(const QString &command, const QJsonObject &args, QObject *context, Reply reply);
    // callback(result, error): error — null или {kind, message, fingerprint}
    Q_INVOKABLE void call(const QString &command, const QVariantMap &args = {}, const QJSValue &callback = {});

    QString computerName() const;
    // [{key, name, path}] — рабочий стол, загрузки и прочее, что есть на этом ПК
    Q_INVOKABLE QVariantList places() const;
    Q_INVOKABLE bool openPath(const QString &path) const;
    Q_INVOKABLE void reveal(const QString &path) const;
    Q_INVOKABLE void copyText(const QString &text) const;
    // Пути файлов из перетаскивания (file:///…)
    Q_INVOKABLE QStringList localPaths(const QList<QUrl> &urls) const;

signals:
    void transfers(const QJsonArray &batches);
    void log(const QVariantList &lines);
    void phase(const QString &name);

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
};

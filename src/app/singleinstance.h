#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QStringList>

class QWindow;

// Одно окно на пользователя: вторая копия передаёт свои аргументы (ссылку ftp://) первой и выходит.
class SingleInstance final : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT

public:
    explicit SingleInstance(QObject *parent = nullptr);
    ~SingleInstance() override;

    // true — уже запущена другая копия, аргументы ей переданы
    bool handOver(const QStringList &arguments);
    void watch(QWindow *window);

    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *result) override;

signals:
    void activated(const QString &argument);

private:
    void *m_mutex = nullptr;
    quintptr m_window = 0;
};

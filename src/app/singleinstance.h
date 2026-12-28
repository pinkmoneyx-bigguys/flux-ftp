#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QStringList>

class QWindow;

// One window per person: a second copy hands its arguments (an ftp:// link) to the first and exits.
class SingleInstance final : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT

public:
    explicit SingleInstance(QObject *parent = nullptr);
    ~SingleInstance() override;

    // true: another copy is running and has got the arguments
    bool handOver(const QStringList &arguments);
    void watch(QWindow *window);

    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *result) override;

signals:
    void activated(const QString &argument);

private:
    void *m_mutex = nullptr;
    quintptr m_window = 0;
};

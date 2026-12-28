#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QWindow>
#include <QtQmlIntegration/qqmlintegration.h>

struct ITaskbarList3;


// The Windows side of the window: progress on the taskbar button, file dialogs, opening files, power.
class Desktop : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(Desktop)
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString computerName READ computerName CONSTANT FINAL)

public:
    explicit Desktop(QObject *parent = nullptr);
    ~Desktop() override;

    // state: "" takes the bar away, else "normal", "paused", "error" or "busy" (no value)
    Q_INVOKABLE void setProgress(QWindow *window, const QString &state, double value);
    // The taskbar button blinks until the window is looked at
    Q_INVOKABLE void callAttention(QWindow *window) const;
    // "sleep", "hibernate" or "shutdown"
    Q_INVOKABLE void power(const QString &action) const;

    QString computerName() const;
    // [{key, name, path}]: the desktop, downloads and so on, as far as they exist
    Q_INVOKABLE QVariantList places() const;
    Q_INVOKABLE bool openPath(const QString &path) const;
    // Opens a file in `program`, or in Notepad when none is chosen and Windows has no editor for the type
    Q_INVOKABLE bool edit(const QString &path, const QString &program) const;
    Q_INVOKABLE void reveal(const QString &path) const;
    Q_INVOKABLE void copyText(const QString &text) const;
    // Paths of files that were dragged in (file:///…)
    Q_INVOKABLE QStringList localPaths(const QList<QUrl> &urls) const;

    // The Windows file dialog; "" when it was closed. filter: "XML files|*.xml|All files|*.*"
    Q_INVOKABLE QString pickFile(QWindow *window, const QString &title, const QString &filter, const QString &start = {}) const;
    Q_INVOKABLE QString pickSaveFile(QWindow *window, const QString &title, const QString &filter, const QString &name) const;
    Q_INVOKABLE QString pickFolder(QWindow *window, const QString &title, const QString &start = {}) const;

private:
    QString pick(QWindow *window, const QString &title, const QString &filter, const QString &start, int kind) const;

    ITaskbarList3 *m_taskbar = nullptr;
    bool m_comReady = false;
};

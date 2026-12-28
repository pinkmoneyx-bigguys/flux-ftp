#pragma once

#include <QObject>
#include <QSettings>
#include <QString>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

#include <memory>

class QJSEngine;
class QQmlEngine;

// Interface choices, kept in %LOCALAPPDATA%\FluxFTP\settings.ini.
// Tests set FLUXFTP_SETTINGS=memory to keep everything in memory.
class UiSettings : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(UiSettings)
    QML_ELEMENT
    QML_SINGLETON

    // "default" (dark), "light" or "system" (as Windows apps); anything else reads as "default"
    Q_PROPERTY(QString style READ style WRITE setStyle NOTIFY styleChanged FINAL)

public:
    static UiSettings *instance();
    static UiSettings *create(QQmlEngine *, QJSEngine *);
    ~UiSettings() override;

    QString style() const;
    void setStyle(const QString &style);

    // Column widths a table remembers, {columnKey: pixels}; {} when never set
    Q_INVOKABLE QVariantMap columnWidths(const QString &table) const;
    Q_INVOKABLE void setColumnWidths(const QString &table, const QVariantMap &widths);

    // Other layout and behaviour choices ("Layout/<key>"): tree shown, toolbar labels, panes...
    // The INI file hands values back as strings: the result takes the type of the default.
    Q_INVOKABLE QVariant layoutValue(const QString &key, const QVariant &defaultValue) const;
    Q_INVOKABLE void setLayoutValue(const QString &key, const QVariant &value);

    // A plain value ("Section/Key"), written out at once
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &defaultValue) const;
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);

    // The folder holding settings.ini, logs and history
    static QString dataDir();

signals:
    void styleChanged();

private:
    UiSettings();
    QVariant value(const QString &key, const QVariant &defaultValue = {}) const;
    void store(const QString &key, const QVariant &value);

    std::unique_ptr<QSettings> m_settings; // null: memory only
    QVariantMap m_memory;
    QString m_style;
};

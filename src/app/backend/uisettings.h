#pragma once

#include <QObject>
#include <QSettings>
#include <QString>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

#include <memory>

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
    // UI language: "" follows Windows, else "en" or "ru"
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged FINAL)

public:
    explicit UiSettings(QObject *parent = nullptr);
    ~UiSettings() override;

    QString style() const;
    void setStyle(const QString &style);
    QString language() const;
    void setLanguage(const QString &language);

    // Column widths a table remembers, {columnKey: pixels}; {} when never set
    Q_INVOKABLE QVariantMap columnWidths(const QString &table) const;
    Q_INVOKABLE void setColumnWidths(const QString &table, const QVariantMap &widths);

    // Other layout and behaviour choices ("Layout/<key>"): tree shown, toolbar labels, panes...
    // The INI file hands values back as strings: the result takes the type of the default.
    Q_INVOKABLE QVariant layoutValue(const QString &key, const QVariant &defaultValue) const;
    Q_INVOKABLE void setLayoutValue(const QString &key, const QVariant &value);

    // Saved option sets of dialogs ("Options/<dialog>"), e.g. the extraction dialog's "Save settings"
    Q_INVOKABLE QVariantMap options(const QString &dialog) const;
    Q_INVOKABLE void setOptions(const QString &dialog, const QVariantMap &values);
    // A plain value ("Section/Key"), written out at once: Explorer's menu reads some of them
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &defaultValue) const;
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);

    // The folder holding settings.ini, logs and history
    static QString dataDir();

signals:
    void styleChanged();
    void languageChanged();

private:
    QVariant value(const QString &key, const QVariant &defaultValue = {}) const;
    void store(const QString &key, const QVariant &value);

    std::unique_ptr<QSettings> m_settings; // null: memory only
    QVariantMap m_memory;
    QString m_style;
    QString m_language;
};

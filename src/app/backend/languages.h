#pragma once

#include <QLocale>
#include <QObject>
#include <QStringList>
#include <QTranslator>
#include <QVariantList>
#include <QtQmlIntegration/qqmlintegration.h>

class QJSEngine;
class QQmlEngine;

// The language of the interface: "" follows Windows. The strings in the code are English, the others are in
// :/i18n/flux_<code>.qm. A Windows language without a translation falls back to English as a whole.
// The same nine languages as in Flux Torrent. A switch takes effect at once, without a restart.
class Languages final : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(Languages)
    QML_ELEMENT
    QML_SINGLETON

    // [{key, label}]: "" (as in Windows) first, then every language under its own name
    Q_PROPERTY(QVariantList options READ options NOTIFY changed FINAL)
    // what was chosen: "" or a code of supported()
    Q_PROPERTY(QString selected READ selected NOTIFY changed FINAL)
    // the language in use
    Q_PROPERTY(QString current READ current NOTIFY changed FINAL)

public:
    static Languages *instance();
    static Languages *create(QQmlEngine *, QJSEngine *);

    static QStringList supported();
    static QString nativeName(const QString &code);
    // The language for a choice: itself, or for "" the best match of `wanted` (most wanted first), else "en"
    static QString resolve(const QString &choice, const QStringList &wanted);

    // Puts the chosen language to work; `engine` is told about later switches
    void install(QQmlEngine *engine = nullptr);

    QVariantList options() const;
    QString selected() const;
    QString current() const { return m_current; }
    Q_INVOKABLE void select(const QString &choice);

    // A file's time and numbers in the formats of the language
    Q_INVOKABLE QString date(double ms) const;
    Q_INVOKABLE QString number(double value, int decimals = 0) const;

signals:
    void changed();

private:
    explicit Languages(QObject *parent = nullptr);

    QTranslator m_translator;
    QString m_current = QStringLiteral("en");
    QLocale m_locale;
    QQmlEngine *m_engine = nullptr;
};

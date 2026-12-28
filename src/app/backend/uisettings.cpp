#include "uisettings.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>

using namespace Qt::Literals::StringLiterals;

namespace
{
    QString normalizedStyle(const QString &style)
    {
        return ((style == u"light") || (style == u"system")) ? style : u"default"_s;
    }

    QString normalizedLanguage(const QString &language)
    {
        return ((language == u"en") || (language == u"ru")) ? language : QString();
    }

    bool inMemory()
    {
        return qEnvironmentVariable("FLUXFTP_SETTINGS") == u"memory";
    }
}

UiSettings::UiSettings(QObject *parent)
    : QObject(parent)
{
    if (!inMemory())
    {
        QDir().mkpath(dataDir());
        m_settings = std::make_unique<QSettings>(dataDir() + u"/settings.ini"_s, QSettings::IniFormat);
    }
    // FLUXFTP_STYLE overrides the saved look (window captures of both looks)
    const QString forced = qEnvironmentVariable("FLUXFTP_STYLE");
    m_style = normalizedStyle(forced.isEmpty() ? value(u"Appearance/Style"_s).toString() : forced);
    m_language = normalizedLanguage(value(u"Appearance/Language"_s).toString());
}

UiSettings::~UiSettings() = default;

QString UiSettings::dataDir()
{
    // Стенд проверки держит настройки отдельно
    if (const QString dir = qEnvironmentVariable("FLUXFTP_DATA"); !dir.isEmpty())
        return dir;
    // Portable mode: a "portable" file next to the program keeps everything beside it
    const QString appDir = QCoreApplication::applicationDirPath();
    if (QFileInfo::exists(appDir + u"/portable"_s))
        return appDir + u"/Data"_s;
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/FluxFTP"_s;
}

QVariant UiSettings::value(const QString &key, const QVariant &defaultValue) const
{
    return m_settings ? m_settings->value(key, defaultValue) : m_memory.value(key, defaultValue);
}

void UiSettings::store(const QString &key, const QVariant &value)
{
    if (m_settings)
        m_settings->setValue(key, value);
    else
        m_memory.insert(key, value);
}

QString UiSettings::style() const
{
    return m_style;
}

void UiSettings::setStyle(const QString &style)
{
    const QString value = normalizedStyle(style);
    if (value == m_style)
        return;
    m_style = value;
    store(u"Appearance/Style"_s, m_style);
    emit styleChanged();
}

QString UiSettings::language() const
{
    return m_language;
}

void UiSettings::setLanguage(const QString &language)
{
    const QString value = normalizedLanguage(language);
    if (value == m_language)
        return;
    m_language = value;
    store(u"Appearance/Language"_s, m_language);
    emit languageChanged();
}

QVariantMap UiSettings::columnWidths(const QString &table) const
{
    const QVariantMap stored = value(u"Layout/%1Columns"_s.arg(table)).toMap();
    // the INI file hands numbers back as strings
    QVariantMap widths;
    for (auto it = stored.cbegin(); it != stored.cend(); ++it)
    {
        bool ok = false;
        const double width = it.value().toDouble(&ok);
        if (ok && (width > 0))
            widths.insert(it.key(), width);
    }
    return widths;
}

void UiSettings::setColumnWidths(const QString &table, const QVariantMap &widths)
{
    store(u"Layout/%1Columns"_s.arg(table), widths);
}

QVariant UiSettings::layoutValue(const QString &key, const QVariant &defaultValue) const
{
    QVariant result = value(u"Layout/"_s + key, defaultValue);
    if (defaultValue.isValid() && result.canConvert(defaultValue.metaType()))
        result.convert(defaultValue.metaType());
    return result;
}

void UiSettings::setLayoutValue(const QString &key, const QVariant &value)
{
    store(u"Layout/"_s + key, value);
}

QVariantMap UiSettings::options(const QString &dialog) const
{
    return value(u"Options/"_s + dialog).toMap();
}

void UiSettings::setOptions(const QString &dialog, const QVariantMap &values)
{
    store(u"Options/"_s + dialog, values);
}

QVariant UiSettings::setting(const QString &key, const QVariant &defaultValue) const
{
    return value(key, defaultValue);
}

void UiSettings::setSetting(const QString &key, const QVariant &value)
{
    store(key, value);
    if (m_settings)
        m_settings->sync();
}

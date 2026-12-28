#include "uisettings.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJSEngine>
#include <QStandardPaths>

using namespace Qt::Literals::StringLiterals;

namespace
{
    QString normalizedStyle(const QString &style)
    {
        return ((style == u"light") || (style == u"system")) ? style : u"default"_s;
    }

    bool inMemory()
    {
        return qEnvironmentVariable("FLUXFTP_SETTINGS") == u"memory";
    }
}

UiSettings *UiSettings::instance()
{
    static UiSettings *settings = new UiSettings;
    return settings;
}

UiSettings *UiSettings::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
    return instance();
}

UiSettings::UiSettings()
{
    if (!inMemory())
    {
        QDir().mkpath(dataDir());
        m_settings = std::make_unique<QSettings>(dataDir() + u"/settings.ini"_s, QSettings::IniFormat);
    }
    // FLUXFTP_STYLE overrides the saved look (window captures of both looks)
    const QString forced = qEnvironmentVariable("FLUXFTP_STYLE");
    m_style = normalizedStyle(forced.isEmpty() ? value(u"Appearance/Style"_s).toString() : forced);
}

UiSettings::~UiSettings() = default;

QString UiSettings::dataDir()
{
    // The test bench keeps its settings apart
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
    return setting(u"Layout/"_s + key, defaultValue);
}

void UiSettings::setLayoutValue(const QString &key, const QVariant &value)
{
    store(u"Layout/"_s + key, value);
}

QVariant UiSettings::setting(const QString &key, const QVariant &defaultValue) const
{
    // the INI file hands everything back as strings
    QVariant result = value(key, defaultValue);
    if (defaultValue.isValid() && result.canConvert(defaultValue.metaType()))
        result.convert(defaultValue.metaType());
    return result;
}

void UiSettings::setSetting(const QString &key, const QVariant &value)
{
    store(key, value);
    if (m_settings)
        m_settings->sync();
}

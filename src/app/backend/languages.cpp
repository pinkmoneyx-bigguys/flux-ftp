#include "languages.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QFontDatabase>
#include <QHash>
#include <QJSEngine>
#include <QQmlEngine>

#include "uisettings.h"

using namespace Qt::Literals::StringLiterals;

namespace
{
    const QString KEY = u"Appearance/Language"_s;

    // Chinese text in the simplified glyphs: Qt's fallback for the Han script otherwise follows the system
    // (a Japanese face on many of them), and the simplified forms come out mixed with others
    void applyScriptFonts(const QString &language)
    {
        const QString chinese = u"Microsoft YaHei UI"_s;
        QFontDatabase::removeApplicationFallbackFontFamily(QChar::Script_Han, chinese);
        if (language == u"zh_CN")
            QFontDatabase::addApplicationFallbackFontFamily(QChar::Script_Han, chinese);
    }
}

Languages::Languages(QObject *parent)
    : QObject(parent)
{
}

Languages *Languages::instance()
{
    static Languages *languages = new Languages(QCoreApplication::instance());
    return languages;
}

Languages *Languages::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
    return instance();
}

QStringList Languages::supported()
{
    return {u"en"_s, u"ru"_s, u"uk"_s, u"de"_s, u"es"_s, u"fr"_s, u"pt_BR"_s, u"pl"_s, u"zh_CN"_s};
}

QString Languages::nativeName(const QString &code)
{
    // written out: QLocale gives some in lower case ("русский") or with the country ("中文（中国）")
    static const QHash<QString, QString> names {
        {u"en"_s, u"English"_s}, {u"ru"_s, u"Русский"_s}, {u"uk"_s, u"Українська"_s}, {u"de"_s, u"Deutsch"_s},
        {u"es"_s, u"Español"_s}, {u"fr"_s, u"Français"_s}, {u"pt_BR"_s, u"Português (Brasil)"_s},
        {u"pl"_s, u"Polski"_s}, {u"zh_CN"_s, u"简体中文"_s},
    };
    return names.value(code, code);
}

QString Languages::resolve(const QString &choice, const QStringList &wanted)
{
    const QStringList codes = supported();
    if (codes.contains(choice))
        return choice;
    for (const QString &name : wanted)
    {
        const QLocale locale(name);
        if (locale.language() == QLocale::Chinese)
        {
            // only the simplified script is translated
            const bool traditional = locale.script() == QLocale::TraditionalChineseScript || locale.territory() == QLocale::Taiwan
                || locale.territory() == QLocale::HongKong || locale.territory() == QLocale::Macao;
            if (!traditional)
                return u"zh_CN"_s;
            continue;
        }
        if (locale.language() == QLocale::Portuguese)
            return u"pt_BR"_s;
        for (const QString &code : codes)
        {
            if (QLocale(code).language() == locale.language())
                return code;
        }
    }
    return u"en"_s;
}

QString Languages::selected() const
{
    const QString choice = UiSettings::instance()->setting(KEY, QString()).toString();
    return supported().contains(choice) ? choice : QString();
}

void Languages::install(QQmlEngine *engine)
{
    if (engine)
        m_engine = engine;
    const QLocale system = QLocale::system();
    const QString code = resolve(selected(), system.uiLanguages());
    // the formats of Windows when its language is the one shown, else those of the language
    m_locale = resolve({}, {system.name()}) == code ? system : QLocale(code);
    QLocale::setDefault(m_locale);
    if (code == m_current && !m_translator.isEmpty())
        return;
    m_current = code;
    applyScriptFonts(code);
    QCoreApplication::removeTranslator(&m_translator);
    // English has a file too: it holds the plural forms
    if (m_translator.load(u":/i18n/flux_"_s + code + u".qm"_s))
        QCoreApplication::installTranslator(&m_translator);
}

QVariantList Languages::options() const
{
    const QString system = resolve({}, QLocale::system().uiLanguages());
    QVariantList list {QVariantMap {{u"key"_s, QString()}, {u"label"_s, tr("System (%1)").arg(nativeName(system))}}};
    for (const QString &code : supported())
        list.append(QVariantMap {{u"key"_s, code}, {u"label"_s, nativeName(code)}});
    return list;
}

void Languages::select(const QString &choice)
{
    const QString value = supported().contains(choice) ? choice : QString();
    if (value == selected())
        return;
    UiSettings::instance()->setSetting(KEY, value);
    install();
    emit changed();
    if (m_engine)
        m_engine->retranslate();
}

QString Languages::date(double ms) const
{
    const QDateTime t = QDateTime::fromMSecsSinceEpoch(qint64(ms));
    return m_locale.toString(t.date(), QLocale::ShortFormat) + u"  "_s + m_locale.toString(t.time(), QLocale::ShortFormat);
}

QString Languages::number(double value, int decimals) const
{
    return m_locale.toString(value, 'f', decimals);
}

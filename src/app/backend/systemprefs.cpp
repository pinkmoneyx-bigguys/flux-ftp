
#include "systemprefs.h"

#include <QOperatingSystemVersion>

#ifdef Q_OS_WIN
#include <QSettings>
#include <QString>
#include <QVariant>

#include <windows.h>

using namespace Qt::Literals::StringLiterals;

#endif

namespace
{
    bool systemReducedMotion()
    {
#ifdef Q_OS_WIN
        // "Animation effects" switch in Settings > Accessibility > Visual effects
        BOOL animationsEnabled = TRUE;
        if (::SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animationsEnabled, 0))
            return (animationsEnabled == FALSE);
#endif
        return false;
    }

    bool systemReducedTransparency()
    {
#ifdef Q_OS_WIN
        // "Transparency effects" switch; a missing value means the default (enabled)
        const QSettings personalize {u"HKEY_CURRENT_USER/Software/Microsoft/Windows/CurrentVersion/Themes/Personalize"_s
                , QSettings::NativeFormat};
        const QVariant value = personalize.value(u"EnableTransparency"_s);
        if (value.isValid())
            return (value.toInt() == 0);
#endif
        return false;
    }
}

SystemPrefs::SystemPrefs(QObject *parent)
    : QObject(parent)
    , m_reducedMotion {systemReducedMotion()}
    , m_reducedTransparency {systemReducedTransparency()}
{
}

bool SystemPrefs::reducedMotion() const
{
    return m_reducedMotion;
}

bool SystemPrefs::reducedTransparency() const
{
    return m_reducedTransparency;
}

int SystemPrefs::windowsBuild() const
{
#ifdef Q_OS_WIN
    return QOperatingSystemVersion::current().microVersion();
#else
    return 0;
#endif
}

void SystemPrefs::refresh()
{
    const bool motion = systemReducedMotion();
    const bool transparency = systemReducedTransparency();
    if ((motion == m_reducedMotion) && (transparency == m_reducedTransparency))
        return;

    m_reducedMotion = motion;
    m_reducedTransparency = transparency;
    emit changed();
}

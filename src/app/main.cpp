#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QPixmap>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>

#include <QWKQuick/qwkquickglobal.h>

#include <qt_windows.h>

#include "core.h"
#include "languages.h"
#include "singleinstance.h"
#ifdef FLUX_DEVTOOLS
#include "devscript.h"
#endif

using namespace Qt::Literals::StringLiterals;

namespace
{
    // The icon of the program, from its own resources
    QIcon programIcon()
    {
        QIcon icon;
        for (const int size : {16, 24, 32, 48, 64, 256})
        {
            const auto handle = static_cast<HICON>(::LoadImageW(::GetModuleHandleW(nullptr), L"IDI_ICON1", IMAGE_ICON, size, size, 0));
            if (handle)
            {
                icon.addPixmap(QPixmap::fromImage(QImage::fromHICON(handle)));
                ::DestroyIcon(handle);
            }
        }
        return icon;
    }
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(u"Flux FTP"_s);
    QGuiApplication::setApplicationVersion(QStringLiteral(FLUXFTP_VERSION));
    QGuiApplication::setWindowIcon(programIcon());

    const QStringList arguments = QGuiApplication::arguments().mid(1);
    SingleInstance instance;
    // the test bench starts a copy of its own beside the one in use
#ifdef FLUX_DEVTOOLS
    const bool bench = qEnvironmentVariableIsSet("FLUXFTP_DATA");
#else
    constexpr bool bench = false;
#endif
    if (!bench && instance.handOver(arguments))
        return 0;

    // All controls are drawn on top of Basic
    QQuickStyle::setStyle(u"Basic"_s);
    QQmlApplicationEngine engine;
    Languages::instance()->install(&engine);
    QWK::registerTypes(&engine);
    engine.setInitialProperties({{u"startArgument"_s, arguments.value(0)}, {u"quiet"_s, bench}});
    engine.loadFromModule(u"FluxFtp"_s, u"Main"_s);
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (bench)
    {
        window->setProperty("_q_showWithoutActivating", true);
        window->setFlags(window->flags() | Qt::Tool | Qt::WindowStaysOnBottomHint | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus);
        window->setOpacity(qEnvironmentVariable("BENCH_OPACITY", u"0"_s).toDouble());
    }
    else
    {
        instance.watch(window);
        QObject::connect(&instance, &SingleInstance::activated, window, [window](const QString &argument)
        {
            QMetaObject::invokeMethod(window, "openArgument", Q_ARG(QVariant, argument));
        });
    }
    QMetaObject::invokeMethod(window, "present");
#ifdef FLUX_DEVTOOLS
    if (const QString script = qEnvironmentVariable("FLUXFTP_SCRIPT"); !script.isEmpty())
        DevScript::run(&engine, window, script);
#endif
    const int code = QGuiApplication::exec();
    Core::shutdown();
    return code;
}

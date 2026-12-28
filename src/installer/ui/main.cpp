// FluxFTPSetup: the setup's interface. The stub runs it from the unpacked files with --source;
// "Installed apps" with --uninstall (it stays in the installed folder for that), and Flux FTP's own updater
// with --update --dir <folder> --pid <its process>. --silent does the same
// without a window, with the usual choices (for scripts and deployment).

#include <windows.h>
#include <objbase.h>

#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QTimer>

#include <QWKQuick/qwkquickglobal.h>

#include "setup.h"

using namespace Qt::Literals::StringLiterals;

int main(int argc, char *argv[])
{
    ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    QGuiApplication app {argc, argv};
    QGuiApplication::setApplicationName(u"Flux FTP setup"_s);

    Setup::Options options;
    bool silent = false;
    const QStringList args = QGuiApplication::arguments();
    for (qsizetype i = 1; i < args.size(); ++i)
    {
        const QString &arg = args[i];
        const QString next = (i + 1 < args.size()) ? args[i + 1] : QString();
        if (arg == u"--uninstall")
            options.mode = u"uninstall"_s;
        else if (arg == u"--update")
            options.mode = u"update"_s;
        else if ((arg == u"--pid") && !next.isEmpty())
            options.appPid = args[++i].toUInt();
        else if ((arg == u"--source") && !next.isEmpty())
            options.source = args[++i];
        else if ((arg == u"--dir") && !next.isEmpty())
            options.targetDir = args[++i];
        else if ((arg == u"--lang") && !next.isEmpty())
            options.language = args[++i];
        else if ((arg == u"--silent") || (arg.compare(u"/S"_s, Qt::CaseInsensitive) == 0))
            silent = true;
    }
    Setup::configure(options);

    if (silent)
    {
        Setup *setup = Setup::create(nullptr, nullptr);
        QObject::connect(setup, &Setup::stateChanged, setup, [setup]
        {
            if (setup->state() == u"done")
                setup->finish();
            else if ((setup->state() == u"failed") || (setup->state() == u"appRunning"))
                QCoreApplication::exit(1);
        });
        QTimer::singleShot(0, setup, &Setup::start);
        const int code = QGuiApplication::exec();
        ::CoUninitialize();
        return code;
    }

    // the faces of Flux FTP itself
    for (const QString &font : {u"Geist-Variable.ttf"_s, u"GeistMono-Variable.ttf"_s})
        QFontDatabase::addApplicationFont(u":/fluxsetup/fonts/"_s + font);

    // simplified Chinese in its own glyphs, not in those of the system's fallback (a Japanese face on many)
    QFontDatabase::addApplicationFallbackFontFamily(QChar::Script_Han, u"Microsoft YaHei UI"_s);

    QQmlApplicationEngine engine;
    QWK::registerTypes(&engine);
    engine.loadFromModule(u"FluxFTPSetup"_s, u"Main"_s);
    if (engine.rootObjects().isEmpty())
        return 1;
    const int code = QGuiApplication::exec();
    ::CoUninitialize();
    return code;
}

#include "setup.h"

#include <windows.h>
#include <wincred.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <tlhelp32.h>

#include <algorithm>

#include <QCoreApplication>
#include <QDate>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QSaveFile>
#include <QSet>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QStorageInfo>

using namespace Qt::Literals::StringLiterals;

namespace
{
    const QString UNINSTALL_KEY = u"HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\FluxFTP"_s;
    const QString CLASSES_KEY = u"HKEY_CURRENT_USER\\Software\\Classes"_s;
    // the program's own key (Settings, Integration writes Capabilities there too)
    const QString APP_KEY = u"HKEY_CURRENT_USER\\Software\\FluxFTP"_s;
    const QString REGISTERED_APPS_KEY = u"HKEY_CURRENT_USER\\Software\\RegisteredApplications"_s;
    const QString MANIFEST = u".flux-install.json"_s;
    const QString APP_EXE = u"FluxFTP.exe"_s;
    const QString SETUP_EXE = u"FluxFTPSetup.exe"_s;
    const QString SHORTCUT_NAME = u"Flux FTP.lnk"_s;
    const QString APP_NAME = u"Flux FTP"_s;
    // the links the program opens when asked to
    const QString URL_PROG_ID = u"FluxFTP.Url"_s;
    const QStringList SCHEMES {u"ftp"_s, u"ftps"_s, u"sftp"_s};

    Setup::Options g_options;

    QString nativePath(const QString &path)
    {
        return QDir::toNativeSeparators(QDir::cleanPath(path));
    }

    bool samePath(const QString &a, const QString &b)
    {
        return QDir::cleanPath(a).compare(QDir::cleanPath(b), Qt::CaseInsensitive) == 0;
    }

    QStringList filesUnder(const QString &root)
    {
        QStringList files;
        QDirIterator it {root, QDir::Files | QDir::Hidden | QDir::System, QDirIterator::Subdirectories};
        const QDir base {root};
        while (it.hasNext())
            files.append(base.relativeFilePath(it.next()));
        files.sort(Qt::CaseInsensitive);
        return files;
    }

    QStringList manifestFiles(const QString &dir)
    {
        QFile file {QDir(dir).filePath(MANIFEST)};
        if (!file.open(QIODevice::ReadOnly))
            return {};
        QStringList files;
        for (const QJsonValue &v : QJsonDocument::fromJson(file.readAll()).object().value(u"files"_s).toArray())
        {
            // The listed files get deleted, so the list may only name files inside the folder: no drives,
            // no "..", nothing that means something in the script finish() writes
            static const QRegularExpression odd {u"[:*?\"<>|%&^\\x00-\\x1f]"_s};
            const QString path = QDir::cleanPath(QDir::fromNativeSeparators(v.toString()));
            const bool inside = !path.isEmpty() && path != u"." && !path.startsWith(u'/') && path != u".." && !path.startsWith(u"../");
            if (inside && !path.contains(odd))
                files.append(path);
        }
        return files;
    }

    bool removeFile(const QString &path)
    {
        // a shortcut counts as a link: it is there even when what it points to is gone
        const QFileInfo info {path};
        if (!info.exists() && !info.isSymLink())
            return true;
        for (int attempt = 0; attempt < 10; ++attempt)
        {
            QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner);
            if (QFile::remove(path))
                return true;
            ::Sleep(150);
        }
        return false;
    }

    // Removes the folders under `root` (deepest first) that are empty, and `root` too if it ends up empty
    void removeEmptyFolders(const QString &root)
    {
        QStringList dirs;
        QDirIterator it {root, QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden, QDirIterator::Subdirectories};
        while (it.hasNext())
            dirs.append(it.next());
        std::sort(dirs.begin(), dirs.end(), [](const QString &a, const QString &b) { return a.size() > b.size(); });
        for (const QString &dir : std::as_const(dirs))
            QDir().rmdir(dir);
        QDir().rmdir(root);
    }

    bool createShortcut(const QString &linkPath, const QString &target, const QString &description)
    {
        IShellLinkW *link = nullptr;
        if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link))))
            return false;
        const std::wstring exe = nativePath(target).toStdWString();
        const std::wstring dir = nativePath(QFileInfo(target).absolutePath()).toStdWString();
        link->SetPath(exe.c_str());
        link->SetWorkingDirectory(dir.c_str());
        link->SetDescription(description.toStdWString().c_str());
        link->SetIconLocation(exe.c_str(), 0);
        IPersistFile *file = nullptr;
        bool ok = false;
        if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&file))))
        {
            ok = SUCCEEDED(file->Save(nativePath(linkPath).toStdWString().c_str(), TRUE));
            file->Release();
        }
        link->Release();
        return ok;
    }

    QString startMenuShortcut()
    {
        return QDir(QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation)).filePath(SHORTCUT_NAME);
    }

    QString desktopShortcut()
    {
        return QDir(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation)).filePath(SHORTCUT_NAME);
    }

    // A string value of HKEY_CURRENT_USER\<subKey>, "" if there is none (reading never creates the key, as
    // QSettings would)
    QString readValue(const QString &subKey, const QString &name)
    {
        wchar_t buffer[2048] = {};
        DWORD size = sizeof(buffer);
        const std::wstring key = subKey.toStdWString();
        const std::wstring value = name.toStdWString();
        if (::RegGetValueW(HKEY_CURRENT_USER, key.c_str(), name.isEmpty() ? nullptr : value.c_str(),
                RRF_RT_REG_SZ | RRF_RT_DWORD, nullptr, buffer, &size) != ERROR_SUCCESS)
        {
            return {};
        }
        return QString::fromWCharArray(buffer);
    }

    // Deletes a key of HKEY_CURRENT_USER with everything under it
    void deleteKey(const QString &subKey)
    {
        ::RegDeleteTreeW(HKEY_CURRENT_USER, subKey.toStdWString().c_str());
        ::RegDeleteKeyW(HKEY_CURRENT_USER, subKey.toStdWString().c_str());
    }

    // A link type goes back to the program that opened it before this one
    void giveBack(QSettings &classes, QSettings &app, const QString &scheme)
    {
        const QString command = scheme + u"/shell/open/command/Default"_s;
        if (!classes.value(command).toString().contains(APP_EXE, Qt::CaseInsensitive))
            return;
        const QString previous = app.value(u"Setup/Previous/"_s + scheme).toString();
        if (previous.isEmpty())
            classes.remove(scheme); // the user's own key was ours alone; Windows' one shows through again
        else
            classes.setValue(command, previous);
    }

    // The nearest folder of `path` that exists (the target may not, yet)
    QString existingAncestor(const QString &path)
    {
        QFileInfo info {path};
        while (!info.exists() && !info.isRoot())
        {
            const QString parent = info.absolutePath();
            if (samePath(parent, info.absoluteFilePath()))
                break;
            info.setFile(parent);
        }
        return info.absoluteFilePath();
    }

    bool canWriteIn(const QString &folder)
    {
        QFile probe {QDir(folder).filePath(u".flux-setup-probe"_s)};
        if (!probe.open(QIODevice::WriteOnly))
            return false;
        probe.close();
        probe.remove();
        return true;
    }

    // Saved passwords: the core keeps them in the credential store as "<server>.Flux FTP"
    void deletePasswords()
    {
        DWORD count = 0;
        PCREDENTIALW *list = nullptr;
        if (!::CredEnumerateW(nullptr, 0, &count, &list))
            return;
        for (DWORD i = 0; i < count; ++i)
        {
            if ((list[i]->Type == CRED_TYPE_GENERIC) && QString::fromWCharArray(list[i]->TargetName).endsWith(u".Flux FTP"))
                ::CredDeleteW(list[i]->TargetName, CRED_TYPE_GENERIC, 0);
        }
        ::CredFree(list);
    }
}

void Setup::configure(const Options &options)
{
    g_options = options;
}

Setup *Setup::create(QQmlEngine *, QJSEngine *)
{
    static Setup *setup = new Setup(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(setup, QJSEngine::CppOwnership);
    return setup;
}

Setup::Setup(QObject *parent)
    : QObject(parent)
    , m_mode {g_options.mode}
    , m_source {g_options.source.isEmpty() ? QCoreApplication::applicationDirPath() : g_options.source}
    , m_language {g_options.language.isEmpty() ? systemLanguage() : g_options.language}
    , m_appPid {g_options.appPid}
{
    const QString uninstallKey = u"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\FluxFTP"_s;
    m_installedVersion = readValue(uninstallKey, u"DisplayVersion"_s);
    const QString installed = readValue(uninstallKey, u"InstallLocation"_s);

    if (!g_options.targetDir.isEmpty())
        m_targetDir = QDir::cleanPath(g_options.targetDir);
    else if (m_mode == u"uninstall")
        m_targetDir = QCoreApplication::applicationDirPath();
    else if (!installed.isEmpty())
        m_targetDir = QDir::cleanPath(installed);
    else
        m_targetDir = defaultTargetDir();

    // an update keeps what the user chose when installing
    if (!m_installedVersion.isEmpty())
    {
        const QFileInfo desktop {desktopShortcut()};
        m_desktopShortcut = desktop.exists() || desktop.isSymLink();
        m_openLinks = readValue(u"Software\\FluxFTP\\Setup"_s, u"OpenLinks"_s) != u"false";
    }

    for (const QString &file : filesUnder(m_source))
        m_required += QFileInfo(QDir(m_source).filePath(file)).size();
}

Setup::~Setup()
{
    if (m_worker.joinable())
        m_worker.join();
}

QString Setup::mode() const { return m_mode; }
QString Setup::version() const { return QStringLiteral(FLUX_VERSION); }
QString Setup::installedVersion() const { return m_installedVersion; }
QString Setup::language() const { return m_language; }
QString Setup::targetDir() const { return nativePath(m_targetDir); }
qint64 Setup::requiredBytes() const { return m_required; }
QString Setup::state() const { return m_state; }
double Setup::progress() const { return m_progress; }
QString Setup::currentFile() const { return m_currentFile; }
QString Setup::error() const { return m_error; }

void Setup::setLanguage(const QString &language)
{
    if (language == m_language)
        return;
    m_language = language;
    emit languageChanged();
}

void Setup::setTargetDir(const QString &dir)
{
    const QString clean = QDir::cleanPath(QDir::fromNativeSeparators(dir.trimmed()));
    if (clean == m_targetDir)
        return;
    m_targetDir = clean;
    emit targetChanged();
}

qint64 Setup::freeBytes() const
{
    return QStorageInfo(existingAncestor(m_targetDir)).bytesAvailable();
}

QString Setup::targetProblem() const
{
    if (m_mode != u"install")
        return {};
    if (QDir::isRelativePath(m_targetDir) || (m_targetDir.size() < 4))
        return u"relative"_s;
    const QDir dir {m_targetDir};
    const bool isApp = dir.exists(APP_EXE) || dir.exists(MANIFEST);
    if (dir.exists() && !isApp && !dir.isEmpty(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden))
        return u"notEmpty"_s;
    if (!canWriteIn(existingAncestor(m_targetDir)))
        return u"notWritable"_s;
    if (freeBytes() < m_required)
        return u"noSpace"_s;
    return {};
}

QString Setup::defaultTargetDir()
{
    // a per-user install: no administrator rights needed
    return QDir::cleanPath(qEnvironmentVariable("LOCALAPPDATA") + u"/Programs/Flux FTP"_s);
}

QString Setup::systemLanguage()
{
    static const QStringList codes {u"en"_s, u"ru"_s, u"uk"_s, u"de"_s, u"es"_s, u"fr"_s, u"pt_BR"_s, u"pl"_s, u"zh_CN"_s};
    for (const QString &wanted : QLocale::system().uiLanguages())
    {
        const QLocale locale {wanted};
        if (locale.language() == QLocale::Chinese)
        {
            if ((locale.script() != QLocale::TraditionalChineseScript) && (locale.territory() != QLocale::Taiwan)
                && (locale.territory() != QLocale::HongKong))
            {
                return u"zh_CN"_s;
            }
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

void Setup::browse()
{
    IFileOpenDialog *dialog = nullptr;
    if (FAILED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog))))
        return;
    DWORD flags = 0;
    dialog->GetOptions(&flags);
    dialog->SetOptions(flags | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST);
    IShellItem *start = nullptr;
    const std::wstring current = nativePath(existingAncestor(m_targetDir)).toStdWString();
    if (SUCCEEDED(::SHCreateItemFromParsingName(current.c_str(), nullptr, IID_PPV_ARGS(&start))))
    {
        dialog->SetFolder(start);
        start->Release();
    }
    if (SUCCEEDED(dialog->Show(::GetActiveWindow())))
    {
        IShellItem *item = nullptr;
        if (SUCCEEDED(dialog->GetResult(&item)))
        {
            PWSTR path = nullptr;
            if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)))
            {
                QString chosen = QDir::fromNativeSeparators(QString::fromWCharArray(path));
                ::CoTaskMemFree(path);
                // a folder with other things in it gets the program in a folder of its own
                const QDir dir {chosen};
                const bool isApp = dir.exists(APP_EXE) || dir.exists(MANIFEST);
                if (!isApp && !dir.isEmpty(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden))
                    chosen = dir.filePath(APP_NAME);
                setTargetDir(chosen);
            }
            item->Release();
        }
    }
    dialog->Release();
}

void Setup::setState(const QString &state, const QString &error)
{
    m_state = state;
    m_error = error;
    emit stateChanged();
}

QList<quint32> Setup::runningApp() const
{
    QList<quint32> pids;
    HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snapshot == INVALID_HANDLE_VALUE)
        return pids;
    PROCESSENTRY32W entry {sizeof(entry)};
    for (BOOL more = ::Process32FirstW(snapshot, &entry); more; more = ::Process32NextW(snapshot, &entry))
    {
        if (_wcsicmp(entry.szExeFile, L"FluxFTP.exe") != 0)
            continue;
        HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, entry.th32ProcessID);
        if (!process)
            continue;
        wchar_t image[MAX_PATH * 4] = {};
        DWORD size = MAX_PATH * 4;
        if (::QueryFullProcessImageNameW(process, 0, image, &size)
            && samePath(QFileInfo(QString::fromWCharArray(image, size)).absolutePath(), m_targetDir))
        {
            pids.append(entry.th32ProcessID);
        }
        ::CloseHandle(process);
    }
    ::CloseHandle(snapshot);
    return pids;
}

bool Setup::waitForApp()
{
    // the Flux FTP that asked for this update is quitting; it saves its queue first
    if (HANDLE process = m_appPid ? ::OpenProcess(SYNCHRONIZE, FALSE, m_appPid) : nullptr)
    {
        ::WaitForSingleObject(process, 60000);
        ::CloseHandle(process);
    }
    m_appPid = 0;
    for (int i = 0; i < 20; ++i)
    {
        if (runningApp().isEmpty())
            return true;
        ::Sleep(250);
    }
    return false;
}

void Setup::closeApp()
{
    const QList<quint32> pids = runningApp();
    ::EnumWindows([](HWND hwnd, LPARAM data) -> BOOL
    {
        const auto *list = reinterpret_cast<const QList<quint32> *>(data);
        DWORD pid = 0;
        ::GetWindowThreadProcessId(hwnd, &pid);
        if (list->contains(pid) && ::IsWindowVisible(hwnd))
            ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
        return TRUE;
    }, reinterpret_cast<LPARAM>(&pids));
    // it quits on its own; start() waits for it
    start();
}

void Setup::start()
{
    if (m_state == u"working")
        return;
    if (m_worker.joinable())
        m_worker.join();
    m_progress = 0;
    m_currentFile.clear();
    setState(u"working"_s);
    emit progressChanged();

    m_worker = std::thread([this]
    {
        ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
        if (m_mode == u"uninstall")
            uninstall();
        else
            install();
        ::CoUninitialize();
    });
}

void Setup::install()
{
    const auto report = [this](const QString &state, const QString &error = {})
    {
        QMetaObject::invokeMethod(this, [this, state, error] { setState(state, error); });
    };

    if (!waitForApp())
    {
        report(u"appRunning"_s);
        return;
    }

    const QDir source {m_source};
    const QDir target {m_targetDir};
    if (!QDir().mkpath(m_targetDir))
    {
        report(u"failed"_s, nativePath(m_targetDir));
        return;
    }

    // the files, in chunks, so the bar moves through the big ones too
    const QStringList files = filesUnder(m_source);
    const QStringList oldFiles = manifestFiles(m_targetDir);
    qint64 done = 0;
    QByteArray buffer;
    buffer.resize(4 << 20);
    for (const QString &file : files)
    {
        QMetaObject::invokeMethod(this, [this, file] { m_currentFile = file; emit progressChanged(); });
        const QString to = target.filePath(file);
        QDir().mkpath(QFileInfo(to).absolutePath());
        removeFile(to);
        QFile in {source.filePath(file)};
        QSaveFile out {to};
        if (!in.open(QIODevice::ReadOnly) || !out.open(QIODevice::WriteOnly))
        {
            report(u"failed"_s, nativePath(to));
            return;
        }
        while (!in.atEnd())
        {
            const qint64 n = in.read(buffer.data(), buffer.size());
            if ((n < 0) || (out.write(buffer.constData(), n) != n))
            {
                report(u"failed"_s, nativePath(to));
                return;
            }
            done += n;
            m_progress = (m_required > 0) ? std::min(0.97, 0.97 * done / m_required) : 0.97;
            QMetaObject::invokeMethod(this, &Setup::progressChanged);
        }
        if (!out.commit())
        {
            report(u"failed"_s, nativePath(to));
            return;
        }
    }

    // what the old version had and this one has not
    const QSet<QString> current {files.cbegin(), files.cend()};
    for (const QString &old : oldFiles)
    {
        if (!current.contains(old) && !old.contains(u".."))
            removeFile(target.filePath(old));
    }
    removeEmptyFolders(m_targetDir);
    QDir().mkpath(m_targetDir);

    QJsonArray list;
    for (const QString &file : files)
        list.append(file);
    QSaveFile manifest {target.filePath(MANIFEST)};
    if (manifest.open(QIODevice::WriteOnly))
    {
        manifest.write(QJsonDocument(QJsonObject {{u"version"_s, version()}, {u"files"_s, list}}).toJson());
        manifest.commit();
    }

    // shortcuts
    const QString exe = target.filePath(APP_EXE);
    QDir().mkpath(QFileInfo(startMenuShortcut()).absolutePath());
    createShortcut(startMenuShortcut(), exe, APP_NAME);
    if (m_desktopShortcut)
        createShortcut(desktopShortcut(), exe, APP_NAME);
    else
        removeFile(desktopShortcut());

    // "Installed apps"
    QSettings uninstall {UNINSTALL_KEY, QSettings::NativeFormat};
    uninstall.setValue(u"DisplayName"_s, APP_NAME);
    uninstall.setValue(u"DisplayVersion"_s, version());
    uninstall.setValue(u"DisplayIcon"_s, nativePath(exe) + u",0"_s);
    uninstall.setValue(u"Publisher"_s, u"pinkmoneyx"_s);
    uninstall.setValue(u"InstallLocation"_s, nativePath(m_targetDir));
    uninstall.setValue(u"UninstallString"_s, u"\"%1\" --uninstall"_s.arg(nativePath(target.filePath(SETUP_EXE))));
    uninstall.setValue(u"QuietUninstallString"_s, u"\"%1\" --uninstall --silent"_s.arg(nativePath(target.filePath(SETUP_EXE))));
    uninstall.setValue(u"InstallDate"_s, QDate::currentDate().toString(u"yyyyMMdd"_s));
    uninstall.setValue(u"EstimatedSize"_s, static_cast<int>(m_required / 1024));
    uninstall.setValue(u"NoModify"_s, 1);
    uninstall.setValue(u"NoRepair"_s, 1);
    uninstall.sync();

    // Windows' Default apps knows the program and the links it opens; it takes them on when asked
    const QString open = u"\"%1\" \"%2\""_s.arg(nativePath(exe), u"%1"_s);
    const QString icon = nativePath(exe) + u",0"_s;
    QSettings classes {CLASSES_KEY, QSettings::NativeFormat};
    QSettings app {APP_KEY, QSettings::NativeFormat};
    app.setValue(u"Setup/OpenLinks"_s, m_openLinks);
    app.setValue(u"Capabilities/ApplicationName"_s, APP_NAME);
    app.setValue(u"Capabilities/ApplicationDescription"_s, u"FTP client"_s);
    app.setValue(u"Capabilities/ApplicationIcon"_s, icon);
    classes.setValue(URL_PROG_ID + u"/Default"_s, u"FTP link"_s);
    classes.setValue(URL_PROG_ID + u"/URL Protocol"_s, QString());
    classes.setValue(URL_PROG_ID + u"/DefaultIcon/Default"_s, icon);
    classes.setValue(URL_PROG_ID + u"/shell/open/command/Default"_s, open);
    for (const QString &scheme : SCHEMES)
    {
        app.setValue(u"Capabilities/URLAssociations/"_s + scheme, URL_PROG_ID);
        const QString command = scheme + u"/shell/open/command/Default"_s;
        const QString current = classes.value(command).toString();
        if (m_openLinks && (current != open))
        {
            // what it was, to give it back on removal; a command of ours from another folder is no "before"
            if (!current.contains(APP_EXE, Qt::CaseInsensitive))
                app.setValue(u"Setup/Previous/"_s + scheme, current);
            classes.setValue(scheme + u"/URL Protocol"_s, QString());
            classes.setValue(command, open);
        }
        else if (!m_openLinks)
        {
            giveBack(classes, app, scheme);
        }
    }
    classes.sync();
    app.sync();
    QSettings registered {REGISTERED_APPS_KEY, QSettings::NativeFormat};
    registered.setValue(APP_NAME, u"Software\\FluxFTP\\Capabilities"_s);
    registered.sync();
    ::SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);

    m_progress = 1;
    QMetaObject::invokeMethod(this, [this] { m_currentFile.clear(); emit progressChanged(); setState(u"done"_s); });
}

void Setup::uninstall()
{
    const auto report = [this](const QString &state, const QString &error = {})
    {
        QMetaObject::invokeMethod(this, [this, state, error] { setState(state, error); });
    };
    if (!waitForApp())
    {
        report(u"appRunning"_s);
        return;
    }

    // the shortcuts first, while what they point to is still there
    const QDir target {m_targetDir};
    removeFile(startMenuShortcut());
    removeFile(desktopShortcut());
    const QStringList files = manifestFiles(m_targetDir);
    int i = 0;
    for (const QString &file : files)
    {
        // this program and the Qt it runs on stay until it quits (finish() removes them then)
        if (!QFile::remove(target.filePath(file)) && QFileInfo::exists(target.filePath(file)))
            m_leftovers.append(file);
        m_progress = 0.8 * (++i) / std::max<qsizetype>(1, files.size());
        QMetaObject::invokeMethod(this, &Setup::progressChanged);
    }
    QFile::remove(target.filePath(MANIFEST));

    // the links go back to what opened them before
    QSettings classes {CLASSES_KEY, QSettings::NativeFormat};
    QSettings app {APP_KEY, QSettings::NativeFormat};
    for (const QString &scheme : SCHEMES)
        giveBack(classes, app, scheme);
    classes.sync();
    deleteKey(u"Software\\Classes\\"_s + URL_PROG_ID);
    QSettings registered {REGISTERED_APPS_KEY, QSettings::NativeFormat};
    registered.remove(APP_NAME);
    registered.sync();
    deleteKey(u"Software\\FluxFTP"_s);
    deleteKey(u"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\FluxFTP"_s);
    ::SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);

    // the servers, the settings and the saved passwords, if asked
    if (m_removeUserData)
    {
        QDir(qEnvironmentVariable("LOCALAPPDATA") + u"/FluxFTP"_s).removeRecursively();
        deletePasswords();
    }

    m_removeFolderOnExit = true;
    m_progress = 1;
    QMetaObject::invokeMethod(this, [this] { emit progressChanged(); setState(u"done"_s); });
}

void Setup::launchApp()
{
    const QString exe = nativePath(QDir(m_targetDir).filePath(APP_EXE));
    std::wstring command = L"\"" + exe.toStdWString() + L"\"";
    STARTUPINFOW si {sizeof(si)};
    PROCESS_INFORMATION pi {};
    const std::wstring dir = nativePath(m_targetDir).toStdWString();
    if (::CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, DETACHED_PROCESS, nullptr, dir.c_str(), &si, &pi))
    {
        // let it come up in front of this window
        ::AllowSetForegroundWindow(pi.dwProcessId);
        ::CloseHandle(pi.hThread);
        ::CloseHandle(pi.hProcess);
    }
}

void Setup::finish()
{
    if (m_removeFolderOnExit)
    {
        // this program and the Qt beside it are still in use: a script removes them once it has quit, then
        // the folders it leaves empty (nothing else there is touched)
        const QString script = QDir(QDir::tempPath()).filePath(u"flux-ftp-uninstall-%1.cmd"_s.arg(::GetCurrentProcessId()));
        QFile file {script};
        if (file.open(QIODevice::WriteOnly))
        {
            QByteArray text = "@echo off\r\nping 127.0.0.1 -n 3 > nul\r\n";
            const QDir target {m_targetDir};
            for (const QString &f : std::as_const(m_leftovers))
                text += "del /f /q \"" + nativePath(target.filePath(f)).toLocal8Bit() + "\" > nul 2>&1\r\n";
            QStringList dirs;
            QDirIterator it {m_targetDir, QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden, QDirIterator::Subdirectories};
            while (it.hasNext())
                dirs.append(it.next());
            std::sort(dirs.begin(), dirs.end(), [](const QString &a, const QString &b) { return a.size() > b.size(); });
            dirs.append(m_targetDir);
            for (const QString &d : std::as_const(dirs))
                text += "rmdir \"" + nativePath(d).toLocal8Bit() + "\" > nul 2>&1\r\n";
            text += "del /f /q \"%~f0\"\r\n";
            file.write(text);
            file.close();
            std::wstring command = L"cmd.exe /c \"" + nativePath(script).toStdWString() + L"\"";
            STARTUPINFOW si {sizeof(si)};
            PROCESS_INFORMATION pi {};
            if (::CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi))
            {
                ::CloseHandle(pi.hThread);
                ::CloseHandle(pi.hProcess);
            }
        }
    }
    QCoreApplication::quit();
}

#include "desktop.h"

#include <QClipboard>
#include <QDir>
#include <QGuiApplication>
#include <QStandardPaths>
#include <QUrl>
#include <QWindow>

#include <qt_windows.h>
#include <powrprof.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <vector>

using Microsoft::WRL::ComPtr;
using namespace Qt::Literals::StringLiterals;

namespace
{
    HWND handleOf(QWindow *window)
    {
        return window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
    }
    std::wstring wide(const QString &s)
    {
        return s.toStdWString();
    }
}

Desktop::Desktop(QObject *parent)
    : QObject(parent)
    , m_comReady(SUCCEEDED(::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)))
{
    if (SUCCEEDED(::CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&m_taskbar)))
        && FAILED(m_taskbar->HrInit()))
    {
        m_taskbar->Release();
        m_taskbar = nullptr;
    }
}

Desktop::~Desktop()
{
    if (m_taskbar)
        m_taskbar->Release();
    if (m_comReady)
        ::CoUninitialize();
}

void Desktop::setProgress(QWindow *window, const QString &state, double value)
{
    if (!m_taskbar || !window)
        return;
    const HWND hwnd = handleOf(window);
    const TBPFLAG flag = state == u"normal" ? TBPF_NORMAL : state == u"paused" ? TBPF_PAUSED
        : state == u"error" ? TBPF_ERROR : state == u"busy" ? TBPF_INDETERMINATE : TBPF_NOPROGRESS;
    m_taskbar->SetProgressState(hwnd, flag);
    if (flag != TBPF_NOPROGRESS && flag != TBPF_INDETERMINATE)
        m_taskbar->SetProgressValue(hwnd, ULONGLONG(qBound(0.0, value, 1.0) * 1000), 1000);
}

void Desktop::callAttention(QWindow *window) const
{
    if (!window || window->isActive())
        return;
    FLASHWINFO info {sizeof(info), handleOf(window), FLASHW_TRAY | FLASHW_TIMERNOFG, 3, 0};
    ::FlashWindowEx(&info);
}

void Desktop::power(const QString &action) const
{
    HANDLE token = nullptr;
    if (::OpenProcessToken(::GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &token))
    {
        TOKEN_PRIVILEGES rights {.PrivilegeCount = 1};
        rights.Privileges[0].Attributes = SE_PRIVILEGE_ENABLED;
        if (::LookupPrivilegeValueW(nullptr, SE_SHUTDOWN_NAME, &rights.Privileges[0].Luid))
            ::AdjustTokenPrivileges(token, FALSE, &rights, 0, nullptr, nullptr);
        ::CloseHandle(token);
    }
    if (action == u"shutdown")
        // without force: a program with unsaved work may still stop it
        ::ExitWindowsEx(EWX_POWEROFF, SHTDN_REASON_MAJOR_OTHER | SHTDN_REASON_FLAG_PLANNED);
    else
        ::SetSuspendState(action == u"hibernate", FALSE, FALSE);
}

QString Desktop::computerName() const
{
    return qEnvironmentVariable("COMPUTERNAME");
}

QVariantList Desktop::places() const
{
    QVariantList out;
    const auto add = [&out](const QString &key, QStandardPaths::StandardLocation where, const QString &name)
    {
        const QString path = QStandardPaths::writableLocation(where);
        if (!path.isEmpty() && QDir(path).exists())
            out.append(QVariantMap {{u"key"_s, key}, {u"name"_s, name}, {u"path"_s, QDir::toNativeSeparators(path)}});
    };
    add(u"desktop"_s, QStandardPaths::DesktopLocation, tr("Desktop", "the folder"));
    add(u"downloads"_s, QStandardPaths::DownloadLocation, tr("Downloads", "the folder"));
    add(u"documents"_s, QStandardPaths::DocumentsLocation, tr("Documents", "the folder"));
    add(u"pictures"_s, QStandardPaths::PicturesLocation, tr("Pictures", "the folder"));
    return out;
}

bool Desktop::openPath(const QString &path) const
{
    return reinterpret_cast<INT_PTR>(::ShellExecuteW(nullptr, L"open", wide(QDir::toNativeSeparators(path)).c_str(), nullptr, nullptr, SW_SHOWNORMAL)) > 32;
}

bool Desktop::edit(const QString &path, const QString &program) const
{
    const std::wstring quoted = wide(u'"' + QDir::toNativeSeparators(path) + u'"');
    const auto run = [&quoted](const wchar_t *exe)
    {
        return reinterpret_cast<INT_PTR>(::ShellExecuteW(nullptr, L"open", exe, quoted.c_str(), nullptr, SW_SHOWNORMAL)) > 32;
    };
    if (!program.isEmpty())
        return run(wide(program).c_str());
    // Never "open": a script or a program from a server must not start because someone wanted to read it
    return reinterpret_cast<INT_PTR>(::ShellExecuteW(nullptr, L"edit", wide(QDir::toNativeSeparators(path)).c_str(), nullptr, nullptr, SW_SHOWNORMAL)) > 32
        || run(L"notepad.exe");
}

void Desktop::reveal(const QString &path) const
{
    if (PIDLIST_ABSOLUTE id = ::ILCreateFromPathW(wide(QDir::toNativeSeparators(path)).c_str()))
    {
        ::SHOpenFolderAndSelectItems(id, 0, nullptr, 0);
        ::ILFree(id);
    }
}

void Desktop::copyText(const QString &text) const
{
    QGuiApplication::clipboard()->setText(text);
}

QStringList Desktop::localPaths(const QList<QUrl> &urls) const
{
    QStringList out;
    for (const QUrl &url : urls)
    {
        if (url.isLocalFile())
            out.append(QDir::toNativeSeparators(url.toLocalFile()));
    }
    return out;
}

QString Desktop::pickFile(QWindow *window, const QString &title, const QString &filter, const QString &start) const
{
    return pick(window, title, filter, start, 0);
}

QString Desktop::pickSaveFile(QWindow *window, const QString &title, const QString &filter, const QString &name) const
{
    return pick(window, title, filter, name, 1);
}

QString Desktop::pickFolder(QWindow *window, const QString &title, const QString &start) const
{
    return pick(window, title, {}, start, 2);
}

QString Desktop::pick(QWindow *window, const QString &title, const QString &filter, const QString &start, int kind) const
{
    ComPtr<IFileDialog> dialog;
    if (FAILED(::CoCreateInstance(kind == 1 ? CLSID_FileSaveDialog : CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog))))
        return {};
    dialog->SetTitle(wide(title).c_str());
    DWORD options = 0;
    dialog->GetOptions(&options);
    dialog->SetOptions(options | FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR | (kind == 2 ? FOS_PICKFOLDERS : 0));

    const QStringList parts = filter.split(u'|', Qt::SkipEmptyParts);
    std::vector<std::wstring> texts;
    for (const QString &p : parts)
        texts.push_back(wide(p));
    std::vector<COMDLG_FILTERSPEC> specs;
    for (size_t i = 0; i + 1 < texts.size(); i += 2)
        specs.push_back({texts[i].c_str(), texts[i + 1].c_str()});
    if (!specs.empty())
        dialog->SetFileTypes(UINT(specs.size()), specs.data());

    if (kind == 1)
    {
        dialog->SetFileName(wide(start).c_str());
        dialog->SetDefaultExtension(wide(start.section(u'.', -1)).c_str());
    }
    else if (!start.isEmpty())
    {
        ComPtr<IShellItem> folder;
        if (SUCCEEDED(::SHCreateItemFromParsingName(wide(QDir::toNativeSeparators(start)).c_str(), nullptr, IID_PPV_ARGS(&folder))))
            dialog->SetFolder(folder.Get());
    }
    ComPtr<IShellItem> item;
    if (FAILED(dialog->Show(handleOf(window))) || FAILED(dialog->GetResult(&item)))
        return {};
    PWSTR raw = nullptr;
    if (FAILED(item->GetDisplayName(SIGDN_FILESYSPATH, &raw)))
        return {};
    const QString path = QString::fromWCharArray(raw);
    ::CoTaskMemFree(raw);
    return path;
}

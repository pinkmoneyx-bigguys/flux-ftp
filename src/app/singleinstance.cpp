#include "singleinstance.h"

#include <QCoreApplication>
#include <QWindow>

#include <qt_windows.h>

namespace
{
    constexpr wchar_t MUTEX[] = L"Local\\FluxFTP.Instance";
    constexpr wchar_t MARK[] = L"FluxFTP.Main";
    constexpr ULONG_PTR ARGUMENT = 0x464C5558; // "FLUX"
}

SingleInstance::SingleInstance(QObject *parent)
    : QObject(parent)
{
}

SingleInstance::~SingleInstance()
{
    if (m_mutex)
        ::CloseHandle(m_mutex);
}

bool SingleInstance::handOver(const QStringList &arguments)
{
    m_mutex = ::CreateMutexW(nullptr, FALSE, MUTEX);
    if (::GetLastError() != ERROR_ALREADY_EXISTS)
        return false;
    // The first copy may not have shown its window yet: wait a little
    for (int i = 0; i < 30; ++i)
    {
        HWND found = nullptr;
        ::EnumWindows([](HWND hwnd, LPARAM out) -> BOOL
        {
            if (!::GetPropW(hwnd, MARK))
                return TRUE;
            *reinterpret_cast<HWND *>(out) = hwnd;
            return FALSE;
        }, reinterpret_cast<LPARAM>(&found));
        if (found)
        {
            DWORD pid = 0;
            ::GetWindowThreadProcessId(found, &pid);
            ::AllowSetForegroundWindow(pid);
            const std::wstring text = arguments.value(0).toStdWString();
            COPYDATASTRUCT data {ARGUMENT, DWORD((text.size() + 1) * sizeof(wchar_t)), const_cast<wchar_t *>(text.c_str())};
            DWORD_PTR ignored = 0;
            ::SendMessageTimeoutW(found, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG, 3000, &ignored);
            return true;
        }
        ::Sleep(100);
    }
    return true;
}

void SingleInstance::watch(QWindow *window)
{
    m_window = window->winId();
    ::SetPropW(reinterpret_cast<HWND>(m_window), MARK, reinterpret_cast<HANDLE>(1));
    QCoreApplication::instance()->installNativeEventFilter(this);
}

bool SingleInstance::nativeEventFilter(const QByteArray &, void *message, qintptr *result)
{
    const auto *msg = static_cast<MSG *>(message);
    if (msg->message != WM_COPYDATA || msg->hwnd != reinterpret_cast<HWND>(m_window))
        return false;
    const auto *data = reinterpret_cast<COPYDATASTRUCT *>(msg->lParam);
    if (!data || data->dwData != ARGUMENT || data->cbData < sizeof(wchar_t) || data->cbData > 16384)
        return false;
    const auto *text = static_cast<const wchar_t *>(data->lpData);
    const QString argument = QString::fromWCharArray(text, int(::wcsnlen(text, data->cbData / sizeof(wchar_t))));
    if (::IsIconic(msg->hwnd))
        ::ShowWindow(msg->hwnd, SW_RESTORE);
    ::SetForegroundWindow(msg->hwnd);
    *result = TRUE;
    QMetaObject::invokeMethod(this, [this, argument] { emit activated(argument); }, Qt::QueuedConnection);
    return true;
}

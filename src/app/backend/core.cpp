#include "core.h"

#include <QClipboard>
#include <QDir>
#include <QGuiApplication>
#include <QJSEngine>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QUrl>

#include <qt_windows.h>
#include <shellapi.h>
#include <shlobj.h>

#include "flux_ftp.h"
#include "uisettings.h"

using namespace Qt::Literals::StringLiterals;

Core *Core::instance()
{
    static Core *core = new Core; // живёт до конца процесса: события приходят из потоков ядра
    return core;
}

Core *Core::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
    return instance();
}

Core::Core()
{
    flux_init(QDir::toNativeSeparators(UiSettings::dataDir()).toUtf8().constData(),
        [](void *context, const char *name, const char *json)
        {
            auto *core = static_cast<Core *>(context);
            QMetaObject::invokeMethod(core, [core, n = QByteArray(name), j = QByteArray(json)]
            {
                core->onEvent(n, j);
            }, Qt::QueuedConnection);
        }, this);
}

void Core::shutdown()
{
    flux_shutdown();
}

void Core::request(const QString &command, const QJsonObject &args, QObject *context, Reply reply)
{
    const quint64 id = m_nextId++;
    if (reply)
        m_pending.insert(id, {context, std::move(reply)});
    flux_call(id, command.toUtf8().constData(), QJsonDocument(args).toJson(QJsonDocument::Compact).constData());
}

void Core::call(const QString &command, const QVariantMap &args, const QJSValue &callback)
{
    QJSEngine *engine = qjsEngine(this);
    request(command, QJsonObject::fromVariantMap(args), this, [engine, callback](const QJsonValue &result, const QJsonObject &error)
    {
        if (!callback.isCallable() || !engine)
            return;
        const QJSValue ret = callback.call({engine->toScriptValue(result.toVariant())
            , error.isEmpty() ? QJSValue(QJSValue::NullValue) : engine->toScriptValue(error.toVariantMap())});
        if (ret.isError())
            qWarning("%s:%d: %s", qUtf8Printable(ret.property(u"fileName"_s).toString()), ret.property(u"lineNumber"_s).toInt(), qUtf8Printable(ret.toString()));
    });
}

void Core::onEvent(const QByteArray &name, const QByteArray &json)
{
    // "connect-phase" присылает голую строку, поэтому читаем через массив
    const QJsonValue value = QJsonDocument::fromJson("[" + json + "]").array().at(0);
    if (name == "reply")
    {
        const QJsonObject o = value.toObject();
        const Pending p = m_pending.take(static_cast<quint64>(o.value(u"id"_s).toDouble()));
        if (p.reply && p.context)
            p.reply(o.value(u"ok"_s), o.value(u"error"_s).toObject());
    }
    else if (name == "transfers")
        emit transfers(value.toArray());
    else if (name == "log")
        emit log(value.toArray().toVariantList());
    else if (name == "connect-phase")
        emit phase(value.toString());
}

QString Core::computerName() const
{
    return qEnvironmentVariable("COMPUTERNAME");
}

QVariantList Core::places() const
{
    QVariantList out;
    const auto add = [&out](const QString &key, QStandardPaths::StandardLocation where, const QString &name)
    {
        const QString path = QStandardPaths::writableLocation(where);
        if (!path.isEmpty() && QDir(path).exists())
            out.append(QVariantMap {{u"key"_s, key}, {u"name"_s, name}, {u"path"_s, QDir::toNativeSeparators(path)}});
    };
    add(u"desktop"_s, QStandardPaths::DesktopLocation, u"Рабочий стол"_s);
    add(u"downloads"_s, QStandardPaths::DownloadLocation, u"Загрузки"_s);
    add(u"documents"_s, QStandardPaths::DocumentsLocation, u"Документы"_s);
    add(u"pictures"_s, QStandardPaths::PicturesLocation, u"Изображения"_s);
    return out;
}

bool Core::openPath(const QString &path) const
{
    const auto file = QDir::toNativeSeparators(path).toStdWString();
    return reinterpret_cast<INT_PTR>(::ShellExecuteW(nullptr, L"open", file.c_str(), nullptr, nullptr, SW_SHOWNORMAL)) > 32;
}

void Core::reveal(const QString &path) const
{
    const auto file = QDir::toNativeSeparators(path).toStdWString();
    if (PIDLIST_ABSOLUTE id = ::ILCreateFromPathW(file.c_str()))
    {
        ::SHOpenFolderAndSelectItems(id, 0, nullptr, 0);
        ::ILFree(id);
    }
}

void Core::copyText(const QString &text) const
{
    QGuiApplication::clipboard()->setText(text);
}

QStringList Core::localPaths(const QList<QUrl> &urls) const
{
    QStringList out;
    for (const QUrl &url : urls)
    {
        if (url.isLocalFile())
            out.append(QDir::toNativeSeparators(url.toLocalFile()));
    }
    return out;
}

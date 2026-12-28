#include "core.h"

#include <QCoreApplication>
#include <QDir>
#include <QJSEngine>
#include <QJsonDocument>

#include "flux_ftp.h"
#include "uisettings.h"

using namespace Qt::Literals::StringLiterals;

Core *Core::instance()
{
    static Core *core = new Core; // lives as long as the process: events come from the core's threads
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

QString Core::text(const QJsonValue &message)
{
    if (!message.isObject())
        return message.toString();
    const QJsonObject o = message.toObject();
    // The templates are listed in coremessages.h for the translators
    const QString pattern = QCoreApplication::translate("Core", o.value(u"t"_s).toString().toUtf8().constData());
    const QJsonArray args = o.value(u"a"_s).toArray();
    // By hand: QString::arg() would also replace a "%2" that came in with the first argument
    QString out;
    for (qsizetype i = 0; i < pattern.size(); ++i)
    {
        const int n = pattern.at(i) == u'%' && i + 1 < pattern.size() ? pattern.at(i + 1).digitValue() : 0;
        if (n > 0 && n <= args.size())
        {
            out += text(args.at(n - 1));
            ++i;
        }
        else
            out += pattern.at(i);
    }
    return out;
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
    const QJsonDocument document = QJsonDocument::fromJson(json);
    const QJsonObject o = document.object();
    if (name == "reply")
    {
        const Pending p = m_pending.take(static_cast<quint64>(o.value(u"id"_s).toDouble()));
        if (!p.reply || !p.context)
            return;
        QJsonObject error = o.value(u"error"_s).toObject();
        if (!error.isEmpty())
            error.insert(u"message"_s, text(error.value(u"message"_s)));
        p.reply(o.value(u"ok"_s), error);
    }
    else if (name == "transfers")
        emit transfers(o);
    else if (name == "log")
    {
        QVariantList lines;
        for (const QJsonValue &l : document.array())
            lines.append(QVariantMap {{u"dir"_s, l[u"dir"_s].toString()}, {u"text"_s, text(l[u"text"_s])}});
        emit log(lines);
    }
    else if (name == "phase")
        emit phase(o.value(u"tab"_s).toInt(), o.value(u"phase"_s).toString());
    else if (name == "question")
        emit question(o.toVariantMap());
    else if (name == "task")
        emit task(o.value(u"id"_s).toInt(), o.value(u"done"_s).toInt(), o.value(u"name"_s).toString());
    else if (name == "found")
        emit found(o.value(u"id"_s).toInt(), o.value(u"items"_s).toArray().toVariantList());
    else if (name == "edited")
        emit edited(o.toVariantMap());
}

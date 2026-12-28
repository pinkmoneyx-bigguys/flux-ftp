#include "updater.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSysInfo>
#include <QUrl>
#include <QVersionNumber>

#include <qt_windows.h>
#include <shellapi.h>

#include "languages.h"
#include "uisettings.h"

using namespace Qt::Literals::StringLiterals;

namespace
{
    const QString AUTOMATIC = u"Updates/Automatic"_s;
    const QString CHECKED = u"Updates/Checked"_s;

    QString workDir()
    {
        return QDir::tempPath() + u"/FluxFTP-update"_s;
    }

    QUrl releaseApi()
    {
#ifdef FLUX_DEVTOOLS
        if (const QString api = qEnvironmentVariable("FLUXFTP_UPDATES"); !api.isEmpty())
            return QUrl(api);
#endif
        return QUrl(u"https://api.github.com/repos/%1/releases/latest"_s.arg(QStringLiteral(FLUX_REPOSITORY)));
    }

    // Put there by the setup, which can put a newer version in its place
    bool installed()
    {
#ifdef FLUX_DEVTOOLS
        if (qEnvironmentVariableIsSet("FLUXFTP_UPDATES"))
            return true;
#endif
        return QFileInfo::exists(QCoreApplication::applicationDirPath() + u"/.flux-install.json"_s);
    }
}

Updater::Updater(QObject *parent)
    : QObject(parent)
    , m_checked(QDateTime::fromString(UiSettings::instance()->setting(CHECKED, QString()).toString(), Qt::ISODate))
    , m_network(new QNetworkAccessManager(this))
{
    QNetworkProxyFactory::setUseSystemConfiguration(true);
    // the setup of an update that went in
    QDir(workDir()).removeRecursively();

    connect(qApp, &QCoreApplication::aboutToQuit, this, [this]
    {
        if (!m_onQuit)
            return;
        // into the folder of this program, once it is gone, in its language
        const std::wstring file = QDir::toNativeSeparators(workDir() + u'/' + m_release.setupName).toStdWString();
        const std::wstring arguments = u"--update --dir \"%1\" --pid %2 --lang %3"_s
            .arg(QDir::toNativeSeparators(QCoreApplication::applicationDirPath()))
            .arg(QCoreApplication::applicationPid())
            .arg(Languages::instance()->current()).toStdWString();
        SHELLEXECUTEINFOW info {};
        info.cbSize = sizeof(info);
        info.fMask = SEE_MASK_NOASYNC;
        info.lpFile = file.c_str();
        info.lpParameters = arguments.c_str();
        info.nShow = SW_SHOWNORMAL;
        ::ShellExecuteExW(&info);
    });
}

bool Updater::canInstall() const
{
    // without a checksum to compare there is no telling what was downloaded
    return installed() && !m_release.setupUrl.isEmpty() && (m_release.sha256.size() == 64);
}

bool Updater::automatic() const
{
    return UiSettings::instance()->setting(AUTOMATIC, true).toBool();
}

void Updater::setAutomatic(const bool on)
{
    if (on == automatic())
        return;
    UiSettings::instance()->setSetting(AUTOMATIC, on);
    emit automaticChanged();
}

QString Updater::repositoryUrl() const
{
    return u"https://github.com/" FLUX_REPOSITORY ""_s;
}

QString Updater::qtVersion() const
{
    return QString::fromLatin1(qVersion());
}

QString Updater::system() const
{
    return u"%1 (%2)"_s.arg(QSysInfo::prettyProductName(), QSysInfo::kernelVersion());
}

int Updater::compare(const QString &a, const QString &b)
{
    const auto split = [](QString text)
    {
        text = text.trimmed();
        if (text.startsWith(u'v', Qt::CaseInsensitive))
            text.remove(0, 1);
        qsizetype end = 0;
        const QVersionNumber number = QVersionNumber::fromString(text, &end).normalized();
        return std::pair {number, text.mid(end)};
    };
    const auto [na, sa] = split(a);
    const auto [nb, sb] = split(b);
    if (const int order = QVersionNumber::compare(na, nb); order != 0)
        return order;
    // "1.0.0-beta" comes before "1.0.0"
    if (sa.isEmpty() != sb.isEmpty())
        return sa.isEmpty() ? 1 : -1;
    return QString::compare(sa, sb, Qt::CaseInsensitive);
}

Updater::Release Updater::parse(const QByteArray &json)
{
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    Release r;
    if (o.value(u"draft"_s).toBool() || o.value(u"prerelease"_s).toBool())
        return r;
    const QString tag = o.value(u"tag_name"_s).toString();
    static const QRegularExpression number {u"^v?[0-9]+(\\.[0-9]+)*(-[0-9A-Za-z.]+)?$"_s, QRegularExpression::CaseInsensitiveOption};
    if (!number.match(tag).hasMatch())
        return r;
    r.version = tag;
    if (r.version.startsWith(u'v', Qt::CaseInsensitive))
        r.version.remove(0, 1);
    // the name becomes a file name and part of a command
    static const QRegularExpression setup {u"^FluxFTP-[0-9A-Za-z.-]+-setup\\.exe$"_s};
    for (const QJsonValue &value : o.value(u"assets"_s).toArray())
    {
        const QJsonObject asset = value.toObject();
        const QString name = asset.value(u"name"_s).toString();
        if (!setup.match(name).hasMatch())
            continue;
        r.setupName = name;
        // put together here, so it leads to the releases of this repository whatever the answer says
        r.setupUrl = u"https://github.com/" FLUX_REPOSITORY "/releases/download/%1/%2"_s.arg(tag, name);
#ifdef FLUX_DEVTOOLS
        if (const QUrl url {asset.value(u"browser_download_url"_s).toString()}; url.host() == u"127.0.0.1")
            r.setupUrl = url.toString();
#endif
        r.setupSize = asset.value(u"size"_s).toInteger();
        const QString digest = asset.value(u"digest"_s).toString();
        if (digest.startsWith(u"sha256:"))
            r.sha256 = digest.mid(7).toLatin1().toLower();
    }
    return r;
}

void Updater::set(const QString &state, const QString &error)
{
    m_state = state;
    m_error = error;
    emit changed();
}

QNetworkRequest Updater::request(const QUrl &url) const
{
    QNetworkRequest r {url};
    r.setHeader(QNetworkRequest::UserAgentHeader, QString(u"FluxFTP/" FLUXFTP_VERSION ""_s));
    r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    r.setTransferTimeout(30000);
    return r;
}

void Updater::checkAtStart()
{
    if (automatic())
        check(true);
}

void Updater::check(const bool quiet)
{
    if ((m_state == u"checking") || (m_state == u"downloading") || (m_state == u"ready"))
        return;
    set(u"checking"_s);
    QNetworkReply *reply = m_network->get(request(releaseApi()));
    connect(reply, &QNetworkReply::finished, this, [this, reply, quiet]
    {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        // GitHub says 404 while nothing is published
        if ((reply->error() != QNetworkReply::NoError) && (status != 404))
        {
            // the answer of a server may hold anything: what the user reads comes from us
            set(quiet ? u"idle"_s : u"error"_s, quiet ? QString()
                : status != 0 ? tr("GitHub answered with error %1. Try again later.").arg(status)
                              : tr("GitHub cannot be reached. Check the internet connection."));
            return;
        }
        const QByteArray answer = reply->readAll();
        if ((status != 404) && !QJsonDocument::fromJson(answer).object().contains(u"tag_name"_s))
        {
            // a sign-in page of a hotel's network, for one
            set(quiet ? u"idle"_s : u"error"_s, quiet ? QString() : tr("Something other than GitHub answered. Check the internet connection."));
            return;
        }
        m_release = (status == 404) ? Release {} : parse(answer);
        m_checked = QDateTime::currentDateTime();
        UiSettings::instance()->setSetting(CHECKED, m_checked.toString(Qt::ISODate));
        const bool newer = !m_release.version.isEmpty() && (compare(m_release.version, QStringLiteral(FLUXFTP_VERSION)) > 0);
        set(newer ? u"available"_s : u"upToDate"_s);
        if (newer && quiet)
            emit found(m_release.version);
    });
}

void Updater::download()
{
    if (m_state != u"available")
        return;
    const QUrl url {m_release.setupUrl};
    if (!canInstall())
        return;
    QDir(workDir()).removeRecursively();
    QDir().mkpath(workDir());
    m_file = new QFile(workDir() + u'/' + m_release.setupName, this);
    if (!m_file->open(QIODevice::WriteOnly))
    {
        delete m_file;
        m_file = nullptr;
        set(u"available"_s, tr("The update could not be saved to the temporary folder."));
        return;
    }
    m_cancelled = false;
    m_progress = 0;
    emit progressChanged();
    set(u"downloading"_s);
    m_reply = m_network->get(request(url));
    connect(m_reply, &QNetworkReply::readyRead, this, [this] { m_file->write(m_reply->readAll()); });
    connect(m_reply, &QNetworkReply::downloadProgress, this, [this](const qint64 have, const qint64 total)
    {
        const qint64 size = (total > 0) ? total : m_release.setupSize;
        m_progress = (size > 0) ? std::min(1.0, double(have) / double(size)) : 0;
        emit progressChanged();
    });
    connect(m_reply, &QNetworkReply::finished, this, &Updater::downloaded);
}

void Updater::cancel()
{
    if (!m_reply)
        return;
    m_cancelled = true;
    m_reply->abort();
}

void Updater::downloaded()
{
    QNetworkReply *reply = m_reply;
    m_reply = nullptr;
    reply->deleteLater();
    m_file->write(reply->readAll());
    const bool written = m_file->flush() && (m_file->error() == QFileDevice::NoError);
    const QString path = m_file->fileName();
    m_file->close();
    delete m_file;
    m_file = nullptr;

    const auto fail = [this, &path](const QString &text)
    {
        QFile::remove(path);
        set(u"available"_s, text);
    };
    // a server that fell silent ends the same way, so the error alone does not tell
    if (std::exchange(m_cancelled, false))
    {
        QFile::remove(path);
        set(u"available"_s);
        return;
    }
    if (reply->error() != QNetworkReply::NoError)
        return fail(tr("The download broke off. Check the internet connection and try again."));
    if (!written)
        return fail(tr("The update could not be saved to the temporary folder."));

    QFile file {path};
    QCryptographicHash hash {QCryptographicHash::Sha256};
    if (!file.open(QIODevice::ReadOnly) || !hash.addData(&file) || (hash.result().toHex() != m_release.sha256))
    {
        file.close();
        return fail(tr("The downloaded file is not the one from the release, so it was deleted. Try again later."));
    }
    file.close();
    set(u"ready"_s);
}

void Updater::installOnQuit(const bool on)
{
    m_onQuit = on && (m_state == u"ready");
}

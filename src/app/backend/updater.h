#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QtQmlIntegration/qqmlintegration.h>

class QFile;
class QNetworkAccessManager;
class QNetworkReply;
class QNetworkRequest;

// Asks GitHub for the latest published release of Flux FTP and offers it when it is newer than this one.
// An installed Flux FTP downloads the setup, checks its size and SHA-256 against what GitHub lists, and
// starts it once the program has quit; a portable or unpacked copy is offered the download in the browser.
// Nothing about the user is sent: the request holds the program's version and no more.
class Updater : public QObject
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(Updater)
    QML_ELEMENT
    QML_SINGLETON

    // "idle", "checking", "upToDate", "available", "downloading", "ready", "error"
    Q_PROPERTY(QString state READ state NOTIFY changed FINAL)
    // why the check ("error") or the download ("available" again) failed
    Q_PROPERTY(QString error READ error NOTIFY changed FINAL)
    Q_PROPERTY(QString version READ version NOTIFY changed FINAL)
    Q_PROPERTY(QDateTime checked READ checked NOTIFY changed FINAL)
    // the newer version can be put in place from here
    Q_PROPERTY(bool canInstall READ canInstall NOTIFY changed FINAL)
    // 0…1 of the download
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged FINAL)
    Q_PROPERTY(bool automatic READ automatic WRITE setAutomatic NOTIFY automaticChanged FINAL)

    Q_PROPERTY(QString repositoryUrl READ repositoryUrl CONSTANT FINAL)
    Q_PROPERTY(QString qtVersion READ qtVersion CONSTANT FINAL)
    // "Windows 11 Version 24H2 (10.0.26100)"
    Q_PROPERTY(QString system READ system CONSTANT FINAL)

public:
    struct Release
    {
        QString version;
        QString setupUrl;
        QString setupName;
        qint64 setupSize = 0;
        QByteArray sha256; // hex, empty when GitHub has none
    };

    explicit Updater(QObject *parent = nullptr);

    QString state() const { return m_state; }
    QString error() const { return m_error; }
    QString version() const { return m_release.version; }
    QDateTime checked() const { return m_checked; }
    bool canInstall() const;
    double progress() const { return m_progress; }
    bool automatic() const;
    void setAutomatic(bool on);
    QString repositoryUrl() const;
    QString qtVersion() const;
    QString system() const;

    // `quiet`: a failure is not mentioned (the check at the start)
    Q_INVOKABLE void check(bool quiet = false);
    // The check at the start, if it is wanted
    Q_INVOKABLE void checkAtStart();
    // Downloads the setup; "ready" follows
    Q_INVOKABLE void download();
    Q_INVOKABLE void cancel();
    // From "ready": the setup starts as soon as the program has quit (off: it does not after all)
    Q_INVOKABLE void installOnQuit(bool on);

    // < 0, 0, > 0; "v1.2.10" > "1.2.9" > "1.2.9-beta"
    static int compare(const QString &a, const QString &b);
    // The latest release out of GitHub's answer; no version when there is nothing to offer
    static Release parse(const QByteArray &json);

signals:
    void changed();
    void progressChanged();
    void automaticChanged();
    // a newer version was found by the check at the start
    void found(const QString &version);

private:
    void set(const QString &state, const QString &error = {});
    void downloaded();
    QNetworkRequest request(const QUrl &url) const;

    QString m_state = QStringLiteral("idle");
    QString m_error;
    Release m_release;
    QDateTime m_checked;
    double m_progress = 0;
    bool m_onQuit = false;
    bool m_cancelled = false;
    QNetworkAccessManager *m_network;
    QPointer<QNetworkReply> m_reply;
    QFile *m_file = nullptr;
};

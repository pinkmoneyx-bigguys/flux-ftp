#pragma once

#include <QAbstractListModel>
#include <QJsonObject>
#include <QSet>
#include <QSortFilterProxyModel>
#include <QTimer>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

// The batches of the transfer queue and the speed of the last two minutes. The core sends a picture of the
// queue ten times a second; rows are updated in place, so bars and numbers move instead of being redrawn.
class TransferModel : public QAbstractListModel
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(TransferModel)
    QML_NAMED_ELEMENT(Transfers)
    QML_SINGLETON

    Q_PROPERTY(int count READ rowCountNow NOTIFY changed FINAL)
    // not finished yet, whether they move or wait
    Q_PROPERTY(int activeCount READ activeCount NOTIFY changed FINAL)
    Q_PROPERTY(int movingCount READ movingCount NOTIFY changed FINAL)
    Q_PROPERTY(int failedCount READ failedCount NOTIFY changed FINAL)
    Q_PROPERTY(bool paused READ paused NOTIFY changed FINAL)
    // the server whose lanes are shown
    Q_PROPERTY(QString site MEMBER m_site NOTIFY changed FINAL)
    // {active, progress, speed} for each direction of that server
    Q_PROPERTY(QVariantMap up READ up NOTIFY changed FINAL)
    Q_PROPERTY(QVariantMap down READ down NOTIFY changed FINAL)
    // the same for the whole queue, both directions
    Q_PROPERTY(QVariantMap total READ total NOTIFY changed FINAL)
    // the first batch that waits for a decision about files whose names are taken, {} for none
    Q_PROPERTY(QVariantMap asking READ asking NOTIFY changed FINAL)
    Q_PROPERTY(int historyInterval READ historyInterval CONSTANT FINAL)
    Q_PROPERTY(double historySampledAt READ historySampledAt NOTIFY historySampled FINAL)

public:
    explicit TransferModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int rowCountNow() const { return int(m_rows.size()); }
    int activeCount() const;
    int movingCount() const;
    int failedCount() const;
    bool paused() const { return m_paused; }
    QVariantMap up() const { return lane(u"upload", m_site); }
    QVariantMap down() const { return lane(u"download", m_site); }
    QVariantMap total() const { return lane({}, {}); }
    QVariantMap asking() const;
    int historyInterval() const { return 1000; }
    double historySampledAt() const { return m_sampledAt; }

    Q_INVOKABLE QVariantMap speedHistory() const;
    Q_INVOKABLE QVariantMap batch(int id) const;
    // Leaves a question for later; decide() brings it back
    Q_INVOKABLE void postpone(int id);
    Q_INVOKABLE void decide(int id);

signals:
    void changed();
    void historySampled();
    // files of a batch are already arriving in the destination folder
    void progressed(const QVariantMap &batch);
    void settled(const QVariantMap &batch);
    // the last moving batch has finished
    void allDone(bool failed);

private:
    void apply(const QJsonObject &queue);
    QVariantMap lane(QStringView direction, const QString &site) const;

    QList<QVariantMap> m_rows; // newest first
    bool m_paused = false;
    QString m_site;
    QSet<int> m_postponed;
    QHash<int, QPair<double, qint64>> m_seen; // batch: files done and when they were shown last
    QVariantList m_downHistory;
    QVariantList m_upHistory;
    QTimer m_sampler;
    double m_sampledAt = 0;
};

// The batches of one tab of the queue: "all", "active", "failed" or "done"
class TransferFilter : public QSortFilterProxyModel
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString show READ show WRITE setShow NOTIFY showChanged FINAL)
    Q_PROPERTY(QAbstractItemModel *source READ sourceModel WRITE setSource NOTIFY sourceChanged FINAL)

public:
    using QSortFilterProxyModel::QSortFilterProxyModel;
    QString show() const { return m_show; }
    void setShow(const QString &show);
    void setSource(QAbstractItemModel *source);

signals:
    void showChanged();
    void sourceChanged();

protected:
    bool filterAcceptsRow(int row, const QModelIndex &parent) const override;

private:
    QString m_show = QStringLiteral("all");
};

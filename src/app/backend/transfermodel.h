#pragma once

#include <QAbstractListModel>
#include <QJsonArray>
#include <QTimer>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>

// Партии передач из ядра и скорость за последние две минуты. Ядро присылает снимок десять раз в
// секунду; строки обновляются на месте, чтобы полосы и цифры двигались, а не перерисовывались.
class TransferModel : public QAbstractListModel
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(TransferModel)
    QML_NAMED_ELEMENT(Transfers)
    QML_SINGLETON

    Q_PROPERTY(int count READ rowCountNow NOTIFY changed FINAL)
    Q_PROPERTY(int activeCount READ activeCount NOTIFY changed FINAL)
    Q_PROPERTY(int failedCount READ failedCount NOTIFY changed FINAL)
    // {active, progress, speed} по каждому направлению
    Q_PROPERTY(QVariantMap up READ up NOTIFY changed FINAL)
    Q_PROPERTY(QVariantMap down READ down NOTIFY changed FINAL)
    Q_PROPERTY(int historyInterval READ historyInterval CONSTANT FINAL)
    Q_PROPERTY(double historySampledAt READ historySampledAt NOTIFY historySampled FINAL)

public:
    explicit TransferModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int rowCountNow() const { return int(m_rows.size()); }
    int activeCount() const;
    int failedCount() const;
    QVariantMap up() const { return lane(u"upload"); }
    QVariantMap down() const { return lane(u"download"); }
    int historyInterval() const { return 1000; }
    double historySampledAt() const { return m_sampledAt; }

    Q_INVOKABLE QVariantMap speedHistory() const;
    Q_INVOKABLE void clear();
    Q_INVOKABLE void dismissSettled();

signals:
    void changed();
    void historySampled();
    // файлы партии уже появляются в папке назначения
    void progressed(const QVariantMap &batch);
    void settled(const QVariantMap &batch);

private:
    void apply(const QJsonArray &batches);
    QVariantMap lane(QStringView direction) const;

    QList<QVariantMap> m_rows; // новые сверху
    QHash<qint64, QPair<double, qint64>> m_seen; // партия → сколько файлов и когда показали в последний раз
    QVariantList m_downHistory;
    QVariantList m_upHistory;
    QTimer m_sampler;
    double m_sampledAt = 0;
};

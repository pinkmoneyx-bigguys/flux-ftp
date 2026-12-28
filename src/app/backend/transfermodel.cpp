#include "transfermodel.h"

#include <QDateTime>

#include "core.h"

using namespace Qt::Literals::StringLiterals;

namespace
{
    constexpr int BatchRole = Qt::UserRole + 1;
    constexpr int HISTORY = 124;
}

TransferModel::TransferModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(Core::instance(), &Core::transfers, this, &TransferModel::apply);
    m_sampler.setInterval(historyInterval());
    connect(&m_sampler, &QTimer::timeout, this, [this]
    {
        const double d = down().value(u"speed"_s).toDouble();
        const double u = up().value(u"speed"_s).toDouble();
        m_downHistory.append(d);
        m_upHistory.append(u);
        while (m_downHistory.size() > HISTORY)
        {
            m_downHistory.removeFirst();
            m_upHistory.removeFirst();
        }
        m_sampledAt = double(QDateTime::currentMSecsSinceEpoch());
        emit historySampled();
    });
}

int TransferModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant TransferModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size() || role != BatchRole)
        return {};
    return m_rows.at(index.row());
}

QHash<int, QByteArray> TransferModel::roleNames() const
{
    return {{BatchRole, "batch"}};
}

int TransferModel::activeCount() const
{
    return int(std::count_if(m_rows.cbegin(), m_rows.cend(), [](const QVariantMap &b) { return !b.value(u"settled"_s).toBool(); }));
}

int TransferModel::failedCount() const
{
    return int(std::count_if(m_rows.cbegin(), m_rows.cend(), [](const QVariantMap &b) { return b.value(u"state"_s) == u"failed"_s; }));
}

QVariantMap TransferModel::lane(QStringView direction) const
{
    double total = 0;
    double done = 0;
    double speed = 0;
    int active = 0;
    bool scanning = false;
    for (const QVariantMap &b : m_rows)
    {
        if (b.value(u"direction"_s).toString() != direction || b.value(u"settled"_s).toBool())
            continue;
        ++active;
        scanning = scanning || b.value(u"scanning"_s).toBool();
        total += b.value(u"bytesTotal"_s).toDouble();
        done += b.value(u"bytesDone"_s).toDouble();
        speed += b.value(u"speed"_s).toDouble();
    }
    return {{u"active"_s, active}, {u"scanning"_s, scanning}, {u"progress"_s, total > 0 ? qMin(1.0, done / total) : 0.0}, {u"speed"_s, speed}};
}

QVariantMap TransferModel::speedHistory() const
{
    return {{u"down"_s, m_downHistory}, {u"up"_s, m_upHistory}};
}

void TransferModel::apply(const QJsonArray &batches)
{
    if (!m_sampler.isActive())
        m_sampler.start();

    QHash<qint64, QVariantMap> incoming;
    QList<qint64> order;
    for (const QJsonValue &v : batches)
    {
        const QVariantMap b = v.toObject().toVariantMap();
        const qint64 id = b.value(u"id"_s).toLongLong();
        incoming.insert(id, b);
        order.append(id);
    }

    QList<QVariantMap> justSettled;
    for (qsizetype i = m_rows.size() - 1; i >= 0; --i)
    {
        const auto it = incoming.constFind(m_rows.at(i).value(u"id"_s).toLongLong());
        if (it == incoming.cend())
        {
            m_seen.remove(m_rows.at(i).value(u"id"_s).toLongLong());
            beginRemoveRows({}, int(i), int(i));
            m_rows.removeAt(i);
            endRemoveRows();
            continue;
        }
        if (m_rows.at(i) == *it)
            continue;
        const bool wasSettled = m_rows.at(i).value(u"settled"_s).toBool();
        m_rows[i] = *it;
        emit dataChanged(index(int(i)), index(int(i)), {BatchRole});
        if (!wasSettled && it->value(u"settled"_s).toBool())
            justSettled.append(*it);
    }
    for (const qint64 id : std::as_const(order))
    {
        const bool known = std::any_of(m_rows.cbegin(), m_rows.cend(), [id](const QVariantMap &b) { return b.value(u"id"_s).toLongLong() == id; });
        if (known)
            continue;
        beginInsertRows({}, 0, 0);
        m_rows.prepend(incoming.value(id));
        endInsertRows();
        if (m_rows.constFirst().value(u"settled"_s).toBool())
            justSettled.append(m_rows.constFirst());
    }
    emit changed();

    // Из большой партии файлы показываем по мере прибытия, но не чаще раза в полторы секунды
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (const QVariantMap &b : std::as_const(m_rows))
    {
        auto &seen = m_seen[b.value(u"id"_s).toLongLong()];
        const double files = b.value(u"filesDone"_s).toDouble();
        if (!b.value(u"settled"_s).toBool() && b.value(u"landed"_s).toList().size() > 1 && files > seen.first && now - seen.second > 1500)
        {
            seen = {files, now};
            emit progressed(b);
        }
    }
    for (const QVariantMap &b : std::as_const(justSettled))
        emit settled(b);
}

void TransferModel::clear()
{
    m_sampler.stop();
    m_seen.clear();
    m_downHistory.clear();
    m_upHistory.clear();
    beginResetModel();
    m_rows.clear();
    endResetModel();
    emit changed();
    emit historySampled();
}

void TransferModel::dismissSettled()
{
    for (const QVariantMap &b : std::as_const(m_rows))
    {
        if (b.value(u"settled"_s).toBool())
            Core::instance()->request(u"batch_dismiss"_s, {{u"id"_s, b.value(u"id"_s).toLongLong()}}, nullptr, {});
    }
}

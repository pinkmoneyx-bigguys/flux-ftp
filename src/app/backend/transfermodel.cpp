#include "transfermodel.h"

#include <QDateTime>
#include <QJsonArray>

#include "core.h"

using namespace Qt::Literals::StringLiterals;

namespace
{
    constexpr int BatchRole = Qt::UserRole + 1;
    constexpr int HISTORY = 124;

    // Messages inside a batch in the language of the interface
    QVariantMap translated(QJsonObject b)
    {
        b.insert(u"error"_s, Core::text(b.value(u"error"_s)));
        b.insert(u"note"_s, Core::text(b.value(u"note"_s)));
        QJsonArray files = b.value(u"files"_s).toArray();
        for (qsizetype i = 0; i < files.size(); ++i)
        {
            QJsonObject f = files.at(i).toObject();
            f.insert(u"error"_s, Core::text(f.value(u"error"_s)));
            files.replace(i, f);
        }
        b.insert(u"files"_s, files);
        return b.toVariantMap();
    }
    int idOf(const QVariantMap &b)
    {
        return b.value(u"id"_s).toInt();
    }
}

TransferModel::TransferModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(Core::instance(), &Core::transfers, this, &TransferModel::apply);
    m_sampler.setInterval(historyInterval());
    connect(&m_sampler, &QTimer::timeout, this, [this]
    {
        m_downHistory.append(lane(u"download", {}).value(u"speed"_s).toDouble());
        m_upHistory.append(lane(u"upload", {}).value(u"speed"_s).toDouble());
        while (m_downHistory.size() > HISTORY)
        {
            m_downHistory.removeFirst();
            m_upHistory.removeFirst();
        }
        m_sampledAt = double(QDateTime::currentMSecsSinceEpoch());
        emit historySampled();
    });
    // what is left from the last time
    Core::instance()->request(u"queue"_s, {}, nullptr, {});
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

int TransferModel::movingCount() const
{
    return int(std::count_if(m_rows.cbegin(), m_rows.cend(), [](const QVariantMap &b) { return b.value(u"moving"_s).toBool(); }));
}

int TransferModel::failedCount() const
{
    return int(std::count_if(m_rows.cbegin(), m_rows.cend(), [](const QVariantMap &b) { return b.value(u"errorCount"_s).toInt() > 0; }));
}

QVariantMap TransferModel::lane(QStringView direction, const QString &site) const
{
    double total = 0;
    double done = 0;
    double speed = 0;
    int active = 0;
    bool scanning = false;
    for (const QVariantMap &b : m_rows)
    {
        if (!b.value(u"moving"_s).toBool() || (!direction.isEmpty() && b.value(u"direction"_s).toString() != direction)
            || (!site.isEmpty() && b.value(u"site"_s).toString() != site))
            continue;
        ++active;
        scanning = scanning || b.value(u"scanning"_s).toBool();
        total += b.value(u"bytesTotal"_s).toDouble();
        done += b.value(u"bytesDone"_s).toDouble();
        speed += b.value(u"speed"_s).toDouble();
    }
    return {{u"active"_s, active}, {u"scanning"_s, scanning}, {u"progress"_s, total > 0 ? qMin(1.0, done / total) : 0.0}, {u"speed"_s, speed}};
}

QVariantMap TransferModel::asking() const
{
    // the oldest first
    for (auto it = m_rows.crbegin(); it != m_rows.crend(); ++it)
    {
        if (!it->value(u"question"_s).toMap().isEmpty() && !m_postponed.contains(idOf(*it)))
            return *it;
    }
    return {};
}

void TransferModel::postpone(int id)
{
    m_postponed.insert(id);
    emit changed();
}

void TransferModel::decide(int id)
{
    m_postponed.remove(id);
    emit changed();
}

QVariantMap TransferModel::batch(int id) const
{
    const auto it = std::find_if(m_rows.cbegin(), m_rows.cend(), [id](const QVariantMap &b) { return idOf(b) == id; });
    return it == m_rows.cend() ? QVariantMap() : *it;
}

QVariantMap TransferModel::speedHistory() const
{
    return {{u"down"_s, m_downHistory}, {u"up"_s, m_upHistory}};
}

void TransferModel::apply(const QJsonObject &queue)
{
    m_paused = queue.value(u"paused"_s).toBool();
    const int movedBefore = movingCount();

    QHash<int, QVariantMap> incoming;
    QList<int> order;
    for (const QJsonValue &v : queue.value(u"batches"_s).toArray())
    {
        const QVariantMap b = translated(v.toObject());
        incoming.insert(idOf(b), b);
        order.append(idOf(b));
    }
    if (!m_sampler.isActive() && !order.isEmpty())
        m_sampler.start();

    QList<QVariantMap> justSettled;
    for (qsizetype i = m_rows.size() - 1; i >= 0; --i)
    {
        const int id = idOf(m_rows.at(i));
        const auto it = incoming.constFind(id);
        if (it == incoming.cend())
        {
            m_seen.remove(id);
            m_postponed.remove(id);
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
    for (const int id : std::as_const(order))
    {
        const bool known = std::any_of(m_rows.cbegin(), m_rows.cend(), [id](const QVariantMap &b) { return idOf(b) == id; });
        if (known)
            continue;
        beginInsertRows({}, 0, 0);
        m_rows.prepend(incoming.value(id));
        endInsertRows();
        if (m_rows.constFirst().value(u"settled"_s).toBool())
            justSettled.append(m_rows.constFirst());
    }
    emit changed();

    // Files of a large batch are shown as they arrive, but not more often than every second and a half
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (const QVariantMap &b : std::as_const(m_rows))
    {
        auto &seen = m_seen[idOf(b)];
        const double files = b.value(u"filesDone"_s).toDouble();
        if (!b.value(u"settled"_s).toBool() && b.value(u"filesTotal"_s).toInt() > 1 && files > seen.first && now - seen.second > 1500)
        {
            seen = {files, now};
            emit progressed(b);
        }
    }
    bool failed = false;
    for (const QVariantMap &b : std::as_const(justSettled))
    {
        failed = failed || b.value(u"state"_s).toString() == u"failed";
        emit settled(b);
    }
    if (movedBefore > 0 && activeCount() == 0)
        emit allDone(failed);
}

void TransferFilter::setShow(const QString &show)
{
    if (m_show == show)
        return;
    beginFilterChange();
    m_show = show;
    endFilterChange();
    emit showChanged();
}

bool TransferFilter::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    if (m_show == u"all")
        return true;
    const QVariantMap b = sourceModel()->index(row, 0, parent).data(BatchRole).toMap();
    if (m_show == u"active")
        return !b.value(u"settled"_s).toBool();
    if (m_show == u"failed")
        return b.value(u"errorCount"_s).toInt() > 0;
    return b.value(u"state"_s).toString() == u"done";
}

void TransferFilter::setSource(QAbstractItemModel *source)
{
    if (sourceModel() == source)
        return;
    setSourceModel(source);
    emit sourceChanged();
}

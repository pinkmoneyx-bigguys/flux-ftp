#include "foldertree.h"

#include <QJsonArray>

#include <algorithm>

#include "core.h"

using namespace Qt::Literals::StringLiterals;

FolderTree::FolderTree(QObject *parent)
    : QAbstractListModel(parent)
{
}

int FolderTree::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant FolderTree::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Node &n = m_rows.at(index.row());
    switch (role)
    {
    case NameRole: return n.name;
    case PathRole: return n.path;
    case DepthRole: return n.depth;
    case ExpandedRole: return n.expanded;
    case LeafRole: return n.leaf;
    default: return {};
    }
}

QHash<int, QByteArray> FolderTree::roleNames() const
{
    return {{NameRole, "name"}, {PathRole, "path"}, {DepthRole, "depth"}, {ExpandedRole, "expanded"}, {LeafRole, "leaf"}};
}

void FolderTree::setPane(FilePane *pane)
{
    if (m_pane == pane)
        return;
    if (m_pane)
        m_pane->disconnect(this);
    m_pane = pane;
    if (pane)
        connect(pane, &FilePane::listed, this, &FolderTree::follow);
    beginResetModel();
    m_rows.clear();
    m_known.clear();
    endResetModel();
    setCurrent(-1);
    emit paneChanged();
    follow();
}

int FolderTree::rowOf(const QString &path) const
{
    const Qt::CaseSensitivity cs = m_pane && m_pane->isRemote() ? Qt::CaseSensitive : Qt::CaseInsensitive;
    for (qsizetype i = 0; i < m_rows.size(); ++i)
    {
        if (m_rows.at(i).path.compare(path, cs) == 0)
            return int(i);
    }
    return -1;
}

int FolderTree::endOf(int row) const
{
    int end = row + 1;
    while (end < m_rows.size() && m_rows.at(end).depth > m_rows.at(row).depth)
        ++end;
    return end;
}

QString FolderTree::pathAt(int row) const
{
    return row >= 0 && row < m_rows.size() ? m_rows.at(row).path : QString();
}

void FolderTree::setCurrent(int row)
{
    if (m_current == row)
        return;
    m_current = row;
    emit currentRowChanged();
}

void FolderTree::follow()
{
    const int token = ++m_token;
    if (!m_pane || !m_pane->ready())
    {
        beginResetModel();
        m_rows.clear();
        m_known.clear();
        endResetModel();
        return setCurrent(-1);
    }
    if (!m_pane->atDrives())
    {
        m_known.insert(m_pane->path(), m_pane->folders());
        if (const int row = rowOf(m_pane->path()); row >= 0)
        {
            const bool leaf = m_known.value(m_pane->path()).isEmpty();
            if (m_rows.at(row).expanded)
                setChildren(row, m_known.value(m_pane->path()));
            if (m_rows.at(row).leaf != leaf)
            {
                m_rows[row].leaf = leaf;
                emit dataChanged(index(row), index(row));
            }
        }
    }
    QStringList chain;
    for (std::optional<QString> p = m_pane->path(); p && (m_pane->isRemote() || !p->isEmpty()); p = m_pane->parentOf(*p))
        chain.prepend(*p);
    if (m_pane->isRemote())
    {
        if (m_rows.isEmpty())
        {
            beginInsertRows({}, 0, 0);
            m_rows.append({.name = u"/"_s, .path = u"/"_s});
            endInsertRows();
            // the first look shows more than a single line
            return expand(0, [this, chain, token] { walk(chain, 0, token); });
        }
        return walk(chain, 0, token);
    }
    Core::instance()->request(u"drives"_s, {}, this, [this, chain, token](const QJsonValue &result, const QJsonObject &)
    {
        QStringList roots;
        for (const QJsonValue &d : result.toArray())
            roots.append(d.toString());
        // a network folder has no drive: \\server\share is its root
        if (!chain.isEmpty() && !roots.contains(chain.constFirst(), Qt::CaseInsensitive))
            roots.append(chain.constFirst());
        for (const QString &r : std::as_const(roots))
        {
            if (rowOf(r) >= 0)
                continue;
            const int at = int(m_rows.size());
            beginInsertRows({}, at, at);
            m_rows.append({.name = r.endsWith(u'\\') ? r.chopped(1) : r, .path = r});
            endInsertRows();
        }
        walk(chain, 0, token);
    });
}

// Unfolds the chain of folders one after another; a listing may have to come in between
void FolderTree::walk(const QStringList &chain, int at, int token)
{
    if (token != m_token)
        return;
    int row = -1;
    for (; at < chain.size(); ++at)
    {
        const int next = rowOf(chain.at(at));
        if (next < 0)
            break;
        row = next;
        if (at + 1 < chain.size() && !m_rows.at(row).expanded)
            return expand(row, [this, chain, at, token] { walk(chain, at, token); });
    }
    setCurrent(row);
}

void FolderTree::toggle(int row)
{
    if (row < 0 || row >= m_rows.size())
        return;
    if (m_rows.at(row).expanded)
        return collapse(row);
    const QString path = m_rows.at(row).path;
    expand(row);
    // what was known may be old by now
    load(path, [this, path](const QStringList &names)
    {
        if (const int now = rowOf(path); now >= 0 && m_rows.at(now).expanded)
            setChildren(now, names);
    });
}

void FolderTree::expand(int row, const Then &then)
{
    const QString path = m_rows.at(row).path;
    const auto open = [this, path, then](const QStringList &names)
    {
        if (const int now = rowOf(path); now >= 0 && !m_rows.at(now).expanded)
        {
            m_rows[now].expanded = true;
            m_rows[now].leaf = names.isEmpty();
            emit dataChanged(index(now), index(now));
            setChildren(now, names);
        }
        if (then)
            then();
    };
    if (m_known.contains(path))
        return open(m_known.value(path));
    load(path, open);
}

void FolderTree::collapse(int row)
{
    m_rows[row].expanded = false;
    emit dataChanged(index(row), index(row));
    const int end = endOf(row);
    if (end > row + 1)
    {
        beginRemoveRows({}, row + 1, end - 1);
        m_rows.remove(row + 1, end - row - 1);
        endRemoveRows();
    }
    if (m_current >= end)
        setCurrent(m_current - (end - row - 1));
    else if (m_current > row)
        setCurrent(row);
}

void FolderTree::setChildren(int row, const QStringList &names)
{
    QStringList sorted = names;
    std::sort(sorted.begin(), sorted.end(), [](const QString &a, const QString &b) { return FilePane::nameKey(a) < FilePane::nameKey(b); });
    const QString parent = m_rows.at(row).path;
    const int depth = m_rows.at(row).depth + 1;
    const QString current = pathAt(m_current);

    for (int i = endOf(row) - 1; i > row; --i)
    {
        if (m_rows.at(i).depth != depth || sorted.contains(m_rows.at(i).name))
            continue;
        const int end = endOf(i);
        beginRemoveRows({}, i, end - 1);
        m_rows.remove(i, end - i);
        endRemoveRows();
    }
    int at = row + 1;
    for (const QString &name : std::as_const(sorted))
    {
        if (at < m_rows.size() && m_rows.at(at).depth == depth && m_rows.at(at).name == name)
        {
            at = endOf(at);
            continue;
        }
        beginInsertRows({}, at, at);
        const QString path = m_pane->join(parent, name);
        m_rows.insert(at, {.name = name, .path = path, .depth = depth, .leaf = m_known.contains(path) && m_known.value(path).isEmpty()});
        endInsertRows();
        ++at;
    }
    setCurrent(current.isEmpty() ? m_current : rowOf(current));
}

void FolderTree::load(const QString &path, const std::function<void(const QStringList &)> &done)
{
    if (!m_pane)
        return;
    const bool hidden = m_pane->showHidden();
    Core::instance()->request(m_pane->isRemote() ? u"remote_list"_s : u"local_list"_s, {{u"path"_s, path}, {u"tab"_s, m_pane->tab()}}, this
        , [this, path, hidden, done](const QJsonValue &result, const QJsonObject &error)
    {
        QStringList names;
        for (const QJsonValue &e : result[u"entries"_s].toArray())
        {
            if (e[u"kind"_s] .toString() == u"dir" && (hidden || !e[u"hidden"_s].toBool()))
                names.append(e[u"name"_s].toString());
        }
        if (error.isEmpty())
            m_known.insert(path, names);
        done(names);
    });
}

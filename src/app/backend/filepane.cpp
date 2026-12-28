#include "filepane.h"

#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QRegularExpression>

#include <algorithm>

#include <windows.h>

#include "core.h"

using namespace Qt::Literals::StringLiterals;

namespace
{
    // 0644 as "rw-r--r--"
    QString rightsText(uint mode)
    {
        QString text = u"rwxrwxrwx"_s;
        for (int i = 0; i < 9; ++i)
        {
            if (!(mode & (1u << (8 - i))))
                text[i] = u'-';
        }
        for (int i = 0; i < 3; ++i) // set user, set group, sticky
        {
            const int at = i * 3 + 2;
            if (mode & (1u << (11 - i)))
                text[at] = i < 2 ? (text.at(at) == u'x' ? u's' : u'S') : (text.at(at) == u'x' ? u't' : u'T');
        }
        return text;
    }

    // The eye cannot follow more moves than this: the list changes as a whole
    constexpr int ANIMATED_CHANGES = 300;

    QString categoryOf(const QString &name, const QString &kind)
    {
        if (kind != u"file")
            return kind;
        static const QHash<QString, QString> known = []
        {
            QHash<QString, QString> map;
            const auto add = [&map](const char *category, const char *list)
            {
                for (const QByteArray &ext : QByteArray(list).split(' '))
                    map.insert(QString::fromLatin1(ext), QString::fromLatin1(category));
            };
            add("archive", "zip 7z rar tar gz tgz bz2 xz zst cab iso img");
            add("image", "png jpg jpeg gif webp svg bmp ico avif heic tif tiff psd");
            add("video", "mp4 mkv avi mov webm m4v wmv mpg mpeg ts");
            add("audio", "mp3 flac wav ogg m4a aac opus wma");
            add("code", "js mjs ts tsx jsx css scss html htm xml json yml yaml toml ini conf cfg py rb go rs c h cpp hpp cs java kt php sql sh ps1 bat cmd lua vue svelte qml htaccess env");
            add("doc", "pdf doc docx odt rtf txt md log csv xls xlsx ods ppt pptx");
            add("exe", "exe msi dll apk nro nsp xci jar");
            return map;
        }();
        const qsizetype dot = name.lastIndexOf(u'.');
        return dot < 0 ? kind : known.value(name.sliced(dot + 1).toLower(), kind);
    }

    bool matches(const QString &name, const QList<QRegularExpression> &masks)
    {
        return std::any_of(masks.cbegin(), masks.cend(), [&name](const QRegularExpression &m) { return m.match(name).hasMatch(); });
    }

    QRegularExpression maskOf(const QString &mask)
    {
        return QRegularExpression(QRegularExpression::wildcardToRegularExpression(mask, QRegularExpression::NonPathWildcardConversion)
            , QRegularExpression::CaseInsensitiveOption);
    }

    QJsonArray pathsOf(const QVariantList &items)
    {
        QJsonArray paths;
        for (const QVariant &i : items)
            paths.append(i.toMap().value(u"path"_s).toString());
        return paths;
    }

    // Only what the core knows
    QJsonArray coreItems(const QVariantList &items)
    {
        QJsonArray out;
        for (const QVariant &i : items)
        {
            const QJsonObject o = QJsonObject::fromVariantMap(i.toMap());
            QJsonObject item;
            for (const QString &key : {u"path"_s, u"name"_s, u"kind"_s, u"size"_s, u"modified"_s})
                item.insert(key, o.value(key));
            out.append(item);
        }
        return out;
    }

    QString baseName(const QString &path)
    {
        static const QRegularExpression tail(u"[\\\\/]+$"_s);
        QString p = path;
        p.remove(tail);
        return p.sliced(std::max(p.lastIndexOf(u'/'), p.lastIndexOf(u'\\')) + 1);
    }
}

FilePane::FilePane(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(Core::instance(), &Core::task, this, [this](int id, int done, const QString &name)
    {
        if (m_job.value(u"id"_s).toInt() != id)
            return;
        QVariantMap job = m_job;
        job.insert(u"done"_s, done);
        job.insert(u"name"_s, name);
        setJob(job);
    });
}

// The order of Explorer: numbers by value, then the alphabets of the user's language. The key comes from
// Windows itself: QCollatorSortKey compares it by words and not by bytes, which mixes the alphabets.
QByteArray FilePane::nameKey(const QString &name)
{
    constexpr DWORD flags = LCMAP_SORTKEY | LINGUISTIC_IGNORECASE | SORT_DIGITSASNUMBERS;
    const auto *text = reinterpret_cast<const wchar_t *>(name.utf16());
    const int size = LCMapStringEx(LOCALE_NAME_USER_DEFAULT, flags, text, int(name.size()), nullptr, 0, nullptr, nullptr, 0);
    QByteArray key(size, Qt::Uninitialized);
    LCMapStringEx(LOCALE_NAME_USER_DEFAULT, flags, text, int(name.size()), reinterpret_cast<wchar_t *>(key.data()), size, nullptr, nullptr, 0);
    return key;
}

int FilePane::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant FilePane::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Entry &e = m_rows.at(index.row());
    switch (role)
    {
    case Qt::DisplayRole:
    case NameRole: return e.name;
    case KindRole: return e.kind;
    case CategoryRole: return e.category;
    case SizeRole: return e.size;
    case ModifiedRole: return e.modified;
    case PermsRole: return e.perms;
    case OwnerRole: return e.owner;
    case MarkRole: return e.mark;
    case HiddenRole: return e.hidden;
    case SelectedRole: return m_selected.contains(e.name);
    case FreshRole: return m_fresh.contains(e.name);
    default: return {};
    }
}

QHash<int, QByteArray> FilePane::roleNames() const
{
    return {{NameRole, "name"}, {KindRole, "kind"}, {CategoryRole, "category"}, {SizeRole, "size"}
        , {ModifiedRole, "modified"}, {HiddenRole, "isHidden"}, {SelectedRole, "selected"}, {FreshRole, "fresh"}
        , {PermsRole, "perms"}, {OwnerRole, "owner"}, {MarkRole, "mark"}};
}

// ---------- Paths. The local "" is the list of drives ----------

QString FilePane::join(const QString &dir, const QString &name) const
{
    const QChar sep = m_remote ? u'/' : u'\\';
    if (dir.isEmpty())
        return name;
    return dir.endsWith(sep) ? dir + name : dir + sep + name;
}

std::optional<QString> FilePane::parentOf(const QString &path) const
{
    if (m_remote)
    {
        QString p = path;
        while (p.endsWith(u'/'))
            p.chop(1);
        if (p.isEmpty())
            return std::nullopt;
        p.truncate(p.lastIndexOf(u'/'));
        return p.isEmpty() ? u"/"_s : p;
    }
    if (path.isEmpty())
        return std::nullopt;
    QString p = path;
    while (p.endsWith(u'\\'))
        p.chop(1);
    static const QRegularExpression drive(u"^[a-zA-Z]:$"_s);
    static const QRegularExpression share(u"^\\\\\\\\[^\\\\]+\\\\[^\\\\]+$"_s);
    if (drive.match(p).hasMatch() || share.match(p).hasMatch())
        return QString();
    p.truncate(p.lastIndexOf(u'\\'));
    return drive.match(p).hasMatch() ? p + u'\\' : p;
}

QVariantList FilePane::crumbs() const
{
    QVariantList out;
    if (!m_path)
        return out;
    std::optional<QString> p = m_path;
    for (int guard = 0; p && guard < 100; ++guard, p = parentOf(*p))
    {
        const bool root = m_remote ? *p == u"/" : p->isEmpty();
        out.prepend(QVariantMap {{u"text"_s, root ? QString() : baseName(*p)}, {u"path"_s, *p}});
    }
    return out;
}

QString FilePane::childPath(const QString &name) const
{
    return join(path(), name);
}

QString FilePane::cleanPath(const QString &raw) const
{
    QString p = raw.trimmed();
    if (p.size() > 1 && p.startsWith(u'"') && p.endsWith(u'"'))
        p = p.sliced(1, p.size() - 2);
    if (m_remote)
    {
        static const QRegularExpression many(u"/{2,}"_s);
        p = (u'/' + p).replace(many, u"/"_s);
        return p.size() > 1 && p.endsWith(u'/') ? p.chopped(1) : p;
    }
    p.replace(u'/', u'\\');
    static const QRegularExpression drive(u"^[a-zA-Z]:?\\\\?$"_s);
    if (drive.match(p).hasMatch())
        return QString(p.at(0).toUpper()) + u":\\"_s;
    while (p.size() > 1 && p.endsWith(u'\\'))
        p.chop(1);
    return p;
}

// ---------- Loading ----------

QList<FilePane::Entry> FilePane::parse(const QVariantList &list) const
{
    QList<Entry> out;
    out.reserve(list.size());
    for (const QVariant &v : list)
    {
        const QVariantMap m = v.toMap();
        Entry e;
        e.name = m.value(u"name"_s).toString();
        e.kind = m.value(u"kind"_s).toString();
        e.category = categoryOf(e.name, e.kind);
        const auto number = [&m](const QString &key)
        {
            const QVariant n = m.value(key);
            return n.isNull() ? -1.0 : n.toDouble();
        };
        e.size = e.kind == u"dir" ? -1 : number(u"size"_s);
        e.modified = number(u"modified"_s);
        e.hidden = m.value(u"hidden"_s).toBool();
        if (const QVariant mode = m.value(u"perms"_s); !mode.isNull())
            e.perms = rightsText(mode.toUInt());
        e.owner = m.value(u"owner"_s).toString();
        e.rough = m.value(u"rough"_s).toInt();
        out.append(std::move(e));
    }
    return out;
}

void FilePane::fetch(const QString &path, std::function<void(const QString &, const QList<Entry> &, const QString &)> done)
{
    if (!m_remote && path.isEmpty())
    {
        Core::instance()->request(u"drives"_s, {}, this, [done](const QJsonValue &result, const QJsonObject &)
        {
            QList<Entry> drives;
            for (const QJsonValue &d : result.toArray())
                drives.append({.name = d.toString(), .kind = u"drive"_s, .category = u"drive"_s});
            done(QString(), drives, QString());
        });
        return;
    }
    Core::instance()->request(m_remote ? u"remote_list"_s : u"local_list"_s, {{u"path"_s, path}, {u"tab"_s, m_tab}}, this
        , [this, done](const QJsonValue &result, const QJsonObject &error)
    {
        done(result[u"path"_s].toString(), parse(result[u"entries"_s].toArray().toVariantList()), error.value(u"message"_s).toString());
    });
}

void FilePane::setLoading(bool on)
{
    if (m_loading == on)
        return;
    m_loading = on;
    emit loadingChanged();
}

void FilePane::setNotice(const QString &text)
{
    if (m_notice == text)
        return;
    m_notice = text;
    emit noticeChanged();
}

void FilePane::open(const QString &path)
{
    go(path, Push);
}

void FilePane::up()
{
    if (!m_path)
        return;
    if (const auto p = parentOf(*m_path))
        go(*p, Push);
}

void FilePane::back()
{
    if (canGoBack())
        go(m_back.constLast(), Back);
}

void FilePane::forward()
{
    if (canGoForward())
        go(m_forward.constLast(), Forward);
}

void FilePane::go(const QString &path, History history)
{
    const int token = ++m_token;
    setLoading(true);
    setNotice({});
    fetch(path, [this, token, history](const QString &at, const QList<Entry> &entries, const QString &error)
    {
        if (token != m_token)
            return;
        setLoading(false);
        if (!error.isEmpty())
            return setNotice(error);
        land(at, entries, history);
    });
}

void FilePane::land(const QString &path, QList<Entry> entries, History history)
{
    const QString old = this->path();
    const bool had = ready();
    const bool same = had && old == path;
    const auto deeper = [this](const QString &a, const QString &b)
    {
        return a != b && b.startsWith(a) && (a.isEmpty() || a.endsWith(m_remote ? u'/' : u'\\') || b.at(a.size()) == (m_remote ? u'/' : u'\\'));
    };
    const int direction = !had || same ? 0 : deeper(old, path) ? 1 : deeper(path, old) ? -1 : 0;

    // Left a folder: the cursor stays on it
    QString from;
    if (direction < 0)
    {
        for (std::optional<QString> p = old; p && *p != path; p = parentOf(*p))
            from = *p;
        if (!from.isEmpty() && !path.isEmpty())
            from = baseName(from);
    }
    if (had && !same)
    {
        if (history == Push)
        {
            m_back.append(old);
            m_forward.clear();
        }
        else if (history == Back)
        {
            m_back.removeLast();
            m_forward.append(old);
        }
        else
        {
            m_forward.removeLast();
            m_back.append(old);
        }
        while (m_back.size() > 50)
            m_back.removeFirst();
    }
    m_path = path;
    m_all = std::move(entries);
    m_selected = from.isEmpty() ? QSet<QString>() : QSet<QString> {from};
    m_current = m_anchor = from;
    m_fresh.clear();
    compare();
    if (!m_filter.isEmpty())
    {
        m_filter.clear();
        emit filterChanged();
    }
    beginResetModel();
    m_rows = arranged();
    endResetModel();
    emit pathChanged();
    emit countChanged();
    emit selectionChanged();
    emit listed();
    emit navigated(direction);
}

void FilePane::present(const QString &path, const QVariantList &entries)
{
    ++m_token;
    m_path.reset();
    m_back.clear();
    m_forward.clear();
    setLoading(false);
    setNotice({});
    land(path, parse(entries), Push);
}

void FilePane::reset()
{
    ++m_token;
    m_path.reset();
    m_back.clear();
    m_forward.clear();
    m_all.clear();
    m_selected.clear();
    m_current.clear();
    m_anchor.clear();
    m_fresh.clear();
    setJob({});
    beginResetModel();
    m_rows.clear();
    endResetModel();
    setLoading(false);
    setNotice({});
    emit pathChanged();
    emit countChanged();
    emit selectionChanged();
    emit listed();
}

void FilePane::refresh(const QStringList &fresh)
{
    if (!m_path)
        return;
    const int token = m_token;
    const QString at = *m_path;
    fetch(at, [this, token, at, fresh](const QString &, const QList<Entry> &entries, const QString &error)
    {
        if (token != m_token || !m_path || *m_path != at)
            return;
        if (!error.isEmpty())
            return setNotice(error);
        m_all = entries;
        m_fresh = QSet<QString>(fresh.cbegin(), fresh.cend());
        compare();
        rebuild(true);
        emit listed();
    });
}

// ---------- The rows and their order ----------

QList<FilePane::Entry> FilePane::arranged() const
{
    const QString q = m_filter.trimmed();
    // "*.jpg" is a mask, anything else is a part of the name
    const bool mask = q.contains(u'*') || q.contains(u'?');
    const QRegularExpression wanted = mask ? maskOf(q) : QRegularExpression();
    // a mask ending in "/" is about folders only, as in the core
    QList<QRegularExpression> skip;
    QList<QRegularExpression> skipFolders;
    for (const QString &m : m_skip)
        (m.endsWith(u'/') ? skipFolders : skip).append(maskOf(m.endsWith(u'/') ? m.chopped(1) : m));
    struct Keyed
    {
        const Entry *entry;
        QByteArray key;
    };
    std::vector<Keyed> list;
    list.reserve(size_t(m_all.size()));
    for (const Entry &e : m_all)
    {
        if ((e.hidden && !m_showHidden) || (m_hideSame && e.mark == u"same") || matches(e.name, skip)
            || (e.kind == u"dir" && matches(e.name, skipFolders)))
            continue;
        if (q.isEmpty() || (mask ? wanted.match(e.name).hasMatch() : e.name.contains(q, Qt::CaseInsensitive)))
            list.push_back({&e, nameKey(e.name)});
    }
    const int by = m_sortKey == u"size" ? 1 : m_sortKey == u"modified" ? 2 : 0;
    const auto word = [this](const Entry *e)
    {
        return m_sortKey == u"type" ? e->name.section(u'.', e->name.contains(u'.') ? -1 : 1).toLower()
            : m_sortKey == u"perms" ? e->perms : m_sortKey == u"owner" ? e->owner : QString();
    };
    std::stable_sort(list.begin(), list.end(), [by, word, this](const Keyed &a, const Keyed &b)
    {
        // folders always come first
        const bool da = a.entry->kind != u"file" && a.entry->kind != u"link";
        const bool db = b.entry->kind != u"file" && b.entry->kind != u"link";
        if (da != db)
            return da;
        if (by)
        {
            const double x = by == 1 ? a.entry->size : a.entry->modified;
            const double y = by == 1 ? b.entry->size : b.entry->modified;
            if (x != y)
                return m_descending ? x > y : x < y;
        }
        else if (const int w = word(a.entry).compare(word(b.entry)); w != 0)
            return m_descending ? w > 0 : w < 0;
        const int c = a.key.compare(b.key);
        return m_descending ? c > 0 : c < 0;
    });
    QList<Entry> out;
    out.reserve(qsizetype(list.size()));
    for (const Keyed &k : list)
        out.append(*k.entry);
    return out;
}

void FilePane::rebuild(bool animated)
{
    QList<Entry> next = arranged();
    QSet<QString> names;
    names.reserve(next.size());
    for (const Entry &e : next)
        names.insert(e.name);

    bool done = false;
    if (animated && !m_rows.isEmpty() && !next.isEmpty())
    {
        // How many rows are to be touched; when there are many, it is better to replace the list
        int changes = 0;
        QSet<QString> had;
        for (const Entry &e : std::as_const(m_rows))
        {
            had.insert(e.name);
            changes += !names.contains(e.name);
        }
        for (const Entry &e : std::as_const(next))
            changes += !had.contains(e.name);
        if (changes <= ANIMATED_CHANGES && next.size() <= 2000)
        {
            for (qsizetype i = m_rows.size() - 1; i >= 0; --i)
            {
                if (names.contains(m_rows.at(i).name))
                    continue;
                beginRemoveRows({}, int(i), int(i));
                m_rows.removeAt(i);
                endRemoveRows();
            }
            int moves = 0;
            for (qsizetype i = 0; i < next.size(); ++i)
            {
                const Entry &e = next.at(i);
                if (i < m_rows.size() && m_rows.at(i).name == e.name)
                {
                    m_rows[i] = e;
                    continue;
                }
                qsizetype at = -1;
                if (had.contains(e.name))
                {
                    for (qsizetype k = i + 1; k < m_rows.size() && at < 0; ++k)
                    {
                        if (m_rows.at(k).name == e.name)
                            at = k;
                    }
                }
                if (at < 0)
                {
                    beginInsertRows({}, int(i), int(i));
                    m_rows.insert(i, e);
                    endInsertRows();
                }
                else if (++moves > ANIMATED_CHANGES)
                    break;
                else
                {
                    beginMoveRows({}, int(at), int(at), {}, int(i));
                    m_rows.move(at, i);
                    endMoveRows();
                    m_rows[i] = e;
                }
            }
            done = m_rows.size() == next.size() && moves <= ANIMATED_CHANGES;
        }
    }
    if (done)
        emit dataChanged(index(0), index(int(m_rows.size()) - 1));
    else
    {
        beginResetModel();
        m_rows = std::move(next);
        endResetModel();
    }
    m_selected.intersect(names);
    if (!names.contains(m_current))
        m_current.clear();
    if (!names.contains(m_anchor))
        m_anchor = m_current;
    emit countChanged();
    emit selectionChanged();
}

void FilePane::sortBy(const QString &key)
{
    if (m_sortKey == key)
        m_descending = !m_descending;
    else
    {
        m_sortKey = key;
        m_descending = key == u"size" || key == u"modified";
    }
    emit sortChanged();
    rebuild(true);
}

void FilePane::setFilter(const QString &filter)
{
    if (m_filter == filter)
        return;
    m_filter = filter;
    emit filterChanged();
    rebuild(false);
}

void FilePane::setShowHidden(bool on)
{
    if (m_showHidden == on)
        return;
    m_showHidden = on;
    emit showHiddenChanged();
    if (m_path)
        rebuild(true);
}


int FilePane::rowOf(const QString &name) const
{
    if (name.isEmpty())
        return -1;
    for (qsizetype i = 0; i < m_rows.size(); ++i)
    {
        if (m_rows.at(i).name == name)
            return int(i);
    }
    return -1;
}

int FilePane::rowForPrefix(const QString &prefix, int from) const
{
    const int n = int(m_rows.size());
    for (int k = 0; k < n; ++k)
    {
        const int row = (std::max(0, from) + k) % n;
        if (m_rows.at(row).name.startsWith(prefix, Qt::CaseInsensitive))
            return row;
    }
    return -1;
}

double FilePane::selectedSize() const
{
    double sum = 0;
    for (const Entry &e : m_rows)
    {
        if (e.size > 0 && m_selected.contains(e.name))
            sum += e.size;
    }
    return sum;
}

void FilePane::selectionTouched()
{
    if (!m_rows.isEmpty())
        emit dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emit selectionChanged();
}

void FilePane::select(int row, int mode)
{
    if (row < 0 || row >= m_rows.size())
        return;
    const QString name = m_rows.at(row).name;
    if (mode == Range)
    {
        const int from = std::max(0, rowOf(m_anchor.isEmpty() ? name : m_anchor));
        m_selected.clear();
        for (int i = std::min(from, row); i <= std::max(from, row); ++i)
            m_selected.insert(m_rows.at(i).name);
        if (m_anchor.isEmpty())
            m_anchor = name;
    }
    else
    {
        if (mode == One)
            m_selected = {name};
        else if (!m_selected.remove(name))
            m_selected.insert(name);
        m_anchor = name;
    }
    m_current = name;
    selectionTouched();
}

void FilePane::moveCurrent(int delta, bool range)
{
    if (m_rows.isEmpty())
        return;
    const int last = int(m_rows.size()) - 1;
    const int at = currentRow();
    const int next = at < 0 ? (delta > 0 ? 0 : last) : std::clamp(at + delta, 0, last);
    select(next, range ? Range : One);
}

void FilePane::selectAll()
{
    for (const Entry &e : std::as_const(m_rows))
        m_selected.insert(e.name);
    selectionTouched();
}

void FilePane::clearSelection()
{
    if (m_selected.isEmpty())
        return;
    m_selected.clear();
    selectionTouched();
}

bool FilePane::isSelected(int row) const
{
    return row >= 0 && row < m_rows.size() && m_selected.contains(m_rows.at(row).name);
}

QVariantMap FilePane::itemAt(int row) const
{
    if (row < 0 || row >= m_rows.size())
        return {};
    const Entry &e = m_rows.at(row);
    QVariantMap out {{u"name"_s, e.name}, {u"kind"_s, e.kind}, {u"category"_s, e.category}, {u"path"_s, join(path(), e.name)}};
    // the core expects whole numbers or null
    out.insert(u"size"_s, e.size < 0 ? QVariant::fromValue(nullptr) : QVariant(qint64(e.size)));
    out.insert(u"modified"_s, e.modified < 0 ? QVariant::fromValue(nullptr) : QVariant(qint64(e.modified)));
    out.insert(u"perms"_s, e.perms);
    out.insert(u"owner"_s, e.owner);
    return out;
}

QVariantList FilePane::selectedItems() const
{
    QVariantList out;
    for (int i = 0; i < m_rows.size(); ++i)
    {
        if (m_selected.contains(m_rows.at(i).name))
            out.append(itemAt(i));
    }
    return out;
}

void FilePane::invertSelection()
{
    QSet<QString> next;
    for (const Entry &e : std::as_const(m_rows))
    {
        if (!m_selected.contains(e.name))
            next.insert(e.name);
    }
    m_selected = next;
    selectionTouched();
}

void FilePane::selectDifferent()
{
    m_selected.clear();
    for (const Entry &e : std::as_const(m_rows))
    {
        if (e.mark == u"only" || e.mark == u"newer" || e.mark == u"differs")
            m_selected.insert(e.name);
    }
    selectionTouched();
}

QStringList FilePane::folders() const
{
    QStringList out;
    for (const Entry &e : m_all)
    {
        if ((e.kind == u"dir" || e.kind == u"drive") && (m_showHidden || !e.hidden))
            out.append(e.name);
    }
    return out;
}

void FilePane::setSkip(const QStringList &masks)
{
    if (m_skip == masks)
        return;
    m_skip = masks;
    emit skipChanged();
    rebuild(true);
}

// ---------- Comparison ----------

void FilePane::setPeer(FilePane *peer)
{
    if (m_peer == peer)
        return;
    disconnect(m_peerListed);
    m_peer = peer;
    if (peer)
    {
        m_peerListed = connect(peer, &FilePane::listed, this, [this]
        {
            if (m_compare.isEmpty())
                return;
            compare();
            rebuild(true);
        });
    }
    emit compareChanged();
}

void FilePane::setCompareMode(const QString &mode)
{
    if (m_compare == mode)
        return;
    m_compare = mode;
    compare();
    rebuild(true);
    emit compareChanged();
}

void FilePane::setHideSame(bool on)
{
    if (m_hideSame == on)
        return;
    m_hideSame = on;
    rebuild(true);
    emit compareChanged();
}

void FilePane::compare()
{
    const bool on = !m_compare.isEmpty() && m_peer && m_peer->ready() && ready() && !m_peer->atDrives() && !atDrives();
    QHash<QString, const Entry *> there;
    if (on)
    {
        for (const Entry &e : std::as_const(m_peer->m_all))
            there.insert(e.name, &e);
    }
    for (Entry &e : m_all)
    {
        e.mark.clear();
        if (!on)
            continue;
        const Entry *o = there.value(e.name);
        if (!o)
            e.mark = u"only"_s;
        else if (e.kind != u"file" || o->kind != u"file")
            continue; // folders on both sides: what is in them is not known here
        else if (m_compare == u"date" && e.modified >= 0 && o->modified >= 0)
        {
            // servers often give the time to the minute, or only the day
            const int rough = std::max(e.rough, o->rough);
            const double grain = rough == 2 ? 86'400'000 : rough == 1 ? 60'000 : 2'000;
            const double d = e.modified - o->modified;
            e.mark = std::abs(d) < grain ? (e.size == o->size ? u"same"_s : u"differs"_s) : d > 0 ? u"newer"_s : u"older"_s;
        }
        else
            e.mark = e.size == o->size ? u"same"_s : u"differs"_s;
    }
}

// ---------- Actions ----------

void FilePane::setJob(const QVariantMap &job)
{
    if (m_job == job)
        return;
    m_job = job;
    emit jobChanged();
}

void FilePane::startJob(const QString &kind, const QString &command, QJsonObject args)
{
    const int task = Core::instance()->newTask();
    args.insert(u"tab"_s, m_tab);
    args.insert(u"task"_s, task);
    setNotice({});
    setJob({{u"id"_s, task}, {u"kind"_s, kind}, {u"done"_s, 0}, {u"name"_s, QString()}});
    Core::instance()->request(command, args, this, [this, task](const QJsonValue &, const QJsonObject &error)
    {
        if (m_job.value(u"id"_s).toInt() == task)
            setJob({});
        if (!error.isEmpty() && error.value(u"kind"_s).toString() != u"cancelled")
            setNotice(error.value(u"message"_s).toString());
        refresh();
    });
}

void FilePane::stopJob()
{
    if (!m_job.isEmpty())
        Core::instance()->request(u"stop"_s, {{u"id"_s, m_job.value(u"id"_s).toInt()}}, nullptr, {});
}

void FilePane::setRights(int mode, const QString &inside)
{
    startJob(u"rights"_s, u"remote_chmod"_s, {{u"items"_s, coreItems(selectedItems())}, {u"mode"_s, mode}, {u"inside"_s, inside}});
}

void FilePane::moveInto(const QVariantList &items, const QString &dest)
{
    if (items.isEmpty())
        return;
    QJsonObject args {{u"tab"_s, m_tab}, {u"dest"_s, dest}};
    if (m_remote)
        args.insert(u"items"_s, coreItems(items));
    else
        args.insert(u"paths"_s, pathsOf(items));
    setNotice({});
    Core::instance()->request(m_remote ? u"remote_move"_s : u"local_move"_s, args, this, [this](const QJsonValue &, const QJsonObject &error)
    {
        if (!error.isEmpty())
            setNotice(error.value(u"message"_s).toString());
        refresh();
    });
}

void FilePane::create(bool folder)
{
    if (!m_path || atDrives())
        return;
    QSet<QString> taken;
    for (const Entry &e : std::as_const(m_all))
        taken.insert(e.name.toLower());
    const QString first = folder ? tr("New folder") : tr("New file.txt");
    QString name = first;
    for (int i = 2; taken.contains(name.toLower()); ++i)
        name = folder ? u"%1 (%2)"_s.arg(first).arg(i) : u"%1 (%2).txt"_s.arg(first.chopped(4)).arg(i);
    const int token = m_token;
    const QString command = (m_remote ? u"remote_"_s : u"local_"_s) + (folder ? u"mkdir"_s : u"touch"_s);
    Core::instance()->request(command, {{u"tab"_s, m_tab}, {u"dir"_s, *m_path}, {u"name"_s, name}}, this
        , [this, name, token](const QJsonValue &, const QJsonObject &error)
    {
        if (!error.isEmpty())
            return setNotice(error.value(u"message"_s).toString());
        if (token != m_token)
            return;
        fetch(path(), [this, name, token](const QString &, const QList<Entry> &entries, const QString &failed)
        {
            if (token != m_token || !failed.isEmpty())
                return;
            m_all = entries;
            compare();
            if (!m_filter.isEmpty())
            {
                m_filter.clear();
                emit filterChanged();
            }
            rebuild(true);
            emit listed();
            if (const int row = rowOf(name); row >= 0)
            {
                select(row, One);
                emit renameRequested(row);
            }
        });
    });
}

void FilePane::rename(int row, const QString &to)
{
    if (row < 0 || row >= m_rows.size() || !m_path)
        return;
    const QString from = m_rows.at(row).name;
    const QString name = to.trimmed();
    if (name.isEmpty() || name == from)
        return;
    if (m_remote && name.contains(u'/'))
        return setNotice(tr("A name cannot contain “/”"));
    const int token = m_token;
    Core::instance()->request(m_remote ? u"remote_rename"_s : u"local_rename"_s
        , {{u"tab"_s, m_tab}, {u"dir"_s, *m_path}, {u"from"_s, from}, {u"to"_s, name}}, this
        , [this, name, from, token](const QJsonValue &, const QJsonObject &error)
    {
        if (!error.isEmpty())
            return setNotice(error.value(u"message"_s).toString());
        if (token != m_token)
            return;
        setNotice({});
        // The name changes in place, the refresh puts it where it belongs
        for (QList<Entry> *list : {&m_all, &m_rows})
        {
            for (Entry &e : *list)
            {
                if (e.name == from)
                {
                    e.name = name;
                    e.category = categoryOf(name, e.kind);
                }
            }
        }
        m_selected = {name};
        m_current = m_anchor = name;
        refresh();
    });
}

void FilePane::removeSelected()
{
    const QVariantList items = selectedItems();
    if (items.isEmpty() || !m_path || atDrives())
        return;
    if (m_remote)
        return startJob(u"delete"_s, u"remote_delete"_s, {{u"items"_s, coreItems(items)}});
    setLoading(true);
    setNotice({});
    const int token = m_token;
    Core::instance()->request(u"local_delete"_s, {{u"paths"_s, pathsOf(items)}}, this, [this, token](const QJsonValue &, const QJsonObject &error)
    {
        if (token != m_token)
            return;
        setLoading(false);
        if (!error.isEmpty())
            setNotice(error.value(u"message"_s).toString());
        refresh();
    });
}

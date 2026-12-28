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
    // Больше стольких перестановок глазом не проследить: список меняется целиком
    constexpr int ANIMATED_CHANGES = 300;

    // Порядок имён как в Проводнике: числа по величине, латиница, затем кириллица. Ключ берём у Windows сами:
    // QCollatorSortKey сравнивает его словами, а не байтами, и алфавиты перемешиваются.
    QByteArray nameKey(const QString &name)
    {
        constexpr DWORD flags = LCMAP_SORTKEY | LINGUISTIC_IGNORECASE | SORT_DIGITSASNUMBERS;
        const auto *text = reinterpret_cast<const wchar_t *>(name.utf16());
        const int size = LCMapStringEx(L"ru-RU", flags, text, int(name.size()), nullptr, 0, nullptr, nullptr, 0);
        QByteArray key(size, Qt::Uninitialized);
        LCMapStringEx(L"ru-RU", flags, text, int(name.size()), reinterpret_cast<wchar_t *>(key.data()), size, nullptr, nullptr, 0);
        return key;
    }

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
    case HiddenRole: return e.hidden;
    case SelectedRole: return m_selected.contains(e.name);
    case FreshRole: return m_fresh.contains(e.name);
    case TransferRole: return m_transferring.contains(e.name);
    default: return {};
    }
}

QHash<int, QByteArray> FilePane::roleNames() const
{
    return {{NameRole, "name"}, {KindRole, "kind"}, {CategoryRole, "category"}, {SizeRole, "size"}
        , {ModifiedRole, "modified"}, {HiddenRole, "isHidden"}, {SelectedRole, "selected"}, {FreshRole, "fresh"}
        , {TransferRole, "transferring"}};
}

// ---------- Пути. Локальный "" — список дисков ----------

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

// ---------- Загрузка ----------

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
    Core::instance()->request(m_remote ? u"remote_list"_s : u"local_list"_s, {{u"path"_s, path}}, this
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

    // Вышли из папки — курсор остаётся на ней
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
    m_transferring.clear();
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
    m_transferring.clear();
    beginResetModel();
    m_rows.clear();
    endResetModel();
    setLoading(false);
    setNotice({});
    emit pathChanged();
    emit countChanged();
    emit selectionChanged();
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
        rebuild(true);
    });
}

// ---------- Порядок строк ----------

QList<FilePane::Entry> FilePane::arranged() const
{
    const QString q = m_filter.trimmed();
    struct Keyed
    {
        const Entry *entry;
        QByteArray key;
    };
    std::vector<Keyed> list;
    list.reserve(size_t(m_all.size()));
    for (const Entry &e : m_all)
    {
        if ((m_showHidden || !e.hidden) && (q.isEmpty() || e.name.contains(q, Qt::CaseInsensitive)))
            list.push_back({&e, nameKey(e.name)});
    }
    const int by = m_sortKey == u"size" ? 1 : m_sortKey == u"modified" ? 2 : 0;
    std::stable_sort(list.begin(), list.end(), [by, this](const Keyed &a, const Keyed &b)
    {
        // папки всегда сверху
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
        // Сколько строк придётся тронуть; если много — проще и честнее заменить список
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
        m_descending = key != u"name";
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

// ---------- Выделение ----------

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
    // ядро ждёт целые числа или null
    out.insert(u"size"_s, e.size < 0 ? QVariant::fromValue(nullptr) : QVariant(qint64(e.size)));
    out.insert(u"modified"_s, e.modified < 0 ? QVariant::fromValue(nullptr) : QVariant(qint64(e.modified)));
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

void FilePane::setTransferring(const QStringList &names)
{
    const QSet<QString> next(names.cbegin(), names.cend());
    if (next == m_transferring)
        return;
    m_transferring = next;
    if (!m_rows.isEmpty())
        emit dataChanged(index(0), index(int(m_rows.size()) - 1), {TransferRole});
}

// ---------- Действия ----------

void FilePane::createFolder()
{
    if (!m_path || atDrives())
        return;
    QSet<QString> taken;
    for (const Entry &e : std::as_const(m_all))
        taken.insert(e.name.toLower());
    QString name = u"Новая папка"_s;
    for (int i = 2; taken.contains(name.toLower()); ++i)
        name = u"Новая папка (%1)"_s.arg(i);
    const int token = m_token;
    Core::instance()->request(m_remote ? u"remote_mkdir"_s : u"local_mkdir"_s, {{u"dir"_s, *m_path}, {u"name"_s, name}}, this
        , [this, name, token](const QJsonValue &, const QJsonObject &error)
    {
        if (!error.isEmpty())
            return setNotice(u"Не удалось создать папку. "_s + error.value(u"message"_s).toString());
        if (token != m_token)
            return;
        fetch(path(), [this, name, token](const QString &, const QList<Entry> &entries, const QString &failed)
        {
            if (token != m_token || !failed.isEmpty())
                return;
            m_all = entries;
            if (!m_filter.isEmpty())
            {
                m_filter.clear();
                emit filterChanged();
            }
            rebuild(true);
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
        return setNotice(u"В имени нельзя использовать «/»"_s);
    const int token = m_token;
    Core::instance()->request(m_remote ? u"remote_rename"_s : u"local_rename"_s
        , {{u"dir"_s, *m_path}, {u"from"_s, from}, {u"to"_s, name}}, this
        , [this, name, from, token](const QJsonValue &, const QJsonObject &error)
    {
        if (!error.isEmpty())
            return setNotice(u"Не удалось переименовать. "_s + error.value(u"message"_s).toString());
        if (token != m_token)
            return;
        setNotice({});
        // Имя меняется на месте, а порядок поправит обновление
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
    QJsonObject args;
    if (m_remote)
        args.insert(u"items"_s, QJsonArray::fromVariantList(items));
    else
    {
        QJsonArray paths;
        for (const QVariant &i : items)
            paths.append(i.toMap().value(u"path"_s).toString());
        args.insert(u"paths"_s, paths);
    }
    const int token = m_token;
    setLoading(true);
    setNotice({});
    Core::instance()->request(m_remote ? u"remote_delete"_s : u"local_delete"_s, args, this
        , [this, token](const QJsonValue &, const QJsonObject &error)
    {
        if (token != m_token)
            return;
        setLoading(false);
        if (!error.isEmpty())
            setNotice(error.value(u"message"_s).toString());
        refresh();
    });
}

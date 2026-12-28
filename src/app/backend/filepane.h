#pragma once

#include <QAbstractListModel>
#include <QJsonObject>
#include <QPointer>
#include <QSet>
#include <QStringList>
#include <QtQmlIntegration/qqmlintegration.h>

#include <functional>
#include <optional>

// One file pane: a folder on this computer or on a server. It asks the core for listings and keeps the
// history, the order, the filters, the selection and the comparison with the other pane. A refresh of the
// same folder changes the rows one by one, so that the list can show what came and what went; going to
// another folder replaces everything at once.
class FilePane : public QAbstractListModel
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(FilePane)
    QML_ELEMENT

    // a pane of a server: commands go there and not to the disk; set once when it is made
    Q_PROPERTY(bool remote MEMBER m_remote NOTIFY remoteChanged FINAL)
    // the tab whose connection a server pane uses
    Q_PROPERTY(int tab MEMBER m_tab NOTIFY remoteChanged FINAL)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged FINAL)
    // [{text, path}] from the root to the current folder
    Q_PROPERTY(QVariantList crumbs READ crumbs NOTIFY pathChanged FINAL)
    // a folder has been opened (on a server: after connecting)
    Q_PROPERTY(bool ready READ ready NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged FINAL)
    Q_PROPERTY(QString notice MEMBER m_notice NOTIFY noticeChanged FINAL)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY pathChanged FINAL)
    // the list of drives: nothing can be put there
    Q_PROPERTY(bool atDrives READ atDrives NOTIFY pathChanged FINAL)
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY sortChanged FINAL)
    Q_PROPERTY(bool sortDescending READ sortDescending NOTIFY sortChanged FINAL)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged FINAL)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged FINAL)
    // names that are not shown and not transferred: "*.bak"
    Q_PROPERTY(QStringList skip READ skip WRITE setSkip NOTIFY skipChanged FINAL)
    // the comparison with the pane next to it: "" (off), "size" or "date"
    Q_PROPERTY(FilePane *peer READ peer WRITE setPeer NOTIFY compareChanged FINAL)
    Q_PROPERTY(QString compareMode READ compareMode WRITE setCompareMode NOTIFY compareChanged FINAL)
    Q_PROPERTY(bool hideSame READ hideSame WRITE setHideSame NOTIFY compareChanged FINAL)
    // a long job on the server: {id, kind: "delete" | "rights", done, name}; {} when there is none
    Q_PROPERTY(QVariantMap job READ job NOTIFY jobChanged FINAL)
    Q_PROPERTY(int currentRow READ currentRow NOTIFY selectionChanged FINAL)
    Q_PROPERTY(int count READ rowCountNow NOTIFY countChanged FINAL)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY countChanged FINAL)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged FINAL)
    Q_PROPERTY(double selectedSize READ selectedSize NOTIFY selectionChanged FINAL)

public:
    enum Role
    {
        NameRole = Qt::UserRole + 1,
        KindRole, // "dir" | "file" | "link" | "drive"
        CategoryRole, // icon and colour of the tile
        SizeRole, // bytes or -1
        ModifiedRole, // ms or -1
        PermsRole, // "rwxr-xr-x" or ""
        OwnerRole,
        HiddenRole,
        SelectedRole,
        FreshRole, // has just arrived with a transfer
        MarkRole // "only" | "newer" | "older" | "differs" | "same" | "" when nothing is compared
    };
    Q_ENUM(Role)
    enum SelectMode { One, Toggle, Range };
    Q_ENUM(SelectMode)

    explicit FilePane(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path.value_or(QString()); }
    bool ready() const { return m_path.has_value(); }
    QVariantList crumbs() const;
    bool loading() const { return m_loading; }
    bool canGoBack() const { return !m_back.isEmpty(); }
    bool canGoForward() const { return !m_forward.isEmpty(); }
    bool canGoUp() const { return m_path && parentOf(*m_path).has_value(); }
    bool atDrives() const { return !m_remote && m_path && m_path->isEmpty(); }
    QString sortKey() const { return m_sortKey; }
    bool sortDescending() const { return m_descending; }
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool on);
    QStringList skip() const { return m_skip; }
    void setSkip(const QStringList &masks);
    FilePane *peer() const { return m_peer; }
    void setPeer(FilePane *peer);
    QString compareMode() const { return m_compare; }
    void setCompareMode(const QString &mode);
    bool hideSame() const { return m_hideSame; }
    void setHideSame(bool on);
    QVariantMap job() const { return m_job; }
    int tab() const { return m_tab; }
    bool isRemote() const { return m_remote; }
    // names of the folders in the current folder, in the order of the list
    QStringList folders() const;
    std::optional<QString> parentOf(const QString &path) const;
    QString join(const QString &dir, const QString &name) const;
    static QByteArray nameKey(const QString &name);

    int currentRow() const { return rowOf(m_current); }
    int rowCountNow() const { return int(m_rows.size()); }
    int totalCount() const { return int(m_all.size()); }
    int selectedCount() const { return int(m_selected.size()); }
    double selectedSize() const;

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void up();
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    // Reads the folder again and keeps the selection. `fresh`: names to light up as just arrived.
    Q_INVOKABLE void refresh(const QStringList &fresh = {});
    // The contents that came with the connection
    Q_INVOKABLE void present(const QString &path, const QVariantList &entries);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void sortBy(const QString &key);

    Q_INVOKABLE void select(int row, int mode);
    Q_INVOKABLE void moveCurrent(int delta, bool range);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void invertSelection();
    // Everything the comparison found to be new or changed here
    Q_INVOKABLE void selectDifferent();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool isSelected(int row) const;
    Q_INVOKABLE int rowOf(const QString &name) const;
    Q_INVOKABLE int rowForPrefix(const QString &prefix, int from) const;
    // {name, kind, category, path, size, modified, perms, owner}
    Q_INVOKABLE QVariantMap itemAt(int row) const;
    Q_INVOKABLE QVariantList selectedItems() const;

    Q_INVOKABLE void createFolder() { create(true); }
    Q_INVOKABLE void createFile() { create(false); }
    Q_INVOKABLE void rename(int row, const QString &to);
    // To the recycle bin from this computer, for good from a server
    Q_INVOKABLE void removeSelected();
    // Moves objects of this side into another folder of this side
    Q_INVOKABLE void moveInto(const QVariantList &items, const QString &dest);
    // inside: "" (only the selected), "all", "files" or "dirs"
    Q_INVOKABLE void setRights(int mode, const QString &inside);
    Q_INVOKABLE void stopJob();

    Q_INVOKABLE QString childPath(const QString &name) const;
    // Brings a typed path into its usual form
    Q_INVOKABLE QString cleanPath(const QString &raw) const;

signals:
    void remoteChanged();
    void pathChanged();
    void loadingChanged();
    void noticeChanged();
    void sortChanged();
    void filterChanged();
    void showHiddenChanged();
    void skipChanged();
    void compareChanged();
    void jobChanged();
    // new contents, whether of the same folder or another one
    void listed();
    void countChanged();
    void selectionChanged();
    // 1: deeper, -1: outwards, 0: some other place
    void navigated(int direction);
    void renameRequested(int row);

private:
    struct Entry
    {
        QString name;
        QString kind;
        QString category;
        double size = -1;
        double modified = -1;
        QString perms;
        QString owner;
        QString mark;
        int rough = 0; // the time is known to the second (0), the minute (1) or the day (2)
        bool hidden = false;
        bool operator==(const Entry &) const = default;
    };
    enum History { Push, Back, Forward };

    void go(const QString &path, History history);
    void land(const QString &path, QList<Entry> entries, History history);
    QList<Entry> parse(const QVariantList &list) const;
    QList<Entry> arranged() const;
    void rebuild(bool animated);
    void setLoading(bool on);
    void setNotice(const QString &text);
    void selectionTouched();
    void create(bool folder);
    void compare();
    void startJob(const QString &kind, const QString &command, QJsonObject args);
    void setJob(const QVariantMap &job);
    void fetch(const QString &path, std::function<void(const QString &, const QList<Entry> &, const QString &error)> done);

    bool m_remote = false;
    int m_tab = 0;
    std::optional<QString> m_path;
    QList<Entry> m_all;
    QList<Entry> m_rows;
    QStringList m_back;
    QStringList m_forward;
    QString m_sortKey = QStringLiteral("name");
    bool m_descending = false;
    QString m_filter;
    bool m_showHidden = false;
    QString m_notice;
    bool m_loading = false;
    int m_token = 0;
    QSet<QString> m_selected;
    QSet<QString> m_fresh;
    QStringList m_skip;
    QPointer<FilePane> m_peer;
    QMetaObject::Connection m_peerListed;
    QString m_compare;
    bool m_hideSame = false;
    QVariantMap m_job;
    QString m_current;
    QString m_anchor;
};

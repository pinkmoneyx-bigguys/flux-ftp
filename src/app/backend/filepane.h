#pragma once

#include <QAbstractListModel>
#include <QSet>
#include <QStringList>
#include <QtQmlIntegration/qqmlintegration.h>

#include <functional>
#include <optional>

// Одна панель файлов: папка на ПК или на сервере. Сама ходит за списками в ядро, держит историю,
// сортировку, фильтр и выделение. Обновление той же папки меняет строки по одной, чтобы список мог
// показать, что появилось и что исчезло; переход в другую папку заменяет всё сразу.
class FilePane : public QAbstractListModel
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(FilePane)
    QML_ELEMENT

    // панель сервера: команды уходят на сервер, а не на диск; задаётся один раз при создании
    Q_PROPERTY(bool remote MEMBER m_remote NOTIFY remoteChanged FINAL)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged FINAL)
    // [{text, path}] от корня до текущей папки
    Q_PROPERTY(QVariantList crumbs READ crumbs NOTIFY pathChanged FINAL)
    // папка открыта хотя бы раз (у сервера — после подключения)
    Q_PROPERTY(bool ready READ ready NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged FINAL)
    Q_PROPERTY(QString notice MEMBER m_notice NOTIFY noticeChanged FINAL)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY pathChanged FINAL)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY pathChanged FINAL)
    // список дисков: сюда нельзя ничего положить
    Q_PROPERTY(bool atDrives READ atDrives NOTIFY pathChanged FINAL)
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY sortChanged FINAL)
    Q_PROPERTY(bool sortDescending READ sortDescending NOTIFY sortChanged FINAL)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged FINAL)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged FINAL)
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
        CategoryRole, // значок и цвет плитки
        SizeRole, // байты или -1
        ModifiedRole, // мс или -1
        HiddenRole,
        SelectedRole,
        FreshRole, // только что приехал передачей
        TransferRole // сейчас участвует в передаче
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
    int currentRow() const { return rowOf(m_current); }
    int rowCountNow() const { return int(m_rows.size()); }
    int totalCount() const { return int(m_all.size()); }
    int selectedCount() const { return int(m_selected.size()); }
    double selectedSize() const;

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void up();
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    // Перечитывает папку, не сбивая выделение. `fresh` — имена, которые нужно подсветить как приехавшие.
    Q_INVOKABLE void refresh(const QStringList &fresh = {});
    // Содержимое, которое пришло вместе с подключением
    Q_INVOKABLE void present(const QString &path, const QVariantList &entries);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void sortBy(const QString &key);

    Q_INVOKABLE void select(int row, int mode);
    Q_INVOKABLE void moveCurrent(int delta, bool range);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool isSelected(int row) const;
    Q_INVOKABLE int rowOf(const QString &name) const;
    Q_INVOKABLE int rowForPrefix(const QString &prefix, int from) const;
    // {name, kind, path, size, modified}
    Q_INVOKABLE QVariantMap itemAt(int row) const;
    Q_INVOKABLE QVariantList selectedItems() const;
    // Имена, которые сейчас передаются из этой папки
    Q_INVOKABLE void setTransferring(const QStringList &names);

    Q_INVOKABLE void createFolder();
    Q_INVOKABLE void rename(int row, const QString &to);
    // С ПК — в корзину, с сервера — навсегда
    Q_INVOKABLE void removeSelected();

    Q_INVOKABLE QString childPath(const QString &name) const;
    // Приводит введённый вручную путь к обычному виду
    Q_INVOKABLE QString cleanPath(const QString &raw) const;

signals:
    void remoteChanged();
    void pathChanged();
    void loadingChanged();
    void noticeChanged();
    void sortChanged();
    void filterChanged();
    void showHiddenChanged();
    void countChanged();
    void selectionChanged();
    // 1 — вошли глубже, -1 — вышли наружу, 0 — другое место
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
    std::optional<QString> parentOf(const QString &path) const;
    QString join(const QString &dir, const QString &name) const;
    void fetch(const QString &path, std::function<void(const QString &, const QList<Entry> &, const QString &error)> done);

    bool m_remote = false;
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
    QSet<QString> m_transferring;
    QString m_current;
    QString m_anchor;
};

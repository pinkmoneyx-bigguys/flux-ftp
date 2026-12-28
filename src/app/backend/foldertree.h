#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QPointer>
#include <QtQmlIntegration/qqmlintegration.h>

#include <functional>

#include "filepane.h"

// The tree of folders above a pane, as a flat list with depths. It follows the pane: the way to the folder
// that is open there gets unfolded. What a listing of the pane shows is taken over without asking again.
class FolderTree : public QAbstractListModel
{
    Q_OBJECT
    Q_DISABLE_COPY_MOVE(FolderTree)
    QML_ELEMENT

    Q_PROPERTY(FilePane *pane READ pane WRITE setPane NOTIFY paneChanged FINAL)
    // the row of the folder open in the pane, or of the closest one that is shown; -1 for none
    Q_PROPERTY(int currentRow READ currentRow NOTIFY currentRowChanged FINAL)

public:
    enum Role
    {
        NameRole = Qt::UserRole + 1,
        PathRole,
        DepthRole,
        ExpandedRole,
        LeafRole // known to have no folders inside
    };

    explicit FolderTree(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    FilePane *pane() const { return m_pane; }
    void setPane(FilePane *pane);
    int currentRow() const { return m_current; }

    Q_INVOKABLE void toggle(int row);
    Q_INVOKABLE QString pathAt(int row) const;

signals:
    void paneChanged();
    void currentRowChanged();

private:
    struct Node
    {
        QString name;
        QString path;
        int depth = 0;
        bool expanded = false;
        bool leaf = false;
    };
    using Then = std::function<void()>;

    void follow();
    void walk(const QStringList &chain, int at, int token);
    void expand(int row, const Then &then = {});
    void collapse(int row);
    void setChildren(int row, const QStringList &names);
    void load(const QString &path, const std::function<void(const QStringList &)> &done);
    void setCurrent(int row);
    int rowOf(const QString &path) const;
    int endOf(int row) const; // the row after the last one inside

    QPointer<FilePane> m_pane;
    QList<Node> m_rows;
    QHash<QString, QStringList> m_known; // folder: names of the folders in it
    int m_current = -1;
    int m_token = 0;
};

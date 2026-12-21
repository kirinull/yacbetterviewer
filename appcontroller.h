#pragma once

#include <QImage>
#include <QJsonArray>
#include <QNetworkRequestFactory>
#include <QQmlEngine>
#include <QRestAccessManager>
#include <QHash>
#include <QSet>
#include <QStandardItemModel>
#include <QTimer>

class AppController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    enum ConnectionState {
        NotConnected,
        Connecting,
        Connected
    };
    Q_ENUM(ConnectionState)

    Q_PROPERTY(ConnectionState connectionState MEMBER m_connectionState NOTIFY connectionStateChanged FINAL)
    Q_PROPERTY(int selectedLibraryId MEMBER m_currentLibraryId NOTIFY currentLibraryIdChanged FINAL)
    Q_PROPERTY(QString selectedComicId MEMBER m_currentComicId NOTIFY currentComicIdChanged FINAL)
    Q_PROPERTY(bool selectedComicOpened MEMBER m_currentComicOpened NOTIFY currentComicOpenedChanged FINAL)
    Q_PROPERTY(QString lastErrorMessage MEMBER m_lastErrorMessage NOTIFY lastErrorMessageChanged FINAL)
    Q_PROPERTY(QStandardItemModel * librariesModel MEMBER m_librariesModel CONSTANT FINAL)
    Q_PROPERTY(QStandardItemModel * comicsModel MEMBER m_comicsModel CONSTANT FINAL)
    // 只包含「当前所在目录的子文件夹」，不再跨请求累积
    Q_PROPERTY(QStandardItemModel * foldersModel MEMBER m_foldersModel CONSTANT FINAL)
    // 当前目录路径（根 → … → 当前），QML 用它画面包屑
    Q_PROPERTY(QVariantList folderCrumbs READ folderCrumbs NOTIFY folderPathChanged FINAL)
    Q_PROPERTY(QString currentFolderName READ currentFolderName NOTIFY folderPathChanged FINAL)
    Q_PROPERTY(bool canGoUpFolder READ canGoUpFolder NOTIFY folderPathChanged FINAL)
    Q_PROPERTY(QString filterText MEMBER m_filterText NOTIFY filterTextChanged FINAL)
    Q_PROPERTY(int filteredCount MEMBER m_filteredCount NOTIFY filteredCountChanged FINAL)
    Q_PROPERTY(int totalComicCount MEMBER m_totalComicCount NOTIFY totalComicCountChanged FINAL)
    Q_PROPERTY(int sortMode MEMBER m_sortMode NOTIFY sortModeChanged FINAL)
    Q_PROPERTY(bool sortAscending MEMBER m_sortAscending NOTIFY sortAscendingChanged FINAL)
    Q_PROPERTY(bool showFinished MEMBER m_showFinished NOTIFY showFinishedChanged FINAL)
    Q_PROPERTY(int finishedCount MEMBER m_finishedCount NOTIFY finishedCountChanged FINAL)
    Q_PROPERTY(bool showFavorites MEMBER m_showFavorites NOTIFY showFavoritesChanged FINAL)
    Q_PROPERTY(int favoriteCount MEMBER m_favoriteCount NOTIFY favoriteCountChanged FINAL)
    Q_PROPERTY(QString authorFilter MEMBER m_authorFilter NOTIFY authorFilterChanged FINAL)
    // 当前 authorFilter 是社团还是作者（真 = 社团）。详情页点的是哪一行就按哪一行筛。
    Q_PROPERTY(bool authorFilterIsCircle MEMBER m_authorFilterIsCircle NOTIFY authorFilterChanged FINAL)
    Q_PROPERTY(QString currentAuthor READ currentAuthor NOTIFY currentComicIdChanged FINAL)
    Q_PROPERTY(QString currentCircle READ currentCircle NOTIFY currentComicIdChanged FINAL)
    // 列表滚动位置：从详情返回时用来回到原来那一行
    Q_PROPERTY(double gridScrollY READ gridScrollY WRITE setGridScrollY NOTIFY gridScrollYChanged FINAL)
    Q_PROPERTY(int gridFirstIndex READ gridFirstIndex WRITE setGridFirstIndex NOTIFY gridFirstIndexChanged FINAL)
    // 列表列数，1 到 4，用户可切，持久化
    Q_PROPERTY(int columnCount READ columnCount WRITE setColumnCount NOTIFY columnCountChanged FINAL)
    // 分页模式：默认关闭（无限流，一次装全部）
    Q_PROPERTY(bool pagedMode READ pagedMode WRITE setPagedMode NOTIFY pagedModeChanged FINAL)
    Q_PROPERTY(int pageSize READ pageSize WRITE setPageSize NOTIFY pageSizeChanged FINAL)
    Q_PROPERTY(int listPage READ listPage WRITE setListPage NOTIFY listPageChanged FINAL)
    Q_PROPERTY(int listPageCount READ listPageCount NOTIFY listPageCountChanged FINAL)
    // 进度一改就 +1，让 QML 里 savedProgress 的绑定能重算
    Q_PROPERTY(int progressRevision READ progressRevision NOTIFY progressChanged FINAL)

    // 排序方式，与 QML 下拉菜单的 index 对应
    enum SortMode {
        SortByAdded = 0,
        SortByName,
        SortByAuthor,
        SortBySize,
        SortByPages,
        SortRandom,
        SortByCircle
    };
    Q_ENUM(SortMode)

    AppController(QObject *parent = nullptr);

    Q_INVOKABLE void connectServer(QUrl serverBaseUrl);
    // 构建时注入的默认服务器地址，为空表示未配置
    Q_INVOKABLE QString defaultServerUrl() const;
    Q_INVOKABLE void updateLibraries();
    Q_INVOKABLE void updateComicsInFolder(QString folderId = QString());
    // 目录按「逐层进入」浏览：openFolder 进子目录，goToCrumb 跳到面包屑某一层，goUpFolder 上一级
    Q_INVOKABLE void openFolder(const QString &folderId, const QString &name);
    Q_INVOKABLE void goToCrumb(int index);
    Q_INVOKABLE void goUpFolder();
    Q_INVOKABLE void openComic();
    Q_INVOKABLE void closeComic();
    Q_INVOKABLE QString coverImageSource(QString comicHash);
    Q_INVOKABLE QModelIndex currentComicModelIndex();
    Q_INVOKABLE QString comicImageSource(int page);

    // 删除本子：调用电脑上的删除服务。文件不直接销毁，

    // 供 QQuickImageProvider 调用：同步取页图（带 X-Request-Id，命中缓存则直接读文件）。
    // QML 的 Image 走 Qt 全局网络栈，带不上请求头，只能绕到 C++ 这边取。
    QImage loadPageImage(int page);
    QString pageCachePath(int page) const;

    // 搜索筛选：在已拉取的列表上本地过滤
    Q_INVOKABLE void setFilter(const QString &text);

    // 排序：在本地对已拉取列表排序
    Q_INVOKABLE void setSort(int mode, bool ascending);
    Q_INVOKABLE void resort();
    // 点「随机洗牌」时换一批顺序；启动/刷新时用持久化 seed 重建
    Q_INVOKABLE void reshuffleRandom();

    // 已读归档：只写本地标记，不动磁盘上的文件
    Q_INVOKABLE void markFinished(const QString &comicId, bool finished);
    Q_INVOKABLE bool isFinished(const QString &comicId) const;
    Q_INVOKABLE void setShowFinished(bool show);

    // 收藏：本地标记，服务端没有写收藏的 API
    Q_INVOKABLE void toggleFavorite(const QString &comicId);
    Q_INVOKABLE bool isFavorite(const QString &comicId) const;
    Q_INVOKABLE void setShowFavorites(bool show);

    // 作者筛选：点详情页的作者名进入该作者的全部作品
    Q_INVOKABLE void filterByAuthor(const QString &author);
    Q_INVOKABLE void clearAuthorFilter();
    QString currentAuthor() const;
    QString currentCircle() const;
    Q_INVOKABLE void filterByCircle(const QString &circle);
    double gridScrollY() const;
    void setGridScrollY(double y);
    int gridFirstIndex() const;
    void setGridFirstIndex(int index);

    // 列数（1-4）
    int columnCount() const;
    void setColumnCount(int count);

    // 分页浏览
    bool pagedMode() const;
    void setPagedMode(bool on);
    int pageSize() const;
    void setPageSize(int size);
    int listPage() const;
    void setListPage(int page);
    int listPageCount() const;
    Q_INVOKABLE void nextListPage();
    Q_INVOKABLE void prevListPage();
    int progressRevision() const;

    // 浏览历史：记录打开过的漫画，最新的在前，上限 100 条
    Q_INVOKABLE QVariantList historyList() const;
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE void openComicFromHistory(const QString &comicId);

    // 下一本：优先同作者，同作者没了就跳到下一个作者
    Q_INVOKABLE bool hasNextComic() const;
    Q_INVOKABLE void openNextComic();

    // 阅读进度：本地持久化，服务端 current_page 作为首次打开时的兜底
    Q_INVOKABLE int savedProgress(const QString &comicId) const;
    Q_INVOKABLE void saveProgress(const QString &comicId, int page);
    Q_INVOKABLE int serverProgress() const;

    // 跨设备同步：本地变更加入队列 / 收到远端后回写模型
    QString comicSyncKey(const QString &comicId) const;
    Q_INVOKABLE void applyRemoteProgress(const QString &key, const QVariantMap &value);
    Q_INVOKABLE void applyRemoteFlag(const QString &key, const QString &field, bool value);
    Q_INVOKABLE void applyRemoteHistory(const QString &key);

signals:
    void librariesLoaded(int count);
    void connectionStateChanged(ConnectionState newState);
    void currentLibraryIdChanged(int newLibraryId);
    void folderPathChanged();
    void currentComicIdChanged(QString newComicId);
    void currentComicOpenedChanged(bool opened);
    void lastErrorMessageChanged(QString errorMessage);
    void filterTextChanged();
    void filteredCountChanged();
    void totalComicCountChanged();
    void sortModeChanged();
    void sortAscendingChanged();
    void showFinishedChanged();
    void finishedCountChanged();
    void showFavoritesChanged();
    void favoriteCountChanged();
    void authorFilterChanged();
    void gridScrollYChanged();
    void gridFirstIndexChanged();
    void columnCountChanged();
    void pagedModeChanged();
    void pageSizeChanged();
    void listPageChanged();
    void listPageCountChanged();
    void progressChanged();
    void historyChanged();
    void comicsReloaded();

    // 同步层监听：携带服务器 key，字段变化后立刻推给 SyncController
    void syncProgressChanged(const QString &key, int page, int total);
    void syncFlagChanged(const QString &key, const QString &field, bool value);
    void syncHistoryChanged(const QString &key);

private:
    QNetworkRequestFactory apiFactory() const;

public:
    // 命中率统计，供验收使用。hit/(hit+miss)，口径为请求数。
    Q_INVOKABLE QString coverCacheStats() const;
    Q_INVOKABLE void resetCoverCacheStats();
    Q_INVOKABLE void clearCoverCache();

public:
    QVariantList folderCrumbs() const;
    QString currentFolderName() const;
    bool canGoUpFolder() const;

private:
    void repopulateComicsModel();
    // 换库时把路径重置成新库的根
    void resetFolderPathToRoot();
    QString libraryName(int libraryId) const;
    void setupSync();
    void rebuildRandomRanks(bool forceNewSeed);
    // 归零列表位置，仅在重新排列（换排序/随机/列数）时调用
    void resetListPosition();
    void resetListPage();
    // 详情页打开时提前 /remote 打开这本（预热），点「开始阅读」时省掉一轮等待
    void schedulePrefetch(const QString &comicId);
    void prefetchComic(const QString &comicId);
    static QString extractAuthor(const QString &fileName);
    static QString extractCircle(const QString &fileName);

    ConnectionState m_connectionState = NotConnected;
    int m_currentLibraryId = -1;
    QString m_currentComicId;
    bool m_currentComicOpened = false;
    QString m_lastErrorMessage;
    QNetworkRequestFactory m_requestFactory;
    QNetworkAccessManager * m_networkAccessManager;
    QRestAccessManager * m_restAccessManager;
    QStandardItemModel * m_librariesModel;
    QStandardItemModel * m_comicsModel;
    QStandardItemModel * m_foldersModel;

    // 当前目录的子文件夹（每次加载整体替换），进目录后只看到这一层
    QStringList m_folderIds;                  // 顺序
    QHash<QString, QString> m_folderNames;    // folderId -> 显示名
    int m_foldersLibraryId = -1;              // 上面的缓存属于哪个库
    QString m_currentFolderId = QStringLiteral("1");   // 当前所在文件夹，不传参的刷新用它
    // 根 → 当前目录，两组长短一致；下标 0 永远是库根
    QVector<QString> m_crumbIds;
    QVector<QString> m_crumbNames;

    QJsonArray m_allComics;      // 全量，用于重新过滤
    QHash<QString, int> m_indexById;   // comicId -> m_allComics 下标，避免线性查找
    QHash<QString, int> m_progressCache;  // comicId -> 本地阅读进度，避免每次读 QSettings
    QString m_filterText;
    int m_filteredCount = 0;
    int m_totalComicCount = 0;
    int m_serverProgress = 0;    // 当前选中漫画的服务端进度
    int m_sortMode = SortByAdded;
    bool m_sortAscending = false;   // 默认最新添加在前
    QHash<QString, int> m_randomRank;  // 随机排序的稳定映射
    bool m_showFinished = false;    // 当前是否在“已看过”视图
    int m_finishedCount = 0;        // 已归档数量（只用于显示）
    QSet<QString> m_finished;       // 已读完的 comicId 集合（本地标记）
    bool m_switchingComic = false;  // “下一本”切换中，不要关阅读器
    bool m_showFavorites = false;   // 当前是否在“收藏”视图
    int m_favoriteCount = 0;
    QSet<QString> m_favorites;      // 收藏的 comicId 集合（本地标记）
    QString m_authorFilter;         // 按作者/社团筛选，空表示不筛
    bool m_authorFilterIsCircle = false;  // true 时 authorFilter 是社团名
    double m_gridScrollY = 0;       // 列表滚动位置（像素）
    int m_gridFirstIndex = -1;      // 列表首个可见项索引（比像素可靠）
    int m_columnCount = 2;          // 列表列数
    bool m_pagedMode = false;       // 分页浏览，默认关闭（无限流）
    int m_pageSize = 100;           // 分页模式下每页本数
    int m_listPage = 0;             // 当前页，0-based
    int m_listPageCount = 1;        // 总页数
    int m_progressRevision = 0;     // 进度变更代号，给 QML 绑定用
    QStringList m_history;          // 浏览历史 comicId，最新的在前
    QTimer *m_scrollSaveTimer = nullptr;  // 滚动位置落盘节流
    QString m_warmedComicId;        // 已经在服务端 /remote 打开过的 comicId
    QString m_pendingPrefetchComicId;   // 待预热的 comicId（防抖中）
    QTimer *m_prefetchTimer = nullptr;
    QString m_pageCacheDir;         // 页面图片缓存目录
};

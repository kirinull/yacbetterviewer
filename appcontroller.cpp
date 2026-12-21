#include "appcontroller.h"
#include "coverimageprovider.h"
#include "synccontroller.h"

#include "dataitems/comicitem.h"
#include "dataitems/folderitem.h"
#include "dataitems/libraryitem.h"

#include <chrono>
#include <algorithm>

#include <QJsonArray>
#include <QJsonDocument>
#include <QUrl>
#include <QJsonObject>
#include <QNetworkReply>
#include <QRandomGenerator>
#include <QRestAccessManager>
#include <QRestReply>
#include <QSet>
#include <QSettings>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>

using namespace std::chrono_literals;

AppController::AppController(QObject *parent)
    : QObject(parent)
    , m_networkAccessManager(new QNetworkAccessManager(this))
    , m_restAccessManager(new QRestAccessManager(m_networkAccessManager, this))
    , m_librariesModel(new QStandardItemModel(this))
    , m_comicsModel(new QStandardItemModel(this))
    , m_foldersModel(new QStandardItemModel(this))
{
    m_librariesModel->setItemRoleNames(LibraryItem::roleNames());
    m_comicsModel->setItemRoleNames(ComicItem::roleNames());
    m_foldersModel->setItemRoleNames(FolderItem::roleNames());

    // 已读标记存在本地设置里，不动磁盘上的文件
    QSettings settings;
    const QStringList archived = settings.value(QStringLiteral("finished")).toStringList();
    for (const QString &id : archived) {
        if (!id.isEmpty()) {
            m_finished.insert(id);
        }
    }
    m_finishedCount = m_finished.size();

    const QStringList favs = settings.value(QStringLiteral("favorites")).toStringList();
    for (const QString &id : favs) {
        if (!id.isEmpty()) {
            m_favorites.insert(id);
        }
    }
    m_favoriteCount = m_favorites.size();

    // 恢复上次的列表位置、列数与浏览历史
    m_columnCount = qBound(1, settings.value(QStringLiteral("grid/columns"), 2).toInt(), 4);
    m_gridFirstIndex = settings.value(QStringLiteral("grid/firstIndex"), -1).toInt();
    m_history = settings.value(QStringLiteral("history")).toStringList();

    // 本地阅读进度一次性读进内存，后续都走缓存。
    // QSettings 里每条 progress/<id> 一个键，这里全量捞出来。
    for (const QString &key : settings.allKeys()) {
        if (key.startsWith(QStringLiteral("progress/"))) {
            m_progressCache.insert(key.mid(9), settings.value(key).toInt());
        }
    }

    // 恢复上次的排序方式。排序不变，记下的行号才有意义；
    // 特别是随机排序，靠持久化的 seed 才能重启后维持同一顺序。
    m_sortMode = settings.value(QStringLiteral("sort/mode"), 0).toInt();
    m_sortAscending = settings.value(QStringLiteral("sort/ascending"), false).toBool();

    // 分页设置
    m_pagedMode = settings.value(QStringLiteral("view/pagedMode"), false).toBool();
    m_pageSize = qBound(1, settings.value(QStringLiteral("view/pageSize"), 100).toInt(), 2000);

    connect(this, &AppController::currentLibraryIdChanged, this, [this](){
        // 换库时回到该库的根目录
        m_currentFolderId = QStringLiteral("1");
    m_crumbIds = {QStringLiteral("1")};
    m_crumbNames = {QStringLiteral("全部")};
    });

    connect(this, &AppController::currentComicIdChanged, this, [this](){
        // "selected" is "current"
        // 切到下一本时不要关阅读器，否则会闪一下详情页
        if (!m_switchingComic) {
            setProperty("selectedComicOpened", false);
            // 进详情页就先把这本在服务端 /remote 打开（服务端打开 cbz 要半秒左右）。
            // 等用户点「开始阅读」时已经暖好，不用再等那一轮。
            if (!m_currentComicId.isEmpty()) {
                schedulePrefetch(m_currentComicId);
            }
        }
        m_serverProgress = 0;
    });

    setupSync();
}

void AppController::setupSync()
{
    SyncController *sync = SyncController::instance();

    connect(this, &AppController::syncProgressChanged, sync,
            [sync](const QString &key, int page, int total) {
        QVariantMap v;
        v.insert(QStringLiteral("page"), page);
        v.insert(QStringLiteral("total"), total);
        v.insert(QStringLiteral("percent"), total > 0 ? double(page) / double(total) : 0.0);
        sync->pushField(key, QStringLiteral("progress"), v);
    });
    connect(this, &AppController::syncFlagChanged, sync,
            [sync](const QString &key, const QString &field, bool value) {
        QVariantMap v;
        v.insert(QStringLiteral("value"), value);
        sync->pushField(key, field, v);
    });
    connect(this, &AppController::syncHistoryChanged, sync, [sync](const QString &key) {
        QVariantMap v;
        v.insert(QStringLiteral("opened"), QDateTime::currentMSecsSinceEpoch());
        sync->pushField(key, QStringLiteral("history"), v);
    });

    connect(sync, &SyncController::progressReceived, this,
            [this](const QString &key, const QVariantMap &value) {
        if (key.startsWith(QStringLiteral("comic:"))) {
            applyRemoteProgress(key, value);
        }
    });
    connect(sync, &SyncController::flagReceived, this,
            [this](const QString &key, const QString &field, bool value, qint64) {
        if (key.startsWith(QStringLiteral("comic:"))) {
            applyRemoteFlag(key, field, value);
        }
    });
    connect(sync, &SyncController::historyReceived, this,
            [this](const QString &key, qint64) {
        if (key.startsWith(QStringLiteral("comic:"))) {
            applyRemoteHistory(key);
        }
    });
}

QString AppController::comicSyncKey(const QString &comicId) const
{
    return QStringLiteral("comic:%1:%2").arg(m_currentLibraryId).arg(comicId);
}

void AppController::applyRemoteProgress(const QString &key, const QVariantMap &value)
{
    const QString comicId = key.section(QLatin1Char(':'), 2);
    const int page = value.value(QStringLiteral("page")).toInt();
    if (comicId.isEmpty() || page <= 0) {
        return;
    }
    m_progressCache.insert(comicId, page);
    QSettings().setValue(QStringLiteral("progress/%1").arg(comicId), page);
    ++m_progressRevision;
    emit progressChanged();
    for (int i = 0; i < m_comicsModel->rowCount(); ++i) {
        const QModelIndex idx = m_comicsModel->index(i, 0);
        if (m_comicsModel->data(idx, ComicItem::IdRole).toString() == comicId) {
            m_comicsModel->setData(idx, page, ComicItem::CurrentPageRole);
            break;
        }
    }
}

void AppController::applyRemoteFlag(const QString &key, const QString &field, bool value)
{
    const QString comicId = key.section(QLatin1Char(':'), 2);
    if (comicId.isEmpty()) {
        return;
    }
    QSettings settings;
    if (field == QStringLiteral("favorite")) {
        if (value) {
            m_favorites.insert(comicId);
        } else {
            m_favorites.remove(comicId);
        }
        settings.setValue(QStringLiteral("favorites"), QStringList(m_favorites.values()));
        m_favoriteCount = m_favorites.size();
        emit favoriteCountChanged();
    } else if (field == QStringLiteral("finished")) {
        if (value) {
            m_finished.insert(comicId);
        } else {
            m_finished.remove(comicId);
        }
        settings.setValue(QStringLiteral("finished"), QStringList(m_finished.values()));
        m_finishedCount = m_finished.size();
        emit finishedCountChanged();
    } else {
        return;
    }
    if (!m_currentComicOpened) {
        repopulateComicsModel();
        emit comicsReloaded();
    }
}

void AppController::applyRemoteHistory(const QString &key)
{
    const QString comicId = key.section(QLatin1Char(':'), 2);
    if (comicId.isEmpty()) {
        return;
    }
    m_history.removeAll(comicId);
    m_history.prepend(comicId);
    while (m_history.size() > 100) {
        m_history.removeLast();
    }
    QSettings().setValue(QStringLiteral("history"), m_history);
    emit historyChanged();
}

QString AppController::defaultServerUrl() const
{
    // 构建时通过 -DYBV_DEFAULT_SERVER=... 注入；
    // 不传则返回空，首次启动仍需手填。
    return QStringLiteral(YBV_DEFAULT_SERVER);
}

void AppController::connectServer(QUrl serverBaseUrl)
{
    setProperty("connectionState", Connecting);
    serverBaseUrl.setPath("/v2/");
    QNetworkRequestFactory api(serverBaseUrl);
    QNetworkRequest req(api.createRequest("version"));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setTransferTimeout(5s);
    m_restAccessManager->get(req, this, [=](QRestReply &reply){
        if (reply.isSuccess()) {
            m_requestFactory.setBaseUrl(serverBaseUrl);
            m_requestFactory.clearCommonHeaders();
            QHttpHeaders commonHeaders;
            commonHeaders.append("X-Request-Id", "114514");
            m_requestFactory.setCommonHeaders(commonHeaders);
            setProperty("connectionState", Connected);
            setProperty("lastErrorMessage", "");
        } else {
            setProperty("connectionState", NotConnected);
            setProperty("lastErrorMessage", QStringLiteral("%1: %2").arg(reply.httpStatus()).arg(reply.errorString()));
        }
    });
}

void AppController::updateLibraries()
{
    m_restAccessManager->get(apiFactory().createRequest("libraries"), this, [=](QRestReply &reply){
        if (reply.isSuccess()) {
            std::optional<QJsonDocument> libraries = reply.readJson();
            if (libraries && !(*libraries).isEmpty() && (*libraries).isArray()) {
                const QJsonArray array = (*libraries).array();
                m_librariesModel->clear();
                for (const QJsonValue & value : array) {
                    QJsonObject libraryObj = value.toObject();
                    m_librariesModel->appendRow(new LibraryItem(libraryObj["id"].toInt(),
                                                                libraryObj["name"].toString(),
                                                                libraryObj["uuid"].toString()));
                }
                emit librariesLoaded(array.count());
            }
        }
    });
}

QVariantList AppController::folderCrumbs() const
{
    QVariantList out;
    out.reserve(m_crumbIds.size());
    for (int i = 0; i < m_crumbIds.size(); ++i) {
        QVariantMap crumb;
        crumb.insert(QStringLiteral("id"), m_crumbIds.at(i));
        crumb.insert(QStringLiteral("name"), m_crumbNames.at(i));
        out.append(crumb);
    }
    return out;
}

QString AppController::currentFolderName() const
{
    return m_crumbNames.isEmpty() ? QString() : m_crumbNames.last();
}

bool AppController::canGoUpFolder() const
{
    return m_crumbIds.size() > 1;
}

QString AppController::libraryName(int libraryId) const
{
    for (int row = 0; row < m_librariesModel->rowCount(); ++row) {
        const QModelIndex idx = m_librariesModel->index(row, 0);
        if (m_librariesModel->data(idx, LibraryItem::IdRole).toInt() == libraryId) {
            return m_librariesModel->data(idx, Qt::DisplayRole).toString();
        }
    }
    return QStringLiteral("全部");
}

void AppController::resetFolderPathToRoot()
{
    m_crumbIds = {QStringLiteral("1")};
    m_crumbNames = {libraryName(m_currentLibraryId)};
    m_currentFolderId = QStringLiteral("1");
    emit folderPathChanged();
}

void AppController::openFolder(const QString &folderId, const QString &name)
{
    if (folderId.isEmpty() || folderId == m_currentFolderId) {
        return;
    }
    m_crumbIds.append(folderId);
    m_crumbNames.append(name);
    emit folderPathChanged();
    updateComicsInFolder(folderId);
}

void AppController::goToCrumb(int index)
{
    if (index < 0 || index >= m_crumbIds.size() - 1) {
        return;   // 越界或者点的就是当前层
    }
    const QString id = m_crumbIds.at(index);
    m_crumbIds.resize(index + 1);
    m_crumbNames.resize(index + 1);
    emit folderPathChanged();
    updateComicsInFolder(id);
}

void AppController::goUpFolder()
{
    if (m_crumbIds.size() <= 1) {
        return;
    }
    goToCrumb(m_crumbIds.size() - 2);
}

void AppController::updateComicsInFolder(QString folderId)
{
    // 不传参数 = 刷新当前文件夹。下拉刷新、页面可见时的补加载都走无参调用，
    // 之前默认成 "1"，在子文件夹里刷新会直接跳回 Root。
    if (folderId.isEmpty()) {
        folderId = m_currentFolderId;
    }
    m_currentFolderId = folderId;
    qDebug() << "[FOLDER] load folder" << folderId;
    m_restAccessManager->get(apiFactory().createRequest(QString("library/%1/folder/%2/content")
                                                            .arg(m_currentLibraryId).arg(folderId)),
                             this, [=](QRestReply &reply){
        if (reply.isSuccess()) {
            std::optional<QJsonDocument> libraries = reply.readJson();
            if (libraries && !(*libraries).isEmpty() && (*libraries).isArray()) {
                const QJsonArray array = (*libraries).array();
                // 文件夹列表只装「当前目录的子文件夹」。
                // 以前是跨请求累积，进几层以后侧边栏里混着各层兄弟目录，
                // 上百个目录根本翻不动；现在改成逐层进入，每层只看到自己这一层。
                if (m_foldersLibraryId != m_currentLibraryId) {
                    m_foldersLibraryId = m_currentLibraryId;
                    resetFolderPathToRoot();
                }
                m_folderIds.clear();
                m_folderNames.clear();

                m_allComics = QJsonArray();
                m_warmedComicId.clear();   // 重新拉数据后之前的预热作废

                for (const QJsonValue & value : array) {
                    QJsonObject obj = value.toObject();
                    if (obj["type"].toString() == QLatin1String("folder")) {
                        const QString folderId = obj["id"].toString();
                        if (!m_folderNames.contains(folderId)) {
                            m_folderIds.append(folderId);
                            m_folderNames.insert(folderId, obj["folder_name"].toString());
                        }
                    } else {
                        m_allComics.append(obj);
                    }
                }

                // 重填子文件夹列表（只含这一层）
                m_foldersModel->clear();
                for (const QString & folderId : std::as_const(m_folderIds)) {
                    QJsonObject folderObj;
                    folderObj["id"] = folderId;
                    m_foldersModel->appendRow(new FolderItem(folderObj, m_folderNames.value(folderId)));
                }

                // 建 id -> 下标索引，供按 id 查找用。
                // 必须在 m_allComics 填完之后建：上一版把这段插到了填充循环前面，
                // 索引一直是空的，作者、社团、历史、服务端进度全都查不到。
                m_indexById.clear();
                m_indexById.reserve(m_allComics.size());
                for (int i = 0; i < m_allComics.size(); ++i) {
                    m_indexById.insert(m_allComics.at(i).toObject()["id"].toString(), i);
                }
                m_totalComicCount = m_allComics.size();
                emit totalComicCountChanged();
                repopulateComicsModel();
                // 无条件通知：列表已重填。QML 靠它恢复滚动位置。
                // 不能用 filteredCountChanged，那个只在数量变化时才发，
                // 页面重建后数量往往一样，信号根本不触发。
                qDebug() << "[SCROLL] 列表重填完成，应恢复位置" << m_gridScrollY;
                emit comicsReloaded();
            }
        }
    });
}

void AppController::repopulateComicsModel()
{
    m_comicsModel->clear();

    // 随机排序的权重靠持久化 seed 重建。启动后第一次填充时这表是空的，
    // 不补就会退回原始顺序，重启后看起来就像「随机没记住」。
    if (m_sortMode == SortRandom && m_randomRank.isEmpty() && !m_allComics.isEmpty()) {
        QSettings settings;
        quint32 seed = settings.value(QStringLiteral("sort/randomSeed"), 0).toUInt();
        if (seed == 0) {
            seed = QRandomGenerator::global()->generate();
            settings.setValue(QStringLiteral("sort/randomSeed"), seed);
        }
        QRandomGenerator rng(seed);
        for (const QJsonValue &value : std::as_const(m_allComics)) {
            m_randomRank.insert(value.toObject()["id"].toString(), rng.generate());
        }
    }

    const QString needle = m_filterText.trimmed();

    // 先过滤，同时把排序要用的键一次算好。
    //
    // 之前排序的比较函数里直接调 extractAuthor / extractCircle，
    // std::sort 平均做 n*log2(n) ≈ 2.5 万次比较，每次比较调两次，
    // 就是约 5 万次字符串提取，每次内部还有两次 QString::mid 分配。
    // 预先算进 Row 之后，提取次数降到 n（2243）次。
    struct Row {
        QJsonObject obj;
        QString name;
        QString group;      // 作者或社团，取决于当前排序模式；其他模式为空
        qlonglong size = 0;
        qlonglong added = 0;
        qlonglong pages = 0;
    };

    QList<Row> rows;
    rows.reserve(m_allComics.size());

    for (const QJsonValue &value : std::as_const(m_allComics)) {
        const QJsonObject obj = value.toObject();
        const QString name = obj["file_name"].toString();

        if (!needle.isEmpty() && !name.contains(needle, Qt::CaseInsensitive)) {
            continue;
        }

        // 作者/社团筛选。按哪一行点进来的决定：filterByAuthor 设 false，
        // filterByCircle 设 true。之前用 m_sortMode == SortByCircle 猜用哪个字段，
        // 排序是随机/名称时点社团，会拿作者字段去比社团名，结果 0 条。
        if (!m_authorFilter.isEmpty()) {
            const QString key = m_authorFilterIsCircle ? extractCircle(name)
                                                       : extractAuthor(name);
            if (key != m_authorFilter) {
                continue;
            }
        }

        const QString id = obj["id"].toString();
        if (m_showFavorites) {
            if (!m_favorites.contains(id)) {
                continue;
            }
        } else if (m_finished.contains(id) != m_showFinished) {
            continue;
        }

        Row row;
        row.obj = obj;
        row.name = name;
        row.size = obj["file_size"].toString().toLongLong();
        row.added = static_cast<qlonglong>(obj["added"].toDouble());
        row.pages = static_cast<qlonglong>(obj["num_pages"].toInt());

        // 只有会用到 group 的排序模式才提前算，其余省掉
        if (m_sortMode == SortByAuthor) {
            row.group = extractAuthor(name);
        } else if (m_sortMode == SortByCircle) {
            row.group = extractCircle(name);
        }

        rows.append(row);
    }

    switch (m_sortMode) {
    case SortRandom:
        std::sort(rows.begin(), rows.end(), [this](const Row &a, const Row &b) {
            return m_randomRank.value(a.obj["id"].toString(), 0)
                 < m_randomRank.value(b.obj["id"].toString(), 0);
        });
        break;
    case SortBySize:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            return m_sortAscending ? a.size < b.size : a.size > b.size;
        });
        break;
    case SortByPages:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            return m_sortAscending ? a.pages < b.pages : a.pages > b.pages;
        });
        break;
    case SortByAuthor:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            const int cmp = QString::localeAwareCompare(a.group, b.group);
            if (cmp != 0) return m_sortAscending ? cmp < 0 : cmp > 0;
            // 同作者内按文件名，保证结果稳定
            const int nc = QString::localeAwareCompare(a.name, b.name);
            return m_sortAscending ? nc < 0 : nc > 0;
        });
        break;
    case SortByName:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            const int cmp = QString::localeAwareCompare(a.name, b.name);
            return m_sortAscending ? cmp < 0 : cmp > 0;
        });
        break;
    case SortByCircle:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            // 没有社团信息的排到最后，避免混进字母序列中间
            if (a.group.isEmpty() != b.group.isEmpty()) {
                return !a.group.isEmpty();
            }
            const int cmp = QString::localeAwareCompare(a.group, b.group);
            if (cmp != 0) return m_sortAscending ? cmp < 0 : cmp > 0;
            const int nc = QString::localeAwareCompare(a.name, b.name);
            return m_sortAscending ? nc < 0 : nc > 0;
        });
        break;
    case SortByAdded:
    default:
        std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
            return m_sortAscending ? a.added < b.added : a.added > b.added;
        });
        break;
    }

    // 分页：模型里只装当前页的切片；无限流模式装全部。
    const int totalRows = rows.size();
    const int pageCount = m_pagedMode
            ? qMax(1, (totalRows + m_pageSize - 1) / m_pageSize)
            : 1;
    if (m_listPageCount != pageCount) {
        m_listPageCount = pageCount;
        emit listPageCountChanged();
    }
    const int clampedPage = qBound(0, m_listPage, pageCount - 1);
    if (m_listPage != clampedPage) {
        m_listPage = clampedPage;
        emit listPageChanged();
    }

    int begin = 0;
    int end = totalRows;
    if (m_pagedMode) {
        begin = m_listPage * m_pageSize;
        end = qMin(begin + m_pageSize, totalRows);
    }

    // 批量插入：appendRow 每行发一次 rowsInserted，2243 行就是 2243 次信号，
    // 每次都会让挂在上面的 GridView 处理一遍插入。改成 appendRows 只发一次。
    QList<QStandardItem *> items;
    items.reserve(end - begin);
    for (int i = begin; i < end; ++i) {
        const Row &row = rows.at(i);
        auto *item = new ComicItem(row.obj, row.name);
        // 角标显示本地进度，本地没有才保留服务端的兜底值
        const int local = savedProgress(row.obj["id"].toString());
        if (local > 0) {
            item->setData(local, ComicItem::CurrentPageRole);
        }
        items.append(item);
    }
    if (!items.isEmpty()) {
        m_comicsModel->invisibleRootItem()->appendRows(items);
    }

    if (m_filteredCount != rows.size()) {
        m_filteredCount = rows.size();
        emit filteredCountChanged();
    }
}

// 文件名格式普遍为 "[作者 (画师)] 标题 [汉化组]..."，取第一个方括号内的内容作为作者。
// 没有方括号时退而取开头到第一个空格之前的部分。
// 从文件名里提取作者与社团。
//
// 同人本常见格式是 "[社团 (作者)] 标题"，也有 "[作者] 标题"。
// 之前这里取的是括号前的内容，等于把社团当成了作者，
// 导致 [遥弤社 (源五郎)] 被归到「遥弤社」下。
// 现在：有括号取括号内的作者，无括号则整体当作作者。
QString AppController::extractAuthor(const QString &fileName)
{
    const int lb = fileName.indexOf(QLatin1Char('['));
    if (lb >= 0) {
        const int rb = fileName.indexOf(QLatin1Char(']'), lb);
        if (rb > lb) {
            const QString inner = fileName.mid(lb + 1, rb - lb - 1).trimmed();

            const int lparen = inner.indexOf(QLatin1Char('('));
            const int rparen = inner.lastIndexOf(QLatin1Char(')'));
            if (lparen >= 0 && rparen > lparen) {
                // "[社团 (作者)]" -> 取作者
                const QString author = inner.mid(lparen + 1, rparen - lparen - 1).trimmed();
                if (!author.isEmpty()) {
                    return author;
                }
            }
            // 没有括号，或括号内为空，整体当作作者
            return inner;
        }
    }
    const int sp = fileName.indexOf(QLatin1Char(' '));
    return (sp > 0 ? fileName.left(sp) : fileName).trimmed();
}

// 提取社团名。"[社团 (作者)]" -> 社团；"[作者]" -> 空（无社团信息）。
QString AppController::extractCircle(const QString &fileName)
{
    const int lb = fileName.indexOf(QLatin1Char('['));
    if (lb >= 0) {
        const int rb = fileName.indexOf(QLatin1Char(']'), lb);
        if (rb > lb) {
            const QString inner = fileName.mid(lb + 1, rb - lb - 1).trimmed();
            const int lparen = inner.indexOf(QLatin1Char('('));
            const int rparen = inner.lastIndexOf(QLatin1Char(')'));
            if (lparen > 0 && rparen > lparen) {
                return inner.left(lparen).trimmed();
            }
        }
    }
    return QString();
}

void AppController::setSort(int mode, bool ascending)
{
    m_sortMode = mode;
    m_sortAscending = ascending;

    // 排序方式持久化：关掉再开还是上次那个排法，
    // 否则列表一重排，记下的行号就指错地方了。
    QSettings settings;
    settings.setValue(QStringLiteral("sort/mode"), mode);
    settings.setValue(QStringLiteral("sort/ascending"), ascending);

    // 重新排列后旧行号失去意义，归零回顶部。
    // 这是唯一该回顶部的场景；点开漫画返回、重启 App 都应该停在原处。
    resetListPosition();
    resetListPage();

    emit sortModeChanged();
    emit sortAscendingChanged();

    if (mode == SortRandom) {
        rebuildRandomRanks(false);
    } else {
        repopulateComicsModel();
    }
}

void AppController::resort()
{
    rebuildRandomRanks(false);
}

// 重建随机权重。
// forceNewSeed = true 表示用户主动点了「随机洗牌」，换一批顺序；
// false 表示启动或刷新时重建，要用上次存下的 seed，
// 否则每次重启随机顺序全变，记下的位置完全没意义。
void AppController::rebuildRandomRanks(bool forceNewSeed)
{
    QSettings settings;
    quint32 seed = 0;
    if (!forceNewSeed) {
        seed = settings.value(QStringLiteral("sort/randomSeed"), 0).toUInt();
    }
    if (seed == 0) {
        seed = QRandomGenerator::global()->generate();
        settings.setValue(QStringLiteral("sort/randomSeed"), seed);
    }

    QRandomGenerator rng(seed);
    m_randomRank.clear();
    for (const QJsonValue &value : std::as_const(m_allComics)) {
        m_randomRank.insert(value.toObject()["id"].toString(), rng.generate());
    }
    repopulateComicsModel();
}

void AppController::reshuffleRandom()
{
    // 随机洗牌同时要把排序切到随机。之前只换了 seed、不切模式，
    // 当前是其他排序（比如按社团、按名称）时点了等于没点 —— 列表顺序
    // 仍然由那个模式决定，表现就是“随机洗牌有时不工作”。
    const bool modeChanged = (m_sortMode != SortRandom);
    m_sortMode = SortRandom;
    m_sortAscending = false;
    {
        QSettings settings;
        settings.setValue(QStringLiteral("sort/mode"), int(m_sortMode));
        settings.setValue(QStringLiteral("sort/ascending"), m_sortAscending);
    }
    // 换了一批顺序，同样归零回顶部
    resetListPosition();
    resetListPage();
    if (modeChanged) {
        emit sortModeChanged();
        emit sortAscendingChanged();
    }
    rebuildRandomRanks(true);
}

// 把列表位置归零。调用方：切换排序、随机洗牌、切换列数。
void AppController::resetListPosition()
{
    if (m_gridFirstIndex == 0 && qFuzzyIsNull(m_gridScrollY)) {
        return;
    }
    m_gridFirstIndex = 0;
    m_gridScrollY = 0;
    QSettings settings;
    settings.setValue(QStringLiteral("grid/firstIndex"), 0);
    emit gridFirstIndexChanged();
    emit gridScrollYChanged();
}

void AppController::markFinished(const QString &comicId, bool finished)
{
    if (comicId.isEmpty()) return;

    if (finished) {
        m_finished.insert(comicId);
    } else {
        m_finished.remove(comicId);
    }

    QSettings settings;
    settings.setValue(QStringLiteral("finished"), QStringList(m_finished.values()));

    m_finishedCount = m_finished.size();
    emit finishedCountChanged();
    emit syncFlagChanged(comicSyncKey(comicId), QStringLiteral("finished"), finished);

    // 正在阅读中不重建列表：被归档的书会从 m_comicsModel 里消失，
    // currentComicModelIndex() 返回无效索引，pageCount 变 0，阅读器会掉到详情页。
    // 关闭阅读器时 closeComic() 会 repopulate。
    // 其他情况（详情页直接点「已看完，归档」、从已看过里「移出」）
    // 要立刻反映到列表，否则要等到下一次重填才看到变化。
    if (!m_currentComicOpened) {
        repopulateComicsModel();
    }
}

bool AppController::isFinished(const QString &comicId) const
{
    return m_finished.contains(comicId);
}

void AppController::setShowFinished(bool show)
{
    if (m_showFinished == show) return;
    m_showFinished = show;
    if (show) {
        m_showFavorites = false;
        emit showFavoritesChanged();
    }
    emit showFinishedChanged();
    resetListPage();
    repopulateComicsModel();
}

void AppController::toggleFavorite(const QString &comicId)
{
    if (comicId.isEmpty()) return;

    if (m_favorites.contains(comicId)) {
        m_favorites.remove(comicId);
    } else {
        m_favorites.insert(comicId);
    }

    QSettings settings;
    settings.setValue(QStringLiteral("favorites"), QStringList(m_favorites.values()));

    m_favoriteCount = m_favorites.size();
    emit favoriteCountChanged();
    emit syncFlagChanged(comicSyncKey(comicId), QStringLiteral("favorite"),
                         m_favorites.contains(comicId));

    // 与归档同理：阅读中不重建列表，避免当前书被抽走后索引失效（closeComic 会重填）。
    // 收藏视图里取消收藏后，该条目会从列表消失、详情索引失效，先把详情关掉。
    if (!m_currentComicOpened) {
        if (m_showFavorites && !m_favorites.contains(comicId)) {
            setProperty("selectedComicId", "");
        }
        repopulateComicsModel();
    }
}

bool AppController::isFavorite(const QString &comicId) const
{
    return m_favorites.contains(comicId);
}

void AppController::setShowFavorites(bool show)
{
    if (m_showFavorites == show) return;
    m_showFavorites = show;
    if (show) {
        m_showFinished = false;
        emit showFinishedChanged();
    }
    emit showFavoritesChanged();
    resetListPage();
    repopulateComicsModel();
}

// 在当前排序后的列表里找当前书的位置，优先下一本同作者的，
// 同作者没有剩余就跳到下一个作者的第一本。
bool AppController::hasNextComic() const
{
    if (m_currentComicId.isEmpty()) return false;

    QString curAuthor;
    int curIdx = -1;
    for (int i = 0; i < m_comicsModel->rowCount(); ++i) {
        QModelIndex idx = m_comicsModel->index(i, 0);
        if (m_comicsModel->data(idx, ComicItem::IdRole).toString() == m_currentComicId) {
            curIdx = i;
            curAuthor = extractAuthor(m_comicsModel->data(idx, Qt::DisplayRole).toString());
            break;
        }
    }
    if (curIdx < 0) return false;

    // 先往后找同作者
    for (int i = curIdx + 1; i < m_comicsModel->rowCount(); ++i) {
        QModelIndex idx = m_comicsModel->index(i, 0);
        if (extractAuthor(m_comicsModel->data(idx, Qt::DisplayRole).toString()) == curAuthor) {
            return true;
        }
    }
    // 再找下一个作者（任意后续条目）
    return curIdx + 1 < m_comicsModel->rowCount();
}

void AppController::openNextComic()
{
    if (m_currentComicId.isEmpty()) return;

    QString curAuthor;
    int curIdx = -1;
    for (int i = 0; i < m_comicsModel->rowCount(); ++i) {
        QModelIndex idx = m_comicsModel->index(i, 0);
        if (m_comicsModel->data(idx, ComicItem::IdRole).toString() == m_currentComicId) {
            curIdx = i;
            curAuthor = extractAuthor(m_comicsModel->data(idx, Qt::DisplayRole).toString());
            break;
        }
    }
    if (curIdx < 0) return;

    QString nextId;
    for (int i = curIdx + 1; i < m_comicsModel->rowCount(); ++i) {
        QModelIndex idx = m_comicsModel->index(i, 0);
        if (extractAuthor(m_comicsModel->data(idx, Qt::DisplayRole).toString()) == curAuthor) {
            nextId = m_comicsModel->data(idx, ComicItem::IdRole).toString();
            break;
        }
    }
    if (nextId.isEmpty() && curIdx + 1 < m_comicsModel->rowCount()) {
        nextId = m_comicsModel->data(m_comicsModel->index(curIdx + 1, 0),
                                     ComicItem::IdRole).toString();
    }
    if (nextId.isEmpty()) return;

    m_switchingComic = true;
    setProperty("selectedComicId", nextId);
    m_switchingComic = false;
    openComic();
}

void AppController::setFilter(const QString &text)
{
    if (m_filterText == text) {
        return;
    }
    m_filterText = text;
    emit filterTextChanged();
    resetListPage();
    repopulateComicsModel();
}

void AppController::openComic()
{
    // 记下服务端保存的进度，供阅读器决定初始页
    m_serverProgress = 0;
    const auto curIt = m_indexById.constFind(m_currentComicId);
    if (curIt != m_indexById.constEnd()) {
        m_serverProgress = m_allComics.at(curIt.value()).toObject()["current_page"].toInt();
    }

    // 记入浏览历史（最新的在前，去重，上限 100）
    if (!m_currentComicId.isEmpty()) {
        m_history.removeAll(m_currentComicId);
        m_history.prepend(m_currentComicId);
        while (m_history.size() > 100) {
            m_history.removeLast();
        }
        QSettings settings;
        settings.setValue(QStringLiteral("history"), m_history);
        emit historyChanged();
        emit syncHistoryChanged(comicSyncKey(m_currentComicId));
    }

    // 服务端要求 X-Request-Id 头，缺失时会直接返回 404（不是 424）。
    // requestFactory 的 commonHeaders 在这里没稳定带到，所以显式补上。
    // 详情页里已经 /remote 预热过这一本：直接进阅读器，不再等一轮网络往返。
    if (!m_currentComicId.isEmpty() && m_warmedComicId == m_currentComicId) {
        setProperty("selectedComicOpened", true);
        return;
    }
    const QString openingId = m_currentComicId;
    QNetworkRequest openReq = apiFactory().createRequest(QString("library/%1/comic/%2/remote")
                                                         .arg(m_currentLibraryId).arg(openingId));
    openReq.setRawHeader("X-Request-Id", "114514");

    m_restAccessManager->get(openReq,
                            this, [=](QRestReply &reply){
        if (reply.isSuccess()) {
            m_warmedComicId = openingId;
            setProperty("selectedComicOpened", true);
        } else {
            setProperty("selectedComicOpened", false);
            setProperty("lastErrorMessage", QStringLiteral("打开失败: %1").arg(reply.httpStatus()));
        }
    });
}

void AppController::prefetchComic(const QString &comicId)
{
    QNetworkRequest prefetchReq = apiFactory().createRequest(QString("library/%1/comic/%2/remote")
                                                             .arg(m_currentLibraryId).arg(comicId));
    prefetchReq.setRawHeader("X-Request-Id", "114514");
    m_restAccessManager->get(prefetchReq, this, [this, comicId](QRestReply &reply) {
        if (reply.isSuccess()) {
            m_warmedComicId = comicId;
        }
    });
}

// 详情页打开时预热：先让服务端把这一本的 cbz 打开（/remote），
// 这样点「开始阅读」时就不用再等 openComic 那一轮（实测约 0.5 秒）。
void AppController::schedulePrefetch(const QString &comicId)
{
    if (comicId.isEmpty()) {
        return;
    }
    m_pendingPrefetchComicId = comicId;
    if (!m_prefetchTimer) {
        m_prefetchTimer = new QTimer(this);
        m_prefetchTimer->setSingleShot(true);
        m_prefetchTimer->setInterval(250);
        connect(m_prefetchTimer, &QTimer::timeout, this, [this]() {
            if (!m_pendingPrefetchComicId.isEmpty()
                    && m_pendingPrefetchComicId != m_warmedComicId) {
                prefetchComic(m_pendingPrefetchComicId);
            }
        });
    }
    m_prefetchTimer->start();
}

void AppController::closeComic()
{
    // the api seems not to proceed by the server, so we simply do nothing but set the property
    setProperty("selectedComicOpened", false);

    // 阅读期间可能产生了归档标记，这里才刷新列表，
    // 避免在阅读中把当前书从模型里抽走导致索引失效。
    repopulateComicsModel();
}

int AppController::savedProgress(const QString &comicId) const
{
    if (comicId.isEmpty()) {
        return 0;
    }
    // 走内存缓存。原来每次求值都新建一个 QSettings 并读盘，
    // 而 historyList() 一次要取上百条，就是上百次 QSettings 构造。
    return m_progressCache.value(comicId, 0);
}

void AppController::saveProgress(const QString &comicId, int page)
{
    if (comicId.isEmpty() || page <= 0) {
        return;
    }
    m_progressCache.insert(comicId, page);
    QSettings settings;
    settings.setValue(QStringLiteral("progress/%1").arg(comicId), page);

    ++m_progressRevision;
    emit progressChanged();

    // 列表里的进度角标立刻跟着变，不用等下次 repopulate
    int total = 0;
    for (int i = 0; i < m_comicsModel->rowCount(); ++i) {
        const QModelIndex idx = m_comicsModel->index(i, 0);
        if (m_comicsModel->data(idx, ComicItem::IdRole).toString() == comicId) {
            total = m_comicsModel->data(idx, ComicItem::PageCountRole).toInt();
            m_comicsModel->setData(idx, page, ComicItem::CurrentPageRole);
            break;
        }
    }
    emit syncProgressChanged(comicSyncKey(comicId), page, total);
}

int AppController::serverProgress() const
{
    return m_serverProgress;
}




QString AppController::coverImageSource(QString comicHash)
{
    if (m_currentLibraryId < 0 || comicHash.isEmpty()) {
        return QString();
    }

    // 封面统一交给 CoverImageProvider：它内部先查本地缓存，
    // 未命中才下载并落盘，一次请求一次下载。
    CoverImageProvider::setBaseUrl(apiFactory().baseUrl());
    CoverImageProvider::setLibraryId(m_currentLibraryId);

    return QStringLiteral("image://cover/") + comicHash;
}

QString AppController::coverCacheStats() const
{
    return CoverImageProvider::statsText();
}

void AppController::resetCoverCacheStats()
{
    CoverImageProvider::resetStats();
}

void AppController::clearCoverCache()
{
    QDir dir(CoverImageProvider::cacheDir());
    const QFileInfoList files = dir.entryInfoList(QStringList() << QStringLiteral("*.jpg")
                                                            << QStringLiteral("*.part"),
                                                 QDir::Files);
    for (const QFileInfo &fi : files) {
        QFile::remove(fi.absoluteFilePath());
    }
}



QModelIndex AppController::currentComicModelIndex()
{
    if (m_currentComicId.isEmpty()) return QModelIndex();
    for (int i = 0; i < m_comicsModel->rowCount(); i++) {
        QModelIndex index = m_comicsModel->index(i, 0);
        if (m_comicsModel->data(index, ComicItem::IdRole) == m_currentComicId) {
            return index;
        }
    }
    return QModelIndex();
}

QString AppController::comicImageSource(int page)
{
    QNetworkRequest req = apiFactory().createRequest(QString("library/%1/comic/%2/page/%3/remote")
                                                            .arg(m_currentLibraryId)
                                                            .arg(m_currentComicId)
                                                            .arg(page));



    return req.url().toString();
}


// 当前选中漫画的作者名，详情页用来显示并支持点进去
double AppController::gridScrollY() const
{
    return m_gridScrollY;
}

void AppController::setGridScrollY(double y)
{
    if (qFuzzyCompare(m_gridScrollY + 1.0, y + 1.0)) {
        return;
    }
    m_gridScrollY = y;
    emit gridScrollYChanged();
}

int AppController::gridFirstIndex() const
{
    return m_gridFirstIndex;
}

// 滚动位置写进 QSettings，下次启动 App 直接回到上次那一行。
// 滚动时这个 setter 会被高频调用，直接写盘会拖慢滚动，
// 所以内存里立即更新，落盘用一个 800ms 的单次定时器节流。
void AppController::setGridFirstIndex(int index)
{
    if (m_gridFirstIndex == index) {
        return;
    }
    m_gridFirstIndex = index;
    emit gridFirstIndexChanged();

    if (!m_scrollSaveTimer) {
        m_scrollSaveTimer = new QTimer(this);
        m_scrollSaveTimer->setSingleShot(true);
        m_scrollSaveTimer->setInterval(800);
        connect(m_scrollSaveTimer, &QTimer::timeout, this, [this]() {
            QSettings settings;
            settings.setValue(QStringLiteral("grid/firstIndex"), m_gridFirstIndex);
        });
    }
    m_scrollSaveTimer->start();
}

int AppController::columnCount() const
{
    return m_columnCount;
}

void AppController::setColumnCount(int count)
{
    count = qBound(1, count, 4);
    if (m_columnCount == count) {
        return;
    }
    m_columnCount = count;
    QSettings settings;
    settings.setValue(QStringLiteral("grid/columns"), count);
    // 列数变了，同一个行号对应的画面完全不同，归零
    resetListPosition();
    emit columnCountChanged();
}

QVariantList AppController::historyList() const
{
    // 用索引查，不再对每条历史遍历全量。
    // 原来最坏是 100 x 2243 = 22 万次元素访问，再加上每条一次 QSettings 构造。
    QVariantList out;
    out.reserve(m_history.size());
    for (const QString &comicId : std::as_const(m_history)) {
        const auto it = m_indexById.constFind(comicId);
        if (it == m_indexById.constEnd()) {
            continue;   // 已不在库里（被删或换了文件夹）
        }
        const QJsonObject obj = m_allComics.at(it.value()).toObject();

        QVariantMap item;
        item[QStringLiteral("comicId")] = comicId;
        item[QStringLiteral("title")] = obj["file_name"].toString();
        item[QStringLiteral("hash")] = obj["hash"].toString();
        item[QStringLiteral("pageCount")] = obj["num_pages"].toInt();
        item[QStringLiteral("currentPage")] = savedProgress(comicId);
        out.append(item);
    }
    return out;
}

void AppController::clearHistory()
{
    m_history.clear();
    QSettings settings;
    settings.remove(QStringLiteral("history"));
    emit historyChanged();
}

void AppController::openComicFromHistory(const QString &comicId)
{
    // 历史里的书可能被「已看过」或搜索过滤掉，先清过滤再定位，
    // 否则详情页拿不到索引，进去是空的
    clearAuthorFilter();
    setShowFinished(false);
    setShowFavorites(false);
    setFilter(QString());

    m_currentComicId = comicId;
    emit currentComicIdChanged(comicId);
}

QString AppController::currentAuthor() const
{
    if (m_currentComicId.isEmpty()) {
        return QString();
    }
    // 走索引，不再遍历全量。这个函数在 QML 里有多处绑定，
    // 原来每次求值都要把 2243 条扫一遍。
    const auto it = m_indexById.constFind(m_currentComicId);
    if (it == m_indexById.constEnd()) {
        return QString();
    }
    return extractAuthor(m_allComics.at(it.value()).toObject()["file_name"].toString());
}

void AppController::filterByAuthor(const QString &author)
{
    if (author.isEmpty()) {
        return;
    }
    m_authorFilterIsCircle = false;
    m_authorFilter = author;
    emit authorFilterChanged();
    // 作者视图里不叠加“已看过/收藏”这些状态筛选，否则容易只看到空列表
    m_showFinished = false;
    m_showFavorites = false;
    emit showFinishedChanged();
    emit showFavoritesChanged();
    // 回到列表
    setProperty("selectedComicId", "");
    resetListPage();
    repopulateComicsModel();
}

QString AppController::currentCircle() const
{
    if (m_currentComicId.isEmpty()) {
        return QString();
    }
    const auto it = m_indexById.constFind(m_currentComicId);
    if (it == m_indexById.constEnd()) {
        return QString();
    }
    return extractCircle(m_allComics.at(it.value()).toObject()["file_name"].toString());
}

void AppController::filterByCircle(const QString &circle)
{
    if (circle.isEmpty()) {
        return;
    }
    // 复用作者筛选的展示逻辑：按社团名过滤列表
    m_authorFilterIsCircle = true;
    m_authorFilter = circle;
    emit authorFilterChanged();
    m_showFinished = false;
    m_showFavorites = false;
    emit showFinishedChanged();
    emit showFavoritesChanged();
    setProperty("selectedComicId", "");
    resetListPage();
    repopulateComicsModel();
}

void AppController::clearAuthorFilter()
{
    if (m_authorFilter.isEmpty()) {
        return;
    }
    m_authorFilter.clear();
    m_authorFilterIsCircle = false;
    emit authorFilterChanged();
    resetListPage();
    repopulateComicsModel();
}

void AppController::resetListPage()
{
    if (m_listPage == 0) {
        return;
    }
    m_listPage = 0;
    emit listPageChanged();
}

bool AppController::pagedMode() const
{
    return m_pagedMode;
}

void AppController::setPagedMode(bool on)
{
    if (m_pagedMode == on) {
        return;
    }
    m_pagedMode = on;
    QSettings settings;
    settings.setValue(QStringLiteral("view/pagedMode"), on);

    m_listPage = 0;
    resetListPosition();
    emit pagedModeChanged();
    emit listPageChanged();
    repopulateComicsModel();
}

int AppController::pageSize() const
{
    return m_pageSize;
}

void AppController::setPageSize(int size)
{
    size = qBound(1, size, 2000);
    if (m_pageSize == size) {
        return;
    }
    m_pageSize = size;
    QSettings settings;
    settings.setValue(QStringLiteral("view/pageSize"), size);

    m_listPage = 0;
    resetListPosition();
    emit pageSizeChanged();
    emit listPageChanged();
    repopulateComicsModel();
}

int AppController::listPage() const
{
    return m_listPage;
}

void AppController::setListPage(int page)
{
    if (!m_pagedMode) {
        return;
    }
    const int target = qBound(0, page, qMax(0, m_listPageCount - 1));
    if (target == m_listPage) {
        return;
    }
    m_listPage = target;
    resetListPosition();
    emit listPageChanged();
    repopulateComicsModel();
}

int AppController::listPageCount() const
{
    return m_listPageCount;
}

void AppController::nextListPage()
{
    setListPage(m_listPage + 1);
}

void AppController::prevListPage()
{
    setListPage(m_listPage - 1);
}

int AppController::progressRevision() const
{
    return m_progressRevision;
}

QNetworkRequestFactory AppController::apiFactory() const
{
    return m_requestFactory;
}
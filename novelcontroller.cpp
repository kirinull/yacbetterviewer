#include "novelcontroller.h"
#include "synccontroller.h"

#include <QDateTime>
#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSet>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QUrlQuery>
#include <QUuid>

namespace {
constexpr int kDefaultPort = 8894;
constexpr int kRefreshIntervalMs = 2000;
}

// ---------------------------------------------------------------- NovelListModel

NovelListModel::NovelListModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int NovelListModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant NovelListModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_rows.size()) {
        return {};
    }
    const QVariantMap &row = m_rows.at(index.row());
    switch (role) {
    case IdRole: return row.value(QStringLiteral("id"));
    case TitleRole: return row.value(QStringLiteral("title"));
    case AuthorRole: return row.value(QStringLiteral("author"));
    case SeriesRole: return row.value(QStringLiteral("series"));
    case CoverRole: return row.value(QStringLiteral("cover"));
    case PercentRole: return row.value(QStringLiteral("percent"));
    case ChapterRole: return row.value(QStringLiteral("chapter"));
    case IndexRole: return row.value(QStringLiteral("index"));
    case CountRole: return row.value(QStringLiteral("count"));
    case FormatRole: return row.value(QStringLiteral("format"));
    case FavoriteRole: return row.value(QStringLiteral("favorite"));
    case FinishedRole: return row.value(QStringLiteral("finished"));
    case DepthRole: return row.value(QStringLiteral("depth"));
    default: return {};
    }
}

QHash<int, QByteArray> NovelListModel::roleNames() const
{
    return {
        { IdRole, "id" },
        { TitleRole, "title" },
        { AuthorRole, "author" },
        { SeriesRole, "series" },
        { CoverRole, "cover" },
        { PercentRole, "percent" },
        { ChapterRole, "chapter" },
        { IndexRole, "index" },
        { CountRole, "count" },
        { FormatRole, "format" },
        { FavoriteRole, "favorite" },
        { FinishedRole, "finished" },
        { DepthRole, "depth" },
    };
}

void NovelListModel::setRows(const QVector<QVariantMap> &rows)
{
    beginResetModel();
    m_rows = rows;
    endResetModel();
}

void NovelListModel::clear()
{
    setRows({});
}

void NovelListModel::setFlag(const QString &id, const QString &field, bool value)
{
    if (id.isEmpty()) {
        return;
    }
    for (int i = 0; i < m_rows.size(); ++i) {
        if (m_rows.at(i).value(QStringLiteral("id")).toString() != id) {
            continue;
        }
        m_rows[i].insert(field, value);
        const QModelIndex idx = index(i, 0);
        emit dataChanged(idx, idx, {field == QStringLiteral("favorite") ? FavoriteRole : FinishedRole});
    }
}

QVariantMap NovelListModel::row(int i) const
{
    return (i >= 0 && i < m_rows.size()) ? m_rows.at(i) : QVariantMap();
}

// ---------------------------------------------------------------- NovelController

NovelController::NovelController(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_baseUrl = settings.value(QStringLiteral("novel/baseUrl")).toString();
    if (m_baseUrl.isEmpty()) {
        // 默认跟漫画服务器同一台机器，端口换成小说服务的
        QString server = settings.value(QStringLiteral("server_url")).toString().trimmed();
        if (!server.isEmpty()) {
            if (!server.contains(QStringLiteral("://"))) {
                server.prepend(QStringLiteral("http://"));
            }
            const QUrl url(server);
            if (!url.host().isEmpty()) {
                m_baseUrl = QStringLiteral("http://%1:%2").arg(url.host()).arg(kDefaultPort);
            }
        }
    }
    if (m_baseUrl.isEmpty()) {
        m_baseUrl = QStringLiteral("http://127.0.0.1:%1").arg(kDefaultPort);
    }

    loadUserData();
    setupSync();

    m_toastTimer = new QTimer(this);
    m_toastTimer->setSingleShot(true);
    m_toastTimer->setInterval(2200);
    connect(m_toastTimer, &QTimer::timeout, this, [this]() {
        m_toast.clear();
        emit toastChanged();
    });
}

void NovelController::setBaseUrl(const QString &url)
{
    QString u = url.trimmed();
    while (u.endsWith(QLatin1Char('/'))) {
        u.chop(1);
    }
    if (!u.isEmpty() && !u.contains(QStringLiteral("://"))) {
        u.prepend(QStringLiteral("http://"));
    }
    if (u == m_baseUrl) {
        return;
    }
    m_baseUrl = u;
    QSettings().setValue(QStringLiteral("novel/baseUrl"), u);
    emit baseUrlChanged();
    if (m_view == QStringLiteral("shelf")) {
        refresh();
        refreshSeries();
        refreshFolders();
        refreshAuthors();
    }
}

void NovelController::setState(int s)
{
    if (m_state == s) {
        return;
    }
    m_state = s;
    emit stateChanged();
}

void NovelController::setError(const QString &e)
{
    m_error = e;
    emit errorMessageChanged();
    setState(Error);
}

void NovelController::getJson(const QString &path,
                              const std::function<void(const QJsonDocument &)> &ok,
                              const std::function<void(const QString &)> &fail)
{
    QNetworkRequest request(QUrl(m_baseUrl + path));
    request.setTransferTimeout(10000);
    request.setRawHeader("Accept", "application/json");
    QNetworkReply *reply = m_nam.get(request);
    connect(reply, &QNetworkReply::finished, this, [reply, ok, fail]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            fail(reply->errorString());
            return;
        }
        QJsonParseError err {};
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll(), &err);
        if (err.error != QJsonParseError::NoError) {
            fail(QStringLiteral("返回内容不是 JSON：%1").arg(err.errorString()));
            return;
        }
        ok(doc);
    });
}

void NovelController::openShelf()
{
    if (m_view != QStringLiteral("shelf")) {
        m_view = QStringLiteral("shelf");
        emit viewChanged();
    }
    refresh();
    if (m_series.rowCount() == 0) {
        refreshSeries();
    }
    if (m_folders.rowCount() == 0) {
        refreshFolders();
    }
    if (m_authors.rowCount() == 0) {
        refreshAuthors();
    }
}

void NovelController::closeShelf()
{
    if (m_view.isEmpty()) {
        return;
    }
    m_view.clear();
    emit viewChanged();
}

void NovelController::setFilter(const QString &f)
{
    if (m_filter == f) {
        return;
    }
    m_filter = f;
    emit filterChanged();
    if (m_view == QStringLiteral("shelf")) {
        refresh();
    }
}

void NovelController::setSeriesFilter(const QString &s)
{
    if (m_seriesFilter == s) {
        return;
    }
    m_seriesFilter = s;
    emit seriesFilterChanged();
    // 筛选可能从详情页 chip 触发，不限定当前视图
    refresh();
}

void NovelController::setFolderFilter(const QString &f)
{
    if (m_folderFilter == f) {
        return;
    }
    m_folderFilter = f;
    emit folderFilterChanged();
    refresh();
}

void NovelController::setAuthorFilter(const QString &a)
{
    if (m_authorFilter == a) {
        return;
    }
    m_authorFilter = a;
    qWarning("novel authorFilter=%s view=%s", qPrintable(a), qPrintable(m_view));
    emit authorFilterChanged();
    // 详情页点作者 chip 时视图还是 detail，这里必须照样重新拉取书架
    refresh();
}

void NovelController::setSort(const QString &s)
{
    if (m_sort == s) {
        return;
    }
    m_sort = s;
    QSettings().setValue(QStringLiteral("novel/sort"), s);
    emit sortChanged();
    if (m_view == QStringLiteral("shelf")) {
        refresh();
    }
}

void NovelController::setListView(const QString &v)
{
    if (m_listView == v) {
        return;
    }
    m_listView = v;
    emit listViewChanged();
    if (m_view == QStringLiteral("shelf")) {
        refresh();
    }
}

void NovelController::openBookmarks()
{
    m_view = QStringLiteral("bookmarks");
    emit viewChanged();
}

void NovelController::closeBookmarks()
{
    // 从详情页进来的回详情页，否则回书架
    m_view = m_selectedBookId.isEmpty() ? QStringLiteral("shelf") : QStringLiteral("detail");
    emit viewChanged();
}

void NovelController::refresh()
{
    setState(Loading);
    m_error.clear();
    emit errorMessageChanged();

    QUrlQuery query;
    if (!m_filter.isEmpty()) {
        query.addQueryItem(QStringLiteral("q"), m_filter);
    }
    if (!m_seriesFilter.isEmpty()) {
        query.addQueryItem(QStringLiteral("series"), m_seriesFilter);
    }
    if (!m_folderFilter.isEmpty()) {
        query.addQueryItem(QStringLiteral("folder"), m_folderFilter);
    }
    if (!m_authorFilter.isEmpty()) {
        query.addQueryItem(QStringLiteral("author"), m_authorFilter);
    }
    query.addQueryItem(QStringLiteral("sort"), m_sort);
    QString path = QStringLiteral("/api/books");
    qWarning("novel refresh filter=%s author=%s", qPrintable(m_filter), qPrintable(m_authorFilter));
    if (!query.isEmpty()) {
        path += QLatin1Char('?');
        path += query.toString(QUrl::FullyEncoded);
    }

    getJson(path, [this](const QJsonDocument &doc) {
        const QJsonArray arr = doc.array();
        QVector<QVariantMap> rows;
        rows.reserve(arr.size());
        for (const QJsonValue &v : arr) {
            const QJsonObject o = v.toObject();
            const QString id = o.value(QStringLiteral("id")).toString();
            double percent = o.value(QStringLiteral("percent")).toDouble();
            int chapter = o.value(QStringLiteral("chapter")).toInt();

            // 本机进度比服务端新，优先用本地
            const QString localJson = QSettings()
                .value(QStringLiteral("novel/progress/%1").arg(id)).toString();
            if (!localJson.isEmpty()) {
                const QJsonObject local = QJsonDocument::fromJson(localJson.toUtf8()).object();
                percent = local.value(QStringLiteral("percent")).toDouble();
                chapter = local.value(QStringLiteral("chapter")).toInt();
            }

            QVariantMap row;
            row.insert(QStringLiteral("id"), id);
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("title")).toString());
            row.insert(QStringLiteral("author"), o.value(QStringLiteral("author")).toString());
            row.insert(QStringLiteral("series"), o.value(QStringLiteral("series")).toString());
            row.insert(QStringLiteral("cover"), o.value(QStringLiteral("cover")).toBool());
            row.insert(QStringLiteral("format"), o.value(QStringLiteral("format")).toString());
            row.insert(QStringLiteral("folder"), o.value(QStringLiteral("folder")).toString());
            row.insert(QStringLiteral("chapters"), o.value(QStringLiteral("chapters")).toInt());
            row.insert(QStringLiteral("percent"), percent);
            row.insert(QStringLiteral("chapter"), chapter);
            row.insert(QStringLiteral("favorite"), m_favorites.contains(id));
            row.insert(QStringLiteral("finished"), m_finished.contains(id));
            if (m_listView == QStringLiteral("favorites") && !m_favorites.contains(id)) {
                continue;
            }
            if (m_listView == QStringLiteral("finished") && !m_finished.contains(id)) {
                continue;
            }
            rows.append(row);
        }
        m_books.setRows(rows);
        m_totalCount = arr.size();
        setState(Ready);
        emit booksChanged();
    }, [this](const QString &err) {
        setError(QStringLiteral("连接小说服务失败：%1").arg(err));
    });
}

void NovelController::refreshSeries()
{
    getJson(QStringLiteral("/api/series"), [this](const QJsonDocument &doc) {
        QVector<QVariantMap> rows;
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            QVariantMap row;
            row.insert(QStringLiteral("count"), o.value(QStringLiteral("count")).toInt());
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("name")).toString());
            row.insert(QStringLiteral("id"), o.value(QStringLiteral("coverBookId")).toString());
            rows.append(row);
        }
        m_series.setRows(rows);
    }, [](const QString &) {
        // 系列列表失败不影响书架
    });
}

void NovelController::refreshFolders()
{
    getJson(QStringLiteral("/api/folders"), [this](const QJsonDocument &doc) {
        QVector<QVariantMap> rows;
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            QVariantMap row;
            row.insert(QStringLiteral("id"), o.value(QStringLiteral("path")).toString());
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("name")).toString());
            row.insert(QStringLiteral("count"), o.value(QStringLiteral("total")).toInt());
            row.insert(QStringLiteral("depth"), o.value(QStringLiteral("depth")).toInt());
            rows.append(row);
        }
        m_folders.setRows(rows);
    }, [](const QString &) {});
}

void NovelController::refreshAuthors()
{
    getJson(QStringLiteral("/api/authors"), [this](const QJsonDocument &doc) {
        QVector<QVariantMap> rows;
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            QVariantMap row;
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("name")).toString());
            row.insert(QStringLiteral("count"), o.value(QStringLiteral("count")).toInt());
            rows.append(row);
        }
        m_authors.setRows(rows);
    }, [](const QString &) {});
}

void NovelController::resetBookState()
{
    m_bookId.clear();
    m_bookTitle.clear();
    m_bookAuthor.clear();
    m_bookSeries.clear();
    m_chapterCount = 0;
    m_chapterIndex = -1;
    m_chapterTitle.clear();
    m_blocks.clear();
    m_resumeBlock = 0;
    m_resumeChapter = -1;
    m_progress = 0.0;
    m_chapters.clear();
    m_chapterLoading = false;
    emit bookChanged();
    emit chapterChanged();
    emit blocksChanged();
    emit resumeChanged();
    emit progressChanged();
    emit chapterLoadingChanged();
}

void NovelController::openBook(const QString &id)
{
    if (id.isEmpty()) {
        return;
    }
    resetBookState();
    m_bookId = id;
    m_selectedBookId = id;
    emit selectedBookChanged();
    pushHistory(id, bookTitleFor(id));
    if (m_view != QStringLiteral("reader")) {
        m_view = QStringLiteral("reader");
        emit viewChanged();
    }
    emit bookChanged();

    m_chapterLoading = true;
    emit chapterLoadingChanged();

    getJson(QStringLiteral("/api/books/%1").arg(id), [this](const QJsonDocument &doc) {
        const QJsonObject o = doc.object();
        m_bookTitle = o.value(QStringLiteral("title")).toString();
        m_bookAuthor = o.value(QStringLiteral("author")).toString();
        m_bookSeries = o.value(QStringLiteral("series")).toString();
        m_chapterCount = o.value(QStringLiteral("chapterCount")).toInt();
        emit bookChanged();
    }, [this](const QString &) {
        // 书籍信息失败不阻断正文，章节列表和正文照常加载
    });

    // 从书签/历史跳转时直接定位到指定章节
    if (m_forceChapter >= 0) {
        const int fc = m_forceChapter;
        const int fb = m_forceBlock;
        m_forceChapter = -1;
        m_forceBlock = 0;
        loadStructure(id, fc, fb);
        return;
    }

    // 本机进度优先；本机没有就问服务端（换设备时靠这个续读）
    const QString localJson = QSettings()
        .value(QStringLiteral("novel/progress/%1").arg(id)).toString();
    if (!localJson.isEmpty()) {
        const QJsonObject o = QJsonDocument::fromJson(localJson.toUtf8()).object();
        m_progress = o.value(QStringLiteral("percent")).toDouble();
        emit progressChanged();
        loadStructure(id, o.value(QStringLiteral("chapter")).toInt(),
                      o.value(QStringLiteral("block")).toInt());
        return;
    }

    getJson(QStringLiteral("/api/progress/%1").arg(id), [this, id](const QJsonDocument &doc) {
        const QJsonObject o = doc.object();
        m_progress = o.value(QStringLiteral("percent")).toDouble();
        emit progressChanged();
        loadStructure(id, o.value(QStringLiteral("chapter")).toInt(),
                      o.value(QStringLiteral("block")).toInt());
    }, [this, id](const QString &) {
        loadStructure(id, 0, 0);
    });
}

void NovelController::loadStructure(const QString &id, int startChapter, int startBlock)
{
    getJson(QStringLiteral("/api/books/%1/chapters").arg(id),
            [this, startChapter, startBlock](const QJsonDocument &doc) {
        QVector<QVariantMap> rows;
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            QVariantMap row;
            row.insert(QStringLiteral("index"), o.value(QStringLiteral("index")).toInt());
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("title")).toString());
            rows.append(row);
        }
        m_chapters.setRows(rows);
        if (!rows.isEmpty()) {
            const int idx = qBound(0, startChapter, int(rows.size()) - 1);
            m_resumeChapter = idx;
            m_resumeBlock = (idx == startChapter) ? startBlock : 0;
            emit resumeChanged();
            openChapter(idx);
        } else {
            m_chapterLoading = false;
            emit chapterLoadingChanged();
        }
    }, [this](const QString &err) {
        m_chapterLoading = false;
        emit chapterLoadingChanged();
        setError(QStringLiteral("加载目录失败：%1").arg(err));
    });
}

void NovelController::openChapter(int index)
{
    if (m_bookId.isEmpty() || index < 0) {
        return;
    }
    if (m_chapterCount > 0 && index >= m_chapterCount) {
        return;
    }
    m_chapterLoading = true;
    emit chapterLoadingChanged();
    getJson(QStringLiteral("/api/books/%1/chapter/%2").arg(m_bookId).arg(index),
            [this, index](const QJsonDocument &doc) {
        const QJsonObject o = doc.object();
        if (m_chapterCount <= 0) {
            m_chapterCount = o.value(QStringLiteral("count")).toInt();
            emit bookChanged();
        }
        QVariantList blocks;
        for (const QJsonValue &v : o.value(QStringLiteral("blocks")).toArray()) {
            const QJsonObject b = v.toObject();
            const QString type = b.value(QStringLiteral("t")).toString();
            QVariantMap item;
            if (type == QStringLiteral("img")) {
                item.insert(QStringLiteral("type"), QStringLiteral("img"));
                item.insert(QStringLiteral("url"), imageUrl(b.value(QStringLiteral("url")).toString()));
            } else {
                item.insert(QStringLiteral("type"), type == QStringLiteral("h")
                                ? QStringLiteral("h") : QStringLiteral("p"));
                item.insert(QStringLiteral("text"), b.value(QStringLiteral("x")).toString());
            }
            blocks.append(item);
        }
        m_chapterIndex = index;
        m_chapterTitle = o.value(QStringLiteral("title")).toString();
        m_blocks = blocks;
        m_chapterLoading = false;
        if (m_state == Error) {
            m_error.clear();
            emit errorMessageChanged();
            setState(Ready);
        }
        emit chapterChanged();
        emit blocksChanged();
        emit chapterLoadingChanged();
    }, [this](const QString &err) {
        m_chapterLoading = false;
        emit chapterLoadingChanged();
        setError(QStringLiteral("加载章节失败：%1").arg(err));
    });
}

void NovelController::nextChapter()
{
    if (m_chapterIndex + 1 < m_chapterCount) {
        m_resumeBlock = 0;
        m_resumeChapter = -1;
        emit resumeChanged();
        openChapter(m_chapterIndex + 1);
    }
}

void NovelController::prevChapter()
{
    if (m_chapterIndex > 0) {
        m_resumeBlock = 0;
        m_resumeChapter = -1;
        emit resumeChanged();
        openChapter(m_chapterIndex - 1);
    }
}

void NovelController::closeBook()
{
    // 退出阅读时把待写的进度立刻落盘，回到详情页百分比才是新的
    if (m_pendingDirty) {
        flushProgress();
    }
    // 返回详情页（与漫画一致）；没有选中书则回书架
    m_blocks.clear();
    // chapterIndex 保留：详情页目录靠它标出上次读到的那章
    m_chapterTitle.clear();
    m_chapterLoading = false;
    emit blocksChanged();
    emit chapterChanged();
    emit chapterLoadingChanged();
    m_view = m_selectedBookId.isEmpty() ? QStringLiteral("shelf") : QStringLiteral("detail");
    emit viewChanged();
    refresh();
}

void NovelController::closeDetail()
{
    m_selectedBookId.clear();
    emit selectedBookChanged();
    m_view = QStringLiteral("shelf");
    emit viewChanged();
    // 不重填书架：收藏 / 已读完在详情页已立即写回模型，
    // 重填会让列表回顶，破坏返回位置
}

void NovelController::selectBook(const QString &id)
{
    qDebug("novel selectBook %s", qPrintable(id));
    if (id.isEmpty()) {
        return;
    }
    m_selectedBookId = id;
    m_bookId = id;
    m_bookTitle.clear();
    m_bookAuthor.clear();
    m_bookSeries.clear();
    m_chapterCount = 0;
    m_progress = 0;
    emit selectedBookChanged();
    emit bookChanged();
    m_view = QStringLiteral("detail");
    emit viewChanged();

    getJson(QStringLiteral("/api/books/%1").arg(id), [this](const QJsonDocument &doc) {
        const QJsonObject o = doc.object();
        m_bookTitle = o.value(QStringLiteral("title")).toString();
        m_bookAuthor = o.value(QStringLiteral("author")).toString();
        m_bookSeries = o.value(QStringLiteral("series")).toString();
        m_chapterCount = o.value(QStringLiteral("chapterCount")).toInt();
        emit bookChanged();
    }, [](const QString &) {});

    // 详情页的目录：与阅读器共用同一个模型，打开阅读时会被重新加载
    getJson(QStringLiteral("/api/books/%1/chapters").arg(id), [this, id](const QJsonDocument &doc) {
        if (m_selectedBookId != id) {
            return;
        }
        QVector<QVariantMap> rows;
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            QVariantMap row;
            row.insert(QStringLiteral("index"), o.value(QStringLiteral("index")).toInt());
            row.insert(QStringLiteral("title"), o.value(QStringLiteral("title")).toString());
            rows.append(row);
        }
        m_chapters.setRows(rows);
    }, [](const QString &) {});

    const QString localJson = QSettings()
        .value(QStringLiteral("novel/progress/%1").arg(id)).toString();
    if (!localJson.isEmpty()) {
        const QJsonObject o = QJsonDocument::fromJson(localJson.toUtf8()).object();
        m_progress = o.value(QStringLiteral("percent")).toDouble();
        m_chapterIndex = o.value(QStringLiteral("chapter")).toInt();
        emit progressChanged();
        emit chapterChanged();
    }
}

void NovelController::startReading()
{
    if (m_selectedBookId.isEmpty()) {
        return;
    }
    openBook(m_selectedBookId);
}

void NovelController::openBookAt(const QString &id, int chapter, int block)
{
    if (id.isEmpty()) {
        return;
    }
    m_forceChapter = qMax(0, chapter);
    m_forceBlock = qMax(0, block);
    openBook(id);
}

QString NovelController::coverUrl(const QString &id) const
{
    if (id.isEmpty()) {
        return {};
    }
    return QStringLiteral("%1/api/books/%2/cover").arg(m_baseUrl, id);
}

QString NovelController::imageUrl(const QString &path) const
{
    if (path.startsWith(QStringLiteral("http"))) {
        return path;
    }
    return m_baseUrl + path;
}

void NovelController::saveProgress(int chapter, int block, int offset)
{
    Q_UNUSED(offset)
    if (m_bookId.isEmpty() || m_chapterCount <= 0) {
        return;
    }

    const double within = m_blocks.isEmpty() ? 0.0
                                            : double(block) / double(m_blocks.size());
    const double percent = qBound(0.0, (double(chapter) + within) / double(m_chapterCount), 1.0);
    m_progress = percent;
    emit progressChanged();

    QJsonObject o;
    o.insert(QStringLiteral("chapter"), chapter);
    o.insert(QStringLiteral("block"), block);
    o.insert(QStringLiteral("percent"), percent);
    QSettings().setValue(QStringLiteral("novel/progress/%1").arg(m_bookId),
                         QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact)));

    m_pendingChapter = chapter;
    m_pendingBlock = block;
    m_pendingPercent = percent;
    if (!m_pendingDirty) {
        m_pendingDirty = true;
        QTimer::singleShot(kRefreshIntervalMs, this, [this]() { flushProgress(); });
    }
}

void NovelController::flushProgress()
{
    if (!m_pendingDirty || m_bookId.isEmpty() || m_pendingChapter < 0) {
        m_pendingDirty = false;
        return;
    }
    m_pendingDirty = false;

    QJsonObject o;
    o.insert(QStringLiteral("chapter"), m_pendingChapter);
    o.insert(QStringLiteral("block"), m_pendingBlock);
    o.insert(QStringLiteral("offset"), 0);
    o.insert(QStringLiteral("percent"), m_pendingPercent);
    const QByteArray body = QJsonDocument(o).toJson(QJsonDocument::Compact);

    QNetworkRequest request(QUrl(QStringLiteral("%1/api/progress/%2").arg(m_baseUrl, m_bookId)));
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    request.setTransferTimeout(6000);
    QNetworkReply *reply = m_nam.put(request, body);
    connect(reply, &QNetworkReply::finished, reply, &QNetworkReply::deleteLater);
}

// ---------------------------------------------------------------- 收藏 / 归档 / 书签 / 历史

QString NovelController::bookTitleFor(const QString &bookId) const
{
    for (int i = 0; i < m_books.rowCount(); ++i) {
        const QVariantMap row = m_books.row(i);
        if (row.value(QStringLiteral("id")).toString() == bookId) {
            return row.value(QStringLiteral("title")).toString();
        }
    }
    return m_bookTitle;
}

void NovelController::loadUserData()
{
    QSettings settings;
    m_favorites.clear();
    for (const QString &id : settings.value(QStringLiteral("novel/favorites")).toStringList()) {
        m_favorites.insert(id);
    }
    m_finished.clear();
    for (const QString &id : settings.value(QStringLiteral("novel/finished")).toStringList()) {
        m_finished.insert(id);
    }
    m_bookmarks = QJsonDocument::fromJson(
        settings.value(QStringLiteral("novel/bookmarks")).toString().toUtf8()).array().toVariantList();
    m_history = QJsonDocument::fromJson(
        settings.value(QStringLiteral("novel/history")).toString().toUtf8()).array().toVariantList();
    m_sort = settings.value(QStringLiteral("novel/sort"), QStringLiteral("added")).toString();
}

void NovelController::saveUserData()
{
    QSettings settings;
    settings.setValue(QStringLiteral("novel/favorites"), QStringList(m_favorites.values()));
    settings.setValue(QStringLiteral("novel/finished"), QStringList(m_finished.values()));
    settings.setValue(QStringLiteral("novel/bookmarks"),
                      QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(m_bookmarks))
                                            .toJson(QJsonDocument::Compact)));
    settings.setValue(QStringLiteral("novel/history"),
                      QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(m_history))
                                            .toJson(QJsonDocument::Compact)));
    settings.setValue(QStringLiteral("novel/sort"), m_sort);
}

bool NovelController::isFavorite(const QString &id) const
{
    return m_favorites.contains(id);
}

void NovelController::showToast(const QString &text)
{
    m_toast = text;
    emit toastChanged();
    if (m_toastTimer) {
        m_toastTimer->start();
    }
}

void NovelController::toggleFavorite(const QString &id)
{
    if (id.isEmpty()) {
        return;
    }
    const bool value = !m_favorites.contains(id);
    if (value) {
        m_favorites.insert(id);
    } else {
        m_favorites.remove(id);
    }
    saveUserData();
    m_books.setFlag(id, QStringLiteral("favorite"), value);
    emit favoritesChanged();
    if (m_listView == QStringLiteral("favorites")) {
        refresh();
    }
    QVariantMap v;
    v.insert(QStringLiteral("value"), value);
    SyncController::instance()->pushField(QStringLiteral("novel:%1").arg(id),
                                          QStringLiteral("favorite"), v);
    showToast(value ? QStringLiteral("已加入收藏") : QStringLiteral("已取消收藏"));
}

bool NovelController::isFinished(const QString &id) const
{
    return m_finished.contains(id);
}

void NovelController::markFinished(const QString &id, bool finished)
{
    if (id.isEmpty()) {
        return;
    }
    if (finished) {
        m_finished.insert(id);
    } else {
        m_finished.remove(id);
    }
    saveUserData();
    m_books.setFlag(id, QStringLiteral("finished"), finished);
    emit finishedChanged();
    if (m_listView == QStringLiteral("finished")) {
        refresh();
    }
    QVariantMap v;
    v.insert(QStringLiteral("value"), finished);
    SyncController::instance()->pushField(QStringLiteral("novel:%1").arg(id),
                                          QStringLiteral("finished"), v);
    showToast(finished ? QStringLiteral("已标记为读完") : QStringLiteral("已移出已读完"));
}

QVariantList NovelController::bookmarksFor(const QString &bookId) const
{
    QVariantList out;
    for (const QVariant &v : m_bookmarks) {
        const QVariantMap b = v.toMap();
        if (b.value(QStringLiteral("bookId")).toString() == bookId) {
            out.append(b);
        }
    }
    return out;
}

void NovelController::addBookmarkHere(int chapter, int block, const QString &note)
{
    if (m_bookId.isEmpty()) {
        return;
    }
    QString snippet;
    if (block >= 0 && block < m_blocks.size()) {
        snippet = m_blocks.at(block).toMap().value(QStringLiteral("text")).toString().left(40);
    }
    const QString id = QStringLiteral("b_%1").arg(
        QUuid::createUuid().toString(QUuid::WithoutBraces).left(8));
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    QVariantMap b;
    b.insert(QStringLiteral("id"), id);
    b.insert(QStringLiteral("bookId"), m_bookId);
    b.insert(QStringLiteral("bookTitle"), m_bookTitle);
    b.insert(QStringLiteral("chapter"), chapter);
    b.insert(QStringLiteral("chapterTitle"), m_chapterTitle);
    b.insert(QStringLiteral("block"), block);
    b.insert(QStringLiteral("offset"), 0);
    b.insert(QStringLiteral("note"), note);
    b.insert(QStringLiteral("snippet"), snippet);
    b.insert(QStringLiteral("created"), now);
    b.insert(QStringLiteral("updated"), now);
    m_bookmarks.prepend(b);
    saveUserData();
    emit bookmarksChanged();
    SyncController::instance()->pushBookmark(QStringLiteral("novel:%1").arg(m_bookId), b);
    showToast(QStringLiteral("已添加书签"));
}

void NovelController::removeBookmark(const QString &bookId, const QString &bookmarkId)
{
    for (int i = 0; i < m_bookmarks.size(); ++i) {
        const QVariantMap b = m_bookmarks.at(i).toMap();
        if (b.value(QStringLiteral("bookId")).toString() == bookId
            && b.value(QStringLiteral("id")).toString() == bookmarkId) {
            m_bookmarks.removeAt(i);
            break;
        }
    }
    saveUserData();
    emit bookmarksChanged();
    SyncController::instance()->deleteBookmark(QStringLiteral("novel:%1").arg(bookId), bookmarkId);
    showToast(QStringLiteral("已删除书签"));
}

void NovelController::openBookmark(const QString &bookId, const QString &bookmarkId)
{
    for (const QVariant &v : std::as_const(m_bookmarks)) {
        const QVariantMap b = v.toMap();
        if (b.value(QStringLiteral("bookId")).toString() == bookId
            && b.value(QStringLiteral("id")).toString() == bookmarkId) {
            openBookAt(bookId, b.value(QStringLiteral("chapter")).toInt(),
                       b.value(QStringLiteral("block")).toInt());
            return;
        }
    }
}

void NovelController::pushHistory(const QString &bookId, const QString &title)
{
    if (bookId.isEmpty()) {
        return;
    }
    for (int i = 0; i < m_history.size(); ++i) {
        if (m_history.at(i).toMap().value(QStringLiteral("bookId")).toString() == bookId) {
            m_history.removeAt(i);
            break;
        }
    }
    QVariantMap h;
    h.insert(QStringLiteral("bookId"), bookId);
    h.insert(QStringLiteral("title"), title.isEmpty() ? bookTitleFor(bookId) : title);
    h.insert(QStringLiteral("opened"), QDateTime::currentMSecsSinceEpoch());
    h.insert(QStringLiteral("chapter"), m_chapterIndex);
    h.insert(QStringLiteral("percent"), m_progress);
    m_history.prepend(h);
    while (m_history.size() > 100) {
        m_history.removeLast();
    }
    saveUserData();
    emit historyChanged();
    QVariantMap v;
    v.insert(QStringLiteral("opened"), h.value(QStringLiteral("opened")));
    SyncController::instance()->pushField(QStringLiteral("novel:%1").arg(bookId),
                                          QStringLiteral("history"), v);
}

void NovelController::clearHistory()
{
    m_history.clear();
    saveUserData();
    emit historyChanged();
}

void NovelController::setupSync()
{
    SyncController *sync = SyncController::instance();
    connect(sync, &SyncController::flagReceived, this,
            [this](const QString &key, const QString &field, bool value, qint64) {
        if (!key.startsWith(QStringLiteral("novel:"))) {
            return;
        }
        const QString id = key.mid(6);
        if (field == QStringLiteral("favorite")) {
            if (value) {
                m_favorites.insert(id);
            } else {
                m_favorites.remove(id);
            }
            saveUserData();
            m_books.setFlag(id, QStringLiteral("favorite"), value);
            if (m_listView == QStringLiteral("favorites")) {
                refresh();
            }
            emit favoritesChanged();
        } else if (field == QStringLiteral("finished")) {
            if (value) {
                m_finished.insert(id);
            } else {
                m_finished.remove(id);
            }
            saveUserData();
            m_books.setFlag(id, QStringLiteral("finished"), value);
            if (m_listView == QStringLiteral("finished")) {
                refresh();
            }
            emit finishedChanged();
        }
    });
    connect(sync, &SyncController::bookmarkReceived, this,
            [this](const QString &key, const QVariantMap &bookmark) {
        if (!key.startsWith(QStringLiteral("novel:"))) {
            return;
        }
        QVariantMap b = bookmark;
        b.insert(QStringLiteral("bookId"), key.mid(6));
        for (int i = 0; i < m_bookmarks.size(); ++i) {
            const QVariantMap cur = m_bookmarks.at(i).toMap();
            if (cur.value(QStringLiteral("id")).toString() == b.value(QStringLiteral("id")).toString()
                && cur.value(QStringLiteral("bookId")).toString() == b.value(QStringLiteral("bookId")).toString()) {
                m_bookmarks[i] = b;
                saveUserData();
                emit bookmarksChanged();
                return;
            }
        }
        m_bookmarks.prepend(b);
        saveUserData();
        emit bookmarksChanged();
    });
    connect(sync, &SyncController::bookmarkDeleted, this,
            [this](const QString &key, const QString &bookmarkId) {
        if (!key.startsWith(QStringLiteral("novel:"))) {
            return;
        }
        const QString bookId = key.mid(6);
        for (int i = 0; i < m_bookmarks.size(); ++i) {
            const QVariantMap b = m_bookmarks.at(i).toMap();
            if (b.value(QStringLiteral("bookId")).toString() == bookId
                && b.value(QStringLiteral("id")).toString() == bookmarkId) {
                m_bookmarks.removeAt(i);
                saveUserData();
                emit bookmarksChanged();
                return;
            }
        }
    });
    connect(sync, &SyncController::historyReceived, this,
            [this](const QString &key, qint64 opened) {
        if (!key.startsWith(QStringLiteral("novel:"))) {
            return;
        }
        const QString id = key.mid(6);
        for (int i = 0; i < m_history.size(); ++i) {
            QVariantMap h = m_history.at(i).toMap();
            if (h.value(QStringLiteral("bookId")).toString() == id) {
                h.insert(QStringLiteral("opened"), opened);
                m_history.removeAt(i);
                m_history.prepend(h);
                saveUserData();
                emit historyChanged();
                return;
            }
        }
        QVariantMap h;
        h.insert(QStringLiteral("bookId"), id);
        h.insert(QStringLiteral("title"), bookTitleFor(id));
        h.insert(QStringLiteral("opened"), opened);
        m_history.prepend(h);
        saveUserData();
        emit historyChanged();
    });
    connect(sync, &SyncController::progressReceived, this,
            [this](const QString &key, const QVariantMap &value) {
        if (!key.startsWith(QStringLiteral("novel:"))) {
            return;
        }
        const QString id = key.mid(6);
        QJsonObject o;
        o.insert(QStringLiteral("chapter"), value.value(QStringLiteral("chapter")).toInt());
        o.insert(QStringLiteral("block"), value.value(QStringLiteral("block")).toInt());
        o.insert(QStringLiteral("percent"), value.value(QStringLiteral("percent")).toDouble());
        QSettings().setValue(QStringLiteral("novel/progress/%1").arg(id),
                             QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact)));
        if (id == m_bookId) {
            m_progress = value.value(QStringLiteral("percent")).toDouble();
            emit progressChanged();
        }
    });
}

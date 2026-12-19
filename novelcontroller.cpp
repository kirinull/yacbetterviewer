#include "novelcontroller.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QUrlQuery>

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
    if (m_view == QStringLiteral("shelf")) {
        refresh();
    }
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
    QString path = QStringLiteral("/api/books");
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
            row.insert(QStringLiteral("percent"), percent);
            row.insert(QStringLiteral("chapter"), chapter);
            rows.append(row);
        }
        m_books.setRows(rows);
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
    m_view = QStringLiteral("shelf");
    emit viewChanged();
    resetBookState();
    refresh();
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

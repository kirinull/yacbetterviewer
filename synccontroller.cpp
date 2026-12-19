#include "synccontroller.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <QUrlQuery>
#include <QUuid>

namespace {
SyncController *g_instance = nullptr;

qint64 nowMs()
{
    return QDateTime::currentMSecsSinceEpoch();
}
}

SyncController::SyncController(QObject *parent)
    : QObject(parent)
{
    g_instance = this;

    QSettings settings;
    m_deviceId = settings.value(QStringLiteral("sync/deviceId")).toString();
    if (m_deviceId.isEmpty()) {
        m_deviceId = QUuid::createUuid().toString(QUuid::WithoutBraces).left(12);
        settings.setValue(QStringLiteral("sync/deviceId"), m_deviceId);
    }
    m_cursor = settings.value(QStringLiteral("sync/cursor"), 0).toLongLong();
    m_enabled = settings.value(QStringLiteral("sync/enabled"), true).toBool();
    deriveBaseUrl();

    m_pushTimer = new QTimer(this);
    m_pushTimer->setSingleShot(true);
    m_pushTimer->setInterval(1500);
    connect(m_pushTimer, &QTimer::timeout, this, &SyncController::flush);

    m_retryTimer = new QTimer(this);
    m_retryTimer->setSingleShot(true);
    connect(m_retryTimer, &QTimer::timeout, this, [this]() {
        pull();
        if (!m_pending.isEmpty()) {
            schedulePush();
        }
    });

    m_pullTimer = new QTimer(this);
    m_pullTimer->setInterval(120000);
    connect(m_pullTimer, &QTimer::timeout, this, [this]() {
        if (m_enabled) {
            pull();
        }
    });
    m_pullTimer->start();

    loadPending();
    if (m_enabled) {
        QTimer::singleShot(800, this, [this]() { pull(); });
    }
}

SyncController *SyncController::instance()
{
    if (!g_instance) {
        g_instance = new SyncController();
    }
    return g_instance;
}

void SyncController::deriveBaseUrl()
{
    QSettings settings;
    QString novel = settings.value(QStringLiteral("novel/baseUrl")).toString();
    if (!novel.isEmpty()) {
        m_baseUrl = novel;
        return;
    }
    QString server = settings.value(QStringLiteral("server_url")).toString().trimmed();
    if (!server.isEmpty()) {
        if (!server.contains(QStringLiteral("://"))) {
            server.prepend(QStringLiteral("http://"));
        }
        const QUrl url(server);
        if (!url.host().isEmpty()) {
            m_baseUrl = QStringLiteral("http://%1:8894").arg(url.host());
        }
    }
    if (m_baseUrl.isEmpty()) {
        m_baseUrl = QStringLiteral("http://127.0.0.1:8894");
    }
}

void SyncController::setBaseUrl(const QString &url)
{
    QString u = url.trimmed();
    while (u.endsWith(QLatin1Char('/'))) {
        u.chop(1);
    }
    if (u == m_baseUrl) {
        return;
    }
    m_baseUrl = u;
    emit baseUrlChanged();
}

void SyncController::setEnabled(bool on)
{
    if (m_enabled == on) {
        return;
    }
    m_enabled = on;
    QSettings().setValue(QStringLiteral("sync/enabled"), on);
    emit enabledChanged();
    emit stateChanged();
    if (on) {
        pull();
        schedulePush();
    } else {
        setState(Offline);
    }
}

QString SyncController::statusText() const
{
    if (!m_enabled) {
        return QStringLiteral("同步已关闭");
    }
    switch (m_state) {
    case Syncing: return QStringLiteral("同步中…");
    case Offline: return QStringLiteral("离线");
    case Error: return QStringLiteral("同步失败");
    default: return m_pending.isEmpty() ? QStringLiteral("已同步") : QStringLiteral("待同步");
    }
}

QString SyncController::statusSummary() const
{
    return QStringLiteral("%1 · 设备 %2%3")
        .arg(statusText(), m_deviceId,
             m_error.isEmpty() ? QString() : QStringLiteral(" · %1").arg(m_error));
}

void SyncController::setState(int s, const QString &err)
{
    m_error = err;
    if (m_state == s && err.isEmpty()) {
        return;
    }
    m_state = s;
    emit stateChanged();
}

qint64 SyncController::stampFor(const QString &key, const QString &field) const
{
    return QSettings().value(QStringLiteral("sync/stamp/%1/%2").arg(key, field), 0).toLongLong();
}

void SyncController::setStamp(const QString &key, const QString &field, qint64 updated)
{
    QSettings().setValue(QStringLiteral("sync/stamp/%1/%2").arg(key, field), updated);
}

void SyncController::pushField(const QString &key, const QString &field, const QVariantMap &value)
{
    if (!m_enabled || key.isEmpty() || field.isEmpty()) {
        return;
    }
    QVariantMap v = value;
    v.insert(QStringLiteral("updated"), nowMs());
    v.insert(QStringLiteral("device"), m_deviceId);
    queueItem(key, field, v);
    setStamp(key, field, v.value(QStringLiteral("updated")).toLongLong());
}

void SyncController::queueItem(const QString &key, const QString &field, const QVariantMap &value)
{
    QVariantMap &item = m_pending[key];
    item.insert(QStringLiteral("key"), key);
    const QVariantMap cur = item.value(field).toMap();
    if (cur.isEmpty()
        || value.value(QStringLiteral("updated")).toLongLong()
           >= cur.value(QStringLiteral("updated")).toLongLong()) {
        item.insert(field, value);
    }
    ++m_pendingVersion;
    savePending();
    schedulePush();
}

void SyncController::pushBookmark(const QString &key, const QVariantMap &bookmark)
{
    if (!m_enabled || key.isEmpty() || bookmark.value(QStringLiteral("id")).toString().isEmpty()) {
        return;
    }
    QVariantMap b = bookmark;
    b.insert(QStringLiteral("updated"), nowMs());
    b.insert(QStringLiteral("device"), m_deviceId);
    b.insert(QStringLiteral("deleted"), false);
    m_pendingBookmarks[key].insert(b.value(QStringLiteral("id")).toString(), b);
    setStamp(key, QStringLiteral("bm|%1").arg(b.value(QStringLiteral("id")).toString()),
             b.value(QStringLiteral("updated")).toLongLong());
    ++m_pendingVersion;
    savePending();
    schedulePush();
}

void SyncController::deleteBookmark(const QString &key, const QString &bookmarkId)
{
    if (!m_enabled || key.isEmpty() || bookmarkId.isEmpty()) {
        return;
    }
    QVariantMap b;
    b.insert(QStringLiteral("id"), bookmarkId);
    b.insert(QStringLiteral("deleted"), true);
    b.insert(QStringLiteral("updated"), nowMs());
    b.insert(QStringLiteral("device"), m_deviceId);
    m_pendingBookmarks[key].insert(bookmarkId, b);
    setStamp(key, QStringLiteral("bm|%1").arg(bookmarkId), b.value(QStringLiteral("updated")).toLongLong());
    ++m_pendingVersion;
    savePending();
    schedulePush();
}

void SyncController::savePending()
{
    QJsonObject root;
    QJsonObject items;
    for (auto it = m_pending.constBegin(); it != m_pending.constEnd(); ++it) {
        items.insert(it.key(), QJsonObject::fromVariantMap(it.value()));
    }
    root.insert(QStringLiteral("items"), items);
    QJsonObject bms;
    for (auto it = m_pendingBookmarks.constBegin(); it != m_pendingBookmarks.constEnd(); ++it) {
        QJsonObject per;
        for (auto bit = it.value().constBegin(); bit != it.value().constEnd(); ++bit) {
            per.insert(bit.key(), QJsonObject::fromVariantMap(bit.value()));
        }
        bms.insert(it.key(), per);
    }
    root.insert(QStringLiteral("bookmarks"), bms);
    QSettings().setValue(QStringLiteral("sync/pending"),
                         QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Compact)));
}

void SyncController::loadPending()
{
    const QString raw = QSettings().value(QStringLiteral("sync/pending")).toString();
    if (raw.isEmpty()) {
        return;
    }
    const QJsonObject root = QJsonDocument::fromJson(raw.toUtf8()).object();
    const QJsonObject items = root.value(QStringLiteral("items")).toObject();
    for (auto it = items.begin(); it != items.end(); ++it) {
        m_pending.insert(it.key(), it.value().toObject().toVariantMap());
    }
    const QJsonObject bms = root.value(QStringLiteral("bookmarks")).toObject();
    for (auto it = bms.begin(); it != bms.end(); ++it) {
        const QJsonObject per = it.value().toObject();
        for (auto bit = per.begin(); bit != per.end(); ++bit) {
            m_pendingBookmarks[it.key()].insert(bit.key(), bit.value().toObject().toVariantMap());
        }
    }
    if (!m_pending.isEmpty() || !m_pendingBookmarks.isEmpty()) {
        schedulePush();
    }
}

void SyncController::schedulePush()
{
    if (!m_enabled) {
        return;
    }
    if (!m_pushTimer->isActive()) {
        m_pushTimer->start();
    }
}

void SyncController::flushNow()
{
    if (m_pushTimer->isActive()) {
        m_pushTimer->stop();
    }
    flush();
}

void SyncController::flush()
{
    if (!m_enabled || m_pushing) {
        return;
    }
    if (m_pending.isEmpty() && m_pendingBookmarks.isEmpty()) {
        return;
    }

    QJsonArray items;
    QSet<QString> keys;
    for (auto it = m_pending.constBegin(); it != m_pending.constEnd(); ++it) {
        keys.insert(it.key());
    }
    for (auto it = m_pendingBookmarks.constBegin(); it != m_pendingBookmarks.constEnd(); ++it) {
        keys.insert(it.key());
    }
    for (const QString &key : keys) {
        QJsonObject item = QJsonObject::fromVariantMap(m_pending.value(key));
        item.insert(QStringLiteral("key"), key);
        QJsonArray bms;
        for (auto it = m_pendingBookmarks.value(key).constBegin();
             it != m_pendingBookmarks.value(key).constEnd(); ++it) {
            bms.append(QJsonObject::fromVariantMap(it.value()));
        }
        if (!bms.isEmpty()) {
            item.insert(QStringLiteral("bookmarks"), bms);
        }
        items.append(item);
    }

    QJsonObject body;
    body.insert(QStringLiteral("deviceId"), m_deviceId);
    body.insert(QStringLiteral("items"), items);

    QNetworkRequest request(QUrl(m_baseUrl + QStringLiteral("/api/sync/state")));
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    request.setTransferTimeout(8000);

    m_pushing = true;
    setState(Syncing);
    const int version = m_pendingVersion;
    QNetworkReply *reply = m_nam.put(request, QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, version]() {
        reply->deleteLater();
        m_pushing = false;
        if (reply->error() != QNetworkReply::NoError) {
            m_attempt++;
            setState(Offline, reply->errorString());
            m_retryTimer->start(qMin(60000, 2000 * (1 << qMin(5, m_attempt))));
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        const qint64 serverTime = root.value(QStringLiteral("serverTime")).toVariant().toLongLong();
        if (version == m_pendingVersion) {
            m_pending.clear();
            m_pendingBookmarks.clear();
            savePending();
        }
        if (serverTime > 0) {
            m_cursor = qMax(m_cursor, serverTime);
            QSettings().setValue(QStringLiteral("sync/cursor"), m_cursor);
        }
        m_attempt = 0;
        setState(Idle);
        if (!(m_pending.isEmpty() && m_pendingBookmarks.isEmpty())) {
            schedulePush();
        }
    });
}

void SyncController::pullNow()
{
    pull();
}

void SyncController::pull()
{
    if (!m_enabled || m_pulling) {
        return;
    }
    m_pulling = true;
    QUrl url(m_baseUrl + QStringLiteral("/api/sync/state"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("since"), QString::number(m_cursor));
    query.addQueryItem(QStringLiteral("modules"), QStringLiteral("comic,novel"));
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setTransferTimeout(8000);

    QNetworkReply *reply = m_nam.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        m_pulling = false;
        if (reply->error() != QNetworkReply::NoError) {
            setState(Offline, reply->errorString());
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        for (const QJsonValue &v : root.value(QStringLiteral("items")).toArray()) {
            applyRemote(v.toObject().toVariantMap());
        }
        const qint64 serverTime = root.value(QStringLiteral("serverTime")).toVariant().toLongLong();
        if (serverTime > 0) {
            m_cursor = qMax(m_cursor, serverTime);
            QSettings().setValue(QStringLiteral("sync/cursor"), m_cursor);
        }
        m_attempt = 0;
        setState(Idle);
    });
}

void SyncController::applyRemote(const QVariantMap &item)
{
    const QString key = item.value(QStringLiteral("key")).toString();
    if (key.isEmpty()) {
        return;
    }
    for (const QString &field : { QStringLiteral("progress"), QStringLiteral("favorite"),
                                  QStringLiteral("finished"), QStringLiteral("history") }) {
        const QVariantMap value = item.value(field).toMap();
        if (value.isEmpty()) {
            continue;
        }
        const qint64 updated = value.value(QStringLiteral("updated")).toLongLong();
        if (updated <= stampFor(key, field)) {
            continue;
        }
        setStamp(key, field, updated);
        if (field == QStringLiteral("progress")) {
            emit progressReceived(key, value);
        } else if (field == QStringLiteral("history")) {
            emit historyReceived(key, value.value(QStringLiteral("opened")).toLongLong());
        } else {
            emit flagReceived(key, field, value.value(QStringLiteral("value")).toBool(), updated);
        }
    }

    const QVariantList bms = item.value(QStringLiteral("bookmarks")).toList();
    for (const QVariant &bv : bms) {
        const QVariantMap b = bv.toMap();
        const QString id = b.value(QStringLiteral("id")).toString();
        if (id.isEmpty()) {
            continue;
        }
        const QString field = QStringLiteral("bm|%1").arg(id);
        const qint64 updated = b.value(QStringLiteral("updated")).toLongLong();
        if (updated <= stampFor(key, field)) {
            continue;
        }
        setStamp(key, field, updated);
        if (b.value(QStringLiteral("deleted")).toBool()) {
            emit bookmarkDeleted(key, id);
        } else {
            emit bookmarkReceived(key, b);
        }
    }
}

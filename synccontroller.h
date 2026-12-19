#ifndef SYNCCONTROLLER_H
#define SYNCCONTROLLER_H

#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantMap>
#include <QVector>
#include <QtQml/qqmlregistration.h>

class QNetworkReply;
class QTimer;
class QJSEngine;
class QQmlEngine;

// 跨设备同步：把小说/漫画的进度、收藏、归档、历史、书签同步到同一台服务器。
// 单例由 main() 创建并注册给 QML（名字 Sync），C++ 侧用 SyncController::instance()。
class SyncController : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(Sync)
    QML_SINGLETON
    Q_PROPERTY(QString deviceId READ deviceId CONSTANT)
    Q_PROPERTY(int state READ state NOTIFY stateChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QString baseUrl READ baseUrl WRITE setBaseUrl NOTIFY baseUrlChanged)

public:
    enum State { Idle = 0, Syncing = 1, Offline = 2, Error = 3 };

    explicit SyncController(QObject *parent = nullptr);
    static SyncController *instance();
    // QML 单例入口：保证 QML 与 C++ 拿到的是同一个对象
    static SyncController *create(QQmlEngine *, QJSEngine *) { return instance(); }

    QString deviceId() const { return m_deviceId; }
    int state() const { return m_state; }
    QString errorMessage() const { return m_error; }
    QString statusText() const;
    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QString baseUrl() const { return m_baseUrl; }
    void setBaseUrl(const QString &url);

    // 本地变更入口（控制器调用）
    void pushField(const QString &key, const QString &field, const QVariantMap &value);
    void pushBookmark(const QString &key, const QVariantMap &bookmark);
    void deleteBookmark(const QString &key, const QString &bookmarkId);

    Q_INVOKABLE void pullNow();
    Q_INVOKABLE void flushNow();
    Q_INVOKABLE QString statusSummary() const;

signals:
    void stateChanged();
    void enabledChanged();
    void baseUrlChanged();

    void progressReceived(const QString &key, const QVariantMap &value);
    void flagReceived(const QString &key, const QString &field, bool value, qint64 updated);
    void historyReceived(const QString &key, qint64 opened);
    void bookmarkReceived(const QString &key, const QVariantMap &bookmark);
    void bookmarkDeleted(const QString &key, const QString &bookmarkId);

private:
    void queueItem(const QString &key, const QString &field, const QVariantMap &value);
    void savePending();
    void loadPending();
    void schedulePush();
    void flush();
    void pull();
    void setState(int s, const QString &err = QString());
    void applyRemote(const QVariantMap &item);
    qint64 stampFor(const QString &key, const QString &field) const;
    void setStamp(const QString &key, const QString &field, qint64 updated);
    void deriveBaseUrl();

    QNetworkAccessManager m_nam;
    QTimer *m_pushTimer = nullptr;
    QTimer *m_retryTimer = nullptr;
    QTimer *m_pullTimer = nullptr;

    QString m_deviceId;
    QString m_baseUrl;
    qint64 m_cursor = 0;
    int m_state = Idle;
    QString m_error;
    bool m_enabled = true;
    bool m_pushing = false;
    bool m_pulling = false;
    int m_attempt = 0;
    int m_pendingVersion = 0;

    QHash<QString, QVariantMap> m_pending;              // key -> fields
    QHash<QString, QHash<QString, QVariantMap>> m_pendingBookmarks; // key -> id -> bookmark
};

#endif // SYNCCONTROLLER_H

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlNetworkAccessManagerFactory>
#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QNetworkRequest>
#include <QStandardPaths>
#include <qqml.h>

#include "dataitems/libraryitem.h"
#include "dataitems/comicitem.h"
#include "dataitems/folderitem.h"
#include "coverimageprovider.h"
#include "synccontroller.h"

class QmlNetworkAccessManager : public QNetworkAccessManager
{
public:
    QmlNetworkAccessManager(QObject *parent = nullptr) : QNetworkAccessManager(parent) {}

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *outgoingData = nullptr) override
    {
        QNetworkRequest newRequest(request);
        newRequest.setRawHeader("X-Request-Id", "114514");
        return QNetworkAccessManager::createRequest(op, newRequest, outgoingData);
    }
};

class QmlNetworkAccessManagerFactory : public QQmlNetworkAccessManagerFactory
{
public:
    inline QNetworkAccessManager *create(QObject *parent) override
    {
        auto *manager = new QmlNetworkAccessManager(parent);
        // 封面和插图走磁盘缓存，避免每次滚动都重新下载
        auto *cache = new QNetworkDiskCache(manager);
        cache->setCacheDirectory(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
                                 + QStringLiteral("/http"));
        cache->setMaximumCacheSize(200LL * 1024 * 1024);
        manager->setCache(cache);
        return manager;
    }
};

int main(int argc, char *argv[])
{
    QCoreApplication::setApplicationName("Pineapple Comic Reader");
    QGuiApplication app(argc, argv);
    app.setOrganizationName("Chestnut Software");
    app.setOrganizationDomain("blumia.net");

    // 全平台统一 Material 风格：Qt 6.5+ 的 Material 实现就是 Material 3，
    // 自带状态层、圆角、海拔与触控反馈，配合 Theme.qml 的 token 使用。
    qputenv("QT_QUICK_CONTROLS_STYLE", QByteArray("Material"));

    qmlRegisterUncreatableMetaObject(LibraryItem::staticMetaObject, "net.blumia.pineapple.comic.reader.libraryitem", 1, 0, "LibraryItem", "enum");
    qmlRegisterUncreatableMetaObject(ComicItem::staticMetaObject, "net.blumia.pineapple.comic.reader.comicitem", 1, 0, "ComicItem", "enum");
    qmlRegisterUncreatableMetaObject(FolderItem::staticMetaObject, "net.blumia.pineapple.comic.reader.folderitem", 1, 0, "FolderItem", "enum");

    QmlNetworkAccessManagerFactory namFactory;

    // 同步单例由 QML_SINGLETON 声明，这里提前建好，保证 C++ 侧使用时也只一份
    SyncController::instance();

    QQmlApplicationEngine engine;
    engine.setNetworkAccessManagerFactory(&namFactory);
    // 封面统一走这个 provider：先本地缓存，没有才下载，避免同一张图取两次
    engine.addImageProvider(QStringLiteral("cover"), new CoverImageProvider(&engine));
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    engine.loadFromModule("net.blumia.pineapple.comic.reader", "Main");

    return app.exec();
}

#ifndef NOVELCONTROLLER_H
#define NOVELCONTROLLER_H

#include <QAbstractListModel>
#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <QtQml/qqmlregistration.h>

#include <functional>

class QTimer;

class NovelListModel : public QAbstractListModel
{
    Q_OBJECT
    QML_ANONYMOUS
public:
    enum Role {
        IdRole = Qt::UserRole + 1,
        TitleRole,
        AuthorRole,
        SeriesRole,
        CoverRole,
        PercentRole,
        ChapterRole,
        IndexRole,
        CountRole,
        FormatRole,
        FavoriteRole,
        FinishedRole,
        DepthRole,
    };

    explicit NovelListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    void setRows(const QVector<QVariantMap> &rows);
    void clear();
    void setFlag(const QString &id, const QString &field, bool value);
    QVariantMap row(int i) const;

private:
    QVector<QVariantMap> m_rows;
};

// 小说服务客户端：书架、章节、正文块、阅读进度。
class NovelController : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(Novel)
    QML_SINGLETON

    Q_PROPERTY(QString baseUrl READ baseUrl WRITE setBaseUrl NOTIFY baseUrlChanged)
    Q_PROPERTY(int state READ state NOTIFY stateChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)
    Q_PROPERTY(NovelListModel *booksModel READ booksModel CONSTANT)
    Q_PROPERTY(NovelListModel *seriesModel READ seriesModel CONSTANT)
    Q_PROPERTY(NovelListModel *chaptersModel READ chaptersModel CONSTANT)
    Q_PROPERTY(NovelListModel *foldersModel READ foldersModel CONSTANT)
    Q_PROPERTY(NovelListModel *authorsModel READ authorsModel CONSTANT)
    Q_PROPERTY(int bookCount READ bookCount NOTIFY booksChanged)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY booksChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(QString seriesFilter READ seriesFilter WRITE setSeriesFilter NOTIFY seriesFilterChanged)
    Q_PROPERTY(QString folderFilter READ folderFilter WRITE setFolderFilter NOTIFY folderFilterChanged)
    Q_PROPERTY(QString authorFilter READ authorFilter WRITE setAuthorFilter NOTIFY authorFilterChanged)
    Q_PROPERTY(QString sort READ sort WRITE setSort NOTIFY sortChanged)
    Q_PROPERTY(QString listView READ listView WRITE setListView NOTIFY listViewChanged)
    Q_PROPERTY(QString view READ view NOTIFY viewChanged)
    Q_PROPERTY(QString selectedBookId READ selectedBookId NOTIFY selectedBookChanged)

    Q_PROPERTY(int favoriteCount READ favoriteCount NOTIFY favoritesChanged)
    Q_PROPERTY(QStringList favoriteIds READ favoriteIds NOTIFY favoritesChanged)
    Q_PROPERTY(int finishedCount READ finishedCount NOTIFY finishedChanged)
    Q_PROPERTY(QStringList finishedIds READ finishedIds NOTIFY finishedChanged)
    Q_PROPERTY(int bookmarkCount READ bookmarkCount NOTIFY bookmarksChanged)
    Q_PROPERTY(QVariantList bookmarks READ bookmarks NOTIFY bookmarksChanged)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)

    Q_PROPERTY(QString bookId READ bookId NOTIFY bookChanged)
    Q_PROPERTY(QString toast READ toast NOTIFY toastChanged)
    Q_PROPERTY(QString bookTitle READ bookTitle NOTIFY bookChanged)
    Q_PROPERTY(QString bookAuthor READ bookAuthor NOTIFY bookChanged)
    Q_PROPERTY(QString bookSeries READ bookSeries NOTIFY bookChanged)
    Q_PROPERTY(int chapterCount READ chapterCount NOTIFY bookChanged)
    Q_PROPERTY(int chapterIndex READ chapterIndex NOTIFY chapterChanged)
    Q_PROPERTY(QString chapterTitle READ chapterTitle NOTIFY chapterChanged)
    Q_PROPERTY(bool chapterLoading READ chapterLoading NOTIFY chapterLoadingChanged)
    Q_PROPERTY(QVariantList blocks READ blocks NOTIFY blocksChanged)
    Q_PROPERTY(int resumeBlock READ resumeBlock NOTIFY resumeChanged)
    Q_PROPERTY(int resumeChapter READ resumeChapter NOTIFY resumeChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)

public:
    enum State { Idle = 0, Loading = 1, Ready = 2, Error = 3 };
    Q_ENUM(State)

    explicit NovelController(QObject *parent = nullptr);

    QString baseUrl() const { return m_baseUrl; }
    void setBaseUrl(const QString &url);

    int state() const { return m_state; }
    QString errorMessage() const { return m_error; }

    NovelListModel *booksModel() { return &m_books; }
    NovelListModel *seriesModel() { return &m_series; }
    NovelListModel *chaptersModel() { return &m_chapters; }
    NovelListModel *foldersModel() { return &m_folders; }
    NovelListModel *authorsModel() { return &m_authors; }
    int bookCount() const { return m_books.rowCount(); }
    int totalCount() const { return m_totalCount; }

    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    QString seriesFilter() const { return m_seriesFilter; }
    void setSeriesFilter(const QString &s);
    QString folderFilter() const { return m_folderFilter; }
    void setFolderFilter(const QString &f);
    QString authorFilter() const { return m_authorFilter; }
    void setAuthorFilter(const QString &a);
    QString sort() const { return m_sort; }
    void setSort(const QString &s);
    QString listView() const { return m_listView; }
    void setListView(const QString &v);

    int favoriteCount() const { return m_favorites.size(); }
    QStringList favoriteIds() const { return m_favorites.values(); }
    int finishedCount() const { return m_finished.size(); }
    QStringList finishedIds() const { return m_finished.values(); }
    int bookmarkCount() const { return m_bookmarks.size(); }
    QVariantList bookmarks() const { return m_bookmarks; }
    QVariantList history() const { return m_history; }
    QString selectedBookId() const { return m_selectedBookId; }

    QString view() const { return m_view; }

    QString bookId() const { return m_bookId; }
    QString bookTitle() const { return m_bookTitle; }
    QString bookAuthor() const { return m_bookAuthor; }
    QString bookSeries() const { return m_bookSeries; }
    int chapterCount() const { return m_chapterCount; }
    int chapterIndex() const { return m_chapterIndex; }
    QString chapterTitle() const { return m_chapterTitle; }
    bool chapterLoading() const { return m_chapterLoading; }
    QVariantList blocks() const { return m_blocks; }
    int resumeBlock() const { return m_resumeBlock; }
    int resumeChapter() const { return m_resumeChapter; }
    double progress() const { return m_progress; }
    QString toast() const { return m_toast; }

    Q_INVOKABLE void openShelf();
    Q_INVOKABLE void closeShelf();
    Q_INVOKABLE void openBookmarks();
    Q_INVOKABLE void closeBookmarks();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshSeries();
    Q_INVOKABLE void refreshFolders();
    Q_INVOKABLE void refreshAuthors();
    Q_INVOKABLE void selectBook(const QString &id);
    Q_INVOKABLE void startReading();
    Q_INVOKABLE void closeDetail();
    Q_INVOKABLE void openBook(const QString &id);
    Q_INVOKABLE void openBookAt(const QString &id, int chapter, int block);
    Q_INVOKABLE void openChapter(int index);
    Q_INVOKABLE void nextChapter();
    Q_INVOKABLE void prevChapter();
    Q_INVOKABLE void closeBook();
    Q_INVOKABLE void saveProgress(int chapter, int block, int offset);

    Q_INVOKABLE bool isFavorite(const QString &id) const;
    Q_INVOKABLE void toggleFavorite(const QString &id);
    Q_INVOKABLE bool isFinished(const QString &id) const;
    Q_INVOKABLE void markFinished(const QString &id, bool finished);
    Q_INVOKABLE void addBookmarkHere(int chapter, int block, const QString &note);
    Q_INVOKABLE void removeBookmark(const QString &bookId, const QString &bookmarkId);
    Q_INVOKABLE QVariantList bookmarksFor(const QString &bookId) const;
    Q_INVOKABLE void openBookmark(const QString &bookId, const QString &bookmarkId);
    Q_INVOKABLE void clearHistory();

    Q_INVOKABLE QString coverUrl(const QString &id) const;
    Q_INVOKABLE QString imageUrl(const QString &path) const;

signals:
    void baseUrlChanged();
    void stateChanged();
    void errorMessageChanged();
    void booksChanged();
    void filterChanged();
    void seriesFilterChanged();
    void folderFilterChanged();
    void authorFilterChanged();
    void sortChanged();
    void listViewChanged();
    void selectedBookChanged();
    void favoritesChanged();
    void finishedChanged();
    void bookmarksChanged();
    void historyChanged();
    void viewChanged();
    void bookChanged();
    void chapterChanged();
    void chapterLoadingChanged();
    void blocksChanged();
    void resumeChanged();
    void progressChanged();
    void toastChanged();

private:
    void getJson(const QString &path,
                 const std::function<void(const QJsonDocument &)> &ok,
                 const std::function<void(const QString &)> &fail);
    void setState(int s);
    void setError(const QString &e);
    void resetBookState();
    void loadChaptersThenOpen(const QString &id, int startChapter, int startBlock);
    void loadStructure(const QString &id, int startChapter, int startBlock);
    void putProgress(int chapter, int block, double percent);
    void flushProgress();
    void setupSync();
    void showToast(const QString &text);
    void loadUserData();
    void saveUserData();
    void pushHistory(const QString &bookId, const QString &title);
    QString bookTitleFor(const QString &bookId) const;

    QNetworkAccessManager m_nam;

    QString m_baseUrl;
    int m_state = Idle;
    QString m_error;

    NovelListModel m_books;
    NovelListModel m_series;
    NovelListModel m_chapters;
    NovelListModel m_folders;
    NovelListModel m_authors;

    QString m_filter;
    QString m_seriesFilter;
    QString m_folderFilter;
    QString m_authorFilter;
    QString m_sort = QStringLiteral("added");
    QString m_listView = QStringLiteral("all");
    int m_totalCount = 0;
    QString m_view;
    QString m_selectedBookId;

    QSet<QString> m_favorites;
    QSet<QString> m_finished;
    QVariantList m_bookmarks;
    QVariantList m_history;

    QString m_bookId;
    QString m_bookTitle;
    QString m_bookAuthor;
    QString m_bookSeries;
    int m_chapterCount = 0;
    int m_chapterIndex = -1;
    QString m_chapterTitle;
    bool m_chapterLoading = false;
    QVariantList m_blocks;
    int m_resumeBlock = 0;
    int m_resumeChapter = -1;
    double m_progress = 0.0;
    int m_forceChapter = -1;
    int m_forceBlock = 0;

    // 进度上报合并：滚动时只留最后一次
    int m_pendingChapter = -1;
    int m_pendingBlock = 0;
    double m_pendingPercent = 0.0;
    bool m_pendingDirty = false;

    QString m_toast;
    QTimer *m_toastTimer = nullptr;
};

#endif // NOVELCONTROLLER_H

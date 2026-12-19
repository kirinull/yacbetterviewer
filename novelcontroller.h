#ifndef NOVELCONTROLLER_H
#define NOVELCONTROLLER_H

#include <QAbstractListModel>
#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <QtQml/qqmlregistration.h>

#include <functional>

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
    };

    explicit NovelListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    void setRows(const QVector<QVariantMap> &rows);
    void clear();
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
    Q_PROPERTY(int bookCount READ bookCount NOTIFY booksChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(QString seriesFilter READ seriesFilter WRITE setSeriesFilter NOTIFY seriesFilterChanged)
    Q_PROPERTY(QString view READ view NOTIFY viewChanged)

    Q_PROPERTY(QString bookId READ bookId NOTIFY bookChanged)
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
    int bookCount() const { return m_books.rowCount(); }

    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    QString seriesFilter() const { return m_seriesFilter; }
    void setSeriesFilter(const QString &s);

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

    Q_INVOKABLE void openShelf();
    Q_INVOKABLE void closeShelf();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshSeries();
    Q_INVOKABLE void openBook(const QString &id);
    Q_INVOKABLE void openChapter(int index);
    Q_INVOKABLE void nextChapter();
    Q_INVOKABLE void prevChapter();
    Q_INVOKABLE void closeBook();
    Q_INVOKABLE void saveProgress(int chapter, int block, int offset);

    Q_INVOKABLE QString coverUrl(const QString &id) const;
    Q_INVOKABLE QString imageUrl(const QString &path) const;

signals:
    void baseUrlChanged();
    void stateChanged();
    void errorMessageChanged();
    void booksChanged();
    void filterChanged();
    void seriesFilterChanged();
    void viewChanged();
    void bookChanged();
    void chapterChanged();
    void chapterLoadingChanged();
    void blocksChanged();
    void resumeChanged();
    void progressChanged();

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

    QNetworkAccessManager m_nam;

    QString m_baseUrl;
    int m_state = Idle;
    QString m_error;

    NovelListModel m_books;
    NovelListModel m_series;
    NovelListModel m_chapters;

    QString m_filter;
    QString m_seriesFilter;
    QString m_view;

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

    // 进度上报合并：滚动时只留最后一次
    int m_pendingChapter = -1;
    int m_pendingBlock = 0;
    double m_pendingPercent = 0.0;
    bool m_pendingDirty = false;
};

#endif // NOVELCONTROLLER_H

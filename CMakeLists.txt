cmake_minimum_required(VERSION 3.16)

project(yacbetterviewer VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Quick Network)

qt_standard_project_setup(REQUIRES 6.8)

qt_add_executable(pcomic
    main.cpp
    appcontroller.cpp
    appcontroller.h
    coverimageprovider.cpp
    coverimageprovider.h
    dataitems/libraryitem.cpp
    dataitems/libraryitem.h
    dataitems/comicitem.cpp
    dataitems/comicitem.h
    dataitems/folderitem.cpp
    dataitems/folderitem.h
    novelcontroller.cpp
    novelcontroller.h
    synccontroller.cpp
    synccontroller.h
)

# 全局设计 token 作为 QML 单例（Theme.xxx）
# 必须在 qt_add_qml_module 之前声明，否则 qmldir 里不会生成 singleton 标记
set_source_files_properties(Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(pcomic
    URI net.blumia.pineapple.comic.reader
    VERSION 1.0
    QML_FILES
        Theme.qml
        Main.qml
        ConnectServerPage.qml
        LibrarySelectionPage.qml
        ComicSelectionPage.qml
        ComicOverviewPage.qml
        ComicViewer.qml
        AppButton.qml
        AppTextField.qml
        AppCard.qml
        AppChip.qml
        AppMenu.qml
        NovelShelfPage.qml
        NovelReaderPage.qml
        NovelOverviewPage.qml
        NovelBookmarksPage.qml
)

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
set_target_properties(pcomic PROPERTIES
#    MACOSX_BUNDLE_GUI_IDENTIFIER net.blumia.pineapple.comic.reader
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
    QT_ANDROID_PACKAGE_NAME "net.blumia.pineapple.comic.reader"
)


target_link_libraries(pcomic
    PRIVATE Qt6::Quick Qt6::Network
)

# 默认服务器地址。构建时可通过 -DYBV_DEFAULT_SERVER=http://x.x.x.x:8080 注入，
# 不传则为空（首次启动需要手填）。
# 不硬编码在源码里，因为公开仓库上带真实内网地址不合适。
set(YBV_DEFAULT_SERVER "" CACHE STRING "首次启动时预填的 YACReader 地址")
target_compile_definitions(pcomic PRIVATE
    YBV_DEFAULT_SERVER="${YBV_DEFAULT_SERVER}"
)
qt_import_plugins(pcomic
    INCLUDE_BY_TYPE imageformats
        # These are the ones that ship by default if we don't use `qt_import_plugins`
        Qt::QGifPlugin Qt::QIcoPlugin Qt::QSvgPlugin Qt::QJpegPlugin
        # We need webp support from Qt imageformats module.
        Qt::QWebpPlugin

    # 尝试过用 EXCLUDE 剔除未使用的样式插件（FluentWinUI3 / Imagine，约 2MB），
    # 但 qt_import_plugins 管不到 QML 模块插件——那部分走 QML 依赖树自动打包，
    # 写了不生效。改用构建后剔除 .so 重打包，会导致 Qt 的 JNI 方法注册失败
    # （UnsatisfiedLinkError: QtNative.updateApplicationState），App 启动即崩。
    # 因此放弃：收益 5.5% 不值得冒崩溃风险。
)

include(GNUInstallDirs)
install(TARGETS pcomic
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

# 自定义 Android 资源（启动图标）。
# android/res/mipmap-*/ic_launcher.png 会覆盖 Qt 模板里的默认图标。
set_property(TARGET pcomic APPEND PROPERTY QT_ANDROID_PACKAGE_SOURCE_DIR
    ${CMAKE_CURRENT_SOURCE_DIR}/android
)

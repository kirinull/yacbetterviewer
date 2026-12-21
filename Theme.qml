pragma Singleton

import QtQuick

// 全 App 唯一的设计 token 来源。
// 颜色、字号、行高、间距、圆角、组件尺寸、动效时长都从这里取，
// 页面里不再写零散的魔法数字。
QtObject {
    // ---------- 主题模式 ----------
    // Main.qml 按系统深浅色设置（isDark），其余页面只读 token。
    property bool isDark: false

    // ---------- 颜色角色（Material 3 近似，低饱和粉 / 墨色） ----------
    readonly property color primary: isDark ? "#EFB8C8" : "#7D5260"
    readonly property color onPrimary: isDark ? "#4A2530" : "#FFFFFF"
    readonly property color primaryContainer: isDark ? "#633B48" : "#FFD9E1"
    readonly property color onPrimaryContainer: isDark ? "#FFD9E1" : "#31101B"

    readonly property color secondary: isDark ? "#E3BDC6" : "#75565F"
    readonly property color onSecondary: isDark ? "#442931" : "#FFFFFF"
    readonly property color secondaryContainer: isDark ? "#5C3F47" : "#F8DDE3"
    readonly property color onSecondaryContainer: isDark ? "#FFD9E1" : "#2C151D"

    readonly property color surface: isDark ? "#181112" : "#FFF8F8"
    readonly property color onSurface: isDark ? "#ECE0E1" : "#1F1A1B"
    readonly property color surfaceVariant: isDark ? "#524347" : "#F3DDE1"
    readonly property color onSurfaceVariant: isDark ? "#D7C1C6" : "#524347"
    readonly property color surfaceContainerLow: isDark ? "#201A1B" : "#FFF1F2"
    readonly property color surfaceContainer: isDark ? "#251E20" : "#FCECEF"
    readonly property color surfaceContainerHigh: isDark ? "#2F2729" : "#F7E5E8"
    readonly property color outline: isDark ? "#9F8C90" : "#857377"
    readonly property color outlineVariant: isDark ? "#524347" : "#D7C1C6"
    readonly property color error: isDark ? "#F2B8B5" : "#B3261E"
    readonly property color onError: isDark ? "#601410" : "#FFFFFF"
    readonly property color inverseSurface: isDark ? "#ECE0E1" : "#352F30"
    readonly property color inverseOnSurface: isDark ? "#352F30" : "#F9EEEE"
    readonly property color scrim: "#80000000"
    readonly property color favorite: "#E0B84A"

    // ---------- 字体阶梯（Material 3 规模的裁剪版） ----------
    readonly property int fontSizeDisplay: 28
    readonly property int fontSizeHeadline: 22
    readonly property int fontSizeTitleLarge: 20
    readonly property int fontSizeTitle: 16
    readonly property int fontSizeBodyLarge: 16
    readonly property int fontSizeBody: 14
    readonly property int fontSizeLabel: 14
    readonly property int fontSizeLabelSmall: 12
    readonly property int fontSizeCaption: 11

    readonly property real lineHeightTitle: 1.25
    readonly property real lineHeightBody: 1.4
    readonly property real lineHeightLabel: 1.3

    // ---------- 间距刻度（4dp 基准） ----------
    readonly property int spaceXs: 4
    readonly property int spaceS: 8
    readonly property int spaceM: 12
    readonly property int spaceL: 16
    readonly property int spaceXl: 24
    readonly property int spaceXxl: 32
    readonly property int pagePadding: 16
    readonly property int gridGap: 8

    // ---------- 形状 ----------
    readonly property int radiusXs: 4
    readonly property int radiusS: 8
    readonly property int radiusM: 12
    readonly property int radiusL: 16
    readonly property int radiusXl: 28

    // ---------- 组件尺寸（触控目标 >= 48） ----------
    readonly property int appBarHeight: 64
    readonly property int buttonHeight: 48
    readonly property int fieldHeight: 56
    readonly property int listItemHeight: 64
    // 选择器类列表（筛选项、单选项）用紧凑行高，一屏能放更多条目
    readonly property int listItemCompact: 52
    readonly property int avatarSize: 40
    readonly property int chipHeight: 32
    readonly property int iconButtonSize: 48
    readonly property int touchTarget: 48
    readonly property int fabSize: 56
    readonly property int pageBarHeight: 56
    readonly property int maxContentWidth: 560
    readonly property int drawerWidth: 320
    readonly property real coverRatio: 1.5

    // ---------- 动效 ----------
    readonly property int durationShort: 150
    readonly property int durationMedium: 250
    readonly property int durationLong: 350

    // ---------- 海拔（Material elevation） ----------
    readonly property int elevationNone: 0
    readonly property int elevationLow: 1
    readonly property int elevationMedium: 2
    readonly property int elevationHigh: 3
}

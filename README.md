# yacbetterviewer

YACReader Library Server 的 Android 客户端。

基于 [BLumia/pineapple-comic-reader](https://github.com/BLumia/pineapple-comic-reader) 改造，补齐了日常使用中缺失的功能。

## 功能

**阅读**
- 纵向连续滚动，第 1 页在上、第 2 页在下
- 阅读进度本地记忆，关掉再开回到原页
- 整屏纯白幕承载阅读内容：页面加载中、加载失败时不会透出详情页
- 打开详情页时预热服务端打开这本（/remote），点开始阅读几乎不用等
- 底部居中页码，点开呼出操作面板：继续阅读 / 下一本 / 已看完归档 / 加入收藏 / 关闭
- 读到最后一页自动归档到「已看过」
- 下一本优先切同作者的作品

**列表**
- 搜索筛选，实时过滤
- 七种排序：添加时间、名称、作者、社团、文件大小、页数、随机洗牌
- 列数可切 1 到 4 列
- 分页浏览：可在「筛选 → 设置」里把整个 App 切换为分页模式，每页 100 / 50 / 20 本或自定义数量（1–2000），底部分页条翻页
- 封面下显示文件名与进度角标（优先显示本地阅读进度）
- 下拉刷新（在子文件夹里刷新的是当前文件夹）
- 点开漫画返回后停在原处，只有主动重新排序才回到顶部

**记忆与历史**
- 排序方式、列数、分页模式与每页数量、滚动位置全部持久化
- 随机排序的种子持久化，重启后顺序不变
- 浏览历史面板，按时间倒序，点击直达

**小说**
- 小说书架接独立的 `novel-server`（Python，无第三方依赖），支持 EPUB / TXT，按顶层文件夹分系列
- 书架：封面网格、书名/作者搜索、系列筛选、阅读百分比
- 阅读器：分段正文（首行缩进）、插图、目录抽屉、上一章 / 下一章、字号 / 行距 / 纸色・白色・夜间三种背景
- 阅读进度本地保存并同步到服务端，换设备可续读
- 入口：库列表页的「小说书架」、「筛选 → 设置」里的「小说书架」

**其他**
- 封面磁盘缓存，命中率 100%，容量上限 120 MB
- 详情页点作者/社团名，筛选该作者/社团的全部作品
- 全面屏手势按层级返回

## 相对上游的技术改动

### 纵向阅读

阅读器从左右翻页（`SwipeView`）改为纵向连续滚动（垂直 `ListView`）。

页面按视口范围懒加载，只有滚动到附近才发请求。这一点很关键：YACReader 服务端对同一本漫画的并发页面请求有限制，一次性请求全部页面会导致后续请求全部返回 404。实测一次性初始化 44 页请求时图片全白。

### 封面缓存

封面走 `QQuickAsyncImageProvider`，内部先查本地缓存，未命中才下载并落盘，一次请求一次下载。

之前 QML 的 `Image` 直连网络会导致同一张封面下载两次（Image 自己拉一次，后台缓存再存一次）。改用 ImageProvider 后路径唯一。

### 列表位置保持

`Main.qml` 用 `StackLayout` 让列表页常驻，从详情返回时页面不销毁重建。滚动位置、排序方式、列数通过 `QSettings` 持久化。

只有主动切换排序、随机洗牌、切换列数时位置归零回顶部，因为重新排列后旧行号已无意义。

### 修复标题显示

`LibrarySelectionPage.qml` 的 `Connections` 里直接引用了不存在的 `model`，导致 `ReferenceError: model is not defined`。改为通过 `AppController.librariesModel` 访问。

### 分页与白幕

列表可在「筛选 → 设置」里切换分页模式，每页 100 / 50 / 20 本或自定义（1–2000），底部分页条翻页。分页模式下模型里只装当前页的切片，筛选、排序、收藏、已看过等视图统一切片。

阅读器根 Item 下垫了一层整屏纯白 `Rectangle`，页面异步加载或加载失败时背后是白底而不是详情页。

### 预热加载

YACReader 的 `/remote` 会给服务端会话设当前漫画并打开 cbz，约 0.5 秒。打开详情页时提前发一次（250ms 防抖），点「开始阅读」时命中预热就直接进阅读器，不再等这一轮。实测同一本 26 页：点开始阅读到首页就绪从 608 ms 降到 169 ms。

### 作者 / 社团筛选

详情页的社团、作者两行都可点击。`filterByAuthor` / `filterByCircle` 记下筛的是哪个字段（`authorFilterIsCircle`），不依赖当前排序模式；点击用 `Qt.callLater` 延后执行，避免在点击处理器里同步销毁详情页。

## 界面规范（Material 3）

全部视觉参数集中在 `Theme.qml`，页面与组件只引用 token，不写零散数值。

### 颜色角色

低饱和粉 + 墨色的 Material 3 配色，浅色 / 深色两套值定义在同一处：`primary` / `onPrimary` / `primaryContainer` / `surface` / `surfaceContainerLow` / `onSurface` / `onSurfaceVariant` / `outline` / `outlineVariant` / `error` / `inverseSurface` 等。控件颜色来自这些角色，不再出现页面级硬编码色值。

### 字体阶梯

| token | 字号 | 用途 |
|---|---|---|
| `fontSizeHeadline` | 22 | 页面主标题 |
| `fontSizeTitleLarge` | 20 | 应用栏、面板标题、详情标题 |
| `fontSizeTitle` | 16 | 列表主文本、按钮大字 |
| `fontSizeBody` / `BodyLarge` | 14 / 16 | 正文、输入框 |
| `fontSizeLabel` / `LabelSmall` | 14 / 12 | 按钮、Chip、辅助信息 |
| `fontSizeCaption` | 11 | 次级说明 |

行高按层级固定：标题 1.25、正文 1.4、标签 1.3。

### 间距与圆角

间距刻度 4dp 基准：4 / 8 / 12 / 16 / 24 / 32；页面左右留白 16dp，网格间距 8dp。圆角 4 / 8 / 12 / 16 / 28，卡片与菜单 12、Chip 8、按钮与输入框沿用组件自身形状。

### 组件

| 组件 | 规范 |
|---|---|
| 按钮 `AppButton` | 高 48；filled / text 两种；水平内边距 24；文字 14 Medium；禁用 38% |
| 输入框 `AppTextField` | 高 56；Material Outlined；左右内边距 16；文字 16 |
| 卡片 `AppCard` | 圆角 12；surfaceContainerLow；1dp outlineVariant 描边 |
| Chip `AppChip` | 高 32；圆角 8；选中 secondaryContainer，未选中描边；按下 8% 状态层 |
| 菜单 `AppMenu` | 行高 48；文字 14；左侧勾选；分组分隔线；宽 300，最大高度 70% 屏高 |
| 列表项 | 单行 64、双行内容自适应；左右内边距 16；带 ripple |
| 应用栏 | 高 64；标题 20 Medium，副标题 12；图标触控区 48 |
| 底部分页栏 | 高 56；翻页组居中，每页数量靠右 |
| 动效 | 150 / 250 / 350 ms 三档，用于状态层与弹出层 |

### 布局

- 统一由 `Theme.pagePadding` 控制左右留白；详情页正文宽度上限 560dp 并居中
- 列表封面固定 2:3 卡片裁切，横竖版混排时卡片高度一致
- 详情页封面按图片真实宽高比计算高度，最高不超过屏幕 55%
- 长文本一律 `elide` + `maximumLineCount`，标题两行封顶
- 触控目标不小于 48dp（图标按钮 48，列表项 64，Chip 32 视觉高度）

## 小说服务

小说不走 YACReader：它只服务漫画。独立 HTTP 服务在仓库内的 `server/`（早期的 `projects/novel-server` 已并入），扫描本地书库（默认 `C:\Users\29267\Documents\light_books4`，不存在时回退到 `light_books`），解析 EPUB / TXT，输出书架、目录、正文、插图、进度与同步接口。

启动：双击 `server/start.bat`，默认监听 `0.0.0.0:8894`。客户端默认用漫画服务器同一台主机的 8894 端口，可在书架顶栏 `⋯` 面板的「服务地址」里改。

### 小说书架与详情

书本层级：库 → 目录 → 书 → 章节。书架提供搜索、作者 / 系列 / 目录筛选、7 种排序、收藏 / 已读完视图、2/3/4 列切换；长按卡片可快捷收藏、标记读完或进详情。

漫画库的目录是「逐层进入」的：面板里只列当前目录的子目录，顶部面包屑可以点任意一层跳回。aimanga 这种几百个文件夹的库，扁平列表滚不到头也判断不了自己在第几层，所以不做成树状长列表。

导航上刻意不用左侧抽屉：目录、作者、系列、排序都放在搜索栏右侧「筛选」弹出的底部面板里（四个分段，选完即关），每行本数、同步、服务地址放在顶栏 `⋯` 面板里。理由是底部面板落在拇指热区内、点一下就收起，而抽屉会压掉阅读宽度，且在单手操作里属于最难够到的左上角。

详情页展示封面、书名、作者 / 系列 chip（点一下直接筛选）、章节数、进度，以及收藏、已读完、开始 / 继续阅读与目录。收藏与已读完都是**双向可逆**的：再点一次就取消，卡片角标、计数和 Snackbar 同时更新。

### 书签与跨设备同步

阅读器顶栏「书签」按当前位置加书签（可写备注）；书签页集中列出所有书签，点一条跳回原文，可单条删除。

进度、收藏、已读完、阅读历史、书签都存在本机（QSettings），并通过 `server` 的 `/api/sync/*` 同步：启动时拉取、进模块后 30 秒节流拉取、本地变更 2 秒防抖推送，字段级 last-write-wins，书签删除写 30 天墓碑。漫画与小说共用同一套同步接口。

## 构建

需要 Qt 6.8.3（含 `qtimageformats` 模块，webp 支持在里面）、NDK r26b、JDK 21、CMake、Ninja。

```bash
cmake -S . -B build \
  -DCMAKE_TOOLCHAIN_FILE=$QT_ANDROID/lib/cmake/Qt6/qt.toolchain.cmake \
  -DQT_HOST_PATH=$QT_HOST \
  -DANDROID_SDK_ROOT=$SDK -DANDROID_NDK_ROOT=$NDK
cmake --build build
```

产物在 `build/android-build/build/outputs/apk/release/`，未签名，需要用 `apksigner` 签名后才能安装。

`NDK` 必须用 r26b。r24 的 libc++ 缺 `std::pmr` 符号，`libQt6Core` 会加载失败。

## 已知限制

- 只构建了 arm64-v8a
- 小说只支持 EPUB 与 TXT；MOBI / AZW3 暂不支持
- 小说书架依赖电脑上运行 `server/start.bat`，服务没开时书架会显示连接错误
- 收藏与归档是本机标记 + 同步服务，不写入 YACReader 服务端（它的 v2 API 没有对应的写字段）
- **不支持在 App 内删除文件**。YACReader 的 v2 API 没有 DELETE 路由，手机也拿不到电脑上的写权限。要删文件请在电脑上操作，或用支持 SMB 的文件管理器挂载共享目录

## License

本项目基于 [BLumia/pineapple-comic-reader](https://github.com/BLumia/pineapple-comic-reader) 修改，遵循上游授权：

**GNU General Public License v3.0 only**

原始代码版权归 BLumia 及上游贡献者所有，修改部分同样以 GPL-3.0 授权。完整条款见 [LICENSE](LICENSE)。

```
This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, version 3 of the License.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.
```

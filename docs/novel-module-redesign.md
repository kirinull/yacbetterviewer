# 小说模块改造方案（与漫画对齐 + 跨设备复用 + 书签 + 性能）

版本：2026-12-20　状态：待确认　适用：yacbetterviewer 客户端 + `server/` 小说服务

---

## 0. 结论摘要

1. 小说模块目前是「一个书架页」，与漫画的「库 → 文件夹 → 本 + 收藏/归档/历史/排序/分页/详情」结构不对齐。改造后按漫画的同一套骨架实现，映射见 §2。
2. 现有后端只能复用「小说阅读进度」，漫画的收藏/归档/历史/进度全部只在本机；小说也没有收藏/归档/书签/历史。要满足「同一 IP 另一台设备复用」，需要把 `server/` 扩成同一个用户数据同步服务，客户端增加同步层。方案见 §3。
3. 书签是本期的必做项；主流阅读器的其他功能按 P0/P1/P2 分级，本期只做 P0（书签、进度、收藏/归档/历史、目录、排版设置）见 §4。
4. 性能基线已实测（§5.1），目标与验收方式见 §5.2/§5.4；服务端热接口 P95 都在 3 ms 内，瓶颈在客户端首帧与冷索引，不在 HTTP 框架。
5. 需要你拍板的点集中在 §10，主要是目录层级深度、归档规则、漫画是否纳入同一同步、同步鉴权四项。

---

## 1. 现状与差距（可核对）

### 1.1 书库事实

- 小说库：`C:\Users\29267\Documents\light_books`（配置里的 `light_books4` 不存在，服务自动回退）。
- 323 本：320 EPUB、3 TXT；另有 10 个 MOBI 未纳入（当前只扫 `.epub/.txt`）。
- 33 个顶层系列；23 本位于系列下的多级子目录（例：`EVA ReTake\香党圣经（误）\RE-TAKE（未和諧版）\...`）；6 本直接放在根目录。
- 漫画库：2 个 YACReader 库，`manga` 约 2671 本，抽屉里可见的文件夹为 Root / 満開開花 / 桃屋しょう猫。

### 1.2 数据归属现状

| 数据 | 漫画 | 小说 |
|---|---|---|
| 内容/元数据 | YACReader 库（服务端） | novel-server 扫描文件 |
| 阅读进度 | 本机 `QSettings progress/<comicId>`；YACReader 返回只读 `current_page` | 本机 `novel/progress/<id>` + 服务端 `/api/progress` |
| 收藏 | 本机 `QSettings favorites` | 无 |
| 看完归档 | 本机 `QSettings finished` | 无 |
| 浏览历史 | 本机 `QSettings history`（最多 100） | 无（只有进度） |
| 书签 | 无 | 无 |
| 排版/显示设置 | 本机 | 本机 `novelReader` |
| 设备身份 | 无 | 无 |

结论：
- 小说：换设备后只有「进度」可能复用（本机无记录时向服务端要），且服务端进度没有设备、字段级时间戳、删除语义。
- 漫画：换设备后内容可复用，但收藏/归档/历史不可复用；进度能否复用取决于 YACReader 的 `current_page`，而客户端本地进度优先，实际体验是「各设备各读各的」。
- 两边的「同一 IP」目前是两套地址：漫画 `:8080`，小说 `:8894`，客户端分别填。

### 1.3 现有后端接口（`server/server.py`）

`/api/health`、`/api/series`、`/api/books`、`/api/books/{id}`、`/api/books/{id}/chapters`、`/api/books/{id}/chapter/{i}`、`/api/books/{id}/cover`、`/api/books/{id}/img`、`/api/progress` GET、`/api/progress/{id}` GET/PUT、`/api/rescan`。

不足：
- 没有用户/设备维度；`progress.json` 是全局单份。
- 没有收藏、归档、历史、书签。
- 没有文件夹树、作者索引、排序字段（字数/章节数可算但未给）。
- 没有 ETag/增量、没有并发写保护（只有进程内锁）。
- 没有鉴权。

---

## 2. 与漫画的层级对齐

### 2.1 目标层级映射

| 漫画模块 | 小说模块（改造后） | 对齐方式 |
|---|---|---|
| 库 library（YACReader） | 书库 root（小说服务 root，可多个） | 同一台主机；客户端只填一次 IP，漫画 `:8080`、小说/同步 `:8894` |
| 文件夹 folder（Root/子文件夹） | 目录 folder（相对 root 的目录） | 抽屉列出「全部 + 顶层系列 + 子目录」；进入目录只看该目录直属的书；「全部」跨目录 |
| 本 comic（.cbz） | 本 book（.epub/.txt） | 网格卡片：封面、标题、作者/进度角标 |
| 作者（括号内） | 作者 `dc:creator` | 详情页可点；书架作者筛选 chip；缺失归「未知作者」 |
| 社团（括号外） | 系列（顶层目录）+ 出版社 | 漫画用社团做归属；小说用「系列」承担同一角色，出版社作副标签，不参与分组 |
| 收藏 | 收藏 | 新增，同一套星标与收藏视图 |
| 已看过归档 | 已读完归档 | 新增；手动 + 读到最后一章自动，可移出 |
| 浏览历史 | 阅读历史 | 新增；按打开时间倒序，最多 100 |
| 7 种排序 | 8 种排序 | 添加时间、书名、作者、系列、文件大小、章节数、字数、随机 |
| 分页/列数 | 分页/列数 | 复用 `pagedMode/pageSize/columnCount` 同一套设置与分页条 |
| 搜索 | 搜索 | 同一交互与防抖 |
| 详情页 | 详情页 | 同一版式：封面、标题、作者/系列 chip、页数/章节数、进度、主按钮、收藏、归档 |

说明：
- 漫画的「社团」在小说没有直接对应物。小说把「系列（顶层目录）」当作社团级归属，出版社只展示不筛选，避免出现两套归属维度。
- 小说有子目录（如 EVA ReTake 的版本目录）。两种落地方式见 §10-Q2：一级系列 + 子目录折叠，或完整目录树。默认建议「抽屉展示目录树，书架按当前目录过滤」。

### 2.2 页面结构对齐

| 页面/组件 | 漫画 | 小说（目标） |
|---|---|---|
| 书架 | 应用栏 + 搜索 + 作者筛选条 + 网格 + 分页条 + 抽屉 | 同左，作者筛选条复用 |
| 抽屉 | 文件夹、选择漫画库、小说入口、显示设置 | 目录、书库信息、显示设置、服务地址 |
| 应用栏图标 | 历史、已看过、收藏、排序 | 历史、已读完、收藏、书签、排序 |
| 详情页 | 封面、标题、社团/作者 chip、页数、续读、开始阅读、收藏、归档 | 封面、标题、作者/系列 chip、章节数/字数、续读、开始阅读、收藏、归档、目录 |
| 阅读器 | 白幕、页码、操作面板 | 正文阅读器 + 书签按钮 + 目录 + 排版设置（已具备） |

---

## 3. 跨设备复用（同一 IP）

### 3.1 目标

- 设备 A、B 连接同一台主机（同一 IP）后：书架内容、阅读进度、收藏、归档、历史、书签一致。
- 小说与漫画都适用；离线时仍可读，恢复后合并。
- 同一账号概念先简化为「同一台服务器 = 同一用户」，不做登录。

### 3.2 后端改造：把 `server/` 扩成用户数据同步服务

保留现有小说接口；新增同步层（同一进程、同一端口）。

存储：`server/cache/sync.json`（原子写），结构：

```json
{
  "schema": 1,
  "serverTime": 1797700000,
  "items": {
    "novel:00ed25319cc8": {
      "module": "novel",
      "itemId": "00ed25319cc8",
      "progress": {"chapter": 2, "block": 10, "percent": 0.12, "updated": 1797700000, "device": "a1b2"},
      "favorite": {"value": true, "updated": 1797700000, "device": "a1b2"},
      "finished": {"value": false, "updated": 1797700000, "device": "a1b2"},
      "history": {"opened": 1797700000, "updated": 1797700000, "device": "a1b2"},
      "bookmarks": {
        "b_9f3c": {"chapter": 2, "block": 10, "offset": 0, "note": "", "snippet": "……",
                   "created": 1797700000, "updated": 1797700000, "deleted": false, "device": "a1b2"}
      }
    },
    "comic:lib_3:8f2a1c": {
      "module": "comic",
      "libraryId": "lib_3",
      "itemId": "8f2a1c",
      "progress": {"page": 12, "total": 40, "percent": 0.3, "updated": 1797700000, "device": "a1b2"},
      "favorite": {"value": false, "updated": 1797700000, "device": "a1b2"},
      "finished": {"value": true, "updated": 1797700000, "device": "a1b2"},
      "history": {"opened": 1797700000, "updated": 1797700000, "device": "a1b2"}
    }
  }
}
```

接口：

| 方法 | 路径 | 说明 | 责任端 |
|---|---|---|---|
| GET | `/api/sync/state?since=<cursor>&modules=comic,novel` | 增量拉取，返回 `serverTime/maxUpdated/items` | 后端 |
| PUT | `/api/sync/state` | 批量 upsert，`{deviceId, items}`，按字段时间戳合并，返回合并结果 | 后端 |
| GET | `/api/sync/bookmarks?module=novel` | 书签页用的扁平列表（可按 bookId 过滤） | 后端 |
| DELETE | `/api/sync/bookmarks/{id}` | 书签删除，写墓碑 | 后端 |
| GET | `/api/sync/health` | 同步可用性、schema 版本、条目数 | 后端 |
| GET | `/api/books?folder=&author=&sort=&page=&size=` | 增加目录/作者/排序/分页参数 | 后端 |
| GET | `/api/folders` | 目录树（名称、路径、直属书数） | 后端 |
| GET | `/api/authors` | 作者索引（名称、书数） | 后端 |

兼容与迁移：
- 保留 `/api/progress`，内部读写同一份 sync 数据；旧 `progress.json` 首次启动时导入。
- 书籍 id 不变（相对路径 SHA1 前 12 位），加目录字段不破坏已有进度。
- 删除书时保留 sync 记录 30 天再清理。

### 3.3 客户端同步层

新增 `SyncController`（C++）：

- `deviceId`：首次启动生成 UUID 存 QSettings（`sync/deviceId`）。
- `lastCursor`：存 `sync/cursor`。
- 队列：本地变更进 `pending`，2 秒防抖批量 PUT；失败指数退避（2/8/30 秒），进程退出前尽力 flush。
- 拉取：启动完成后、进入漫画/小说模块、下拉刷新时触发；带 `If-None-Match`/`since`。
- 应用：漫画侧写入 AppController 的收藏/归档/历史/进度缓存并刷新模型角标；小说侧写入 NovelController。
- 状态：`syncState`（idle/syncing/offline/error）在抽屉里显示一行「已同步 / 离线」。
- 开关：`sync/enabled`，默认开；关掉则纯本地。

变更来源：
- 漫画：`saveProgress`、`toggleFavorite`、`markFinished`、打开漫画写 history。
- 小说：`saveProgress`、收藏/归档/历史/书签 CRUD。

### 3.4 冲突处理

| 数据类型 | 规则 |
|---|---|
| 进度 | 字段级 last-write-wins，比较 `updated`；相同则 deviceId 字典序大者胜；服务端拒绝比现有值早的写入（防止回退），但允许 `force` |
| 收藏/归档 | 同上，按 `value` 整体 LWW |
| 历史 | 合并取最近 100 条，按 `opened` 排序 |
| 书签 | 按书签 id 合并；同 id LWW；不同设备同位置视为同一书签（chapter+block+offset 去重）；删除写 `deleted=true` 墓碑，保留 30 天 |
| 时钟偏差 | 客户端 `updated` 超过服务端时间 5 分钟则钳制到 serverTime；服务端记录 `receivedAt` |

冲突提示：默认静默 LWW，只记 `sync/log`；可选在阅读中收到明显更新的进度时弹 Snackbar「另一台设备读到第 X 章，点击跳转」，本期列为 P1。

### 3.5 触发时机

| 时机 | 动作 |
|---|---|
| 应用启动、QML 就绪 | pull（异步，不阻塞首屏） |
| 进入漫画列表 / 小说书架 | 若距上次 pull > 30s，pull |
| 下拉刷新 | pull 后 push |
| 本地进度/收藏/归档/书签变化 | 入队，2s 防抖 push |
| 应用切后台 / 退出 | 尽力 flush |
| 网络恢复 | 退避重试 |

### 3.6 依赖与限制

- 依赖：同一主机同时运行 YACReader（8080）和本服务（8894）；客户端只填一次 IP，由 host 派生两个端口。
- 限制：服务本身无鉴权，仅限局域网；同步是单用户模型，不做多用户隔离。
- 漫画进度双源：YACReader 的 `current_page` 只读，作为「从未同步过的设备」的兜底；一旦 sync 有记录，以 sync 的 `updated` 为准。
- 若小说服务未启动：小说模块显示连接错误；漫画仍可读，sync 进入离线模式，本地数据不变。

---

## 4. 功能调研与本期范围

### 4.1 调研来源

- Moon+ Reader（Google Play 功能列表）：书签、高亮/批注、词典、TTS、阅读统计、主题、自动滚动、Dropbox/WebDAV 备份与跨设备阅读位置同步。
  https://play.google.com/store/apps/details?id=com.flyersoft.moonreader
- KOReader User Guide：阅读进度同步（KOSync）、高亮/笔记/书签同步、统计、词典。
  https://koreader.rocks/user_guide/
- 微信读书：书签、划线、想法、阅读时长、听书；同一账号跨设备同步进度、书签、笔记。
  https://sj.qq.com/blog/1774607873243
- ReadEra：目录、全文搜索、书签/语录、字体、亮度、阅读进度、TTS；Premium 通过 Google Drive 同步书籍/进度/书签/语录。
  https://readera.org/
- Legado 阅读3.0：书签、WebDAV 同步阅读进度与书签、朗读、替换净化、备份。
  https://github.com/hadc188/reader

### 4.2 候选功能与取舍

| 功能 | 主流实现 | 价值 | 成本 | 本期 |
|---|---|---|---|---|
| 书签（新增/列表/跳转/删除） | Moon+/KOReader/微信读书/Legado/ReadEra 全有 | 高 | 中 | ✅ P0 |
| 阅读进度跨设备 | KOReader、微信读书、ReadEra | 高 | 中 | ✅ P0 |
| 收藏 / 已读完 / 历史 | Moon+ 书架、微信读书 | 高（对齐漫画） | 低 | ✅ P0 |
| 目录 | 全有 | 高 | 已有 | ✅ P0 |
| 字号/行距/背景 | Moon+ 10+ 主题、ReadEra | 高 | 已有 | ✅ P0 |
| 作者筛选 / 排序 / 分页 | Moon+ 书架、微信读书 | 高（对齐漫画） | 中 | ✅ P0 |
| 划线/笔记 | KOReader/Moon+/微信读书 | 高 | 高（QML 文本选择） | ⏳ P1 |
| 全文搜索 | ReadEra/Moon+ | 中高 | 中 | ⏳ P1 |
| 阅读统计（时长/天数） | KOReader/Moon+/微信读书 | 中 | 中 | ⏳ P1 |
| TTS 朗读 | Moon+/Legado/微信读书 | 中 | 中高（JNI） | ⏳ P1 |
| 自动滚动/翻页 | Moon+ | 中 | 低 | ⏳ P1 |
| 亮度手势 | Moon+/Legado | 中 | 低 | ⏳ P1 |
| 词典/翻译 | Moon+/KOReader | 中 | 高 | ⏳ P2 |
| 替换净化规则 | Legado | 中（网文） | 中 | ⏳ P2 |
| 多书源 | Legado | 低（本地库） | 高 | ❌ |
| MOBI/AZW3 | Moon+/ReadEra | 低（10 本） | 中 | ❌ |

### 4.3 本期（P0）范围

- 书签：阅读器顶栏一键加书签（当前首个可见段落），书签列表（本书 / 全部），跳转、删除、可选备注。
- 书签页：独立页面，按书分组，显示章节名、片段、时间；支持「继续阅读」。
- 进度、收藏、已读完、历史：小说新增，漫画接入同步。
- 层级对齐：目录抽屉、作者筛选、排序、分页、详情页。
- 跨设备同步：小说 + 漫画的用户数据；离线可用。

---

## 5. 性能与算法

### 5.1 实测基线（2026-12-20，localhost，服务已热）

| 接口 | P50 | P95 | 最大 | 体积 |
|---|---|---|---|---|
| `/api/books` | 1.5 ms | 2.4 ms | 9.7 ms | 85.6 KB |
| `/api/series` | 0.4 ms | 0.8 ms | 2.9 ms | 4.1 KB |
| `/api/books/{id}` | 0.4 ms | 0.6 ms | 2.3 ms | 0.3 KB |
| `/api/books/{id}/chapters` | 0.4 ms | 0.6 ms | 1.2 ms | 1.9 KB |
| `/api/books/{id}/chapter/2` | 1.2 ms | 1.7 ms | 23.7 ms | 49.2 KB |
| `/api/books/{id}/cover` | 1.0 ms | 1.3 ms | 57.4 ms | 39.6 KB |

- 冷索引 323 本：**1.53 s**；带磁盘元数据缓存的二次重建：**0.03 s**。
- 复现命令：`python server/bench.py`、`python server/bench_cold.py`。

### 5.2 目标（验收口径）

| 指标 | 目标 | 测量方式 |
|---|---|---|
| 书架首屏（点击入口→首屏封面可见） | P95 ≤ 600 ms（LAN） | 客户端 `[PERF] shelf_first_paint` 日志，20 次 |
| 章节打开（点击→首段文字） | P95 ≤ 500 ms | `[PERF] chapter_ready`，20 次 |
| `/api/books` | P95 ≤ 50 ms | bench.py |
| 章节接口（冷启动首次） | P95 ≤ 250 ms | bench 冷进程 |
| 冷索引（323 本） | ≤ 2.5 s | bench_cold.py |
| 增量扫描 | ≤ 300 ms | 新增 bench_incr.py |
| 书签列表 | P95 ≤ 150 ms | 客户端日志 |
| 同步 pull/push（增量） | P95 ≤ 200 ms，≤ 50 KB | 服务端日志 + bench |
| 阅读器内存增量 | ≤ 80 MB | `adb shell dumpsys meminfo` |
| 书架内存增量 | ≤ 60 MB | 同上 |

### 5.3 优化点与算法

服务端：
1. 索引：一次 `os.walk` + `mtime:size` 签名；命中 `cache/meta.json` 不重复解析；新增 `/api/rescan` 增量模式，只重扫变化的文件。复杂度 O(N) 文件遍历，解析只发生在变化文件。
2. 目录/作者索引：扫描时同时构建 `folders`、`authors` 字典，接口直接切片，O(1) 查询 + O(k) 序列化。
3. 章节缓存：`(bookId, chapterIndex, contentHash)` 为键的 LRU（64 章）；正文 payload 49 KB 属于可控范围，超过 200 KB 的章节建议分块 `?part=`（P1）。
4. 传输：`ETag` + `If-None-Match` 返回 304；`/api/books` 支持 `fields` 精简字段；gzip（可选）。
5. 同步：按 `since` 增量；服务端只返回变化的 item；写入批量合并，避免每字段一次 IO。

客户端：
1. 首屏：先渲染本地缓存的书架快照（QSettings/JSON），网络返回后 diff 更新，不整表 reset。
2. 章节：请求返回后按块类型预计算高度，避免 `Text` 隐式高度递归；ListNeck 预取下一章（滚动到 85% 时）；插图 `sourceSize` 限制解码尺寸。
3. 书签/进度：本地优先，异步同步，不阻塞 UI。
4. 同步合并：按 id diff，只更新变化的行，保持滚动位置。

### 5.4 验证方法

- 服务端：`bench.py` 增加冷启动、增量扫描、书签接口、sync 接口四组；每组 3 轮取 P95。
- 客户端：在关键路径埋 `console.log("[PERF] ... ms")`，用 `adb logcat -s qml` 采集 20 次，脚本计算 P95。
- 内存：`adb shell dumpsys meminfo net.blumia.pineapple.comic.reader | findstr TOTAL`，打开 5 本书前后对比。
- 回归：漫画列表 2671 本、小说 323 本、章节 21/563 块的边界样本各 3 本。

---

## 6. 改动范围

### 6.1 后端（`server/server.py`、`server/*.md`）

- 新增 `/api/folders`、`/api/authors`；`/api/books` 支持 `folder/author/sort/page/size`。
- 新增 `/api/sync/*`（state/bookmarks/health）；同步存储与迁移。
- 保留 `/api/progress`（兼容层）。
- 增加 ETag、gzip、请求上限、错误码规范。
- 单测/基准脚本：`bench.py`、`bench_cold.py`、`bench_sync.py`。

### 6.2 客户端 C++

- 新增 `synccontroller.{h,cpp}`：设备 ID、增量拉取、变更队列、冲突合并、状态。
- `AppController`：对外暴露收藏/归档/历史/进度的变更信号与远端应用入口；启动时从 sync 恢复。
- `NovelController`：新增目录/作者/书架分页、收藏/归档/历史、书签 CRUD、`foldersModel`、`authorsModel`；进度走 sync。
- `main.cpp`：注册 SyncController；统一服务器地址派生（host 一次输入，:`8080`/`:8894`）。

### 6.3 客户端 QML

- `NovelShelfPage.qml`：应用栏补齐历史/已读完/收藏/书签/排序；目录抽屉；作者筛选；分页条；列数。
- 新增 `NovelOverviewPage.qml`：详情页，对齐漫画详情。
- 新增 `NovelBookmarkPage.qml` 或抽屉：本书/全部书签、跳转、删除、备注。
- `NovelReaderPage.qml`：顶栏书签按钮、书签状态、书签列表入口；长按加书签（可选）；跳转定位。
- `Main.qml`：新增页面栈与返回层级；同步状态提示。
- `Theme.qml`：如需要，补充书签/同步状态色。

### 6.4 责任端

| 工作 | 责任 | 依赖 |
|---|---|---|
| 目录/作者索引、书架参数、同步存储与接口 | 后端 | 无 |
| 同步客户端、冲突合并、漫画侧接入 | 客户端 C++ | 后端接口 |
| 书架/详情/书签页、层级对齐 | 客户端 QML | C++ 属性 |
| 性能埋点与基准 | 共用 | 服务与客户端均可跑 |
| 两设备验收 | 共用 | 同一 IP、两台设备 |

---

## 7. 实施步骤

| 阶段 | 内容 | 交付 | 依赖 | 预估 |
|---|---|---|---|---|
| P0-1 | 后端：folders/authors/books 参数 + ETag | 接口 + bench | 无 | 0.5 天 |
| P0-2 | 后端：sync 存储与接口、旧进度迁移 | `/api/sync/*` + 测试 | P0-1 | 1 天 |
| P0-3 | 客户端：SyncController + 漫画接入 | 漫画收藏/归档/历史/进度跨设备 | P0-2 | 1 天 |
| P0-4 | 客户端：小说层级对齐（抽屉/作者/排序/分页/详情） | 小说书架与详情 | P0-1 | 1.5 天 |
| P0-5 | 客户端：书签（阅读器 + 列表页 + 同步） | 书签全流程 | P0-2/P0-4 | 1 天 |
| P0-6 | 性能埋点、基准、两设备验收、文档 | 验收报告 | 全部 | 0.5 天 |

---

## 8. 风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| 漫画进度双源（YACReader vs sync） | 两设备显示不一致 | sync 记录带时间戳；无记录时回退 `current_page`；设置里可强制以 sync 为准 |
| 删除/取消收藏被旧设备「复活」 | 数据回滚 | 墓碑 + LWW；服务端拒绝旧时间戳 |
| 书签锚点随文件更新失效 | 跳转错位 | 存 `chapterHash`；不一致时回到章首并提示 |
| 目录层级改造改变书架过滤 | 用户找不到书 | 保留「全部」，迁移旧排序/筛选设置；id 不变 |
| 同步阻塞首屏 | 启动变慢 | 异步 pull；本地快照先渲染；超时 3s 降级 |
| 无鉴权 | 局域网他人可改 | 本期文档标注；P1 加 token/IP 白名单 |
| 大章节（563 块）渲染卡顿 | 滚动掉帧 | ListView 虚拟化 + 预计算高度 + 缓存；必要时分块加载 |
| 服务未启动 | 小说不可用 | 明确错误页与「服务地址」入口；漫画不受影响 |

---

## 9. 验收清单

功能：
- [ ] 小说书架：目录抽屉、作者筛选、8 种排序、分页/列数、收藏/已读完/历史视图，与漫画交互一致。
- [ ] 小说详情页字段与漫画详情一一对应；作者/系列可点筛选。
- [ ] 书签：阅读器加书签 → 书签页可见 → 跳转定位准确 → 删除生效。
- [ ] 收藏/归档/历史：小说与漫画都能跨设备看到。
- [ ] 阅读进度：设备 A 读到第 3 章，设备 B 打开同书直接续读。
- [ ] 冲突：两设备改同一本书的收藏，最后操作者生效；删除书签不被旧设备复活。
- [ ] 离线：断开服务，阅读/书签仍可用；恢复后合并。

性能（每项 3 轮取 P95）：
- [ ] 书架首屏 ≤ 600 ms；章节打开 ≤ 500 ms；书签页 ≤ 150 ms。
- [ ] `/api/books` ≤ 50 ms；章节接口冷启动 ≤ 250 ms；冷索引 ≤ 2.5 s；增量 ≤ 300 ms。
- [ ] 阅读器内存增量 ≤ 80 MB；书架 ≤ 60 MB。

数据与回归：
- [ ] 旧进度/收藏迁移后不丢；book id 不变。
- [ ] 漫画 2671 本列表、小说 323 本、21 章与 563 块章节无回归。
- [ ] `adb logcat` 无 QML 错误、无绑定循环。

---

## 10. 待确认项

| # | 问题 | 选项 | 建议 |
|---|---|---|---|
| Q1 | 最终书库路径 | `light_books4` / `light_books` | 用现有 `light_books`；`light_books4` 若稍后创建，改配置即可 |
| Q2 | 目录层级 | 一级系列 / 完整目录树 | 抽屉展示完整目录树，书架按当前目录过滤 |
| Q3 | 归档规则 | 手动 / 读完自动 / 两者 | 读到最后一章自动 + 手动「已读完」，可移出 |
| Q4 | 作者缺失 | 归「未知作者」/ 用系列名 | 未知作者，避免污染系列 |
| Q5 | 书签粒度 | 章 / 章+块 / 章+块+字符 | 章+块+字符偏移，另存片段 |
| Q6 | 漫画是否纳入同一同步 | 是 / 只小说 | 是；否则「同一 IP 复用」只覆盖一半 |
| Q7 | 进度冲突策略 | 静默 LWW / 提示 | 静默 LWW + 冲突日志；提示列 P1 |
| Q8 | 同步鉴权 | 无 / token | 本期无，P1 加 token |
| Q9 | 划线/笔记/TTS/全文搜索 | 本期做 / 下期 | 下期（P1） |
| Q10 | 阅读设置是否跨设备 | 是 / 否 | 否（设备差异大） |

确认 Q1–Q6 后即可按 §7 开工；Q7–Q10 可以边做边定。

---

## 附：可复现命令

```powershell
# 服务端热接口基准（P50/P95）
cd F:\openhanako\projects\pineapple-comic-reader-plus\server
python bench.py

# 冷索引 / 二次索引
python bench_cold.py

# 服务健康
curl http://127.0.0.1:8894/api/health
```

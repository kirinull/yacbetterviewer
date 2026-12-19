# novel-server

给 yacbetterviewer 用的轻量小说书库服务。只用 Python 标准库，不装任何依赖。

## 能做什么

- 扫描本地书库目录里的 `.epub` 和 `.txt`，按顶层文件夹分成系列
- 解析 EPUB 2 / 3：书名、作者、封面、目录（NCX / nav）、正文段落、插图
- 给 Android 客户端提供 JSON 接口，并按需返回封面和插图
- 保存阅读进度（章节 + 段落 + 百分比），客户端可在书架上显示读到多少

MOBI / AZW3 暂不支持。

## 配置

`config.json`：

```json
{
  "root": "C:\\Users\\29267\\Documents\\light_books4",
  "fallbackRoot": "C:\\Users\\29267\\Documents\\light_books",
  "host": "0.0.0.0",
  "port": 8894
}
```

- `root`：书库目录。目录下每个子文件夹算一个系列，里面的 epub 每本算一卷
- `fallbackRoot`：`root` 不存在时临时改用它，并在日志和 `/api/health` 里给出警告
- 也可以用环境变量覆盖：`NOVEL_ROOT` / `NOVEL_HOST` / `NOVEL_PORT`

## 启动

双击 `start.bat`，或：

```bat
cd F:\openhanako\projects\novel-server
python server.py
```

启动后会打印手机应该填的地址，例如 `http://192.168.1.10:8894`。

首次启动会扫描并解析 323 本书的元数据，约 2 秒；之后走 `cache/` 下的索引缓存。

## 接口

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/health` | 服务状态、书库路径、书与系列数量 |
| GET | `/api/books?q=&series=` | 书架列表，支持按书名/作者/系列搜索和系列筛选 |
| GET | `/api/series` | 系列列表与数量 |
| GET | `/api/books/{id}` | 书籍信息（作者、系列、章节数） |
| GET | `/api/books/{id}/chapters` | 目录 |
| GET | `/api/books/{id}/chapter/{index}` | 正文，按段落/标题/图片分块 |
| GET | `/api/books/{id}/cover` | 封面 |
| GET | `/api/books/{id}/img?href=` | 书内插图 |
| GET | `/api/progress` | 全部阅读进度 |
| GET | `/api/progress/{id}` | 单本进度 |
| PUT | `/api/progress/{id}` | 写入进度，body：`{"chapter":0,"block":0,"offset":0,"percent":0.12}` |
| POST | `/api/rescan` | 重新扫描书库 |

书籍 `id` 是相对路径的 SHA1 前 12 位，增删文件后不会串号；文件名改动会生成新 id。

## 防火墙

第一次运行时 Windows 可能弹窗询问是否允许访问网络，选“专用网络”。

如果手机连不上，手动放行端口（管理员 PowerShell）：

```powershell
New-NetFirewallRule -DisplayName "novel-server 8894" -Direction Inbound -Protocol TCP -LocalPort 8894 -Action Allow -Profile Private
```

## 数据位置

- 索引与元数据缓存：`cache/index.json`、`cache/meta.json`、`cache/ch_*.json`
- 阅读进度：`cache/progress.json`
- 删除 `cache/` 不会丢书和进度以外的任何东西；删掉后下次启动会重建索引

## 安全

服务本身没有鉴权，只适合在家庭局域网使用。不要把它映射到公网。

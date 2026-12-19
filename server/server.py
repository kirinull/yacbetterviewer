#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""light_books 小说服务

把本地 EPUB / TXT 书库通过 HTTP 暴露给 Android 客户端。只用标准库，无第三方依赖。

接口：
  GET  /api/health
  GET  /api/series
  GET  /api/books?q=&series=
  GET  /api/books/{id}
  GET  /api/books/{id}/chapters
  GET  /api/books/{id}/chapter/{index}
  GET  /api/books/{id}/cover
  GET  /api/books/{id}/img?href=
  GET  /api/progress
  GET  /api/progress/{id}
  PUT  /api/progress/{id}    body: {"chapter":0,"block":0,"offset":0,"percent":0.0}

配置在 config.json，可用环境变量 NOVEL_ROOT / NOVEL_PORT / NOVEL_HOST 覆盖。
"""

from __future__ import annotations

import hashlib
import html
import json
import mimetypes
import os
import posixpath
import re
import socket
import sys
import threading
import time
import traceback
import zipfile
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs, unquote

VERSION = "1.1.0"
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CONFIG = {
    "root": r"C:\Users\29267\Documents\light_books4",
    "fallbackRoot": r"C:\Users\29267\Documents\light_books",
    "host": "0.0.0.0",
    "port": 8894,
    "coverCacheMB": 120,
}

NS = {
    "c": "urn:oasis:names:tc:opendocument:xmlns:container",
    "opf": "http://www.idpf.org/2007/opf",
    "dc": "http://purl.org/dc/elements/1.1/",
    "ncx": "http://www.daisy.org/z3986/2005/ncx/",
    "x": "http://www.w3.org/1999/xhtml",
}

BLOCK_TAGS = {"p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "blockquote", "section", "article", "pre"}
HEADING_TAGS = {"h1", "h2", "h3"}
SKIP_TAGS = {"script", "style", "head", "rt", "rp"}

JUNK_CHAPTER_RE = re.compile(
    r"^(标题|目录|目次|封面|封底|制作信息|制作说明|版权|版权页|contents|cover|titlepage|nav|toc|"
    r"image[-_ ].*|.*_[^_]{1,40}_轻小说|.*\.(x?html?|jpg|jpeg|png|gif))$",
    re.I,
)

_lock = threading.RLock()
_index = None          # dict: root, generated, books(list)
_meta_cache = {}       # path -> (sig, meta)
_chapter_cache = {}    # path -> (sig, chapters)
_block_cache = {}      # (path, idx) -> blocks (小 LRU)
_progress = {}
_progress_dirty = False
_sync = {}
_sync_loaded = False


# --------------------------- 基础工具 ---------------------------

def now() -> float:
    return time.time()


def now_ms() -> int:
    return int(now() * 1000)


def log(*args):
    print(time.strftime("[%H:%M:%S]"), *args, flush=True)


def load_config() -> dict:
    cfg = dict(DEFAULT_CONFIG)
    cfg_path = os.path.join(BASE_DIR, "config.json")
    if os.path.exists(cfg_path):
        try:
            with open(cfg_path, "r", encoding="utf-8") as f:
                cfg.update(json.load(f))
        except Exception as exc:
            log("config.json 读取失败，使用默认配置：", exc)
    cfg["root"] = os.environ.get("NOVEL_ROOT", cfg["root"])
    cfg["host"] = os.environ.get("NOVEL_HOST", cfg["host"])
    try:
        cfg["port"] = int(os.environ.get("NOVEL_PORT", cfg["port"]))
    except ValueError:
        pass
    return cfg


def resolve_root(cfg: dict) -> tuple[str, str | None]:
    root = os.path.expanduser(cfg["root"])
    if os.path.isdir(root):
        return root, None
    alt = os.path.expanduser(cfg.get("fallbackRoot") or "")
    if alt and os.path.isdir(alt):
        return alt, f"配置的书库目录不存在：{root}，已临时改用 {alt}"
    return root, f"书库目录不存在：{root}"


def book_id(rel: str) -> str:
    return hashlib.sha1(rel.encode("utf-8")).hexdigest()[:12]


def sig_of(path: str):
    st = os.stat(path)
    return f"{int(st.st_mtime)}:{st.st_size}"


def cache_path(name: str) -> str:
    d = os.path.join(BASE_DIR, "cache")
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, name)


def read_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, path)


def norm_text(s: str) -> str:
    s = s.replace("\u3000", " ").replace("\xa0", " ")
    s = re.sub(r"[ \t\r\f\v]+", " ", s)
    s = re.sub(r" *\n *", "\n", s)
    return s.strip()


def open_zip(path: str):
    """Windows 下文件偶尔被索引服务/杀毒软件临时占用，重试几次再放弃。"""
    last = None
    for _ in range(4):
        try:
            return zipfile.ZipFile(path)
        except PermissionError as exc:
            last = exc
            time.sleep(0.15)
    raise last


# --------------------------- EPUB 解析 ---------------------------

class TextBlocks(HTMLParser):
    """把 XHTML 拆成段落 / 标题 / 图片块。"""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.blocks = []
        self.buf = []
        self.skip = 0
        self.heading = 0

    def flush(self):
        text = norm_text("".join(self.buf))
        self.buf.clear()
        if text:
            if self.heading:
                self.blocks.append({"t": "h", "x": text})
                self.heading = 0
            else:
                # 极短且无标点的行更像小标题，按段落处理即可
                self.blocks.append({"t": "p", "x": text})

    def handle_starttag(self, tag, attrs):
        if tag in SKIP_TAGS:
            self.skip += 1
            return
        if tag == "br":
            self.buf.append("\n")
            return
        if tag == "img":
            src = dict(attrs).get("src")
            if src:
                self.flush()
                self.blocks.append({"t": "img", "src": src})
            return
        if tag in BLOCK_TAGS:
            self.flush()
            if tag in HEADING_TAGS:
                self.heading = int(tag[1])

    def handle_startendtag(self, tag, attrs):
        if tag == "img":
            src = dict(attrs).get("src")
            if src:
                self.flush()
                self.blocks.append({"t": "img", "src": src})

    def handle_endtag(self, tag):
        if tag in SKIP_TAGS:
            self.skip = max(0, self.skip - 1)
            return
        if tag in BLOCK_TAGS:
            self.flush()

    def handle_data(self, data):
        if not self.skip:
            self.buf.append(data)


class EpubBook:
    def __init__(self, path: str):
        self.path = path
        self.z = open_zip(path)
        self.opf_path = self._find_opf()
        self.opf_dir = posixpath.dirname(self.opf_path)
        self.opf = ET.fromstring(self.z.read(self.opf_path))
        self.manifest = {}
        self._read_manifest()
        self.spine = self._read_spine()
        self._title = ""

    @property
    def book_title(self) -> str:
        if not self._title:
            try:
                self._title = (self.meta() or {}).get("title", "") or ""
            except Exception:
                self._title = ""
        return self._title

    def _find_opf(self) -> str:
        try:
            root = ET.fromstring(self.z.read("META-INF/container.xml"))
            node = root.find(".//c:rootfile", NS)
            if node is not None and node.get("full-path"):
                return node.get("full-path")
        except Exception:
            pass
        for name in self.z.namelist():
            if name.lower().endswith(".opf"):
                return name
        raise ValueError("找不到 OPF")

    def _abs(self, href: str) -> str:
        if not href:
            return ""
        href = unquote(href.split("#")[0])
        base = posixpath.dirname(self.opf_path)
        return posixpath.normpath(posixpath.join(base, href))

    def _read_manifest(self):
        for item in self.opf.findall(".//opf:manifest/opf:item", NS):
            iid = item.get("id")
            href = item.get("href")
            if not iid or not href:
                continue
            self.manifest[iid] = {
                "href": self._abs(href),
                "type": item.get("media-type") or "",
                "props": item.get("properties") or "",
            }

    def _read_spine(self):
        out = []
        for ref in self.opf.findall(".//opf:spine/opf:itemref", NS):
            iid = ref.get("idref")
            if iid in self.manifest:
                item = self.manifest[iid]
                if "html" in item["type"] or item["href"].lower().endswith((".xhtml", ".html", ".htm")):
                    out.append(item["href"])
        return out

    def meta(self) -> dict:
        md = self.opf.find(".//opf:metadata", NS)
        title = creator = publisher = description = ""
        if md is not None:
            def dc(tag):
                n = md.find(f"dc:{tag}", NS)
                return (n.text or "").strip() if n is not None and n.text else ""
            title, creator = dc("title"), dc("creator")
            publisher, description = dc("publisher"), dc("description")
        cover = self._cover_href(md)
        return {
            "title": html.unescape(title),
            "author": html.unescape(creator),
            "publisher": html.unescape(publisher),
            "description": html.unescape(description[:500]),
            "cover": cover,
            "chapters": len(self.spine),
        }

    def _cover_href(self, md) -> str:
        # EPUB3: properties="cover-image"
        for item in self.manifest.values():
            if "cover-image" in item["props"]:
                return item["href"]
        # EPUB2: <meta name="cover" content="id">
        if md is not None:
            for m in md.findall("opf:meta", NS):
                if (m.get("name") or "").lower() == "cover":
                    item = self.manifest.get(m.get("content") or "")
                    if item:
                        return item["href"]
        # 退路：第一张图片
        for item in self.manifest.values():
            if item["type"].startswith("image/"):
                return item["href"]
        return ""

    def toc_titles(self) -> dict:
        """href -> 标题，优先 EPUB3 nav，其次 NCX。"""
        titles = {}
        nav_href = next((i["href"] for i in self.manifest.values() if "nav" in i["props"].split()), "")
        if nav_href:
            try:
                tree = ET.fromstring(self.z.read(nav_href))
                for a in tree.findall(".//x:a", NS):
                    href = a.get("href") or ""
                    text = "".join(a.itertext()).strip()
                    if href and text:
                        titles[self._abs(posixpath.join(posixpath.dirname(nav_href), href))] = text
            except Exception:
                pass
        ncx = next((i["href"] for i in self.manifest.values() if "dtbncx" in i["type"]), "")
        if ncx:
            try:
                tree = ET.fromstring(self.z.read(ncx))
                for np in tree.findall(".//ncx:navPoint", NS):
                    src = np.find(".//ncx:content", NS)
                    label = np.find(".//ncx:text", NS)
                    if src is not None and label is not None:
                        href = self._abs(posixpath.join(posixpath.dirname(ncx), src.get("src") or ""))
                        text = "".join(label.itertext()).strip()
                        if href and text:
                            titles.setdefault(href, text)
            except Exception:
                pass
        return titles

    def chapters(self) -> list:
        titles = self.toc_titles()
        out = []
        for i, href in enumerate(self.spine):
            blocks = self.blocks(href)
            if not blocks:
                continue
            # 第一页若是纯图片或空页，当封面处理
            if i == 0 and all(b["t"] == "img" for b in blocks):
                continue
            title = titles.get(href, "")
            if not title:
                title = next((b["x"] for b in blocks if b["t"] == "h"), "")
            if not title:
                title = self._chapter_title(href)
            title = title or posixpath.basename(href)
            # 目录里常把自己的书名当成一条“章节”，跳过
            if title.strip() == self.book_title.strip():
                continue
            if is_junk_chapter(title):
                continue
            out.append({"href": href, "title": title, "index": len(out)})
        return out

    def _chapter_title(self, href: str) -> str:
        try:
            raw = self.decode(self.z.read(href))
            m = re.search(r"<title[^>]*>(.*?)</title>", raw, re.S | re.I)
            if m:
                return html.unescape(re.sub(r"<[^>]+>", "", m.group(1))).strip()
        except Exception:
            pass
        return ""

    @staticmethod
    def decode(raw: bytes) -> str:
        for enc in ("utf-8-sig", "utf-8", "gb18030", "big5", "utf-16"):
            try:
                return raw.decode(enc)
            except UnicodeDecodeError:
                continue
        return raw.decode("utf-8", "replace")

    def blocks(self, href: str) -> list:
        key = (self.path, href)
        cached = _block_cache.get(key)
        if cached is not None:
            return cached
        raw = self.decode(self.z.read(href))
        parser = TextBlocks()
        try:
            parser.feed(raw)
            parser.close()
            parser.flush()
        except Exception:
            pass
        blocks = []
        base = posixpath.dirname(href)
        for b in parser.blocks:
            if b["t"] == "img":
                src = posixpath.normpath(posixpath.join(base, b["src"]))
                if src in self.z.namelist():
                    blocks.append({"t": "img", "src": src})
                continue
            if len(b["x"]) <= 1:
                continue
            blocks.append(b)
        if len(_block_cache) > 40:
            _block_cache.clear()
        _block_cache[key] = blocks
        return blocks

    def cover_bytes(self) -> tuple[bytes, str] | tuple[None, str]:
        href = self.meta().get("cover")
        if href and href in self.z.namelist():
            return self.z.read(href), mimetypes.guess_type(href)[0] or "image/jpeg"
        return None, ""

    def resource(self, href: str):
        if href in self.z.namelist():
            return self.z.read(href)
        return None


# --------------------------- TXT 解析 ---------------------------

CHAPTER_RE = re.compile(
    r"^(第[0-9零一二三四五六七八九十百千万两〇]+[章节回卷话部篇集]|序章|楔子|尾声|终章|后记|番外|前言|引子)[^\n]{0,40}$"
)


def txt_chapters(path: str) -> list:
    raw = open(path, "rb").read()
    text = None
    for enc in ("utf-8-sig", "utf-8", "gb18030", "utf-16"):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    if text is None:
        text = raw.decode("utf-8", "replace")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    lines = [ln.strip() for ln in text.split("\n")]
    chapters = []
    cur_title = "正文"
    buf = []
    for ln in lines:
        if CHAPTER_RE.match(ln):
            if buf:
                chapters.append({"title": cur_title, "href": f"#{len(chapters)}", "index": len(chapters),
                                 "content": "\n".join(buf)})
            cur_title = ln
            buf = []
        else:
            buf.append(ln)
    if buf or not chapters:
        chapters.append({"title": cur_title, "href": f"#{len(chapters)}", "index": len(chapters),
                         "content": "\n".join(buf)})
    return chapters


def txt_blocks(text: str) -> list:
    out = []
    for para in re.split(r"\n\s*\n|\n", text):
        para = norm_text(para)
        if len(para) > 1:
            out.append({"t": "p", "x": para})
    return out


# --------------------------- 索引与缓存 ---------------------------

def build_index(cfg: dict) -> dict:
    root, warning = resolve_root(cfg)
    if warning:
        log("警告：" + warning)
    books = []
    if os.path.isdir(root):
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
            for fn in sorted(filenames):
                low = fn.lower()
                if not low.endswith((".epub", ".txt")):
                    continue
                path = os.path.join(dirpath, fn)
                rel = os.path.relpath(path, root)
                parts = rel.split(os.sep)
                series = parts[0] if len(parts) > 1 else ""
                folder = "/".join(parts[:-1])
                entry = {"id": book_id(rel), "path": path, "rel": rel, "series": series,
                         "folder": folder,
                         "format": low.rsplit(".", 1)[-1], "size": os.path.getsize(path),
                         "mtime": int(os.path.getmtime(path))}
                if low.endswith(".epub"):
                    try:
                        meta = book_meta(path)
                        entry.update(title=meta["title"], author=meta["author"], cover=bool(meta["cover"]),
                                     chapters=int(meta.get("chapters") or 0))
                    except Exception as exc:
                        entry.update(title=os.path.splitext(fn)[0], author="", cover=False, chapters=0)
                        log("EPUB 解析失败：", rel, exc)
                else:
                    try:
                        chapters = len(txt_chapters(path))
                    except Exception:
                        chapters = 0
                    entry.update(title=os.path.splitext(fn)[0], author="", cover=False, chapters=chapters)
                if not entry.get("author"):
                    entry["author"] = ""
                if not entry.get("title"):
                    entry["title"] = os.path.splitext(fn)[0]
                # 标题前的 [作者] 前缀：作者缺失时用它补作者，与已有作者重复时去掉
                m = re.match(r"^\s*[\[\u3010【]([^\]\u3011】]{1,30})[\]\u3011】][\.\uff0e\u3001_\s]*", entry["title"])
                if m:
                    name = m.group(1).strip()
                    rest = entry["title"][m.end():].strip()
                    if not entry["author"] and rest:
                        entry["author"] = name
                        entry["title"] = rest
                    elif entry["author"] and name == entry["author"].strip() and rest:
                        entry["title"] = rest
                books.append(entry)
    books.sort(key=lambda b: (b["series"].lower(), natural_key(b["title"])))
    idx = {"schema": 4, "root": root, "warning": warning, "generated": int(now()), "books": books}
    write_json(cache_path("index.json"), idx)
    return idx


def natural_key(s: str):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", s or "")]


def is_junk_chapter(title: str) -> bool:
    """EPUB 的 spine 里常混着封面、目录、制作信息、纯图片页，
    它们不是正文章节，扫目录时会被误当成章。"""
    t = (title or "").strip().lower()
    if not t:
        return False
    if JUNK_CHAPTER_RE.match(t):
        return True
    # 没有任何汉字/假名/字母的标题（纯数字、符号）也当脏数据
    return not re.search(r"[0-9a-z\u3040-\u30ff\u4e00-\u9fff]", t)


def book_meta(path: str) -> dict:
    sig = sig_of(path)
    hit = _meta_cache.get(path)
    if hit and hit[0] == sig:
        return hit[1]
    cache_file = cache_path("meta.json")
    with _lock:
        disk = read_json(cache_file, {})
        old = disk.get(path)
    if old and old.get("sig") == sig and "chapters" in (old.get("meta") or {}):
        _meta_cache[path] = (sig, old["meta"])
        return old["meta"]
    book = EpubBook(path)
    try:
        meta = book.meta()
    finally:
        book.z.close()
    _meta_cache[path] = (sig, meta)
    with _lock:
        disk = read_json(cache_file, {})
        disk[path] = {"sig": sig, "meta": meta}
        write_json(cache_file, disk)
    return meta


def get_index(cfg: dict) -> dict:
    global _index
    with _lock:
        if _index is None:
            cached = read_json(cache_path("index.json"), None)
            root, _ = resolve_root(cfg)
            if cached and cached.get("root") == root and cached.get("schema") == 4 and cached.get("books"):
                _index = cached
            else:
                _index = build_index(cfg)
        return _index


def find_book(cfg: dict, bid: str) -> dict | None:
    for b in get_index(cfg)["books"]:
        if b["id"] == bid:
            return b
    return None


def book_chapters(cfg: dict, b: dict) -> list:
    cache_file = cache_path(f"ch_{b['id']}.json")
    sig = f"{b['mtime']}:{b['size']}"
    hit = _chapter_cache.get(b["path"])
    if hit and hit[0] == sig:
        return hit[1]
    cached = read_json(cache_file, None)
    if cached and cached.get("sig") == sig and cached.get("v") == 4:
        _chapter_cache[b["path"]] = (sig, cached["chapters"])
        return cached["chapters"]
    if b["format"] == "epub":
        with EpubBook(b["path"]) as book:
            chapters = book.chapters()
    else:
        chapters = txt_chapters(b["path"])
        for ch in chapters:
            ch.pop("content", None)
    _chapter_cache[b["path"]] = (sig, chapters)
    write_json(cache_file, {"sig": sig, "v": 4, "chapters": chapters})
    return chapters


def chapter_blocks(cfg: dict, b: dict, index: int) -> dict:
    chapters = book_chapters(cfg, b)
    if index < 0 or index >= len(chapters):
        raise KeyError("章节不存在")
    ch = chapters[index]
    if b["format"] == "epub":
        with EpubBook(b["path"]) as book:
            blocks = book.blocks(ch["href"])
        # 章节首行者与标题重复（有的是 h，有的是 p），去掉
        if blocks and blocks[0]["t"] in ("h", "p"):
            first = blocks[0]["x"].replace(" ", "").replace("\u3000", "")
            title = ch["title"].replace(" ", "").replace("\u3000", "")
            if first == title:
                blocks = blocks[1:]
    else:
        all_ch = txt_chapters(b["path"])
        blocks = txt_blocks(all_ch[index].get("content", ""))
    for blk in blocks:
        if blk["t"] == "img":
            from urllib.parse import quote
            blk["url"] = f"/api/books/{b['id']}/img?href={quote(blk['src'], safe='/')}"
    return {"index": index, "title": ch["title"], "count": len(chapters), "blocks": blocks}


# 让 EpubBook 支持 with
EpubBook.__enter__ = lambda self: self
EpubBook.__exit__ = lambda self, *a: self.z.close()


# --------------------------- 用户数据 / 跨设备同步 ---------------------------

def progress_file() -> str:
    return os.path.join(BASE_DIR, "cache", "progress.json")


def sync_file() -> str:
    return os.path.join(BASE_DIR, "cache", "sync.json")


def _newer(inc: dict, cur: dict | None) -> bool:
    if not cur:
        return True
    iu, cu = int(inc.get("updated", 0)), int(cur.get("updated", 0))
    if iu != cu:
        return iu > cu
    return str(inc.get("device", "")) > str(cur.get("device", ""))


def _clamp_updated(value, server_now: int) -> int:
    try:
        v = int(value)
    except (TypeError, ValueError):
        v = server_now
    return max(0, min(v, server_now + 300_000))


def _migrate_sync(data: dict) -> dict:
    """旧数据是秒级时间戳，统一升级到毫秒，避免同一秒内后写被旧值顶回去。"""
    if int(data.get("schema", 1)) >= 2:
        return data

    def conv(obj):
        if not isinstance(obj, dict):
            return
        for key in ("updated", "created"):
            v = obj.get(key)
            if isinstance(v, (int, float)) and 0 < v < 10**11:
                obj[key] = int(v * 1000)

    for item in data.get("items", {}).values():
        for field in ("progress", "favorite", "finished", "history"):
            conv(item.get(field))
        for b in (item.get("bookmarks") or {}).values():
            conv(b)
        conv(item)
        if "serverUpdated" not in item:
            item["serverUpdated"] = int(item.get("updated", 0))
    st = data.get("serverTime", 0)
    if isinstance(st, (int, float)) and 0 < st < 10**11:
        data["serverTime"] = int(st * 1000)
    data["schema"] = 2
    return data


def _merge_field(cur: dict | None, inc: dict, device: str, server_now: int) -> dict:
    inc = dict(inc)
    inc["updated"] = _clamp_updated(inc.get("updated", server_now), server_now)
    inc["device"] = inc.get("device") or device
    if cur is None or _newer(inc, cur):
        return inc
    return cur


def _item_key_parts(key: str):
    parts = key.split(":")
    if len(parts) >= 3 and parts[0] == "comic":
        return "comic", parts[2], parts[1]
    if len(parts) >= 2:
        return parts[0], parts[1], ""
    return "", "", ""


def _merge_item(key: str, inc: dict, device: str, server_now: int) -> dict:
    module, item_id, library_id = _item_key_parts(key)
    item = _sync["items"].get(key)
    if item is None:
        item = {"module": module, "itemId": item_id, "libraryId": library_id, "bookmarks": {}}
    for field in ("progress", "favorite", "finished", "history"):
        if field in inc and isinstance(inc[field], dict):
            item[field] = _merge_field(item.get(field), inc[field], device, server_now)
    for b in inc.get("bookmarks", []) or []:
        bid = str(b.get("id", ""))
        if not bid:
            continue
        cur = item["bookmarks"].get(bid)
        b = dict(b)
        b["updated"] = _clamp_updated(b.get("updated", server_now), server_now)
        b["device"] = b.get("device") or device
        b["deleted"] = bool(b.get("deleted", False))
        if cur is None or _newer(b, cur):
            item["bookmarks"][bid] = b
    stamps = [int(item[f].get("updated", 0)) for f in ("progress", "favorite", "finished", "history") if item.get(f)]
    stamps += [int(b.get("updated", 0)) for b in item["bookmarks"].values()]
    item["updated"] = max(stamps) if stamps else int(server_now)
    item["serverUpdated"] = int(server_now)
    _sync["items"][key] = item
    return item


def refresh_progress_cache():
    global _progress
    _progress = {}
    for key, item in _sync.get("items", {}).items():
        if item.get("module") != "novel":
            continue
        p = item.get("progress") or {}
        if not p:
            continue
        _progress[item["itemId"]] = {
            "chapter": int(p.get("chapter", 0)),
            "block": int(p.get("block", 0)),
            "offset": int(p.get("offset", 0)),
            "percent": float(p.get("percent", 0)),
            "updated": int(p.get("updated", 0)),
        }


def load_sync():
    global _sync, _sync_loaded
    if _sync_loaded:
        return
    data = read_json(sync_file(), None)
    if not isinstance(data, dict) or "items" not in data:
        data = {"schema": 2, "serverTime": now_ms(), "items": {}}
        old = read_json(progress_file(), {})
        if isinstance(old, dict):
            for bid, p in old.items():
                data["items"][f"novel:{bid}"] = {
                    "module": "novel", "itemId": bid, "libraryId": "", "bookmarks": {},
                    "progress": {
                        "chapter": int(p.get("chapter", 0)), "block": int(p.get("block", 0)),
                        "offset": int(p.get("offset", 0)), "percent": float(p.get("percent", 0)),
                        "updated": int(float(p.get("updated", 0)) * 1000), "device": "legacy",
                    },
                    "updated": int(float(p.get("updated", 0)) * 1000),
                }
        write_json(sync_file(), data)
    else:
        data = _migrate_sync(data)
    _sync = data
    for item in _sync.get("items", {}).values():
        if "serverUpdated" not in item:
            item["serverUpdated"] = int(item.get("updated", 0))
    _sync_loaded = True
    refresh_progress_cache()


def save_sync():
    with _lock:
        _sync["serverTime"] = now_ms()
        write_json(sync_file(), _sync)


def load_progress():
    load_sync()
    refresh_progress_cache()


def save_progress():
    save_sync()


def sync_state(since: int = 0, modules: list | None = None) -> dict:
    load_sync()
    server_now = now_ms()
    items = []
    for item in _sync["items"].values():
        if modules and item.get("module") not in modules:
            continue
        if int(item.get("serverUpdated", item.get("updated", 0))) <= since:
            continue
        out = json.loads(json.dumps(item))
        out["key"] = (f"comic:{item.get('libraryId')}:{item['itemId']}"
                      if item.get("module") == "comic" else f"novel:{item['itemId']}")
        out["bookmarks"] = [dict(b, id=bid) for bid, b in item.get("bookmarks", {}).items()]
        items.append(out)
    items.sort(key=lambda x: int(x.get("serverUpdated", 0)))
    max_updated = max((int(i.get("serverUpdated", i.get("updated", 0))) for i in _sync["items"].values()), default=0)
    return {"serverTime": server_now, "maxUpdated": max_updated, "items": items}


def sync_put(body: dict) -> dict:
    load_sync()
    server_now = now_ms()
    device = str(body.get("deviceId", ""))[:64] or "unknown"
    merged = []
    for inc in body.get("items", []) or []:
        key = str(inc.get("key", ""))
        if not key or key.count(":") < 1:
            continue
        merged.append(_merge_item(key, inc, device, server_now))
    _sync["serverTime"] = server_now
    save_sync()
    refresh_progress_cache()
    out = []
    for item in merged:
        copy = json.loads(json.dumps(item))
        copy["bookmarks"] = [dict(b, id=bid) for bid, b in item.get("bookmarks", {}).items()]
        copy["key"] = (f"comic:{item.get('libraryId')}:{item['itemId']}"
                       if item.get("module") == "comic" else f"novel:{item['itemId']}")
        out.append(copy)
    return {"ok": True, "serverTime": server_now, "items": out}


def sync_bookmarks(module: str = "novel", book_id: str = "") -> list:
    load_sync()
    out = []
    for item in _sync["items"].values():
        if item.get("module") != module:
            continue
        if book_id and item.get("itemId") != book_id:
            continue
        for bid, b in item.get("bookmarks", {}).items():
            if b.get("deleted"):
                continue
            out.append({"bookId": item["itemId"], "id": bid, **b})
    out.sort(key=lambda x: -int(x.get("updated", 0)))
    return out


def sync_delete_bookmark(bookmark_id: str, module: str = "novel", book_id: str = "", device: str = ""):
    load_sync()
    server_now = now_ms()
    for key, item in _sync["items"].items():
        if item.get("module") != module:
            continue
        if book_id and item.get("itemId") != book_id:
            continue
        b = item.get("bookmarks", {}).get(bookmark_id)
        if b is None:
            continue
        b = dict(b)
        b["deleted"] = True
        b["updated"] = server_now
        b["device"] = device or b.get("device", "")
        item["bookmarks"][bookmark_id] = b
        item["updated"] = max(int(item.get("updated", 0)), server_now)
        save_sync()
        return True
    return False


def put_progress(bid: str, body: dict) -> dict:
    load_sync()
    server_now = now_ms()
    item = _merge_item(f"novel:{bid}", {"progress": {
        "chapter": int(body.get("chapter", 0)),
        "block": int(body.get("block", 0)),
        "offset": int(body.get("offset", 0)),
        "percent": float(body.get("percent", 0)),
        "updated": server_now,
    }}, "legacy", server_now)
    _sync["serverTime"] = server_now
    save_sync()
    refresh_progress_cache()
    return {"ok": True, "updated": item.get("updated", server_now)}


# --------------------------- HTTP ---------------------------

class Api:
    def __init__(self, cfg):
        self.cfg = cfg

    def health(self):
        idx = get_index(self.cfg)
        return {
            "ok": True,
            "version": VERSION,
            "root": idx["root"],
            "rootExists": os.path.isdir(idx["root"]),
            "warning": idx.get("warning"),
            "books": len(idx["books"]),
            "series": len({b["series"] for b in idx["books"] if b["series"]}),
        }

    def series(self):
        idx = get_index(self.cfg)
        groups = {}
        for b in idx["books"]:
            name = b["series"]
            if not name:
                continue
            g = groups.setdefault(name, {"name": name, "count": 0, "coverBookId": b["id"], "author": b["author"]})
            g["count"] += 1
        return sorted(groups.values(), key=lambda g: natural_key(g["name"]))

    def books(self, q="", series="", folder=None, author="", sort="added", page=0, size=0, seed=0):
        idx = get_index(self.cfg)
        load_progress()
        q = (q or "").strip().lower()
        out = []
        for b in idx["books"]:
            if series and b["series"] != series:
                continue
            if folder is not None and folder != "":
                # 文件夹按前缀匹配：选父目录时把子目录里的书也算进来
                if not (b.get("folder", "") == folder or b.get("folder", "").startswith(folder + "/")):
                    continue
            if author and b.get("author", "") != author:
                continue
            if q and q not in (b["title"] + " " + b["author"] + " " + b["series"]).lower():
                continue
            p = _progress.get(b["id"]) or {}
            out.append({
                "id": b["id"], "title": b["title"], "author": b["author"], "series": b["series"],
                "folder": b.get("folder", ""),
                "format": b["format"], "size": b["size"], "chapters": b.get("chapters", 0),
                "added": b.get("mtime", 0),
                "cover": bool(b.get("cover")),
                "percent": p.get("percent", 0), "updated": p.get("updated", 0),
                "chapter": p.get("chapter", 0),
            })

        if sort == "title":
            out.sort(key=lambda x: natural_key(x["title"]))
        elif sort == "author":
            out.sort(key=lambda x: (x["author"], natural_key(x["title"])))
        elif sort == "folder":
            out.sort(key=lambda x: (natural_key(x["folder"]), natural_key(x["title"])))
        elif sort == "size":
            out.sort(key=lambda x: -x["size"])
        elif sort == "chapters":
            out.sort(key=lambda x: -x["chapters"])
        elif sort == "random":
            rnd = random.Random(seed or 0)
            rnd.shuffle(out)
        else:  # added
            out.sort(key=lambda x: -x["added"])
        return out

    def book(self, bid):
        b = find_book(self.cfg, bid)
        if not b:
            raise KeyError("book not found")
        chapters = book_chapters(self.cfg, b)
        p = _progress.get(bid) or {}
        return {"id": b["id"], "title": b["title"], "author": b["author"], "series": b["series"],
                "folder": b.get("folder", ""), "format": b["format"], "size": b["size"],
                "chapters": b.get("chapters", 0), "added": b.get("mtime", 0),
                "cover": bool(b.get("cover")),
                "chapterCount": len(chapters), "progress": p}

    def folders(self):
        idx = get_index(self.cfg)
        direct = {}
        for b in idx["books"]:
            f = b.get("folder", "")
            direct[f] = direct.get(f, 0) + 1
        entries = {"": {"path": "", "name": "全部", "depth": 0,
                        "direct": direct.get("", 0), "total": len(idx["books"])}}
        for f in direct:
            if not f:
                continue
            parts = f.split("/")
            for i in range(1, len(parts) + 1):
                p = "/".join(parts[:i])
                entries.setdefault(p, {"path": p, "name": parts[i - 1], "depth": i - 1,
                                       "direct": direct.get(p, 0), "total": 0})
            for i in range(1, len(parts) + 1):
                p = "/".join(parts[:i])
                entries[p]["total"] += direct[f]
        return sorted(entries.values(), key=lambda e: (e["depth"], natural_key(e["path"])))

    def authors(self):
        idx = get_index(self.cfg)
        counts = {}
        for b in idx["books"]:
            counts[b.get("author", "")] = counts.get(b.get("author", ""), 0) + 1
        return [{"name": k, "count": v} for k, v in
                sorted(((k, v) for k, v in counts.items() if k), key=lambda kv: (-kv[1], natural_key(kv[0])))]

    def chapters(self, bid):
        b = find_book(self.cfg, bid)
        if not b:
            raise KeyError("book not found")
        return book_chapters(self.cfg, b)

    def chapter(self, bid, index):
        b = find_book(self.cfg, bid)
        if not b:
            raise KeyError("book not found")
        return chapter_blocks(self.cfg, b, index)

    def cover(self, bid):
        b = find_book(self.cfg, bid)
        if not b or b["format"] != "epub":
            return None, ""
        with EpubBook(b["path"]) as book:
            return book.cover_bytes()

    def image(self, bid, href):
        b = find_book(self.cfg, bid)
        if not b or b["format"] != "epub":
            return None, ""
        with EpubBook(b["path"]) as book:
            data = book.resource(href)
        return data, mimetypes.guess_type(href)[0] or "application/octet-stream"


class Handler(BaseHTTPRequestHandler):
    server_version = "NovelServer/" + VERSION
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        if "/cover" in self.path or "/img" in self.path:
            return
        log("%s %s" % (self.address_string(), fmt % args))

    def send_json(self, obj, code=200, cache=False):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store" if not cache else "public, max-age=60")
        self.end_headers()
        self.wfile.write(body)

    def send_bytes(self, data, ctype, cache_seconds=86400):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", f"public, max-age={cache_seconds}")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        api: Api = self.server.api
        u = urlparse(self.path)
        path = u.path
        qs = parse_qs(u.query)
        try:
            if path == "/api/health":
                return self.send_json(api.health())
            if path == "/api/series":
                return self.send_json(api.series())
            if path == "/api/folders":
                return self.send_json(api.folders())
            if path == "/api/authors":
                return self.send_json(api.authors())
            if path == "/api/books":
                page = int(qs.get("page", ["0"])[0] or 0)
                size = int(qs.get("size", ["0"])[0] or 0)
                items = api.books(
                    q=qs.get("q", [""])[0],
                    series=qs.get("series", [""])[0],
                    folder=qs["folder"][0] if "folder" in qs else None,
                    author=qs.get("author", [""])[0],
                    sort=qs.get("sort", ["added"])[0],
                    page=page,
                    size=size,
                    seed=int(qs.get("seed", ["0"])[0] or 0),
                )
                total = len(items)
                if size > 0:
                    items = items[page * size:(page + 1) * size]
                    pages = (total + size - 1) // size
                else:
                    pages = 1
                body = json.dumps(items, ensure_ascii=False).encode("utf-8")
                etag = '"' + hashlib.sha1(
                    (self.path + "|" + str(get_index(api.cfg).get("generated", 0))).encode("utf-8")
                ).hexdigest()[:16] + '"'
                if self.headers.get("If-None-Match") == etag:
                    self.send_response(304)
                    self.send_header("ETag", etag)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.send_header("Cache-Control", "no-store")
                self.send_header("ETag", etag)
                self.send_header("X-Total-Count", str(total))
                self.send_header("X-Page-Count", str(pages))
                self.end_headers()
                self.wfile.write(body)
                return
            m = re.match(r"^/api/books/([0-9a-f]{12})$", path)
            if m:
                return self.send_json(api.book(m.group(1)))
            m = re.match(r"^/api/books/([0-9a-f]{12})/chapters$", path)
            if m:
                return self.send_json(api.chapters(m.group(1)))
            m = re.match(r"^/api/books/([0-9a-f]{12})/chapter/(\d+)$", path)
            if m:
                return self.send_json(api.chapter(m.group(1), int(m.group(2))))
            m = re.match(r"^/api/books/([0-9a-f]{12})/cover$", path)
            if m:
                data, ctype = api.cover(m.group(1))
                if data:
                    return self.send_bytes(data, ctype)
                return self.send_json({"error": "no cover"}, 404)
            m = re.match(r"^/api/books/([0-9a-f]{12})/img$", path)
            if m:
                href = qs.get("href", [""])[0]
                data, ctype = api.image(m.group(1), href)
                if data:
                    return self.send_bytes(data, ctype)
                return self.send_json({"error": "no image"}, 404)
            if path == "/api/progress":
                load_progress()
                return self.send_json(_progress)
            m = re.match(r"^/api/progress/([0-9a-f]{12})$", path)
            if m:
                load_progress()
                return self.send_json(_progress.get(m.group(1), {}))
            if path == "/api/sync/health":
                load_sync()
                return self.send_json({
                    "ok": True, "schema": _sync.get("schema", 1),
                    "items": len(_sync.get("items", {})),
                    "serverTime": now_ms(),
                })
            if path == "/api/sync/state":
                modules = [x for x in qs.get("modules", [""])[0].split(",") if x]
                since = int(qs.get("since", ["0"])[0] or 0)
                return self.send_json(sync_state(since, modules or None))
            if path == "/api/sync/bookmarks":
                module = qs.get("module", ["novel"])[0]
                book_id = qs.get("bookId", [""])[0]
                return self.send_json(sync_bookmarks(module, book_id))
            if path == "/":
                return self.send_json(api.health())
            return self.send_json({"error": "not found"}, 404)
        except KeyError as exc:
            return self.send_json({"error": str(exc)}, 404)
        except Exception as exc:
            log("请求出错", self.path, repr(exc))
            traceback.print_exc()
            return self.send_json({"error": repr(exc)}, 500)

    def do_PUT(self):
        api: Api = self.server.api
        path = urlparse(self.path).path
        try:
            length = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(length) or b"{}")
        except Exception:
            return self.send_json({"error": "bad json"}, 400)

        if path == "/api/sync/state":
            return self.send_json(sync_put(body))

        m = re.match(r"^/api/progress/([0-9a-f]{12})$", path)
        if not m:
            return self.send_json({"error": "not found"}, 404)
        return self.send_json(put_progress(m.group(1), body))

    def do_DELETE(self):
        u = urlparse(self.path)
        m = re.match(r"^/api/sync/bookmarks/([A-Za-z0-9_\-]+)$", u.path)
        if not m:
            return self.send_json({"error": "not found"}, 404)
        qs = parse_qs(u.query)
        ok = sync_delete_bookmark(
            m.group(1),
            module=qs.get("module", ["novel"])[0],
            book_id=qs.get("bookId", [""])[0],
            device=qs.get("deviceId", [""])[0],
        )
        return self.send_json({"ok": ok})

    def do_POST(self):
        if urlparse(self.path).path == "/api/rescan":
            global _index
            with _lock:
                _index = build_index(self.server.api.cfg)
            return self.send_json(self.server.api.health())
        return self.send_json({"error": "not found"}, 404)


def local_ips():
    ips = []
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ips.append(s.getsockname()[0])
        s.close()
    except Exception:
        pass
    return ips


def main():
    cfg = load_config()
    api = Api(cfg)
    idx = get_index(cfg)
    load_progress()
    port = cfg["port"]
    srv = ThreadingHTTPServer((cfg["host"], port), Handler)
    srv.api = api
    log(f"书库：{idx['root']}（{len(idx['books'])} 本）")
    if idx.get("warning"):
        log("警告：" + idx["warning"])
    log(f"监听：http://{cfg['host']}:{port}")
    for ip in local_ips():
        log(f"手机填：http://{ip}:{port}")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        log("退出")


if __name__ == "__main__":
    main()

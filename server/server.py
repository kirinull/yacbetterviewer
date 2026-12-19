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

VERSION = "1.0.0"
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

_lock = threading.RLock()
_index = None          # dict: root, generated, books(list)
_meta_cache = {}       # path -> (sig, meta)
_chapter_cache = {}    # path -> (sig, chapters)
_block_cache = {}      # (path, idx) -> blocks (小 LRU)
_progress = {}
_progress_dirty = False


# --------------------------- 基础工具 ---------------------------

def now() -> float:
    return time.time()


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
            out.append({"href": href, "title": title or posixpath.basename(href), "index": len(out)})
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
                series = rel.split(os.sep)[0] if os.sep in rel else ""
                if series == rel:
                    series = ""
                entry = {"id": book_id(rel), "path": path, "rel": rel, "series": series,
                         "format": low.rsplit(".", 1)[-1], "size": os.path.getsize(path),
                         "mtime": int(os.path.getmtime(path))}
                if low.endswith(".epub"):
                    try:
                        meta = book_meta(path)
                        entry.update(title=meta["title"], author=meta["author"], cover=bool(meta["cover"]))
                    except Exception as exc:
                        entry.update(title=os.path.splitext(fn)[0], author="", cover=False)
                        log("EPUB 解析失败：", rel, exc)
                else:
                    entry.update(title=os.path.splitext(fn)[0], author="", cover=False)
                if not entry.get("title"):
                    entry["title"] = os.path.splitext(fn)[0]
                books.append(entry)
    books.sort(key=lambda b: (b["series"].lower(), natural_key(b["title"])))
    idx = {"root": root, "warning": warning, "generated": int(now()), "books": books}
    write_json(cache_path("index.json"), idx)
    return idx


def natural_key(s: str):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", s or "")]


def book_meta(path: str) -> dict:
    sig = sig_of(path)
    hit = _meta_cache.get(path)
    if hit and hit[0] == sig:
        return hit[1]
    cache_file = cache_path("meta.json")
    with _lock:
        disk = read_json(cache_file, {})
        old = disk.get(path)
    if old and old.get("sig") == sig:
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
            if cached and cached.get("root") == root and cached.get("books"):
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
    if cached and cached.get("sig") == sig:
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
    write_json(cache_file, {"sig": sig, "chapters": chapters})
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


# --------------------------- 进度存储 ---------------------------

def progress_file() -> str:
    return os.path.join(BASE_DIR, "cache", "progress.json")


def load_progress():
    global _progress
    if not _progress:
        _progress = read_json(progress_file(), {})


def save_progress():
    with _lock:
        write_json(progress_file(), _progress)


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

    def books(self, q="", series=""):
        idx = get_index(self.cfg)
        load_progress()
        q = (q or "").strip().lower()
        out = []
        for b in idx["books"]:
            if series and b["series"] != series:
                continue
            if q and q not in (b["title"] + " " + b["author"] + " " + b["series"]).lower():
                continue
            p = _progress.get(b["id"]) or {}
            out.append({
                "id": b["id"], "title": b["title"], "author": b["author"], "series": b["series"],
                "format": b["format"], "size": b["size"],
                "cover": bool(b.get("cover")),
                "percent": p.get("percent", 0), "updated": p.get("updated", 0),
                "chapter": p.get("chapter", 0),
            })
        out.sort(key=lambda b: (b["series"], natural_key(b["title"])))
        return out

    def book(self, bid):
        b = find_book(self.cfg, bid)
        if not b:
            raise KeyError("book not found")
        chapters = book_chapters(self.cfg, b)
        p = _progress.get(bid) or {}
        return {"id": b["id"], "title": b["title"], "author": b["author"], "series": b["series"],
                "format": b["format"], "size": b["size"], "cover": bool(b.get("cover")),
                "chapterCount": len(chapters), "progress": p}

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
            if path == "/api/books":
                return self.send_json(api.books(qs.get("q", [""])[0], qs.get("series", [""])[0]))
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
        m = re.match(r"^/api/progress/([0-9a-f]{12})$", urlparse(self.path).path)
        if not m:
            return self.send_json({"error": "not found"}, 404)
        try:
            length = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(length) or b"{}")
        except Exception:
            return self.send_json({"error": "bad json"}, 400)
        bid = m.group(1)
        load_progress()
        with _lock:
            _progress[bid] = {
                "chapter": int(body.get("chapter", 0)),
                "block": int(body.get("block", 0)),
                "offset": int(body.get("offset", 0)),
                "percent": float(body.get("percent", 0)),
                "updated": int(now()),
            }
            save_progress()
        return self.send_json({"ok": True})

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

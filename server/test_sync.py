import http.client, json, time, urllib.parse

HOST, PORT = "127.0.0.1", 8894

def req(method, path, body=None, headers=None):
    c = http.client.HTTPConnection(HOST, PORT, timeout=10)
    h = {"Content-Type": "application/json"} if body is not None else {}
    if headers:
        h.update(headers)
    data = json.dumps(body).encode() if body is not None else None
    c.request(method, path, body=data, headers=h)
    r = c.getresponse()
    raw = r.read()
    ctype = r.getheader("Content-Type", "") or ""
    out = json.loads(raw) if raw and ctype.startswith("application/json") else raw
    hdrs = dict(r.getheaders())
    c.close()
    return r.status, out, hdrs

st, health, _ = req("GET", "/api/health")
print("health", st, health["books"], health["series"])

st, folders, _ = req("GET", "/api/folders")
print("folders", st, len(folders), folders[:2])
deep = [f for f in folders if f["path"].startswith("EVA ReTake/")]
print("deep folders", deep[:3])

st, authors, _ = req("GET", "/api/authors")
print("authors", st, len(authors), authors[:2])

q = urllib.parse.urlencode({"folder": "EVA ReTake/香党圣经（误）/RE-TAKE（未和諧版）"})
st, books, _ = req("GET", "/api/books?" + q)
print("folder books", st, len(books), [b["title"][:26] for b in books[:2]])

q = urllib.parse.urlencode({"sort": "chapters", "size": 5, "page": 0})
st, books, hdr = req("GET", "/api/books?" + q)
print("paged", st, len(books), hdr.get("X-Total-Count"), hdr.get("X-Page-Count"),
      [(b["title"][:12], b["chapters"]) for b in books[:2]])
etag = hdr.get("ETag")
st, _, hdr2 = req("GET", "/api/books?" + q, headers={"If-None-Match": etag})
print("etag", st, hdr2.get("ETag"))

now = int(time.time())
bid = books[0]["id"]
key = f"novel:{bid}"
body = {"deviceId": "devA", "items": [{
    "key": key,
    "progress": {"chapter": 3, "block": 5, "percent": 0.12, "updated": now},
    "favorite": {"value": True, "updated": now},
    "bookmarks": [{"id": "b_test1", "chapter": 3, "block": 5, "offset": 0,
                   "note": "", "snippet": "测试", "created": now, "updated": now}],
}]}
st, merged, _ = req("PUT", "/api/sync/state", body)
print("putA", st, merged["items"][0]["favorite"]["value"], len(merged["items"][0]["bookmarks"]))

st, state, _ = req("GET", "/api/sync/state?since=0")
item = next(i for i in state["items"] if i.get("key") == key)
print("state", st, len(state["items"]), item["progress"]["chapter"], item["favorite"]["value"],
      [b["id"] for b in item["bookmarks"]])

body = {"deviceId": "devB", "items": [{"key": key, "favorite": {"value": False, "updated": now + 10}}]}
st, merged, _ = req("PUT", "/api/sync/state", body)
item = next(i for i in merged["items"] if i.get("key") == key)
print("putB favorite", item["favorite"]["value"])

st, prog, _ = req("GET", f"/api/progress/{bid}")
print("compat progress", st, prog)
st, out, _ = req("PUT", f"/api/progress/{bid}", {"chapter": 4, "block": 1, "percent": 0.2})
print("compat put", st, out)
st, prog, _ = req("GET", f"/api/progress/{bid}")
print("compat progress after", prog)

st, bms, _ = req("GET", "/api/sync/bookmarks?module=novel")
print("bookmarks", st, [(b["bookId"], b["id"]) for b in bms][:3])
st, out, _ = req("DELETE", "/api/sync/bookmarks/b_test1?module=novel&bookId=" + bid)
print("delete", st, out)
st, bms, _ = req("GET", "/api/sync/bookmarks?module=novel")
print("bookmarks after delete", st, len(bms))

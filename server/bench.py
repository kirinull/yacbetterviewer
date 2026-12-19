import http.client, json, statistics, time

HOST, PORT = "127.0.0.1", 8894

def get(path, n=120):
    times = []
    size = 0
    conn = http.client.HTTPConnection(HOST, PORT, timeout=10)
    for i in range(n):
        t0 = time.perf_counter()
        conn.request("GET", path)
        r = conn.getresponse()
        body = r.read()
        times.append((time.perf_counter() - t0) * 1000)
        size = len(body)
    conn.close()
    times.sort()
    p50 = statistics.median(times)
    p95 = times[int(len(times) * 0.95) - 1]
    return round(p50, 1), round(p95, 1), round(max(times), 1), size

books = json.loads(open("cache/index.json", encoding="utf-8").read())["books"]
bid = next(b["id"] for b in books if b["format"] == "epub" and b["title"].startswith("86-不存在的战区- Ep.1"))
paths = [
    ("/api/books", "/api/books"),
    ("/api/series", "/api/series"),
    (f"/api/books/{bid}", f"/api/books/{bid}"),
    (f"/api/books/{bid}/chapters", f"/api/books/{bid}/chapters"),
    (f"/api/books/{bid}/chapter/2", f"/api/books/{bid}/chapter/2"),
    (f"/api/books/{bid}/cover", f"/api/books/{bid}/cover"),
]
for label, p in paths:
    p50, p95, mx, size = get(p)
    print(f"{label:44s} p50={p50:6.1f}ms p95={p95:6.1f}ms max={mx:6.1f}ms payload={size/1024:7.1f}KB")

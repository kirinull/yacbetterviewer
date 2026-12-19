import json, os, shutil, time, sys

tmp = os.path.join(os.environ["TEMP"], "novel_cold")
if os.path.isdir(tmp):
    shutil.rmtree(tmp)
os.makedirs(tmp)
shutil.copy(r"F:\openhanako\projects\pineapple-comic-reader-plus\server\server.py", tmp)
with open(os.path.join(tmp, "config.json"), "w", encoding="utf-8") as f:
    json.dump({"root": r"C:\Users\29267\Documents\light_books", "host": "127.0.0.1", "port": 8895}, f)

sys.path.insert(0, tmp)
os.chdir(tmp)
import server  # noqa: E402

cfg = server.load_config()
t = time.perf_counter()
idx = server.build_index(cfg)
dt = time.perf_counter() - t
print(f"cold index: books={len(idx['books'])} time={dt:.2f}s")

t = time.perf_counter()
idx2 = server.build_index(cfg)
print(f"rebuild (disk meta cache): {time.perf_counter()-t:.2f}s")

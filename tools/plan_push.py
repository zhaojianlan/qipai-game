"""量一下待推文件的体积分布，用来定 push_files 的安全分批大小。"""
import json
import os
import sys

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS_DIR)

from sync_github import local_blob_sha, remote_tree, OWNER, REPO, BRANCH  # noqa: E402

manifest = json.load(open(sys.argv[1], "r", encoding="utf-8"))
remote = remote_tree()

todo = []
for item in manifest:
    want = local_blob_sha(item["local"])
    if remote.get(item["path"]) != want:
        size = os.path.getsize(item["local"])
        todo.append((item["path"], size, want, remote.get(item["path"])))

print(f"need_update = {len(todo)}  total = {sum(t[1] for t in todo)} bytes")
for limit in (400_000, 600_000, 800_000, 1_000_000):
    chunks, cur, curb = [], [], 0
    for p, s, _w, _g in todo:
        if cur and curb + s > limit:
            chunks.append((len(cur), curb))
            cur, curb = [], 0
        cur.append(p)
        curb += s
    if cur:
        chunks.append((len(cur), curb))
    print(f"  limit={limit:>9} -> {len(chunks)} chunk(s), sizes={[c[1] for c in chunks]}")

print("\ntop 12 by size:")
for p, s, _w, _g in sorted(todo, key=lambda x: -x[1])[:12]:
    print(f"  {s:>9}  {p}")

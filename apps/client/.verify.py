import json, os, subprocess, sys, re
sys.argv = ["verify", r"D:\newpro\game\棋牌游戏\tools\manifest_ui.json"]
sys.path.insert(0, r"D:\newpro\game\棋牌游戏\tools")
import submit as S

files = json.load(open(r"D:\newpro\game\棋牌游戏\tools\manifest_ui.json", encoding="utf-8"))
ok = bad = miss = 0
for it in files:
    rel = it["path"]
    remote_sha = S.get_sha(rel)
    if not remote_sha:
        print(f"MISSING {rel}")
        miss += 1
        continue
    local = subprocess.run(
        ["git", "hash-object", it["local"]],
        capture_output=True, text=True,
    ).stdout.strip()
    if local and local.startswith(remote_sha):
        ok += 1
    else:
        print(f"DIFF  {rel}\n   remote={remote_sha}\n   local ={local}")
        bad += 1
print(f"\nblob SHA identical: {ok} | diff: {bad} | missing: {miss}  (total {len(files)})")

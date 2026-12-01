import json, os, subprocess, sys, importlib.util
spec = importlib.util.spec_from_file_location("subm", r"D:\newpro\game\棋牌游戏\tools\submit.py")
S = importlib.util.module_from_spec(spec)
sys.argv = ["submit", r"D:\newpro\game\棋牌游戏\tools\manifest_ui.json"]
spec.loader.exec_module(S)
files = json.load(open(r"D:\newpro\game\棋牌游戏\tools\manifest_ui.json", encoding="utf-8"))
files += json.load(open(r"D:\newpro\game\棋牌游戏\tools\manifest_ui2.json", encoding="utf-8"))
ok = bad = miss = 0
for it in files:
    remote = S.get_sha(it["path"])
    if not remote:
        print("MISSING", it["path"]); miss += 1; continue
    local = subprocess.run(["git","hash-object",it["local"]],capture_output=True,text=True).stdout.strip()
    if local and local.startswith(remote): ok += 1
    else:
        print("DIFF", it["path"], remote, local); bad += 1
print(f"\nblob SHA identical: {ok} | diff: {bad} | missing: {miss}  (total {len(files)})")

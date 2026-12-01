"""校对远端 GitHub 文件与本地是否一致。

做法：
  1. 本地：按 submit.py 的读取方式（文本模式 + 通用换行）算出 git blob SHA
  2. 远端：connector__github__get_file_contents 取回 blob SHA
  3. 比对；不一致的写进输出清单，供 submit.py 重提

注意：本脚本用**独立的** args 临时文件（_verify_args.json），
      不与 submit.py 共用 _args.json，避免并发写坏参数。

用法:
    python verify_remote.py tools/manifest_new.json            # 全量校对
    python verify_remote.py tools/manifest_new.json out.json   # 同时输出待重提清单
    python verify_remote.py tools/manifest_new.json out.json --fix   # 自动重提不一致项
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import time

OWNER = "zhaojianlan"
REPO = "qipai-game"
BRANCH = "main"

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ARGS_FILE = os.path.join(TOOLS_DIR, "_verify_args.json")


def call(tool, args):
    with open(ARGS_FILE, "w", encoding="utf-8") as f:
        json.dump(args, f, ensure_ascii=False)
    cmd = [
        "mcode-tools", "connector", "call", tool,
        "--args-file", ARGS_FILE,
    ]
    out = subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        shell=True,
    )
    return out.stdout.strip(), out.stderr.strip(), out.returncode


def blob_sha(data: bytes) -> str:
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def local_blob_sha(path):
    """复刻 submit.py 的读取语义：文本模式读 utf-8（通用换行归一）后再编码。"""
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()
    return blob_sha(text.encode("utf-8"))


def remote_sha(path):
    stdout, stderr, code = call(
        "connector__github__get_file_contents",
        {"owner": OWNER, "repo": REPO, "path": path, "ref": BRANCH},
    )
    if code != 0:
        return None, f"call failed: {stderr[:200]}"
    m = re.search(r"\(SHA:\s*([0-9a-f]{7,40})\)", stdout)
    if m:
        return m.group(1), None
    try:
        obj = json.loads(stdout)
    except Exception:
        return None, f"unparsable: {stdout[:200]}"

    def find_sha(node):
        if isinstance(node, dict):
            if isinstance(node.get("sha"), str):
                return node["sha"]
            for v in node.values():
                r = find_sha(v)
                if r:
                    return r
        elif isinstance(node, list):
            for v in node:
                r = find_sha(v)
                if r:
                    return r
        elif isinstance(node, str) and node.strip().startswith("{"):
            try:
                return find_sha(json.loads(node))
            except Exception:
                return None
        return None

    s = find_sha(obj)
    if s:
        return s, None
    return None, f"no sha in response: {stdout[:200]}"


def put_file(path, content, sha=None):
    args = {
        "owner": OWNER,
        "repo": REPO,
        "path": path,
        "branch": BRANCH,
        "message": f"fix: sync {path}",
        "content": content,
    }
    if sha:
        args["sha"] = sha
    stdout, stderr, code = call("connector__github__create_or_update_file", args)
    return code == 0, stdout, stderr


def main():
    manifest_path = sys.argv[1]
    out_path = sys.argv[2] if len(sys.argv) > 2 else None
    do_fix = "--fix" in sys.argv

    with open(manifest_path, "r", encoding="utf-8") as f:
        files = json.load(f)

    mismatched = []
    missing = []
    ok = 0
    errors = []

    for i, item in enumerate(files, 1):
        path = item["path"]
        local = item["local"]
        try:
            want = local_blob_sha(local)
        except OSError as e:
            errors.append((path, f"local read failed: {e}"))
            continue

        got, err = remote_sha(path)
        if got is None:
            missing.append({"path": path, "local": local})
            errors.append((path, err))
            print(f"MISS {path}", flush=True)
        elif got != want:
            mismatched.append({"path": path, "local": local})
            print(f"DIFF {path}\n     remote={got}\n     local ={want}", flush=True)
        else:
            ok += 1
            if i % 20 == 0:
                print(f"  ...{i}/{len(files)} ok={ok}", flush=True)
        time.sleep(0.15)

    print(f"\n== total={len(files)} ok={ok} mismatch={len(mismatched)} missing={len(missing)}")

    if errors:
        print("-- errors --")
        for p, e in errors[:30]:
            print(f"  {p}: {e}")

    todo = mismatched + missing
    if out_path:
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump(todo, f, ensure_ascii=False, indent=2)
        print(f"todo list -> {out_path} ({len(todo)})")

    if do_fix and todo:
        print(f"\n== resubmitting {len(todo)} file(s) ==")
        fixed = 0
        for item in todo:
            path = item["path"]
            with open(item["local"], "r", encoding="utf-8") as f:
                content = f.read()
            cur, _ = remote_sha(path)
            success, stdout, stderr = put_file(path, content, cur)
            if success:
                fixed += 1
                print(f"OK   {path}", flush=True)
            else:
                print(f"FAIL {path}: {stderr[:200]}", flush=True)
            time.sleep(0.4)
        print(f"\nresubmitted ok={fixed}/{len(todo)}")

    sys.exit(0)


if __name__ == "__main__":
    main()

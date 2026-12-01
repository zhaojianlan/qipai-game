"""删除仓库里的文件（GitHub MCP 文本接口没有删除，改用 delete_file 连接器）。

用法：python delete_files.py <files.json>
files.json: ["apps/server/lib/lan_room.dart", ...]
"""
import json
import os
import subprocess
import sys
import time

OWNER = "zhaojianlan"
REPO = "qipai-game"
BRANCH = "main"


def call(tool, args):
    args_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_args.json")
    with open(args_file, "w", encoding="utf-8") as f:
        json.dump(args, f, ensure_ascii=False)
    cmd = ["mcode-tools", "connector", "call", tool, "--args-file", args_file]
    out = subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8",
        errors="replace", shell=True,
    )
    return out.stdout.strip(), out.stderr.strip(), out.returncode


def get_sha(path):
    stdout, stderr, code = call(
        "connector__github__get_file_contents",
        {"owner": OWNER, "repo": REPO, "path": path, "ref": BRANCH},
    )
    if code != 0:
        return None
    import re
    m = re.search(r"\(SHA:\s*([0-9a-f]{7,40})\)", stdout)
    if m:
        return m.group(1)
    return None


def main():
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        paths = json.load(f)

    ok = fail = 0
    for path in paths:
        sha = get_sha(path)
        if not sha:
            print(f"SKIP (远端没有 / 取不到 SHA) {path}")
            continue
        stdout, stderr, code = call(
            "connector__github__delete_file",
            {
                "owner": OWNER,
                "repo": REPO,
                "path": path,
                "branch": BRANCH,
                "message": f"chore: remove {path}",
                "sha": sha,
            },
        )
        if code == 0:
            print(f"DEL  {path}")
            ok += 1
        else:
            print(f"FAIL {path}: {stderr[:200]}")
            fail += 1
        time.sleep(0.4)
    print(f"\ndeleted={ok} failed={fail}")
    sys.exit(1 if fail else 0)


if __name__ == "__main__":
    main()

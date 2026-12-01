import json
import os
import subprocess
import sys
import time

# 通过 mcode-tools CLI 调用 GitHub connector 提交文件。
# 用法：python submit.py <files-manifest.json>
# manifest: [{ "path": "...", "local": "..." }, ...]

manifest_path = sys.argv[1]
with open(manifest_path, "r", encoding="utf-8") as f:
    files = json.load(f)

OWNER = "zhaojianlan"
REPO = "qipai-game"
BRANCH = "main"


def call(tool, args):
    args_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_args.json")
    with open(args_file, "w", encoding="utf-8") as f:
        json.dump(args, f, ensure_ascii=False)
    cmd = [
        "mcode-tools", "connector", "call", tool,
        "--args-file", args_file,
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


def get_sha(path):
    stdout, stderr, code = call(
        "connector__github__get_file_contents",
        {"owner": OWNER, "repo": REPO, "path": path, "ref": BRANCH},
    )
    if code != 0:
        return None

    # 响应形如：
    # [{"type":"text","text":"successfully downloaded text file (SHA: abc123...)"}, ...]
    # SHA 只出现在这段文本里，用正则提取最可靠。
    import re
    m = re.search(r"\(SHA:\s*([0-9a-f]{7,40})\)", stdout)
    if m:
        return m.group(1)

    try:
        obj = json.loads(stdout)
    except Exception:
        return None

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

    return find_sha(obj)


def put_file(path, content, sha=None):
    args = {
        "owner": OWNER,
        "repo": REPO,
        "path": path,
        "branch": BRANCH,
        "message": f"feat: {path}",
        "content": content,
    }
    if sha:
        args["sha"] = sha
    stdout, stderr, code = call("connector__github__create_or_update_file", args)
    return code == 0, stdout, stderr


def main():
    ok = 0
    fail = 0
    for item in files:
        path = item["path"]
        local = item["local"]
        with open(local, "r", encoding="utf-8") as f:
            content = f.read()
        sha = get_sha(path)
        success, stdout, stderr = put_file(path, content, sha)
        if success:
            ok += 1
            print(f"OK   {path}")
        else:
            fail += 1
            print(f"FAIL {path}: {stderr[:200]}")
        time.sleep(0.4)
    print(f"\ncommitted={ok} failed={fail}")
    sys.exit(1 if fail else 0)


if __name__ == "__main__":
    main()

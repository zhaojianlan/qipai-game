"""快速同步本地文件到 GitHub（一次 tree 调用代替 224 次 get_file_contents）。

为什么不用 verify_remote.py：
    get_file_contents 每次都要起一次 mcode-tools CLI 进程（约 20 秒/次），
    224 个文件要跑一个多小时。get_repository_tree 一次就能拿回全仓 blob SHA，
    本地按 git blob 规则算 SHA 后逐个比对，几十秒完成。

流程：
    1. get_repository_tree(recursive=True)  -> 远端 path -> blob sha
    2. 本地按 "文本模式读（换行归一）+ utf-8" 算 git blob sha
    3. 只把不一致/缺失的文件按体积分批 push_files（每批一个 commit）
    4. 再拉一次 tree 复核，输出最终一致率

用法:
    python sync_github.py tools/manifest_char.json          # 只查差异
    python sync_github.py tools/manifest_char.json --push   # 查差异并推送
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
CHUNK_BYTES = 350_000  # 单次 push_files 的**原始内容**上限。
# 连接器会把内容 base64 进 JSON，JSON 体积约为原始内容的 1.33 倍，
# 实测原始 1.2MB 会触发 connector_payload_too_large，350KB 安全。

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ARGS_FILE = os.path.join(TOOLS_DIR, "_sync_args.json")


def call(tool, args):
    with open(ARGS_FILE, "w", encoding="utf-8") as f:
        json.dump(args, f, ensure_ascii=False)
    cmd = ["mcode-tools", "connector", "call", tool, "--args-file", ARGS_FILE]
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
    """复刻 git 的文本处理：换行归一为 LF，再按 utf-8 编码。"""
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()
    return blob_sha(text.encode("utf-8"))


def remote_tree():
    """返回 {path: blob_sha}；只收 type == blob。"""
    stdout, stderr, code = call(
        "connector__github__get_repository_tree",
        {"owner": OWNER, "repo": REPO, "tree_sha": BRANCH, "recursive": True},
    )
    if code != 0:
        raise SystemExit(f"get_repository_tree failed: {stderr[:400]}")

    payload = None
    try:
        obj = json.loads(stdout)
        for node in obj:
            if isinstance(node, dict) and node.get("type") == "text":
                payload = json.loads(node["text"])
                break
    except Exception:
        pass
    if payload is None:
        raise SystemExit(f"cannot parse tree response: {stdout[:400]}")

    out = {}
    for entry in payload.get("tree", []):
        if entry.get("type") == "blob":
            out[entry["path"]] = entry["sha"]
    if payload.get("truncated"):
        print("WARNING: tree response truncated; recursive list may be incomplete")
    return out


def push_chunk(files, message):
    """files: [(path, content)]，一次 push_files 一个 commit。"""
    args = {
        "owner": OWNER,
        "repo": REPO,
        "branch": BRANCH,
        "message": message,
        "files": [{"path": p, "content": c} for p, c in files],
    }
    stdout, stderr, code = call("connector__github__push_files", args)
    return code == 0, stdout, stderr


def main():
    manifest_path = sys.argv[1]
    do_push = "--push" in sys.argv

    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    print(f"manifest: {len(manifest)} files", flush=True)
    remote = remote_tree()
    print(f"remote tree: {len(remote)} blobs", flush=True)

    todo = []
    for item in manifest:
        path = item["path"]
        local = item["local"]
        want = local_blob_sha(local)
        got = remote.get(path)
        if got != want:
            todo.append((path, local, want, got))

    print(f"\n== total={len(manifest)} match={len(manifest) - len(todo)} need_update={len(todo)}")
    for path, local, want, got in todo:
        kind = "NEW" if got is None else "DIFF"
        print(f"  {kind:4} {path}")

    # 远端有、本地清单没有的 = 远端残留（本地已删除或被规则排除）
    in_manifest = {item["path"] for item in manifest}
    extra = sorted(p for p in remote if p not in in_manifest)
    if extra:
        print(f"\n== remote-only (not in manifest): {len(extra)}")
        for p in extra:
            print(f"  REMOTE {p}")

    if not do_push:
        return 0
    if not todo:
        print("\nremote already in sync; nothing to push")
        return 0

    # 分批：按内容体积切
    chunks = []
    cur, cur_bytes = [], 0
    for path, local, _want, _got in todo:
        with open(local, "r", encoding="utf-8") as f:
            content = f.read()
        size = len(content.encode("utf-8"))
        if cur and cur_bytes + size > CHUNK_BYTES:
            chunks.append(cur)
            cur, cur_bytes = [], 0
        cur.append((path, content))
        cur_bytes += size
    if cur:
        chunks.append(cur)

    print(f"\n== pushing {len(todo)} file(s) in {len(chunks)} commit(s)")
    failed = []
    for i, chunk in enumerate(chunks, 1):
        ok, stdout, stderr = push_chunk(chunk, f"chore: sync {len(chunk)} project file(s)")
        names = chunk[0][0]
        if ok:
            print(f"OK   chunk {i}/{len(chunks)} ({len(chunk)} files, from {names})", flush=True)
        else:
            print(f"FAIL chunk {i}/{len(chunks)}: {stderr[:300]}", flush=True)
            failed.append([p for p, _ in chunk])
        time.sleep(1.0)

    if failed:
        print(f"\n!! {len(failed)} file(s) failed to push")
        for p in failed:
            print(f"   {p}")

    # 复核
    time.sleep(2)
    remote2 = remote_tree()
    bad = []
    for path, local, want, _got in todo:
        if remote2.get(path) != want:
            bad.append(path)
    print(f"\n== verify: pushed={len(todo)} still_mismatch={len(bad)}")
    for p in bad:
        print(f"   MISMATCH {p}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())

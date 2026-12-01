"""从 base64 还原美术资源。

仓库里以 `.b64` 文本形式存储 AI 生成的图片（二进制文件无法直接通过
GitHub MCP 的文本接口提交），本脚本负责还原成真实 JPG。

用法：
    python tools/restore_art.py            # 还原到 assets/art/
    python tools/restore_art.py <src_b64_dir> <dst_dir>
"""
import base64
import os
import sys

# 需要还原的资源清单
ASSETS = [
    "lobby_bg.jpg",
    "table_bg.jpg",
    "card_back.jpg",
    "app_logo.jpg",
]


def restore(b64_dir, dst_dir):
    os.makedirs(dst_dir, exist_ok=True)
    ok = 0
    missing = 0
    for name in ASSETS:
        src = os.path.join(b64_dir, f"{name}.b64")
        dst = os.path.join(dst_dir, name)
        if not os.path.exists(src):
            print(f"MISSING {name}.b64")
            missing += 1
            continue
        with open(src, "r", encoding="utf-8") as f:
            raw = f.read().strip()
        data = base64.b64decode(raw)
        with open(dst, "wb") as f:
            f.write(data)
        # 校验 JPEG 文件头
        magic_ok = data[:2] == b"\xff\xd8"
        print(f"{name}: {len(data)/1024:.0f}KB  {'OK' if magic_ok else 'BAD'}")
        if magic_ok:
            ok += 1
    print(f"\nrestored={ok} missing={missing}")
    return 1 if missing else 0


if __name__ == "__main__":
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(repo, "assets", "art_b64")
    dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(repo, "assets", "art")
    sys.exit(restore(src, dst))

"""从仓库里的 base64 文本还原全部二进制资源。

GitHub MCP 的文本提交接口无法传二进制（PNG / JAR），所以这些文件在仓库里
以 base64 文本存放，还原后才能真正构建出 Android APK 与鸿蒙 HAP。

还原三类：
  1) assets/bin_b64/manifest.json 里登记的图标与 gradle-wrapper.jar
  2) assets/art_b64/*.b64 里的 AI 美术（同时还原到 apps/client/assets/art/
     —— 这是 Flutter 客户端 pubspec.yaml 里声明的 assets 目录）
  3) assets/ui_b64/*.b64 里的 UI 真实渲染快照（还原到 docs/ui/，
     注意这是**降采样版**，原图跑一次快照测试即可重新生成）

用法:
    python tools/restore_binaries.py
"""
import base64
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

ART_FILES = ["lobby_bg.jpg", "table_bg.jpg", "card_back.jpg", "app_logo.jpg"]
ART_B64_DIR = os.path.join(ROOT, "assets", "art_b64")
ART_DESTS = [
    os.path.join(ROOT, "assets", "art"),
    os.path.join(ROOT, "apps", "client", "assets", "art"),
]
BIN_DIR = os.path.join(ROOT, "assets", "bin_b64")
UI_B64_DIR = os.path.join(ROOT, "assets", "ui_b64")
CHAR_B64_DIR = os.path.join(ROOT, "assets", "chars", "preview_b64")


def restore_from_manifest():
    mpath = os.path.join(BIN_DIR, "manifest.json")
    if not os.path.isfile(mpath):
        print(f"[SKIP] no manifest: {mpath}")
        return 0, 0
    manifest = json.load(open(mpath, encoding="utf-8"))
    ok = miss = 0
    for dest, name in manifest.items():
        src = os.path.join(BIN_DIR, name)
        if not os.path.isfile(src):
            print(f"MISSING {name}  ->  {dest}")
            miss += 1
            continue
        data = base64.b64decode(open(src, "r", encoding="utf-8").read().strip())
        out = os.path.join(ROOT, dest.replace("/", os.sep))
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with open(out, "wb") as f:
            f.write(data)
        print(f"{dest}  ({len(data)/1024:.1f} KB)")
        ok += 1
    return ok, miss


def restore_art():
    ok = miss = 0
    for name in ART_FILES:
        src = os.path.join(ART_B64_DIR, name + ".b64")
        if not os.path.isfile(src):
            print(f"MISSING {name}.b64")
            miss += 1
            continue
        data = base64.b64decode(open(src, "r", encoding="utf-8").read().strip())
        for dst_dir in ART_DESTS:
            os.makedirs(dst_dir, exist_ok=True)
            with open(os.path.join(dst_dir, name), "wb") as f:
                f.write(data)
        magic_ok = data[:2] == b"\xff\xd8"
        print(f"{name}  ({len(data)/1024:.1f} KB)  jpeg_magic={'OK' if magic_ok else 'BAD'}")
        ok += 1 if magic_ok else 0
        if not magic_ok:
            miss += 1
    return ok, miss


def restore_ui():
    """还原 UI 快照图（降采样版）到 docs/ui/。

    默认**不覆盖**已存在的文件：本地 docs/ui/ 存的是 1080x2340 的高清原图
    （跑一次快照测试就能重新生成），仓库里存的是 600px 的降采样版。
    要强制覆盖用 --force。
    """
    mpath = os.path.join(UI_B64_DIR, "manifest.json")
    if not os.path.isfile(mpath):
        print(f"[SKIP] no manifest: {mpath}")
        return 0, 0
    manifest = json.load(open(mpath, encoding="utf-8"))
    ok = miss = 0
    for dest, name in manifest.items():
        src = os.path.join(UI_B64_DIR, name)
        if not os.path.isfile(src):
            print(f"MISSING {name}  ->  {dest}")
            miss += 1
            continue
        data = base64.b64decode(open(src, "r", encoding="utf-8").read().strip())
        out = os.path.join(ROOT, dest.replace("/", os.sep))
        if os.path.isfile(out) and os.path.getsize(out) >= len(data) \
                and "--force" not in sys.argv:
            print(f"{dest}  (已有 {os.path.getsize(out)/1024:.1f} KB，保留本地高清版)")
            ok += 1
            continue
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with open(out, "wb") as f:
            f.write(data)
        magic_ok = data[:4] == b"\x89PNG"
        print(f"{dest}  ({len(data)/1024:.1f} KB)  png_magic={'OK' if magic_ok else 'BAD'}")
        ok += 1 if magic_ok else 0
        if not magic_ok:
            miss += 1
    return ok, miss


def restore_chars():
    """还原人物方向稿（降采样版）到 assets/chars/drafts/。

    默认**不覆盖**已存在的文件：本地存的是原图（AI 直接出的 832x1248），
    仓库里存的是 600px 的降采样预览版。要强制覆盖用 --force。
    """
    mpath = os.path.join(CHAR_B64_DIR, "manifest.json")
    if not os.path.isfile(mpath):
        print(f"[SKIP] no manifest: {mpath}")
        return 0, 0
    manifest = json.load(open(mpath, encoding="utf-8"))
    ok = miss = 0
    for dest, name in manifest.items():
        src = os.path.join(CHAR_B64_DIR, name)
        if not os.path.isfile(src):
            print(f"MISSING {name}  ->  {dest}")
            miss += 1
            continue
        data = base64.b64decode(open(src, "r", encoding="utf-8").read().strip())
        out = os.path.join(ROOT, dest.replace("/", os.sep))
        if os.path.isfile(out) and os.path.getsize(out) >= len(data) \
                and "--force" not in sys.argv:
            print(f"{dest}  (已有 {os.path.getsize(out)/1024:.1f} KB，保留本地原图)")
            ok += 1
            continue
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with open(out, "wb") as f:
            f.write(data)
        magic_ok = data[:4] == b"\x89PNG"
        print(f"{dest}  ({len(data)/1024:.1f} KB)  png_magic={'OK' if magic_ok else 'BAD'}")
        ok += 1 if magic_ok else 0
        if not magic_ok:
            miss += 1
    return ok, miss


def main():
    print("== binaries (icons / gradle-wrapper.jar) ==")
    b_ok, b_miss = restore_from_manifest()
    print("\n== AI art (assets/art_b64) ==")
    a_ok, a_miss = restore_art()
    print("\n== UI snapshots (assets/ui_b64) ==")
    u_ok, u_miss = restore_ui()
    print("\n== char drafts (assets/chars/preview_b64) ==")
    c_ok, c_miss = restore_chars()
    print(f"\nbinaries ok={b_ok} miss={b_miss} | art ok={a_ok} miss={a_miss} "
          f"| ui ok={u_ok} miss={u_miss} | chars ok={c_ok} miss={c_miss}")
    return 1 if (b_miss or a_miss or u_miss or c_miss) else 0


if __name__ == "__main__":
    sys.exit(main())

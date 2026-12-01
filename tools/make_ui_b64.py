"""把 UI 快照图以 base64 形式落到 assets/ui_b64/ 并生成 manifest。

背景
----
和 tools/make_bin_b64.py 同一个原因：GitHub MCP 的 create_or_update_file
只接受文本内容，且有约 512KB 的 payload 上限，PNG 走不了直连。

UI 快照原图在 1080x2340 下每张约 2MB，直接 base64 会撑到 2.7MB。
所以这里先**降采样 + 量化**（600px 宽 / 128 色）再 base64，
单张约 300KB，base64 后约 400KB，能过限。
原图不丢失 —— 跑 `flutter test test/ui_snapshot_test.dart` 随时能重新生成。

用法（一次性）：
    python tools/make_ui_b64.py
"""
import base64
import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "ui_b64")
CHAR_OUT_DIR = os.path.join(ROOT, "assets", "chars", "preview_b64")
SRC_DIR = os.path.join(ROOT, "docs", "ui")

# 仓库相对路径（还原后的落点）
#
# **自动发现** docs/ui/ 下所有 PNG —— 之前是写死的列表，
# 新增快照场景（比如经济系统的签到面板、结算明细）就容易漏掉，
# 漏掉的后果是「仓库里没有这张预览」，而本地看不出差别。
SHOTS = sorted(
    f"docs/ui/{name}"
    for name in os.listdir(os.path.join(ROOT, "docs", "ui"))
    if name.lower().endswith(".png")
)

# 人物方向稿（AI 生成）：单独一路 base64，还原到 assets/chars/drafts/
CHAR_SHOTS = [
    "assets/chars/drafts/char_A_female_01.png",
    "assets/chars/drafts/char_A_female_01_cutout.png",
    "assets/chars/drafts/char_A_male_01.png",
    "assets/chars/drafts/char_A_male_01_cutout.png",
    "assets/chars/drafts/char_B_female_01.png",
    "assets/chars/drafts/char_B_female_01_cutout.png",
    "assets/chars/drafts/char_B_male_01.png",
    "assets/chars/drafts/char_B_male_01_cutout.png",
    "assets/chars/drafts/char_C_female_01.png",
    "assets/chars/drafts/char_C_female_01_cutout.png",
    "assets/chars/drafts/char_C_male_01.png",
    "assets/chars/drafts/char_C_male_01_cutout.png",
]

# 提交前的降采样参数
RESIZE_WIDTH = 600
COLORS = 128


def b64_name(dest):
    """docs/ui/lobby.png -> docs__ui__lobby.png.b64"""
    return dest.replace("/", "__") + ".b64"


def compress(src, dst):
    """降采样 + 量化。

    注意：带 alpha 的源图（人物抠图稿）**不能** convert("RGB")，
    否则透明通道被丢弃，抠图预览会和原图完全一样（还原到仓库后也是不透明的）。
    带 alpha 时走 FASTOCTREE（支持 RGBA），保住透明。
    """
    with Image.open(src) as im:
        has_alpha = im.mode in ("RGBA", "LA") or (
            im.mode == "P" and "transparency" in im.info
        )
        if has_alpha:
            im = im.convert("RGBA")
            if im.width > RESIZE_WIDTH:
                im = im.resize(
                    (RESIZE_WIDTH, round(RESIZE_WIDTH * im.height / im.width)),
                    Image.LANCZOS,
                )
            q = im.quantize(colors=COLORS, method=Image.FASTOCTREE,
                            dither=Image.FLOYDSTEINBERG)
            q.save(dst, optimize=True)
        else:
            im = im.convert("RGB")
            if im.width > RESIZE_WIDTH:
                im = im.resize(
                    (RESIZE_WIDTH, round(RESIZE_WIDTH * im.height / im.width)),
                    Image.LANCZOS,
                )
            q = im.quantize(colors=COLORS, method=Image.MEDIANCUT,
                            dither=Image.FLOYDSTEINBERG)
            q.save(dst, optimize=True)
    return os.path.getsize(dst)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    manifest = {}
    total = 0
    for dest in SHOTS:
        src = os.path.join(SRC_DIR, os.path.basename(dest))
        if not os.path.isfile(src):
            print(f"[MISSING] {src}")
            continue
        tmp = os.path.join(OUT_DIR, "_tmp.png")
        size = compress(src, tmp)
        raw = open(tmp, "rb").read()
        os.remove(tmp)

        name = b64_name(dest)
        with open(os.path.join(OUT_DIR, name), "w", encoding="utf-8") as f:
            f.write(base64.b64encode(raw).decode("ascii"))
        manifest[dest] = name
        total += len(raw)
        print(f"  {size/1024:8.1f} KB  {dest}  ->  {name}")

    mpath = os.path.join(OUT_DIR, "manifest.json")
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    print(f"\n{len(manifest)} shots, {total/1024:.1f} KB -> {OUT_DIR}")
    print(f"manifest -> {mpath}")

    # 报告陈旧文件（快照被删了之后，对应的 .b64 还留在仓库里）。
    # 这里只**报告**不删除 —— 删除由人确认后再做，免得脚本默默毁东西。
    keep = set(manifest.values())
    stale = sorted(
        name
        for name in os.listdir(OUT_DIR)
        if name.endswith(".b64") and name not in keep
    )
    if stale:
        print(f"\n[STALE] {len(stale)} 个 .b64 不在本次 manifest 里，确认后可删：")
        for name in stale:
            print(f"    {name}")

    # ---- 人物方向稿 ----
    os.makedirs(CHAR_OUT_DIR, exist_ok=True)
    cm = {}
    ctotal = 0
    for dest in CHAR_SHOTS:
        src = os.path.join(ROOT, dest.replace("/", os.sep))
        if not os.path.isfile(src):
            print(f"[MISSING] {src}")
            continue
        tmp = os.path.join(CHAR_OUT_DIR, "_tmp.png")
        size = compress(src, tmp)
        raw = open(tmp, "rb").read()
        os.remove(tmp)

        name = b64_name(dest)
        with open(os.path.join(CHAR_OUT_DIR, name), "w", encoding="utf-8") as f:
            f.write(base64.b64encode(raw).decode("ascii"))
        cm[dest] = name
        ctotal += len(raw)
        print(f"  {size/1024:8.1f} KB  {dest}  ->  {name}")

    cpath = os.path.join(CHAR_OUT_DIR, "manifest.json")
    with open(cpath, "w", encoding="utf-8") as f:
        json.dump(cm, f, ensure_ascii=False, indent=2)
    print(f"\n{len(cm)} char shots, {ctotal/1024:.1f} KB -> {CHAR_OUT_DIR}")
    print(f"manifest -> {cpath}")


if __name__ == "__main__":
    main()

"""压缩 UI 美术资源。

目标：
1. 移动端合理尺寸（大厅背景 1080x1920，牌桌背景 1920x1080，图标 512x512）
2. 足够小的体积，便于打包与仓库存储
3. 统一 JPEG 质量

用法：python compress_art.py <src_dir> <dst_dir>
"""
import os
import sys

from PIL import Image

# 目标规格：文件 -> (最大宽, 最大高, JPEG 质量)
#
# 体积约束：GitHub MCP 的文本提交接口有 payload 上限（约 512KB），
# 而二进制文件只能以 base64 文本提交（体积 ×1.33）。
# 因此这里把每张图压到 base64 后 < 400KB，即原图 < 300KB。
SPECS = {
    "lobby_bg.jpg": (900, 1600, 62),
    "table_bg.jpg": (1400, 790, 62),
    "card_back.jpg": (420, 600, 72),
    "app_logo.jpg": (384, 384, 78),
}


def compress(src_dir, dst_dir):
    os.makedirs(dst_dir, exist_ok=True)
    total_before = 0
    total_after = 0
    for name, (max_w, max_h, quality) in SPECS.items():
        src = os.path.join(src_dir, name)
        if not os.path.exists(src):
            print(f"SKIP {name}: not found")
            continue
        dst = os.path.join(dst_dir, name)
        before = os.path.getsize(src)
        total_before += before

        with Image.open(src) as im:
            im = im.convert("RGB")
            # 等比缩放到不超过目标尺寸
            ratio = min(max_w / im.width, max_h / im.height, 1.0)
            if ratio < 1.0:
                im = im.resize(
                    (int(im.width * ratio), int(im.height * ratio)),
                    Image.LANCZOS,
                )
            im.save(dst, "JPEG", quality=quality, optimize=True, progressive=True)

        after = os.path.getsize(dst)
        total_after += after
        with Image.open(dst) as check:
            dims = f"{check.width}x{check.height}"
        print(
            f"{name}: {before/1024:.0f}KB -> {after/1024:.0f}KB  {dims}"
        )

    print(
        f"\ntotal: {total_before/1024:.0f}KB -> {total_after/1024:.0f}KB "
        f"({100 - total_after*100//max(total_before,1)}% smaller)"
    )


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else "assets/art"
    dst = sys.argv[2] if len(sys.argv) > 2 else "assets/art_opt"
    compress(src, dst)

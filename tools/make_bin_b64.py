"""把二进制资源以 base64 形式落到 assets/bin_b64/ 并生成 manifest。

背景
----
GitHub MCP 的 create_or_update_file / push_files 只接受文本内容，且有约 512KB
的 payload 上限，所以 PNG / JAR 这类二进制只能走 base64 文本通道。

用法（一次性）：
    python tools/make_bin_b64.py
"""
import base64
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "bin_b64")

# 仓库相对路径 -> 本地源文件（源文件与仓库路径一一对应）
BINARIES = [
    "apps/client/android/gradle/wrapper/gradle-wrapper.jar",
    "apps/client/android/app/src/main/res/mipmap-hdpi/ic_launcher.png",
    "apps/client/android/app/src/main/res/mipmap-mdpi/ic_launcher.png",
    "apps/client/android/app/src/main/res/mipmap-xhdpi/ic_launcher.png",
    "apps/client/android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png",
    "apps/client/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png",
    "apps/client/ohos/AppScope/resources/base/media/app_icon.png",
    "apps/client/ohos/entry/src/main/resources/base/media/icon.png",
    "apps/client/ohos/entry/src/ohosTest/resources/base/media/icon.png",
]

# AI 生成的写实国潮人物立绘（256x256 透明 PNG）。
# 走同一套 base64 文本通道，否则 clone 下来的仓库缺素材、构建不出同样的包。
CHAR_ASSETS = [
    "char_moyi_ke",
    "char_qingshan_shusheng",
    "char_hongyi_xianv",
    "char_baima_jianke",
    "outfit_yunwen_jinpao",
    "outfit_liuyun_jian",
    "outfit_anwen_xuanjia",
    "outfit_cuijin_xiapei",
    "outfit_zijin_xiaoyi",
    "outfit_baiyun_dieyi",
    "outfit_xingchen_daopao",
    "outfit_longwen_jinyi",
]
BINARIES += [f"apps/client/assets/chars/{k}.png" for k in CHAR_ASSETS]


def b64_name(dest):
    """apps/client/a/b/c.png -> apps_client_a_b_c.png.b64"""
    flat = dest.replace("/", "__")
    return flat + ".b64"


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    manifest = {}
    total = 0
    for dest in BINARIES:
        src = os.path.join(ROOT, dest.replace("/", os.sep))
        if not os.path.isfile(src):
            print(f"[MISSING] {src}")
            continue
        raw = open(src, "rb").read()
        name = b64_name(dest)
        with open(os.path.join(OUT_DIR, name), "w", encoding="utf-8") as f:
            f.write(base64.b64encode(raw).decode("ascii"))
        manifest[dest] = name
        total += len(raw)
        print(f"  {len(raw)/1024:8.1f} KB  {dest}  ->  {name}")

    mpath = os.path.join(OUT_DIR, "manifest.json")
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    print(f"\n{len(manifest)} binaries, {total/1024:.1f} KB raw -> {OUT_DIR}")
    print(f"manifest -> {mpath}")


if __name__ == "__main__":
    main()

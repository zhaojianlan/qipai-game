"""把生成的人物素材做成客户端可直接用的透明头像 PNG。

流程（每个素材）：
  1. get_asset_url(node_id) → 下载原图（保留原始 file_name）
  2. upload_temp_url(原图) → remove_image_background → 透明 PNG
  3. 缩放到 256x256 → apps/client/assets/chars/<key>.png

产出：
  assets/chars/generated/<key>.jpg   原图（带背景）
  assets/chars/generated/<key>.png   透明底成品
  apps/client/assets/chars/<key>.png 客户端资源

用法：python tools/build_char_assets.py
"""
import json
import os
import shutil
import subprocess
import urllib.request

from PIL import Image

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)
GEN_DIR = os.path.join(ROOT, "assets", "chars", "generated")
APP_DIR = os.path.join(ROOT, "apps", "client", "assets", "chars")
SIZE = 256


def run(cmd):
    return subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
        shell=True,
    )


def get_url(node_id):
    out = run(["mcode-tools", "get_asset_url", node_id])
    return json.loads(out.stdout)["download_url"]


def download(url, dest):
    with urllib.request.urlopen(url, timeout=120) as r, open(dest, "wb") as f:
        f.write(r.read())


def upload(path):
    # The project path contains Chinese characters. cmd.exe (shell=True) mangles
    # them, so copy to an ASCII temp name first and upload that.
    tmp_dir = os.path.join(os.environ.get("TEMP", "C:/Temp"), "qipai_upload")
    os.makedirs(tmp_dir, exist_ok=True)
    safe = os.path.join(tmp_dir, os.path.basename(path))
    shutil.copyfile(path, safe)
    try:
        out = run(["mcode-tools", "upload_temp_url", safe])
        return json.loads(out.stdout)["temp_url"]
    finally:
        try:
            os.remove(safe)
        except OSError:
            pass


def remove_bg(image_url):
    # NOTE: the temp URL contains '&' and '?'. Passing it via --args on a
    # Windows shell would let cmd.exe split it into separate commands,
    # so always go through an args file.
    args_file = os.path.join(TOOLS_DIR, "_bg_args.json")
    with open(args_file, "w", encoding="utf-8") as f:
        json.dump({"image_url": image_url}, f)
    out = run([
        "mcode-tools", "connector", "call", "connector__matrix__remove_image_background",
        "--args-file", args_file,
    ])
    if out.returncode != 0:
        return None, out.stderr[:300]
    try:
        data = json.loads(out.stdout)
    except Exception:
        return None, out.stdout[:300] + out.stderr[:300]
    if data.get("code") != 0:
        return None, str(data.get("message", ""))[:300]
    return data, None


def main():
    with open(os.path.join(TOOLS_DIR, "char_receipt.json"), "r", encoding="utf-8") as f:
        receipt = json.load(f)

    os.makedirs(GEN_DIR, exist_ok=True)
    os.makedirs(APP_DIR, exist_ok=True)

    manifest = {}
    for item in receipt:
        key = item["key"]
        node = item["node_id"]
        jpg = os.path.join(GEN_DIR, f"{key}.jpg")
        png = os.path.join(APP_DIR, f"{key}.png")

        url = get_url(node)
        if not os.path.isfile(jpg) or os.path.getsize(jpg) == 0:
            download(url, jpg)
        print(f"downloaded {key}.jpg")

        tmp = upload(jpg)
        cut, err = remove_bg(tmp)
        if cut is None:
            print(f"  BG FAIL {key}: {err}")
            continue
        curl = get_url(cut["node_id"])
        raw = os.path.join(GEN_DIR, f"{key}_cutout.png")
        download(curl, raw)

        with Image.open(raw) as im:
            im = im.convert("RGBA")
            im = im.resize((SIZE, SIZE), Image.LANCZOS)
            im.save(png, optimize=True)

        manifest[key] = {
            "source_node": node,
            "cutout_node": cut["node_id"],
            "asset": f"assets/chars/{key}.png",
        }
        print(f"  -> {png} ({os.path.getsize(png)} bytes)")

    with open(os.path.join(TOOLS_DIR, "char_assets.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    print(f"\n{len(manifest)} assets -> {APP_DIR}")


if __name__ == "__main__":
    main()

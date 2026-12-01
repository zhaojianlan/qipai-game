"""校验 assets/ui_b64 里的 base64 预览与当前 docs/ui/*.png **逐字节一致**。

为什么需要它：
`make_ui_b64.py` 生成的是某一时刻的降采样快照。如果之后源码改了、
重新跑了一次快照测试，仓库里存的那份 base64 就**过期了** ——
而两边都"看起来正常"，没人会发现。

这个脚本用 `make_ui_b64.compress()` **同一个函数**重新压缩一遍当前 PNG，
再和磁盘上的 .b64 比对（base64 文本完全相同才算一致）。

用法：python tools/verify_ui_b64.py
退出码：0 = 全部一致；1 = 有不一致（列出需要重新生成的项）
"""
import base64
import importlib.util
import json
import os
import sys

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)

spec = importlib.util.spec_from_file_location(
    "make_ui_b64", os.path.join(TOOLS_DIR, "make_ui_b64.py")
)
mub = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mub)


def main():
    out_dir = os.path.join(ROOT, "assets", "ui_b64")
    manifest_path = os.path.join(out_dir, "manifest.json")
    if not os.path.isfile(manifest_path):
        print(f"[MISS] no manifest: {manifest_path}")
        return 1

    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    tmp = os.path.join(out_dir, "_verify_tmp.png")
    bad = []
    for dest, name in manifest.items():
        src = os.path.join(ROOT, dest.replace("/", os.sep))
        b64_path = os.path.join(out_dir, name)
        if not os.path.isfile(src):
            print(f"[MISS] source gone: {dest}")
            bad.append(dest)
            continue
        if not os.path.isfile(b64_path):
            print(f"[MISS] b64 gone: {name}")
            bad.append(dest)
            continue
        mub.compress(src, tmp)
        with open(tmp, "rb") as f:
            fresh = base64.b64encode(f.read()).decode("ascii")
        if os.path.exists(tmp):
            os.remove(tmp)
        with open(b64_path, "r", encoding="utf-8") as f:
            stored = f.read()
        if fresh == stored:
            print(f"SAME  {dest}")
        else:
            print(f"DIFF  {dest}  ({name} 已过期，需要重新生成)")
            bad.append(dest)

    print(f"\n{len(manifest) - len(bad)}/{len(manifest)} 一致")
    if bad:
        print("请运行：python tools/make_ui_b64.py")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

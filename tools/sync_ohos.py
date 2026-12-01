"""把鸿蒙工程目录从 subst 盘符复制到真实 ASCII 路径。

背景：hvigor 在 subst 虚拟盘符（Q:/R:/P:）下解析模块路径会报
"Path not found. At file: R:\\...\\ohos\\entry"，
必须让构建跑在真实文件系统路径上。

用法：python sync_ohos.py <src_ohos_dir> <dst_project_dir>
"""
import os
import shutil
import sys


def copy_tree(src, dst):
    """复制目录树，跳过构建产物与依赖缓存。"""
    if os.path.exists(dst):
        shutil.rmtree(dst, ignore_errors=True)
    os.makedirs(dst, exist_ok=True)

    skip_dirs = {".hvigor", "build", "oh_modules", "node_modules", ".cxx"}
    copied = 0
    for root, dirs, files in os.walk(src):
        dirs[:] = [d for d in dirs if d not in skip_dirs]
        rel = os.path.relpath(root, src)
        out_dir = os.path.join(dst, rel) if rel != "." else dst
        os.makedirs(out_dir, exist_ok=True)
        for f in files:
            if f.endswith((".pyc",)):
                continue
            shutil.copy2(os.path.join(root, f), os.path.join(out_dir, f))
            copied += 1
    return copied


def main():
    src = sys.argv[1]
    dst_project = sys.argv[2]
    src_ohos = os.path.join(src, "ohos")
    dst_ohos = os.path.join(dst_project, "ohos")

    if not os.path.isdir(src_ohos):
        print(f"[ERROR] source ohos dir not found: {src_ohos}")
        sys.exit(1)

    n = copy_tree(src_ohos, dst_ohos)
    print(f"copied {n} files -> {dst_ohos}")


if __name__ == "__main__":
    main()

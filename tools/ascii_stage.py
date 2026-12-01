"""把 Flutter(鸿蒙) SDK 与项目工程复制到纯 ASCII 的真实路径。

背景（两个独立的硬约束，都是 hvigor 强制的）：
  1) hvigor 的 exitIfNotExists() 要求 fs.realpathSync.native(p) === p，
     Windows 下 realpathSync.native 会展开 subst 盘符，因此 R:/Q:/P: 全部失败。
  2) hvigor 错误码 00306003「Invalid project path」要求工程路径只含
     字母/数字/-/_/./()/空格/@，中文路径直接被拒（且日志里会显示 UTF-8
     被按 GBK 解读的乱码）。

所以：SDK 与工程都必须落在 D:\\newpro\\game\\ 下的纯 ASCII 真实路径。

用法: python ascii_stage.py
"""
import os
import shutil
import sys
import time

SRC_ROOT = r"D:\newpro\game\棋牌游戏"
SRC_SDK = os.path.join(SRC_ROOT, "flutter_flutter_ohos")
DST_SDK = r"D:\newpro\game\flutter_ohos"
DST_PROJ = r"D:\newpro\game\qipai-build"


def copytree(src, dst, ignore_names=(), ignore_suffixes=()):
    t0 = time.time()
    n = 0
    total = 0

    def _ignore(dirpath, names):
        out = set()
        for name in names:
            if name in ignore_names:
                out.add(name)
            elif any(name.endswith(s) for s in ignore_suffixes):
                out.add(name)
        return out

    for root, dirs, files in os.walk(src, topdown=True):
        dirs[:] = [d for d in dirs if d not in ignore_names]
        rel = os.path.relpath(root, src)
        out_dir = dst if rel == "." else os.path.join(dst, rel)
        os.makedirs(out_dir, exist_ok=True)
        for f in files:
            if any(f.endswith(s) for s in ignore_suffixes):
                continue
            s = os.path.join(root, f)
            d = os.path.join(out_dir, f)
            try:
                shutil.copy2(s, d)
                n += 1
                total += os.path.getsize(s)
            except (PermissionError, OSError) as e:
                print(f"  [skip] {s} -> {e}")
        if n and n % 2000 == 0:
            print(f"  ... {n} files, {total/1e9:.2f} GB, {time.time()-t0:.0f}s", flush=True)
    print(f"  done {src} -> {dst}: {n} files, {total/1e9:.2f} GB, {time.time()-t0:.0f}s", flush=True)
    return n


def main():
    print("[1/3] Flutter ohos SDK -> ASCII path", flush=True)
    if not os.path.isdir(SRC_SDK):
        print(f"[ERROR] src sdk missing: {SRC_SDK}")
        sys.exit(1)
    copytree(SRC_SDK, DST_SDK, ignore_names={".git.lock"}, ignore_suffixes=(".pyc",))

    print("[2/3] client app -> ASCII path", flush=True)
    copytree(
        os.path.join(SRC_ROOT, "apps", "client"),
        os.path.join(DST_PROJ, "apps", "client"),
        ignore_names={
            ".dart_tool", "build", ".gradle", ".idea", ".cxx",
            "node_modules", "oh_modules", ".hvigor",
        },
        ignore_suffixes=(".pyc",),
    )

    print("[3/3] game_core + root files -> ASCII path", flush=True)
    copytree(
        os.path.join(SRC_ROOT, "packages", "game_core"),
        os.path.join(DST_PROJ, "packages", "game_core"),
        ignore_names={".dart_tool", "build"},
        ignore_suffixes=(".pyc",),
    )
    for name in ("analysis_options.yaml", ".gitignore", "README.md", "DESIGN.md"):
        s = os.path.join(SRC_ROOT, name)
        if os.path.exists(s):
            shutil.copy2(s, os.path.join(DST_PROJ, name))
            print(f"  + {name}", flush=True)

    print("[OK] staged at", DST_PROJ, flush=True)


if __name__ == "__main__":
    main()

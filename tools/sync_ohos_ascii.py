"""把主工程同步到鸿蒙纯 ASCII 构建树。

为什么需要：HarmonyOS 的 hvigor 强制工程路径为纯 ASCII，
而且 realpathSync.native 会展开 SUBST 盘符 —— 所以必须在
D:\\newpro\\game\\qipai-build 这棵真实的 ASCII 树上构建。

本机安全策略：禁用 Remove-Item；跨目录递归复制用 Python。
"""
import os
import shutil
import sys

SRC = r"D:\newpro\game\棋牌游戏"
DST = r"D:\newpro\game\qipai-build"

# 需要同步的目录 / 文件（相对 SRC）
DIRS = [
    ("apps/client/lib", "apps/client/lib"),
    ("apps/client/test", "apps/client/test"),
    ("apps/client/assets", "apps/client/assets"),
    ("apps/client/ohos", "apps/client/ohos"),
    ("packages/game_core/lib", "packages/game_core/lib"),
    ("packages/game_core/test", "packages/game_core/test"),
    ("packages/lan_core/lib", "packages/lan_core/lib"),
    ("packages/lan_core/test", "packages/lan_core/test"),
    ("packages/player_profile/lib", "packages/player_profile/lib"),
    ("packages/player_profile/test", "packages/player_profile/test"),
]

FILES = [
    ("apps/client/pubspec.yaml", "apps/client/pubspec.yaml"),
    ("packages/game_core/pubspec.yaml", "packages/game_core/pubspec.yaml"),
    ("packages/game_core/analysis_options.yaml",
     "packages/game_core/analysis_options.yaml"),
    ("packages/lan_core/pubspec.yaml", "packages/lan_core/pubspec.yaml"),
    ("packages/lan_core/analysis_options.yaml", "packages/lan_core/analysis_options.yaml"),
    ("packages/player_profile/pubspec.yaml", "packages/player_profile/pubspec.yaml"),
    ("packages/player_profile/analysis_options.yaml",
     "packages/player_profile/analysis_options.yaml"),
    ("analysis_options.yaml", "analysis_options.yaml"),
    ("DESIGN.md", "DESIGN.md"),
    ("README.md", "README.md"),
]

SKIP_DIRS = {".dart_tool", "build", ".idea", ".git"}


def copy_dir(rel_src: str, rel_dst: str) -> int:
    s = os.path.join(SRC, rel_src)
    d = os.path.join(DST, rel_dst)
    if not os.path.isdir(s):
        print("SKIP (missing):", rel_src)
        return 0
    count = 0
    for root, dirs, files in os.walk(s):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
        rel = os.path.relpath(root, s)
        target_root = d if rel == "." else os.path.join(d, rel)
        os.makedirs(target_root, exist_ok=True)
        for f in files:
            if f.endswith((".log", ".err")) and f.startswith("."):
                continue
            src_f = os.path.join(root, f)
            dst_f = os.path.join(target_root, f)
            shutil.copy2(src_f, dst_f)
            count += 1
    print(f"OK  {rel_src} -> {rel_dst}  ({count} files)")
    return count


def copy_file(rel_src: str, rel_dst: str) -> None:
    s = os.path.join(SRC, rel_src)
    d = os.path.join(DST, rel_dst)
    if not os.path.isfile(s):
        print("SKIP (missing):", rel_src)
        return
    os.makedirs(os.path.dirname(d), exist_ok=True)
    shutil.copy2(s, d)
    print(f"OK  {rel_src}")


total = 0
for a, b in DIRS:
    total += copy_dir(a, b)
for a, b in FILES:
    copy_file(a, b)
print(f"TOTAL copied files: {total}")

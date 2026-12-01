import os, shutil, sys
src_root = r"D:\newpro\game\棋牌游戏"
dst_root = r"D:\newpro\game\qipai-build"
# 同步客户端源码 / 资源 / 测试（不含 build、.dart_tool、ohos 工程）
targets = [
    ("apps/client/lib", "apps/client/lib"),
    ("apps/client/test", "apps/client/test"),
    ("apps/client/assets", "apps/client/assets"),
    ("apps/client/pubspec.yaml", "apps/client/pubspec.yaml"),
    ("apps/client/pubspec.lock", "apps/client/pubspec.lock"),
    ("packages/game_core/lib", "packages/game_core/lib"),
]
n = 0
for s, d in targets:
    sp, dp = os.path.join(src_root, s), os.path.join(dst_root, d)
    if os.path.isfile(sp):
        os.makedirs(os.path.dirname(dp), exist_ok=True)
        shutil.copy2(sp, dp)
        n += 1
        print("file", d)
    else:
        if os.path.exists(dp):
            shutil.rmtree(dp)
        shutil.copytree(sp, dp, dirs_exist_ok=True)
        for root, _, files in os.walk(sp):
            for f in files:
                n += 1
        print("dir ", d, sum(len(f) for _, _, f in os.walk(sp)), "files")
print("total", n)

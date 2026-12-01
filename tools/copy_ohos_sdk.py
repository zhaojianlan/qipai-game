"""把 DevEco Studio 自带的鸿蒙 SDK 复制到可写路径。

为什么
----
HarmonyOS 6.x / OpenHarmony API 24 砍掉了 autoFill API 的大部分声明，
而 OpenHarmony-SIG Flutter fork（oh-3.50.0-preview）自带的引擎 HAR 是按
API 17/18 编译的，仍在引用 ViewData / FillRequest / requestAutoFill，
导致 assembleHap 阶段 15 个 ArkTS Compiler Error。

修复方式是把被删掉的类型声明补回 SDK（纯类型层，运行时无影响）。
但 DevEco Studio 安装在 ``D:\\Program Files\\`` 下，普通用户**没有写权限**，
补丁打不进去 —— 所以先把整份 SDK 复制到可写路径，再在副本上打补丁，
构建时用 ``DEVECO_SDK_HOME`` 指过去。

用法: python copy_ohos_sdk.py [src] [dst]
"""
import os
import shutil
import sys
import time

SRC = sys.argv[1] if len(sys.argv) > 1 else r"D:\Program Files\Huawei\DevEco Studio\sdk"
DST = sys.argv[2] if len(sys.argv) > 2 else r"D:\newpro\game\harmony_sdk"


def main():
    if not os.path.isdir(SRC):
        print(f"[ERROR] src sdk not found: {SRC}")
        sys.exit(1)

    t0 = time.time()
    n = 0
    total = 0

    for root, dirs, files in os.walk(SRC):
        rel = os.path.relpath(root, SRC)
        out_dir = DST if rel == "." else os.path.join(DST, rel)
        os.makedirs(out_dir, exist_ok=True)
        for f in files:
            s = os.path.join(root, f)
            d = os.path.join(out_dir, f)
            try:
                shutil.copy2(s, d)
                n += 1
                total += os.path.getsize(s)
            except (PermissionError, OSError) as e:
                print(f"  [skip] {f}: {e}")
        if n and n % 5000 == 0:
            print(f"  ... {n} files, {total/1e9:.2f} GB, {time.time()-t0:.0f}s", flush=True)

    print(f"[OK] copied {n} files, {total/1e9:.2f} GB in {time.time()-t0:.0f}s")
    print(f"      -> {DST}")


if __name__ == "__main__":
    main()

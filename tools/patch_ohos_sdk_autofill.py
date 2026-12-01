"""给鸿蒙 SDK 的 autoFillManager 声明打补丁（幂等）。

背景
----
HarmonyOS 6.x / OpenHarmony API 24 把 autoFill API 砍到只剩
``requestAutoSave(context, callback)`` 与 ``AutoSaveCallback``。
而 OpenHarmony-SIG 的 Flutter fork（oh-3.50.0-preview）自带按 API 17/18 编译的
引擎 HAR，其 OhosAutoFillHelper.ets 仍在引用 ViewData / FillRequest /
requestAutoFill 等已被删除的成员。ArkTS 对整个 HAR 做类型检查（不看运行时守卫），
于是 assembleHap 阶段报 15 个 ArkTS Compiler Error。

解法
----
把被删掉的**类型声明**补回 SDK 的
``default/openharmony/ets/api/@ohos.app.ability.autoFillManager.d.ts``。
纯类型层改动，运行时不受影响 —— 引擎每个调用点都有
``if (deviceInfo.sdkApiVersion < AUTOFILL_SUPPORT_API /* == 26 *\\/)`` 守卫，
API 24 设备上根本不会走进 autofill（而且本项目也没有输入框）。

用法
----
    python patch_ohos_sdk_autofill.py [sdk_root]
    # sdk_root 默认为 D:\\Program Files\\Huawei\\DevEco Studio\\sdk
"""
import os
import shutil
import sys

DEFAULT_SDK = r"D:\newpro\game\harmony_sdk"
FALLBACK_SDK = r"D:\Program Files\Huawei\DevEco Studio\sdk"
TARGET_REL = os.path.join("default", "openharmony", "ets", "api",
                          "@ohos.app.ability.autoFillManager.d.ts")
PATCH_REL = os.path.join("tools", "ohos_sdk_patch",
                          "@ohos.app.ability.autoFillManager.d.ts")
MARKER = "LOCAL PATCH (see tools/patch_ohos_sdk_autofill.py)"


def main():
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    sdk_root = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SDK
    if not os.path.isdir(sdk_root):
        sdk_root = FALLBACK_SDK
        print(f"[warn] {DEFAULT_SDK} not found, falling back to {sdk_root}")
    target = os.path.join(sdk_root, TARGET_REL)
    patch = os.path.join(project_root, PATCH_REL)

    if not os.path.isfile(target):
        print(f"[ERROR] target d.ts not found: {target}")
        sys.exit(1)
    if not os.path.isfile(patch):
        print(f"[ERROR] patch file not found: {patch}")
        sys.exit(1)

    current = open(target, encoding="utf-8", errors="replace").read()
    if MARKER in current:
        print(f"[SKIP] already patched: {target}")
        return

    backup = target + ".orig"
    if not os.path.exists(backup):
        shutil.copy2(target, backup)
        print(f"[backup] {backup}")

    # SDK files may be read-only; drop the target first so the copy can
    # recreate it with fresh (writable) attributes.
    if os.path.exists(target):
        os.chmod(target, 0o666)
        os.remove(target)
    shutil.copy2(patch, target)
    os.chmod(target, 0o666)
    print(f"[patched] {target}")
    print("  restored: AutoFillType / AutoFillTriggerType / ViewData / FillRequest /")
    print("             SaveRequest / AutoFillCallback / FillFailureResult /")
    print("             requestAutoFill / requestAutoSave(3-arg)")


if __name__ == "__main__":
    main()

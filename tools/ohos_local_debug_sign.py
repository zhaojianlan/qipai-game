"""Wire an EXISTING DevEco signing material into the ASCII HarmonyOS build tree.

Why this exists
---------------
HarmonyOS refuses to install a HAP whose bundleName is not authorized by the
signing profile (.p7b), and the profile also carries a device UDID whitelist.
The only signing material on this machine is the debug profile DevEco
auto-generated for an EARLIER project (bundleName ``com.mama.tetrisgame``).
It cannot be reused for ``com.example.qipai_client``.

For local debugging on the emulator we therefore borrow that profile
temporarily:
    * rewrite ``AppScope/app.json5``  -> bundleName = the profile's bundle name
    * rewrite ``build-profile.json5`` -> a signingConfigs entry pointing at
      the profile / cert / p12, with DevEco's ENCRYPTED passwords copied
      verbatim (hvigor decrypts them itself, see DESIGN.md pitfall 35)

The passwords are READ FROM the DevEco project that owns the material
(``~/DevEcoStudioProjects/MyApplication2/build-profile.json5``) instead of
being hardcoded here, so this script keeps working if DevEco re-issues the
material.

THIS IS A DEBUG-ONLY HACK. Never ship a package signed with another app's
profile. Run ``tools/sync_ohos_ascii.py`` afterwards to restore the tree.

Usage
-----
    python tools/ohos_local_debug_sign.py [--project <ascii project dir>]
"""

import argparse
import json
import os
import re
import sys

DEFAULT_PROJECT = r"D:\newpro\game\qipai-build\apps\client"
DEVECO_PROJECT = os.path.join(
    os.path.expanduser("~"), "DevEcoStudioProjects", "MyApplication2"
)


def fail(msg):
    print("[ERROR] " + msg)
    sys.exit(1)


def read_json5ish(path):
    """build-profile.json5 is JSON5, but DevEco writes plain JSON there.
    Strip // line comments and trailing commas before parsing."""
    text = open(path, encoding="utf-8").read()
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r",(\s*[}\]])", r"\1", text)
    return json.loads(text)


def find_material():
    bp = os.path.join(DEVECO_PROJECT, "build-profile.json5")
    if not os.path.isfile(bp):
        fail("DevEco signing material not found at: " + bp)
    data = read_json5ish(bp)
    configs = data.get("app", {}).get("signingConfigs", [])
    if not configs:
        fail("no signingConfigs in " + bp)
    for cfg in configs:
        m = cfg.get("material", {})
        profile = m.get("profile", "")
        if profile and os.path.isfile(profile):
            return cfg, m
    fail("no signingConfig with an existing .p7b in " + bp)


def profile_bundle_name(p7b_path):
    raw = open(p7b_path, "rb").read()
    m = re.search(rb'"bundle-name"\s*:\s*"([^"]+)"', raw)
    if not m:
        fail("cannot read bundle-name out of " + p7b_path)
    return m.group(1).decode("utf-8")


def write(path, obj):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(obj, indent=2, ensure_ascii=False))
        f.write("\n")
    print("  wrote " + path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--project", default=DEFAULT_PROJECT)
    args = ap.parse_args()

    ohos = os.path.join(args.project, "ohos")
    if not os.path.isdir(ohos):
        fail("ohos dir not found: " + ohos)

    cfg, material = find_material()
    p7b = material["profile"]
    bundle = profile_bundle_name(p7b)
    print("[info] signing config : " + cfg.get("name", "?"))
    print("[info] profile        : " + p7b)
    print("[info] bundle-name    : " + bundle)

    # 1) build-profile.json5 -> attach the material to the "default" product
    bp_path = os.path.join(ohos, "build-profile.json5")
    bp = read_json5ish(bp_path)
    app = bp.setdefault("app", {})
    app["signingConfigs"] = [
        {
            "name": cfg.get("name", "ces"),
            "type": cfg.get("type", "HarmonyOS"),
            "material": material,
        }
    ]
    products = app.setdefault("products", [])
    if not products:
        fail("no products in " + bp_path)
    products[0]["signingConfig"] = cfg.get("name", "ces")
    write(bp_path, bp)

    # 2) AppScope/app.json5 -> bundleName must match the profile
    app_path = os.path.join(ohos, "AppScope", "app.json5")
    appjson = read_json5ish(app_path)
    old = appjson.get("app", {}).get("bundleName")
    appjson.setdefault("app", {})["bundleName"] = bundle
    write(app_path, appjson)
    if old != bundle:
        print("[warn] bundleName changed %s -> %s (DEBUG ONLY)" % (old, bundle))
        print("[warn] restore with: python tools/sync_ohos_ascii.py")


if __name__ == "__main__":
    main()

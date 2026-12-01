import json, os
ROOT = r"D:\newpro\game\棋牌游戏"
files = [
    "apps/client/lib/main.dart",
    "apps/client/lib/pages/table_page.dart",
    "apps/client/test/ui_snapshot_test.dart",
    "apps/client/test/support/test_fonts.dart",
]
manifest = []
for rel in files:
    p = os.path.join(ROOT, rel.replace("/", os.sep))
    manifest.append({"path": rel, "local": p})
out = os.path.join(ROOT, "tools", "manifest_ui2.json")
json.dump(manifest, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print("entries:", len(manifest))

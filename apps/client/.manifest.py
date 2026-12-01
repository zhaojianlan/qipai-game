import json, os
ROOT = r"D:\newpro\game\棋牌游戏"
files = [
    ".gitignore",
    "DESIGN.md",
    "README.md",
    "apps/client/lib/theme/app_theme.dart",
    "apps/client/lib/pages/lobby_page.dart",
    "apps/client/lib/pages/table_page.dart",
    "apps/client/lib/widgets/playing_card.dart",
    "apps/client/lib/widgets/fan_hand.dart",
    "apps/client/test/ui_snapshot_test.dart",
    "apps/client/test/support/test_fonts.dart",
    "apps/client/test/fan_hand_test.dart",
    "apps/client/test/card_suit_test.dart",
    "tools/make_ui_b64.py",
    "tools/restore_binaries.py",
    "assets/ui_b64/manifest.json",
    "assets/ui_b64/docs__ui__lobby.png.b64",
    "assets/ui_b64/docs__ui__table_doudizhu.png.b64",
    "assets/ui_b64/docs__ui__table_doudizhu_selected.png.b64",
    "assets/ui_b64/docs__ui__table_sandaha.png.b64",
]
manifest = []
missing = []
for rel in files:
    p = os.path.join(ROOT, rel.replace("/", os.sep))
    if not os.path.isfile(p):
        missing.append(rel); continue
    manifest.append({"path": rel, "local": p})
out = os.path.join(ROOT, "tools", "manifest_ui.json")
json.dump(manifest, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print("manifest entries:", len(manifest), "missing:", missing)
for m in manifest:
    print(f"  {os.path.getsize(m['local'])/1024:9.1f} KB  {m['path']}")

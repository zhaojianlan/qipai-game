"""给商城清单的每个商品补上 assetPath。

素材是 AI 生成的写实国潮头像（透明 PNG），落在
apps/client/assets/chars/<id>.png，assetPath 直接填仓库相对路径。

用法：python tools/wire_char_assets.py
"""
import os
import re

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)
CATALOG = os.path.join(
    ROOT, "packages", "player_profile", "lib", "src", "shop_catalog.dart"
)

ASSET_DIR = "assets/chars"

# 商城里所有商品 id（与 ShopCatalog.all 一一对应）
IDS = [
    "outfit_yunwen_jinpao",
    "outfit_liuyun_jian",
    "outfit_anwen_xuanjia",
    "outfit_cuijin_xiapei",
    "outfit_zijin_xiaoyi",
    "outfit_baiyun_dieyi",
    "outfit_xingchen_daopao",
    "outfit_longwen_jinyi",
    "char_moyi_ke",
    "char_qingshan_shusheng",
    "char_hongyi_xianv",
    "char_baima_jianke",
]


def main():
    src = open(CATALOG, "r", encoding="utf-8", newline="").read()
    for item_id in IDS:
        # 在该商品的 rarity 行之后插入 assetPath
        pattern = re.compile(
            r"(id: '" + re.escape(item_id) + r"',.*?rarity: ShopRarity\.\w+,\n)(\s*\),)",
            re.S,
        )
        new, n = pattern.subn(
            "\\1      assetPath: '" + ASSET_DIR + "/" + item_id + ".png',\n\\2",
            src,
        )
        if n != 1:
            raise SystemExit(f"FAILED to patch {item_id}: matched {n} blocks")
        src = new
        print(f"ok {item_id} -> {ASSET_DIR}/{item_id}.png")

    open(CATALOG, "w", encoding="utf-8", newline="").write(src)
    print(f"\npatched {len(IDS)} items -> {CATALOG}")


if __name__ == "__main__":
    main()

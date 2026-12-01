"""生成商城人物素材的出图请求（写实真人 · 国潮古风）。

流程：
  1. 把两张 A 方向写实稿上传成临时 URL，当作**风格参考图**（走 reference 路径，
     12 张素材的风格、光线、配色统一）。
  2. 按商城清单生成 12 条请求（4 角色 + 8 服装），拆成两个批次文件
     （单次 requests 上限 10）。

用法：python tools/make_char_requests.py
产出：tools/char_batch1.json / tools/char_batch2.json
"""
import json
import os
import subprocess

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS_DIR)

REF_FEMALE = os.path.join(ROOT, "assets", "chars", "drafts", "char_A_female_01.png")
REF_MALE = os.path.join(ROOT, "assets", "chars", "drafts", "char_A_male_01.png")

STYLE = (
    "Photorealistic studio portrait, chest-up framing, subject centered and "
    "looking straight at the camera, soft even lighting, sharp facial detail, "
    "same deep blue gradient studio background, same photographic rendering as "
)

# ---------------------------------------------------------------- 角色 4 张
CHARACTERS = [
    dict(
        key="char_moyi_ke",
        who="male",
        subject=(
            "a Chinese man in his early thirties with a calm, steady gaze, short "
            "neat hair gathered into a simple topknot, wearing a plain ink-black "
            "traditional Chinese robe with restrained dark-gold trim at the collar "
            "and cuffs, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="char_qingshan_shusheng",
        who="male",
        subject=(
            "a young Chinese scholar in his twenties with thin round spectacles and "
            "a gentle smile, hair in a neat scholar's topknot, wearing a pale "
            "celadon-blue traditional Chinese scholar robe with a long folded fan "
            "tucked at his side, holding a fan of four playing cards in one hand at "
            "chest level"
        ),
    ),
    dict(
        key="char_hongyi_xianv",
        who="female",
        subject=(
            "a Chinese woman in her twenties with a fierce, confident expression, "
            "long black hair in a high ponytail tied with a red ribbon, wearing a "
            "fiery red traditional Chinese robe embroidered with gold thread, "
            "holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="char_baima_jianke",
        who="male",
        subject=(
            "a Chinese swordsman in his forties with long white hair and sharp "
            "features, wearing a black and silver traditional Chinese robe, a "
            "slender straight sword resting across one shoulder, holding a fan of "
            "four playing cards in one hand at chest level"
        ),
    ),
]

# ---------------------------------------------------------------- 服装 8 张
OUTFITS = [
    dict(
        key="outfit_yunwen_jinpao",
        who="female",
        subject=(
            "a Chinese woman in a plain blue-green traditional Chinese brocade robe "
            "embroidered with delicate pale cloud motifs, simple hair bun with a "
            "jade hairpin, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_liuyun_jian",
        who="male",
        subject=(
            "a Chinese man whose traditional Chinese robe has flowing cloud-shaped "
            "shoulder lines drifting across the upper body, soft pale-blue silk, "
            "hair in a simple topknot, holding a fan of four playing cards in one "
            "hand at chest level"
        ),
    ),
    dict(
        key="outfit_anwen_xuanjia",
        who="male",
        subject=(
            "a Chinese man wearing dark black lamellar armour overlaid with subtle "
            "antique-gold engraved patterns, broad shoulder guards, a serious "
            "expression, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_cuijin_xiapei",
        who="female",
        subject=(
            "a Chinese woman wearing an emerald-green ceremonial cape edged and "
            "outlined with fine gold thread, the fabric glowing jade green, hair in "
            "an elegant bun, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_zijin_xiaoyi",
        who="female",
        subject=(
            "a Chinese woman wearing a sheer purple-rose silk robe with gold light "
            "shining through the translucent fabric, delicate layered gauze, hair "
            "in a high bun, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_baiyun_dieyi",
        who="male",
        subject=(
            "a Chinese man wearing a layered cloak in white and pale grey whose "
            "overlapping folds drift like rolling clouds, calm dignified expression, "
            "holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_xingchen_daopao",
        who="male",
        subject=(
            "a Chinese man wearing a deep midnight-blue robe scattered with small "
            "embroidered silver stars and a faint nebula shimmer, long sleeves, "
            "holding a fan of four playing cards in one hand at chest level"
        ),
    ),
    dict(
        key="outfit_longwen_jinyi",
        who="female",
        subject=(
            "a Chinese woman wearing a magnificent golden thread robe woven with "
            "coiling dragon motifs, rich antique gold with emerald accents, "
            "regal expression, holding a fan of four playing cards in one hand at chest level"
        ),
    ),
]

ALL = [("character", c) for c in CHARACTERS] + [("outfit", o) for o in OUTFITS]


def upload(path):
    out = subprocess.run(
        ["mcode-tools", "upload_temp_url", path],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
        shell=True,
    )
    data = json.loads(out.stdout)
    return data["temp_url"], data["mime_type"]


def build_request(kind, item, refs):
    ref = refs[item["who"]]
    pic = "图1" if item["who"] == "female" else "图2"
    prompt = (
        f"{STYLE}{pic}. Subject: {item['subject']}."
    )
    return {
        "prompt": prompt,
        "reference_images": [{"url": ref["url"], "mime_type": ref["mime_type"]}],
        "aspect_ratio": "1:1",
        "area": "2K",
        "n": 1,
        "output_format": "jpeg",
        "output_file": f"{item['key']}",
    }


def main():
    female_url, female_mime = upload(REF_FEMALE)
    male_url, male_mime = upload(REF_MALE)
    refs = {
        "female": {"url": female_url, "mime_type": female_mime},
        "male": {"url": male_url, "mime_type": male_mime},
    }
    print("refs uploaded")

    requests = [build_request(kind, item, refs) for kind, item in ALL]
    half = 6
    for i in range(0, len(requests), half):
        batch = requests[i:i + half]
        path = os.path.join(TOOLS_DIR, f"char_batch{i // half + 1}.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"requests": batch}, f, ensure_ascii=False, indent=2)
        print(f"{len(batch)} requests -> {path}")

    with open(os.path.join(TOOLS_DIR, "char_index.json"), "w", encoding="utf-8") as f:
        json.dump(
            [{"key": item["key"], "category": kind, "who": item["who"]}
             for kind, item in ALL],
            f, ensure_ascii=False, indent=2,
        )


if __name__ == "__main__":
    main()

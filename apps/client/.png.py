from PIL import Image
import os, base64
d = r"D:\newpro\game\棋牌游戏\docs\ui"
out = r"D:\newpro\game\棋牌游戏\docs\ui_opt"
for f in ["lobby.png","table_doudizhu.png","table_doudizhu_selected.png","table_sandaha.png"]:
    im = Image.open(os.path.join(d,f)).convert("RGB")
    im = im.resize((600, int(600*im.height/im.width)), Image.LANCZOS)
    q = im.quantize(colors=128, method=Image.MEDIANCUT, dither=Image.FLOYDSTEINBERG)
    p = os.path.join(out, f)
    q.save(p, optimize=True)
    kb = os.path.getsize(p)//1024
    b64 = base64.b64encode(open(p,'rb').read())
    print(f, kb, "KB -> b64", len(b64)//1024, "KB")

from PIL import Image
im = Image.open(r"D:\newpro\game\棋牌游戏\docs\ui\lobby.png")
im.crop((600, 380, 900, 720)).resize((600, 680), Image.LANCZOS).save(r"D:\newpro\game\棋牌游戏\docs\ui\_zoom_spade.png")
im2 = Image.open(r"D:\newpro\game\棋牌游戏\docs\ui\table_doudizhu.png")
im2.crop((0, 1830, 560, 2060)).resize((1120, 460), Image.LANCZOS).save(r"D:\newpro\game\棋牌游戏\docs\ui\_zoom_pips.png")
print("ok")

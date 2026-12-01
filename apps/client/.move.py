import os, shutil
ROOT = r"D:\newpro\game\棋牌游戏"
dst = os.path.join(ROOT, "packages", "lan_core", "lib", "src")
os.makedirs(dst, exist_ok=True)
# 把客户端已写好的两个文件搬进共享包
shutil.copy2(os.path.join(ROOT, "apps", "client", "lib", "net", "lan_protocol.dart"),
             os.path.join(dst, "lan_protocol.dart"))
shutil.copy2(os.path.join(ROOT, "apps", "client", "lib", "net", "lan_discovery.dart"),
             os.path.join(dst, "lan_discovery.dart"))
print("copied")

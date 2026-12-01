import re
p = r"R:\apps\client\lib\pages\table_page.dart"
t = open(p, "rb").read().decode("utf-8")
# 删掉旧的 _StatusBar 类（已被 _BottomBar 内联）
start = t.find("/// 牌桌底部的状态条：阶段 / 规则要点 / 剩牌。")
end = t.find("class _StatusItem extends StatelessWidget {")
if start > 0 and end > start:
    t = t[:start] + t[end:]
    print("removed old _StatusBar")
open(p, "wb").write(t.encode("utf-8"))

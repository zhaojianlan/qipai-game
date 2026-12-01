p = r"D:\newpro\game\棋牌游戏\packages\lan_core\lib\src\lan_host.dart"
t = open(p, "rb").read().decode("utf-8")
t = t.replace("/// **纯 Dart**：`ServerSocket` + `WebSocketTransformer` 全在 dart:io 里，",
              "/// **纯 Dart**：`HttpServer` + `WebSocketTransformer` 全在 dart:io 里，")
open(p, "wb").write(t.encode("utf-8"))
p2 = r"D:\newpro\game\棋牌游戏\packages\lan_core\pubspec.yaml"
t2 = open(p2, "rb").read().decode("utf-8")
t2 = t2.replace("""dependencies:
  web_socket_channel: ^3.0.1
""", """dependencies:
  # 刻意零依赖：局域网全部用 dart:io（HttpServer / RawDatagramSocket）实现，
  # 保证客户端与服务端在 Android / HarmonyOS 上都不引入任何原生代码。
""")
open(p2, "wb").write(t2.encode("utf-8"))
print("ok")

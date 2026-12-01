import re
p = r"D:\newpro\game\棋牌游戏\packages\lan_core\lib\src\lan_host.dart"
t = open(p, "rb").read().decode("utf-8")

# 1) 去掉 web_socket_channel 依赖，用 dart:io 的 WebSocket
t = t.replace(
"""import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

""", "")
t = t.replace("  final Map<WebSocketChannel, _HostClient> _clients = {};",
              "  final Map<WebSocket, _HostClient> _clients = {};")
t = t.replace("  final WebSocketChannel channel;", "  final WebSocket channel;")

# 2) wsPort / udpPort 改成可变
t = t.replace("""  /// 房主内置 WebSocket 服务端口。
  final int wsPort;

  /// UDP 房间发现端口。
  final int udpPort;""",
"""  /// 房主内置 WebSocket 服务端口。
  int wsPort;

  /// UDP 房间发现端口。
  int udpPort;""")

# 3) _handleSocket 改成 async + await upgrade
t = t.replace("""  void _handleSocket(Socket socket) {
    try {
      final channel = WebSocketTransformer.upgrade(socket);
      final client = _HostClient(channel);
      _clients[channel] = client;

      channel.stream.listen(
        (dynamic raw) => _handleMessage(client, raw as String),
        onDone: () => _removeClient(client),
        onError: (Object _) => _removeClient(client),
      );
    } catch (_) {
      socket.destroy();
    }
  }""",
"""  Future<void> _handleSocket(Socket socket) async {
    try {
      final ws = await WebSocketTransformer.upgrade(socket);
      final client = _HostClient(ws);
      _clients[ws] = client;

      ws.listen(
        (dynamic raw) => _handleMessage(client, raw as String),
        onDone: () => _removeClient(client),
        onError: (Object _) => _removeClient(client),
        cancelOnError: true,
      );
    } catch (_) {
      socket.destroy();
    }
  }""")

# 4) sink.add -> add
t = t.replace("client.channel.sink.add(jsonEncode({", "client.channel.add(jsonEncode({")

# 5) _parse 返回类型改成私有消息类
t = t.replace("""  static Map<String, dynamic>? _parse(String raw) {
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map<String, dynamic>) return null;
      final t = obj['t'];
      if (t is! String) return null;
      final data = obj['data'];
      return {
        'type': t,
        'data': data is Map<String, dynamic> ? data : const {},
      };
    } catch (_) {
      return null;
    }
  }""",
"""  static _Msg? _parse(String raw) {
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map<String, dynamic>) return null;
      final t = obj['t'];
      if (t is! String) return null;
      final data = obj['data'];
      return _Msg(t, data is Map<String, dynamic> ? data : const {});
    } catch (_) {
      return null;
    }
  }""")
t = t.replace("    switch (msg.type) {", "    switch (msg.type) {")

# 6) 补 _Msg 类
t += """

/// 房主端解析出来的协议消息。
class _Msg {
  const _Msg(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;
}
"""
open(p, "wb").write(t.encode("utf-8"))
print("patched")

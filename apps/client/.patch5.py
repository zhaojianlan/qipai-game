p = r"D:\newpro\game\棋牌游戏\packages\lan_core\lib\src\lan_host.dart"
t = open(p, "rb").read().decode("utf-8")

t = t.replace("  ServerSocket? _wsServer;", "  HttpServer? _wsServer;")

t = t.replace("""    final ws = await ServerSocket.bind(InternetAddress.anyIPv4, wsPort);
    wsPort = ws.port;
    _wsServer = ws;
    ws.listen((socket) => _handleSocket(socket));""",
"""    // 用 HttpServer 而不是 ServerSocket：dart:io 的
    // WebSocketTransformer.upgrade 只接受 HttpRequest（要先走 HTTP Upgrade）。
    final ws = await HttpServer.bind(InternetAddress.anyIPv4, wsPort);
    wsPort = ws.port;
    _wsServer = ws;
    ws.listen((request) => _handleRequest(request));""")

t = t.replace("""  Future<void> _handleSocket(Socket socket) async {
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
  }""",
"""  Future<void> _handleRequest(HttpRequest request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = 400;
      await request.response.close();
      return;
    }
    try {
      final ws = await WebSocketTransformer.upgrade(request);
      final client = _HostClient(ws);
      _clients[ws] = client;

      ws.listen(
        (dynamic raw) => _handleMessage(client, raw as String),
        onDone: () => _removeClient(client),
        onError: (Object _) => _removeClient(client),
        cancelOnError: true,
      );
    } catch (_) {
      // 升级失败，忽略
    }
  }""")

t = t.replace("client.channel.sink.add(jsonEncode({", "client.channel.add(jsonEncode({")
t = t.replace("      await client.channel.sink.close();", "      await client.channel.close();")
open(p, "wb").write(t.encode("utf-8"))
print("ok")

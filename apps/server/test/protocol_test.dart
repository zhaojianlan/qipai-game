import 'package:game_core/game_core.dart';
import 'package:lan_core/lan_core.dart';
import 'package:qipai_server/protocol.dart';
import 'package:test/test.dart';

/// 服务端协议层的单测。
///
/// 守住两件事：
/// 1. **非法输入不能变成合法消息** —— `WsMessage.parse` 对任何畸形 JSON 都必须返回 null，
///    否则服务端会把攻击者发来的垃圾当成指令执行。
/// 2. **牌的编解码必须无损且拒绝越界** —— `CardCodec` 的 rank/suit 越界会让引擎
///    拿到不存在的牌。
void main() {
  group('WsMessage.parse', () {
    test('正常消息', () {
      final m = WsMessage.parse('{"t":"login","data":{"userId":"u1"}}');
      expect(m, isNotNull);
      expect(m!.t, 'login');
      expect(m.data['userId'], 'u1');
    });

    test('缺少 data 字段时按空 map 处理', () {
      final m = WsMessage.parse('{"t":"match"}');
      expect(m, isNotNull);
      expect(m!.t, 'match');
      expect(m.data, isEmpty);
    });

    test('data 不是对象时按空 map 处理', () {
      final m = WsMessage.parse('{"t":"match","data":123}');
      expect(m, isNotNull);
      expect(m!.data, isEmpty);
    });

    test('非法 JSON 返回 null', () {
      expect(WsMessage.parse('not json'), isNull);
      expect(WsMessage.parse(''), isNull);
      expect(WsMessage.parse('[]'), isNull);
      expect(WsMessage.parse('"hello"'), isNull);
    });

    test('t 不是字符串返回 null', () {
      expect(WsMessage.parse('{"t":42}'), isNull);
      expect(WsMessage.parse('{"data":{}}'), isNull);
    });
  });

  group('WsMessage 往返', () {
    test('encode -> parse 保持 t 和 data 不变', () {
      const original = WsMessage(t: WsType.play, data: {'cards': [1, 2, 3]});
      final back = WsMessage.parse(original.encode());
      expect(back, isNotNull);
      expect(back!.t, original.t);
      expect(back.data['cards'], [1, 2, 3]);
    });
  });

  group('CardCodec', () {
    test('编解码无损', () {
      const card = Card(Rank.rA, Suit.heart, copy: 1);
      final back = CardCodec.decode(CardCodec.encode(card));
      expect(back, isNotNull);
      expect(back!.rank, card.rank);
      expect(back.suit, card.suit);
      expect(back.copy, card.copy);
    });

    test('越界的 rank / suit 被拒绝', () {
      expect(CardCodec.decode({'r': 99, 's': 0}), isNull);
      expect(CardCodec.decode({'r': -1, 's': 0}), isNull);
      expect(CardCodec.decode({'r': 0, 's': 4}), isNull);
      expect(CardCodec.decode({'r': 0, 's': -1}), isNull);
      expect(CardCodec.decode({'r': 0, 's': 0, 'c': 2}), isNull);
    });

    test('非整数字段被拒绝', () {
      expect(CardCodec.decode({'r': '1', 's': 0}), isNull);
      expect(CardCodec.decode({'r': 1, 's': '0'}), isNull);
    });

    test('decodeAll 跳过非法项而不是整体失败', () {
      final out = CardCodec.decodeAll([
        {'r': 0, 's': 0},
        {'r': 99, 's': 0},
        {'r': 1, 's': 1},
      ]);
      expect(out.length, 2);
    });
  });

  group('协议常量与 lan_core 一致', () {
    test('局域网消息类型指向 lan_core 的定义（防止两端协议漂移）', () {
      expect(WsType.createRoom, LanProtocol.createRoom);
      expect(WsType.joinRoom, LanProtocol.joinRoom);
      expect(WsType.setSeatBot, LanProtocol.setSeatBot);
      expect(WsType.startRoom, LanProtocol.startRoom);
      expect(WsType.roomState, LanProtocol.roomState);
      expect(WsType.roomError, LanProtocol.roomError);
      expect(WsType.gameStart, LanProtocol.gameStart);
    });
  });
}

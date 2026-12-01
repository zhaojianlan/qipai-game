import 'package:lan_core/lan_core.dart';
import 'package:test/test.dart';

void main() {
  group('房间创建', () {
    test('斗地主 3 个座位，房主占 0 号位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '测试房',
      );
      expect(room.seats.length, 3);
      expect(room.seatOf('u1')?.seatIndex, 0);
      expect(room.seatOf('u1')?.isHost, isTrue);
      expect(room.humanCount, 1);
    });

    test('三打哈 4 个座位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'sanDaHa',
        roomName: '测试房',
      );
      expect(room.seats.length, 4);
      expect(room.maxPlayers, 4);
    });

    test('botCount 指定的电脑位从 1 号位开始', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'sanDaHa',
        roomName: '测试房',
        botCount: 2,
      );
      expect(room.seats[0].isBot, isFalse);
      expect(room.seats[1].isBot, isTrue);
      expect(room.seats[2].isBot, isTrue);
      expect(room.seats[3].isBot, isFalse);
      expect(room.humanCount, 1); // 电脑不计入真人
      expect(room.occupiedCount, 3);
    });
  });

  group('加入房间', () {
    test('依次占空位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      final s2 = m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      final s3 = m.joinRoom(roomId: room.roomId, userId: 'u3', name: '丙');
      expect(s2?.seatIndex, 1);
      expect(s3?.seatIndex, 2);
      expect(room.humanCount, 3);
    });

    test('坐满后返回 null', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      m.joinRoom(roomId: room.roomId, userId: 'u3', name: '丙');
      expect(m.joinRoom(roomId: room.roomId, userId: 'u4', name: '丁'), isNull);
    });

    test('房间不存在返回 null', () {
      final m = LanRoomManager();
      expect(m.joinRoom(roomId: 'nope', userId: 'u2', name: '乙'), isNull);
    });

    test('重复加入返回原座位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      final a = m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      final b = m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      expect(a?.seatIndex, b?.seatIndex);
      expect(room.humanCount, 2);
    });
  });

  group('设置电脑玩家', () {
    test('真人位可切成电脑，并记住原真人', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      final ok = m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u1',
        seatIndex: 1,
        isBot: true,
      );
      expect(ok, isTrue);
      expect(room.seats[1].isBot, isTrue);
      expect(room.seats[1].name, '电脑玩家');
      expect(room.seats[1].botFormerUserId, 'u2');
    });

    test('切回真人恢复原玩家', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u1',
        seatIndex: 1,
        isBot: true,
      );
      m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u1',
        seatIndex: 1,
        isBot: false,
      );
      expect(room.seats[1].isBot, isFalse);
      expect(room.seats[1].userId, 'u2');
      expect(room.seats[1].name, '乙');
    });

    test('非房主无权设置', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      final ok = m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u2', // 不是房主
        seatIndex: 0,
        isBot: true,
      );
      expect(ok, isFalse);
      expect(room.seats[0].isBot, isFalse);
    });

    test('房主位不能被改成电脑', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      final ok = m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u1',
        seatIndex: 0,
        isBot: true,
      );
      expect(ok, isFalse);
      expect(room.seats[0].isHost, isTrue);
    });
  });

  group('离开房间', () {
    test('普通玩家离开只清空自己的座位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      m.leaveRoom('u2');
      expect(room.seats[1].isEmpty, isTrue);
      expect(m.roomById(room.roomId), isNotNull);
    });

    test('房主离开解散房间', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.leaveRoom('u1');
      expect(m.roomById(room.roomId), isNull);
      expect(m.rooms, isEmpty);
    });
  });

  group('开局条件', () {
    test('有空位时不能开始', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      expect(room.canStart, isFalse);
    });

    test('电脑占位同样算占座', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
        botCount: 2,
      );
      // 3 个座位：房主 + 2 个电脑
      expect(room.occupiedCount, 3);
      expect(room.humanCount, 1);
      expect(room.canStart, isTrue);
    });

    test('把真人切成电脑后仍然占座，不会空出座位', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      m.setSeatBot(
        roomId: room.roomId,
        hostUserId: 'u1',
        seatIndex: 1,
        isBot: true,
      );
      expect(room.occupiedCount, 2); // 房主 + 电脑
      expect(room.canStart, isFalse); // 3 号位还空着
    });

    test('坐满且有真人可以开始', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
        botCount: 1,
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      expect(room.canStart, isTrue);
      final ok = m.startRoom(roomId: room.roomId, hostUserId: 'u1');
      expect(ok, isTrue);
      expect(room.phase, 'playing');
    });

    test('非房主不能开始', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
        botCount: 2,
      );
      expect(room.canStart, isTrue);
      final ok = m.startRoom(roomId: room.roomId, hostUserId: 'u9');
      expect(ok, isFalse);
      expect(room.phase, 'waiting');
    });
  });

  group('房间状态序列化', () {
    test('roomState 带 mySeat 与座位列表', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
      final json = room.toStateJson('u2');
      expect(json['roomId'], room.roomId);
      expect(json['mySeat'], 1);
      expect((json['seats'] as List).length, 3);
      final seats = LanRoomState.fromJson(json);
      expect(seats?.mySeat, 1);
      expect(seats?.seats[1].name, '乙');
      expect(seats?.occupiedCount, 2);
    });

    test('不在房间时 mySeat 为 -1', () {
      final m = LanRoomManager();
      final room = m.createRoom(
        hostUserId: 'u1',
        hostName: '甲',
        kind: 'douDiZhu',
        roomName: '房',
      );
      expect(room.toStateJson('nobody')['mySeat'], -1);
    });
  });
}

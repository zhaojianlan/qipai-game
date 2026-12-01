/// 头衔档位（段位）。
///
/// 字段 [colorValue] 是 **ARGB int**（不是 Flutter 的 Color），
/// 这样纯 Dart 包不必依赖 Flutter，UI 侧再用 `Color(tier.colorValue)` 转换。
class TitleTier {
  const TitleTier({
    required this.id,
    required this.name,
    required this.minScore,
    required this.colorValue,
    required this.description,
  });

  /// 唯一 id。
  final String id;

  /// 档位名，例如「黄金」。
  final String name;

  /// 达到该分数即获得此档位（**含**该分数）。
  final int minScore;

  /// 徽章 / 颜色条颜色（ARGB）。
  final int colorValue;

  /// 一句话说明。
  final String description;

  /// [colorValue] 的别名，读起来更顺。
  int get argb => colorValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'minScore': minScore,
        'colorValue': colorValue,
        'description': description,
      };

  factory TitleTier.fromJson(Map<String, dynamic> json) => TitleTier(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        minScore: (json['minScore'] as num?)?.toInt() ?? 0,
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFFFFFFFF,
        description: json['description'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is TitleTier && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'TitleTier($id / $name @ $minScore)';
}

/// 头衔阶梯。
///
/// 阶梯**参考王者荣耀的段位**命名，共 8 档，分数阈值递增且互不重叠，
/// 从 0 分（青铜）起覆盖全部玩家。
class TitleLadder {
  TitleLadder._();

  /// 全部档位，**按 minScore 升序**。
  static const List<TitleTier> all = <TitleTier>[
    TitleTier(
      id: 'bronze',
      name: '青铜',
      minScore: 0,
      colorValue: 0xFF9A6B3F, // 暗褐
      description: '初入牌局 · 小试身手',
    ),
    TitleTier(
      id: 'silver',
      name: '白银',
      minScore: 300,
      colorValue: 0xFFBFC7CE, // 银灰
      description: '渐入佳境 · 牌运渐盛',
    ),
    TitleTier(
      id: 'gold',
      name: '黄金',
      minScore: 900,
      colorValue: 0xFFD9A425, // 暗金
      description: '稳扎稳打 · 战意正浓',
    ),
    TitleTier(
      id: 'platinum',
      name: '铂金',
      minScore: 1800,
      colorValue: 0xFF3FBFA8, // 铂金青
      description: '技高一筹 · 掌控牌桌',
    ),
    TitleTier(
      id: 'diamond',
      name: '钻石',
      minScore: 3200,
      colorValue: 0xFF4FA8FF, // 亮蓝
      description: '眼疾手快 · 步步为营',
    ),
    TitleTier(
      id: 'star',
      name: '星耀',
      minScore: 5200,
      colorValue: 0xFFA55CFF, // 星耀紫
      description: '运筹帷幄 · 众望所归',
    ),
    TitleTier(
      id: 'glory',
      name: '荣耀王者',
      minScore: 8000,
      colorValue: 0xFFE0483C, // 红金
      description: '一方霸主 · 睥睨群雄',
    ),
    TitleTier(
      id: 'legend',
      name: '传说王者',
      minScore: 12000,
      colorValue: 0xFFFFD76E, // 彩虹金
      description: '传说之境 · 名动棋牌堂',
    ),
  ];

  /// 按分数取当前档位。
  ///
  /// 规则：**分数达不到就是低档**（不是看玩家自己选的 id）。
  /// - score 恰好等于某档 [TitleTier.minScore] → 就是该档；
  /// - score 低于该档 → 落到上一档；
  /// - score = 0 → 青铜。
  static TitleTier forScore(int score) {
    TitleTier result = all.first;
    for (final tier in all) {
      if (score >= tier.minScore) {
        result = tier;
      } else {
        break;
      }
    }
    return result;
  }

  /// 下一个**尚未达成**的档位；已满级返回 null。
  static TitleTier? nextForScore(int score) {
    for (final tier in all) {
      if (score < tier.minScore) return tier;
    }
    return null;
  }

  /// 按 id 查档位；找不到返回 null。
  static TitleTier? byId(String id) {
    for (final tier in all) {
      if (tier.id == id) return tier;
    }
    return null;
  }
}

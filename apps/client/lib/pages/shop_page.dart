import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../theme/app_theme.dart';

/// 商城页（**只做横屏**）。
///
/// 功能：
/// - 顶部钱包区显示**游戏币**与**积分**两个独立数值（从档案读，绝不写死）。
/// - 分类切换：全部 / 服装 / 角色（分段控件，不是下拉）。
/// - 商品网格**分页**展示（每页 8 个），底部固定「上一页 / 第 N 页 / 下一页」。
/// - 购买 / 装备真正调用 [PlayerProfile.purchase] / [PlayerProfile.equip]，
///   余额不足时给可见提示，不静默失败。
class ShopPage extends StatefulWidget {
  const ShopPage({super.key, this.profile, this.onProfileChanged});

  /// 注入的玩家档案。
  ///
  /// 传 null 时使用 [ProfileStore] 的**本地默认档案**，页面顶部会标明「本地默认档案」。
  final PlayerProfile? profile;

  /// 档案发生变化（购买 / 装备）时回调，把最新档案同步给大厅 / 牌桌。
  final void Function(PlayerProfile profile)? onProfileChanged;

  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage> {
  /// 每页商品数。
  static const int _pageSize = 8;

  /// 当前分类（null = 全部）。
  ShopCategory? _category;

  /// 当前页码（从 1 开始）。
  int _page = 1;

  /// 当前档案。
  ///
  /// 注：这里持有的是**注入的同一个实例**（不做深拷贝），
  /// 这样外部持有的档案永远是最新的；变更时再通过 [ShopPage.onProfileChanged] 通知一次。
  late PlayerProfile _profile;

  /// 是否用的是本地默认档案（页面需要标明）。
  late bool _isLocalDefault;

  @override
  void initState() {
    super.initState();
    final injected = widget.profile;
    _isLocalDefault = injected == null;
    _profile = injected ?? ProfileStore().profile;
  }

  @override
  void didUpdateWidget(covariant ShopPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final injected = widget.profile;
    if (injected != null && !identical(injected, _profile)) {
      _profile = injected;
      _isLocalDefault = false;
    }
  }

  /// 当前分类下的全部商品。
  List<ShopItem> get _allItems => ShopCatalog.byCategory(_category);

  /// 总页数（至少 1 页）。
  int get _pageCount {
    final n = (_allItems.length / _pageSize).ceil();
    return n < 1 ? 1 : n;
  }

  /// 当前页要显示的商品。
  List<ShopItem> get _visibleItems {
    final items = _allItems;
    final start = (_page - 1) * _pageSize;
    if (start >= items.length) return const <ShopItem>[];
    final end = (start + _pageSize) > items.length
        ? items.length
        : start + _pageSize;
    return items.sublist(start, end);
  }

  // ---------------- 操作 ----------------

  void _selectCategory(ShopCategory? category) {
    setState(() {
      _category = category;
      _page = 1; // 换分类回到第一页
    });
  }

  void _goPage(int page) {
    final next = page.clamp(1, _pageCount);
    if (next == _page) return;
    setState(() => _page = next);
  }

  /// 购买商品。
  void _buy(ShopItem item) {
    final ok = _profile.purchase(item);
    if (!ok) {
      _toast('余额不足，${_shortfallText(item)}', danger: true);
      return;
    }
    setState(() {});
    widget.onProfileChanged?.call(_profile);
    _toast('已购入「${item.name}」');
  }

  /// 装备商品（角色替换 / 服装叠加）。
  void _equip(ShopItem item) {
    final ok = _profile.equip(item);
    if (!ok) {
      _toast('还没有「${item.name}」，先去商城买吧', danger: true);
      return;
    }
    setState(() {});
    widget.onProfileChanged?.call(_profile);
    _toast(item.isCharacter ? '已换装为「${item.name}」' : '已穿戴「${item.name}」');
  }

  /// 还差多少钱（购买失败时给玩家看差额）。
  String _shortfallText(ShopItem item) {
    final coins = _profile.wallet.coins;
    final points = _profile.wallet.points;
    final parts = <String>[];
    if (item.canBuyWithCoins && coins < item.priceCoins) {
      parts.add('${item.priceCoins - coins} 币');
    }
    if (item.canBuyWithPoints && points < item.pricePoints) {
      parts.add('${item.pricePoints - points} 分');
    }
    if (parts.isEmpty) return '钱包余额不足';
    return '还差 ${parts.join(' / ')}';
  }

  /// 当前商品是否买得起（用于价格文字变色）。
  bool _affordable(ShopItem item) {
    final wallet = _profile.wallet;
    if (item.canBuyWithCoins && wallet.coins >= item.priceCoins) return true;
    if (item.canBuyWithPoints && wallet.points >= item.pricePoints) return true;
    return false;
  }

  void _toast(String message, {bool danger = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppTheme.font(
            const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
          ),
        ),
        backgroundColor: danger ? AppTheme.danger : AppTheme.jade,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage(AppTheme.lobbyBgAsset),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
        child: Container(
          // 渐变遮罩，保证文字可读
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.bgDeep.withValues(alpha: 0.82),
                AppTheme.bgDeep.withValues(alpha: 0.45),
                AppTheme.bgDeep.withValues(alpha: 0.92),
              ],
              stops: const [0, 0.45, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _topBar(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Column(
                      children: [
                        Expanded(child: _grid()),
                        const SizedBox(height: 4),
                        _pager(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 16, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              size: 17,
              color: AppTheme.goldLight,
            ),
            visualDensity: VisualDensity.compact,
          ),
          Text(
            '商 城',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.goldLight,
                letterSpacing: 4,
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (_isLocalDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.bgDeep.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(
                  color: AppTheme.goldDim.withValues(alpha: 0.6),
                  width: 1,
                ),
              ),
              child: Text(
                '本地默认档案',
                style: AppTheme.font(
                  const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                ),
              ),
            ),
          const Spacer(),
          // 分类切换（分段控件）：全部 / 服装 / 角色
          // 放在顶栏是为了**省横屏的高度** —— 横屏 780x360 的纵向空间很紧。
          SizedBox(width: 208, child: _categoryBar()),
          const SizedBox(width: 12),
          // 钱包：金币 / 积分（都从档案读）
          _WalletChip(
            icon: Icons.monetization_on_outlined,
            value: '${_profile.wallet.coins}',
            label: '币',
          ),
          const SizedBox(width: 6),
          _WalletChip(
            icon: Icons.star_outline,
            value: '${_profile.wallet.points}',
            label: '分',
          ),
        ],
      ),
    );
  }

  Widget _categoryBar() {
    const labels = <String>['全部', '服装', '角色'];
    final values = <ShopCategory?>[
      null,
      ShopCategory.outfit,
      ShopCategory.character,
    ];
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: _Segment(
              label: labels[i],
              selected: _category == values[i],
              onTap: () => _selectCategory(values[i]),
            ),
          ),
          if (i != labels.length - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }

  Widget _grid() {
    final items = _visibleItems;
    if (items.isEmpty) {
      return Center(
        child: Text(
          '该分类暂时没有商品',
          style: AppTheme.font(
            TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary.withValues(alpha: 0.6),
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // 横屏：宽屏 3 列、窄屏 2 列
        final columns = constraints.maxWidth >= 600 ? 3 : 2;
        final cardWidth = (constraints.maxWidth - (columns - 1) * 7) / columns;
        // 卡片目标高度 ~84：横屏 780x360 下 3 行正好排满一页 8 件
        final aspect = (cardWidth / 84).clamp(1.8, 4.4).toDouble();
        return GridView.builder(
          padding: const EdgeInsets.symmetric(vertical: 2),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 7,
            crossAxisSpacing: 7,
            childAspectRatio: aspect,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) => _itemCard(items[index]),
        );
      },
    );
  }

  Widget _itemCard(ShopItem item) {
    final owned = _profile.owns(item.id);
    final equipped = item.isCharacter
        ? _profile.isEquippedCharacter(item.id)
        : _profile.isEquippedOutfit(item.id);
    final accent = Color(item.rarity.colorValue);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.92,
        shadow: [
          BoxShadow(
            color: AppTheme.bgDeep.withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          _itemAvatar(item),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.font(
                          const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        item.rarity.label,
                        style: AppTheme.font(
                          TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  item.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 9,
                      color: AppTheme.textSecondary.withValues(alpha: 0.85),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                _priceRow(item),
              ],
            ),
          ),
          const SizedBox(width: 5),
          _actionButton(item, owned: owned, equipped: equipped),
        ],
      ),
    );
  }

  /// 商品图标：有素材用素材，没有素材画程序化圆形头像占位。
  Widget _itemAvatar(ShopItem item) {
    final accent = Color(item.rarity.colorValue);
    if (item.hasAsset) {
      // 素材是 256x256 的透明 PNG 半身像，裁成圆形 + 稀有度描边，
      // 和程序化占位头像保持同样的视觉规格。
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppTheme.bgDeep.withValues(alpha: 0.65),
          border: Border.all(color: accent.withValues(alpha: 0.9), width: 1.6),
          boxShadow: [
            BoxShadow(color: accent.withValues(alpha: 0.22), blurRadius: 10),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          item.assetPath,
          fit: BoxFit.cover,
          // 素材缺失时回落程序化占位，不让页面报错
          errorBuilder: (_, __, ___) => _placeholderAvatar(item),
        ),
      );
    }
    return _placeholderAvatar(item);
  }

  /// 程序化头像占位：底色 + 名称首字 + 稀有度描边色。
  Widget _placeholderAvatar(ShopItem item) {
    final accent = Color(item.rarity.colorValue);
    final first = item.name.isEmpty ? '?' : item.name.substring(0, 1);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.bgDeep.withValues(alpha: 0.65),
        border: Border.all(color: accent.withValues(alpha: 0.9), width: 1.6),
        boxShadow: [
          BoxShadow(color: accent.withValues(alpha: 0.22), blurRadius: 10),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        first,
        style: AppTheme.font(
          TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: accent),
        ),
      ),
    );
  }

  Widget _priceRow(ShopItem item) {
    final affordable = _affordable(item);
    final color = affordable ? AppTheme.goldLight : AppTheme.danger;
    final chips = <Widget>[];

    if (item.canBuyWithCoins) {
      chips.add(
        _priceChip(Icons.monetization_on_outlined, '${item.priceCoins}', color),
      );
    }
    if (item.canBuyWithPoints) {
      if (chips.isNotEmpty) chips.add(const SizedBox(width: 6));
      chips.add(_priceChip(Icons.star_outline, '${item.pricePoints}', color));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: chips);
  }

  Widget _priceChip(IconData icon, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: color.withValues(alpha: 0.9)),
        const SizedBox(width: 2),
        Text(
          value,
          style: AppTheme.font(
            TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ),
      ],
    );
  }

  /// 状态按钮：购买 / 装备 / 穿戴 / 装备中 / 穿戴中。
  Widget _actionButton(
    ShopItem item, {
    required bool owned,
    required bool equipped,
  }) {
    String label;
    VoidCallback? onPressed;
    bool filled = true;

    if (!owned) {
      label = '购买';
      onPressed = () => _buy(item);
    } else if (equipped) {
      label = item.isCharacter ? '装备中' : '穿戴中';
      onPressed = null;
      filled = false;
    } else {
      label = item.isCharacter ? '装备' : '穿戴';
      onPressed = () => _equip(item);
    }

    final style = filled
        ? AppTheme.primaryButtonStyle(height: 30, fontSize: 12)
        : AppTheme.secondaryButtonStyle(height: 30, fontSize: 12);

    final textStyle = WidgetStatePropertyAll(
      AppTheme.font(
        const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
    );

    final button = filled
        ? FilledButton(
            onPressed: onPressed,
            style: style.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(64, 30)),
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              textStyle: textStyle,
            ),
            child: Text(label, maxLines: 1),
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: style.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(64, 30)),
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              textStyle: textStyle,
            ),
            child: Text(label, maxLines: 1),
          );

    return SizedBox(width: 64, child: button);
  }

  /// 底部分页控件。
  Widget _pager() {
    final count = _pageCount;
    return Row(
      children: [
        Text(
          '共 ${_allItems.length} 件 · 每页 $_pageSize 件',
          style: AppTheme.font(
            const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
          ),
        ),
        const Spacer(),
        Text(
          '第 $_page / $count 页',
          style: AppTheme.font(
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.goldLight,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          height: 30,
          child: OutlinedButton(
            onPressed: _page > 1 ? () => _goPage(_page - 1) : null,
            style: AppTheme.secondaryButtonStyle(height: 30, fontSize: 12)
                .copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(92, 30)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  // 按钮样式自带 textStyle 会**整体替换**主题字体，
                  // 所以必须显式走 AppTheme.font 补上字体族，否则中文会掉成方块。
                  textStyle: WidgetStatePropertyAll(
                    AppTheme.font(
                      const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            child: const Text('上一页'),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          height: 30,
          child: FilledButton(
            onPressed: _page < count ? () => _goPage(_page + 1) : null,
            style: AppTheme.primaryButtonStyle(height: 30, fontSize: 12)
                .copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(92, 30)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  textStyle: WidgetStatePropertyAll(
                    AppTheme.font(
                      const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            child: const Text('下一页'),
          ),
        ),
      ],
    );
  }
}

/// 钱包小方块（金币 / 积分）。
class _WalletChip extends StatelessWidget {
  const _WalletChip({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.goldDim),
          const SizedBox(width: 4),
          Text(
            value,
            style: AppTheme.font(
              const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
              ),
            ),
          ),
          Text(
            label,
            style: AppTheme.font(
              TextStyle(
                fontSize: 10,
                color: AppTheme.textSecondary.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分段选择器（全部 / 服装 / 角色）。
class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          // 未选中时不铺底色（null = 不填充），选中时是暗金
          color: selected ? AppTheme.gold : null,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: selected
                ? AppTheme.gold
                : AppTheme.goldDim.withValues(alpha: 0.7),
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.font(
            TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? AppTheme.onPrimary : AppTheme.goldLight,
            ),
          ),
        ),
      ),
    );
  }
}

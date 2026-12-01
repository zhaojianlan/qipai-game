import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../theme/app_theme.dart';

/// 头衔页（**只做横屏**）。
///
/// 头衔阶梯参考王者荣耀段位：青铜 → 白银 → 黄金 → 铂金 → 钻石 → 星耀 →
/// 荣耀王者 → 传说王者，共 8 档，按**段位分**自动晋升。
class TitlePage extends StatefulWidget {
  const TitlePage({super.key, this.profile, this.onProfileChanged});

  /// 注入的玩家档案。
  ///
  /// 传 null 时使用 [ProfileStore] 的**本地默认档案**，页面顶部会标明「本地默认档案」。
  final PlayerProfile? profile;

  /// 档案发生变化时回调（例如换了个头衔展示）。
  final void Function(PlayerProfile profile)? onProfileChanged;

  @override
  State<TitlePage> createState() => _TitlePageState();
}

class _TitlePageState extends State<TitlePage> {
  /// 每页显示的档位数。
  static const int _pageSize = 5;

  /// 当前页码（从 1 开始）。
  int _page = 1;

  /// 当前档案。
  ///
  /// 注：持有的是**注入的同一个实例**（不做深拷贝），外部读到的永远是最新的。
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
  void didUpdateWidget(covariant TitlePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final injected = widget.profile;
    if (injected != null && !identical(injected, _profile)) {
      _profile = injected;
      _isLocalDefault = false;
    }
  }

  /// 总页数（至少 1 页）。
  int get _pageCount {
    final n = (TitleLadder.all.length / _pageSize).ceil();
    return n < 1 ? 1 : n;
  }

  /// 当前页要显示的档位。
  List<TitleTier> get _visibleTiers {
    final start = (_page - 1) * _pageSize;
    if (start >= TitleLadder.all.length) return const <TitleTier>[];
    final end = (start + _pageSize) > TitleLadder.all.length
        ? TitleLadder.all.length
        : start + _pageSize;
    return TitleLadder.all.sublist(start, end);
  }

  void _goPage(int page) {
    final next = page.clamp(1, _pageCount);
    if (next == _page) return;
    setState(() => _page = next);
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
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Column(
                      children: [
                        _currentPanel(),
                        const SizedBox(height: 6),
                        Expanded(child: _tierList()),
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
      padding: const EdgeInsets.fromLTRB(6, 2, 16, 4),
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
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
          ),
          Text(
            '头 衔',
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
          Text(
            '段位分 ${_profile.score}',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 当前段位展示 + 距离下一档的进度条。
  Widget _currentPanel() {
    final current = _profile.currentTitle;
    final next = _profile.nextTitle;
    final accent = Color(current.colorValue);

    final double progress;
    final String hint;
    if (next == null) {
      progress = 1;
      hint = '已达最高段位';
    } else {
      final span = next.minScore - current.minScore;
      final done = _profile.score - current.minScore;
      progress = span <= 0 ? 1 : (done / span).clamp(0.0, 1.0).toDouble();
      hint = '距离下一档还差 ${next.minScore - _profile.score} 分';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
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
          _tierBadge(current, size: 32),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: accent,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  current.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '当前 ${_profile.score} 分',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                width: 190,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: accent.withValues(alpha: 0.18),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                hint,
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 10,
                    color: next == null
                        ? AppTheme.goldLight
                        : AppTheme.textSecondary.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 头衔阶梯列表。
  Widget _tierList() {
    final tiers = _visibleTiers;
    final currentId = _profile.currentTitle.id;
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 2),
      itemCount: tiers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final tier = tiers[index];
        return _tierRow(tier, isCurrent: tier.id == currentId);
      },
    );
  }

  Widget _tierRow(TitleTier tier, {required bool isCurrent}) {
    final accent = Color(tier.colorValue);
    final reached = _profile.score >= tier.minScore;

    final String statusText;
    if (isCurrent) {
      statusText = '当前段位';
    } else if (reached) {
      statusText = '已达成';
    } else {
      statusText = '未达成';
    }

    final statusColor = isCurrent
        ? AppTheme.goldLight
        : (reached ? accent : AppTheme.textSecondary.withValues(alpha: 0.6));

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: isCurrent ? 0.62 : 0.42),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isCurrent
              ? AppTheme.gold.withValues(alpha: 0.9)
              : accent.withValues(alpha: reached ? 0.55 : 0.25),
          width: isCurrent ? 1.6 : 1,
        ),
      ),
      child: Row(
        children: [
          _tierBadge(tier, size: 26, dimmed: !reached),
          const SizedBox(width: 8),
          Text(
            tier.name,
            style: AppTheme.font(
              TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: reached ? accent : AppTheme.textSecondary,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 说明与档位名同一行 —— 横屏纵向空间有限，5 档要一屏排下
          Expanded(
            child: Text(
              tier.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.font(
                TextStyle(
                  fontSize: 9,
                  color: AppTheme.textSecondary.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${tier.minScore} 分',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: statusColor.withValues(alpha: 0.7)),
            ),
            child: Text(
              statusText,
              style: AppTheme.font(
                TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 档位徽章（用该档的 ARGB 颜色）。
  Widget _tierBadge(TitleTier tier, {double size = 30, bool dimmed = false}) {
    final accent = Color(tier.colorValue);
    final first = tier.name.isEmpty ? '?' : tier.name.substring(0, 1);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withValues(alpha: dimmed ? 0.16 : 0.26),
        border: Border.all(
          color: accent.withValues(alpha: dimmed ? 0.45 : 0.95),
          width: size >= 34 ? 2 : 1.5,
        ),
        boxShadow: dimmed
            ? null
            : [BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 10)],
      ),
      alignment: Alignment.center,
      child: Text(
        first,
        style: AppTheme.font(
          TextStyle(
            fontSize: size * 0.44,
            fontWeight: FontWeight.w800,
            color: dimmed ? accent.withValues(alpha: 0.6) : accent,
          ),
        ),
      ),
    );
  }

  /// 底部分页控件。
  Widget _pager() {
    final count = _pageCount;
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '第 $_page / $count 页 · 共 ${TitleLadder.all.length} 档',
              style: AppTheme.font(
                const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.goldLight,
                ),
              ),
            ),
          ),
        ),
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
        const SizedBox(width: 8),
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

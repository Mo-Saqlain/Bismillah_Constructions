import 'package:flutter/material.dart';

/// One entry in a tab's Windows-10-style sub-tab strip.
///
/// [builder] receives a `resetSelf` callback: an embedded transaction form
/// calls it (via its `onSaved`) after a successful save so the host swaps in
/// a fresh, blank form instead of the screen trying to pop a route.
class SubScreen {
  const SubScreen(this.icon, this.label, this.builder);
  final IconData icon;
  final String label;
  final Widget Function(VoidCallback resetSelf) builder;
}

/// Hosts a set of screens behind a horizontal sub-tab strip. Clicking a tab
/// swaps the body inline (no route push). Screens are built lazily on first
/// visit and kept alive (state preserved) via an [IndexedStack].
class TabScreenHost extends StatefulWidget {
  const TabScreenHost({
    super.key,
    required this.screens,
    this.initialIndex = 0,
    this.secondary = false,
  });
  final List<SubScreen> screens;
  final int initialIndex;

  /// A host nested inside another host's sub-tab (e.g. Reports → Ledgers).
  /// Its strip is tinted and more compact so the two levels read apart.
  final bool secondary;

  @override
  State<TabScreenHost> createState() => _TabScreenHostState();
}

class _TabScreenHostState extends State<TabScreenHost> {
  late int _selected = widget.initialIndex;
  final Map<int, Widget> _cache = {};

  /// Per-index build generation. Bumping it (via resetSelf) discards the
  /// cached instance and mounts a fresh one — used to reset embedded forms.
  final Map<int, int> _gen = {};

  Widget _build(int i) {
    final gen = _gen[i] ?? 0;
    return KeyedSubtree(
      key: ValueKey('sub_${i}_$gen'),
      child: widget.screens[i].builder(() {
        if (!mounted) return;
        setState(() {
          _gen[i] = gen + 1;
          _cache.remove(i);
        });
      }),
    );
  }

  void _select(int i) {
    if (i == _selected) return;
    setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    // Role-dependent entries (admin-only, always last) can disappear; fall
    // back to the first screen rather than indexing past the end.
    if (_selected >= widget.screens.length) {
      _selected = 0;
      _cache.removeWhere((i, _) => i >= widget.screens.length);
    }
    // Ensure the visible screen is materialised this frame.
    _cache.putIfAbsent(_selected, () => _build(_selected));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SubTabStrip(
          screens: widget.screens,
          selected: _selected,
          onSelect: _select,
          secondary: widget.secondary,
        ),
        Expanded(
          child: IndexedStack(
            index: _selected,
            children: [
              for (var i = 0; i < widget.screens.length; i++)
                _cache[i] ?? const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubTabStrip extends StatelessWidget {
  const _SubTabStrip({
    required this.screens,
    required this.selected,
    required this.onSelect,
    required this.secondary,
  });
  final List<SubScreen> screens;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: secondary
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : Theme.of(context).cardColor,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
      ),
      // Grid, not scroll: every tab gets the same width and wraps onto the
      // next row in aligned columns, so all sub-tabs stay visible.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final padX = secondary ? 12.0 : 14.0;
            final measure = _measureCell(context, padX);
            final avail = constraints.maxWidth;
            final cols = screens.isEmpty
                ? 1
                : (avail / measure).floor().clamp(1, screens.length);
            final rows = (screens.length / cols).ceil();
            // One row keeps its natural uniform width (a classic tab strip);
            // several rows stretch to fill the width so the grid has no
            // ragged right edge. floor() guards against rounding overflow.
            final cellW = rows > 1 ? (avail / cols).floorToDouble() : measure;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var r = 0; r < rows; r++)
                  Row(
                    children: [
                      for (var c = 0; c < cols; c++)
                        SizedBox(
                          width: cellW,
                          child: r * cols + c < screens.length
                              ? _SubTab(
                                  screen: screens[r * cols + c],
                                  selected: r * cols + c == selected,
                                  compact: secondary,
                                  onTap: () => onSelect(r * cols + c),
                                )
                              : null,
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Width of the widest tab (icon + gap + bold label + padding) — the
  /// uniform cell width. Measured in the bold weight the selected tab uses
  /// so selecting never makes a label overflow its cell.
  double _measureCell(BuildContext context, double padX) {
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final sc in screens) {
      final tp = TextPainter(
        text: TextSpan(
          text: sc.label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (tp.width > widest) widest = tp.width;
      tp.dispose();
    }
    return (padX * 2 + 17 + 7 + widest).ceilToDouble() + 2;
  }
}

class _SubTab extends StatelessWidget {
  const _SubTab({
    required this.screen,
    required this.selected,
    required this.compact,
    required this.onTap,
  });
  final SubScreen screen;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: compact ? 8 : 11,
        ),
        decoration: BoxDecoration(
          // Windows-10 "pivot" look: a solid accent underline on the
          // selected tab, flat everywhere else.
          border: Border(
            bottom: BorderSide(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(screen.icon, size: 17, color: fg),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                screen.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

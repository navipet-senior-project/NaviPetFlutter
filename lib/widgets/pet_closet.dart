import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';
import '../screens/pet_pack_reveal.dart' show PetItemArt;
import '../theme/app_theme.dart';
import 'pet_outfit_layers.dart';

const _labels = {
  PetItemCategory.hats: 'Hats',
  PetItemCategory.clothes: 'Clothes',
  PetItemCategory.accessories: 'Accessories',
};

const _slotLabels = {
  PetItemCategory.hats: 'Hat slot, change',
  PetItemCategory.clothes: 'Clothes slot, change',
  PetItemCategory.accessories: 'Accessory slot, change',
};

Color _chipColor(PetRarity rarity) => switch (rarity) {
  PetRarity.common => NaviColors.shallows,
  PetRarity.uncommon => const Color(0xFFBFEBD6),
  PetRarity.rare => const Color(0xFFBCD3F7),
  PetRarity.epic => const Color(0xFFDCCFF7),
  PetRarity.legendary => const Color(0xFFFFE29A),
};

/// The Customize screen body: the pet and category tabs stay put while only
/// the item grid scrolls, so every pick is visible on the pet.
class PetCloset extends StatefulWidget {
  const PetCloset({
    super.key,
    required this.state,
    required this.onEquip,
    required this.onPacks,
    this.banner,
  });

  final PetPackState state;

  /// Null while a request is running.
  final ValueChanged<PetItem>? onEquip;
  final VoidCallback onPacks;
  final Widget? banner;

  @override
  State<PetCloset> createState() => _PetClosetState();
}

class _PetClosetState extends State<PetCloset> {
  PetItemCategory _category = PetItemCategory.hats;

  Iterable<PetItem> _items() sync* {
    final state = widget.state;
    final legacyCap =
        state.owned.contains('grad_cap') &&
        (!state.owned.contains('graduation_cap') ||
            state.equipped[PetItemCategory.hats] == 'grad_cap');
    for (final item in state.catalog.items) {
      if (item.id != 'graduation_cap' || !legacyCap) yield item;
    }
    for (final item in legacyWardrobeItems) {
      if (item.id == 'grad_cap' ? legacyCap : state.owned.contains(item.id)) {
        yield item;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    // Owned items first, so new pack rewards are not buried under locked ones.
    final inCategory = _items().where((item) => item.category == _category);
    final items = [
      ...inCategory.where((item) => state.owned.contains(item.id)),
      ...inCategory.where((item) => !state.owned.contains(item.id)),
    ];
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final sideBySide = height < 360 && constraints.maxWidth >= 480;
        final preview = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _preview(
            sideBySide ? math.max(0, height - 5) : math.min(236, height * .4),
          ),
        );
        final tabs = Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              for (final category in PetItemCategory.values) ...[
                if (category.index > 0) const SizedBox(width: 8),
                Expanded(child: _tab(category)),
              ],
            ],
          ),
        );
        final pinTabs = height >= (sideBySide ? 150 : 240);
        final grid = CustomScrollView(
          key: PageStorageKey(_category),
          slivers: [
            if (!pinTabs) SliverToBoxAdapter(child: tabs),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              sliver: SliverGrid.count(
                crossAxisCount: largeText ? 2 : 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [for (final item in items) _tile(item)],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              sliver: SliverToBoxAdapter(child: _packsLink()),
            ),
          ],
        );
        final browser = Column(
          children: [
            if (pinTabs) tabs,
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  grid,
                  // Floats over the grid so a failed save shows at any scroll.
                  if (widget.banner case final banner?)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: banner,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
        if (sideBySide) {
          return Row(
            children: [
              SizedBox(width: constraints.maxWidth * .38, child: preview),
              Expanded(child: browser),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            preview,
            Expanded(child: browser),
          ],
        );
      },
    );
  }

  Widget _preview(double height) {
    // Short previews tighten the slot column so it is not scaled below 48px.
    final short = height < 190;
    final inset = short ? 4.0 : 8.0;
    final state = widget.state;
    final worn = state.catalog.equippedItems(state.equipped.values).toList();
    return Container(
      key: const ValueKey('closet-preview'),
      height: height,
      margin: const EdgeInsets.only(bottom: 5),
      decoration: Sticker.box(color: NaviColors.shallows, radius: 28),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/navipet_background.png',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Semantics(
                    image: true,
                    label: worn.isEmpty
                        ? 'Your shark'
                        : 'Your shark wearing ${worn.map((i) => i.name).join(', ')}',
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/images/navipet-open.png',
                          excludeFromSemantics: true,
                        ),
                        ...petOutfitLayers(worn),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: inset,
              right: 8,
              bottom: inset,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topRight,
                child: Column(
                  children: [
                    for (final category in PetItemCategory.values)
                      _slot(
                        category,
                        worn.where((i) => i.category == category).firstOrNull,
                        gap: short ? 3 : 8,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slot(
    PetItemCategory category,
    PetItem? worn, {
    required double gap,
  }) => Semantics(
    button: true,
    label: _slotLabels[category],
    excludeSemantics: true,
    onTap: () => setState(() => _category = category),
    child: _Pressable(
      radius: 14,
      onTap: () => setState(() => _category = category),
      child: Container(
        width: 48,
        height: 48,
        margin: EdgeInsets.only(bottom: gap),
        padding: const EdgeInsets.all(5),
        decoration: Sticker.box(color: NaviColors.paper, radius: 14, depth: 3),
        child: worn == null
            ? const Icon(Icons.add_rounded, color: NaviColors.muted)
            : PetItemArt(item: worn),
      ),
    ),
  );

  Widget _tab(PetItemCategory category) {
    final selected = _category == category;
    void select() => setState(() => _category = category);
    return Semantics(
      button: true,
      selected: selected,
      label: _labels[category],
      excludeSemantics: true,
      onTap: select,
      child: _Pressable(
        radius: 18,
        onTap: select,
        child: Container(
          height: 60,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: Sticker.box(
            color: selected ? NaviColors.gold : NaviColors.white,
            radius: 18,
            depth: 4,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size.square(26),
                painter: _TabIcon(category),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_labels[category]!, style: NaviText.display(14)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(PetItem item) {
    final owned = widget.state.owned.contains(item.id);
    final worn = widget.state.equipped[item.category] == item.id;
    final onEquip = widget.onEquip;
    final tap = !owned || onEquip == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            onEquip(item);
          };
    final status = !owned
        ? 'locked, find it by ripping packs'
        : worn
        ? 'wearing, tap to remove'
        : 'owned, tap to wear';
    return Semantics(
      key: ValueKey('closet-item-${item.id}'),
      button: owned,
      selected: worn,
      label: '${item.name}, ${item.rarity.name}, $status',
      excludeSemantics: true,
      onTap: tap,
      child: _Pressable(
        radius: 20,
        onTap: tap,
        child: Container(
          decoration: Sticker.box(
            color: !owned
                ? const Color(0xFFEEF2F8)
                : worn
                ? NaviColors.gold
                : NaviColors.paper,
            radius: 20,
            depth: 4,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Opacity(
                          opacity: owned ? 1 : .5,
                          child: SizedBox.expand(child: PetItemArt(item: item)),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.name,
                          maxLines: 1,
                          style: NaviText.display(13, weight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: Sticker.box(
                            color: _chipColor(item.rarity),
                            radius: 9,
                            depth: 0,
                            borderWidth: 2,
                          ),
                          child: Text(
                            item.rarity.name.toUpperCase(),
                            style: NaviText.display(11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (worn || !owned)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: worn ? NaviColors.kelp : NaviColors.white,
                      border: Border.all(color: NaviColors.ink, width: 2.5),
                    ),
                    child: Icon(
                      worn ? Icons.check_rounded : Icons.lock_outline_rounded,
                      size: 12,
                      color: NaviColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _packsLink() => Semantics(
    button: true,
    child: _Pressable(
      radius: 18,
      onTap: widget.onPacks,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: Sticker.box(color: NaviColors.paper, radius: 18, depth: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.style_rounded, size: 20, color: NaviColors.ink),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Locked items come from ripping packs',
                style: NaviText.display(15, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A tap target that also takes keyboard focus and shows it.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.radius,
    required this.onTap,
    required this.child,
  });

  final double radius;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: widget.onTap,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        border: _focused
            ? Border.all(color: NaviColors.swatchCoral, width: 4)
            : null,
      ),
      child: widget.child,
    ),
  );
}

/// The design's hat, shirt and glasses tab icons, drawn on its 64px grid.
class _TabIcon extends CustomPainter {
  const _TabIcon(this.category);

  final PetItemCategory category;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    final ink = Paint()
      ..color = NaviColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void shape(Path path, Color color) {
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, ink);
    }

    RRect box(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    switch (category) {
      case PetItemCategory.hats:
        shape(
          Path()
            ..moveTo(10, 44)
            ..cubicTo(10, 26, 19, 16, 32, 16)
            ..cubicTo(45, 16, 54, 26, 54, 44)
            ..close(),
          NaviColors.coral,
        );
        shape(Path()..addRRect(box(8, 42, 48, 10, 4)), NaviColors.gold);
        shape(
          Path()..addOval(const Rect.fromLTWH(27, 9, 10, 10)),
          NaviColors.white,
        );
      case PetItemCategory.clothes:
        shape(
          Path()
            ..moveTo(20, 10)
            ..lineTo(8, 20)
            ..lineTo(15, 30)
            ..lineTo(21, 27)
            ..lineTo(21, 54)
            ..lineTo(43, 54)
            ..lineTo(43, 27)
            ..lineTo(49, 30)
            ..lineTo(56, 20)
            ..lineTo(44, 10)
            ..cubicTo(42, 15, 38, 17, 32, 17)
            ..cubicTo(26, 17, 22, 15, 20, 10)
            ..close(),
          NaviColors.coral,
        );
      case PetItemCategory.accessories:
        const lens = Color(0xFF2A3F66);
        shape(Path()..addRRect(box(5, 24, 23, 17, 6)), lens);
        shape(Path()..addRRect(box(36, 24, 23, 17, 6)), lens);
        canvas.drawLine(const Offset(28, 30), const Offset(36, 30), ink);
    }
  }

  @override
  bool shouldRepaint(_TabIcon oldDelegate) => oldDelegate.category != category;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/pet_economy_preview.dart';
import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/pet_gem_store.dart';
import '../widgets/pet_item_image.dart';
import '../widgets/pet_outfit_layers.dart';
import '../widgets/pet_section_navigation.dart';
import '../widgets/sticker.dart';
import 'pet_pack_reveal.dart';

enum PetCollectionPage { store, packs, wardrobe }

/// Rarity-coloured chip with ink outline and ink text.
class _RarityChip extends StatelessWidget {
  const _RarityChip(this.rarity, {this.label});

  final PetRarity rarity;
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: Sticker.box(
      color: rarityGlow(rarity),
      radius: 12,
      depth: 0,
      borderWidth: 2,
    ),
    child: Text(
      label ?? rarity.name.toUpperCase(),
      style: NaviText.display(12, weight: FontWeight.w600),
    ),
  );
}

class PetCollectionScreen extends StatefulWidget {
  const PetCollectionScreen(this.page, {super.key, this.service});

  final PetCollectionPage page;
  final PetPackService? service;

  @override
  State<PetCollectionScreen> createState() => _PetCollectionScreenState();
}

class _PetCollectionScreenState extends State<PetCollectionScreen> {
  late final _service = widget.service ?? HttpPetPackService.current();
  PetPackState? _state;
  PetItemCategory _category = PetItemCategory.hats;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(Future<void> Function(PetPackService) action) async {
    final service = _service;
    if (_busy || service == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(service);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PackProblem
              ? error.message
              : 'Could not reach your collection. Refresh to try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run((service) async {
    final app = context.read<AppState?>();
    final userId = app?.activeUser?.id;
    final revision = app?.petBalanceRevision;
    final state = await service.load();
    if (userId != null) {
      app?.applyPackBalance(userId, state.balance, readRevision: revision);
    }
    if (mounted) setState(() => _state = state);
  });

  Future<void> _buy(int quantity) => _run((service) async {
    final app = context.read<AppState?>();
    final userId = app?.activeUser?.id;
    final state = await service.buy(quantity);
    if (userId != null) app?.applyPackBalance(userId, state.balance);
    if (!mounted) return;
    setState(() => _state = state);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          quantity == 1
              ? '1 pack added to My Packs'
              : '$quantity packs added to My Packs',
        ),
      ),
    );
  });

  Future<void> _open(PetPackState state, int count) => _run((service) async {
    final app = context.read<AppState?>();
    final userId = app?.activeUser?.id;
    final opening = await service.open(count);
    if (userId != null) app?.applyPackBalance(userId, opening.balance);
    if (!mounted) return;
    setState(
      () => _state = PetPackState(
        opening.balance,
        opening.unopened,
        {...state.owned, for (final reward in opening.rewards) reward.item.id},
        state.equipped,
        catalog: opening.catalog ?? state.catalog,
        packPrices: state.packPrices,
      ),
    );
    final images = {
      for (final reward in opening.rewards)
        if (petItemImageProvider(reward.item) case final NetworkImage image)
          image,
    };
    await Future.wait([
      for (final image in images)
        precacheImage(image, context, onError: (_, _) {}),
    ]).timeout(const Duration(seconds: 2), onTimeout: () => []);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PetPackReveal(opening: opening),
      ),
    );
  });

  void _showIndex(PetPackCatalog catalog) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: NaviColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      side: BorderSide(color: NaviColors.ink, width: Sticker.border),
    ),
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Pack Index', style: NaviText.display(26)),
            const SizedBox(height: 4),
            Text(
              'Each pack gives one random item. Chances are per pack.',
              style: NaviText.body(14, weight: FontWeight.w600),
            ),
            for (final tier in catalog.tiers) ...[
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: _RarityChip(
                  tier.rarity,
                  label:
                      '${tier.rarity.name.toUpperCase()} · ${(tier.chance * 100).toStringAsFixed(2)}% · ${tier.duplicateRefund} gems back for duplicates',
                ),
              ),
              for (final item in catalog.items.where(
                (item) => item.rarity == tier.rarity,
              ))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SizedBox.square(
                    dimension: 52,
                    child: PetItemArt(item: item),
                  ),
                  title: Text(item.name, style: NaviText.body(15)),
                ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _packWithIndex(PetPackCatalog catalog) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const SizedBox(width: 48),
      const FinStylePack(),
      StickerIconButton(
        tooltip: 'Pack Index',
        onPressed: () => _showIndex(catalog),
        icon: Icons.menu_book_rounded,
      ),
    ],
  );

  Future<void> _equip(PetItem item, PetPackState state) =>
      _run((service) async {
        final equipped = {...state.equipped};
        final wearing = equipped[item.category] != item.id;
        await service.equip(item, wearing: wearing);
        if (wearing) {
          equipped[item.category] = item.id;
        } else {
          equipped.remove(item.category);
        }
        if (mounted) {
          setState(
            () => _state = PetPackState(
              state.balance,
              state.unopened,
              state.owned,
              equipped,
              catalog: state.catalog,
              packPrices: state.packPrices,
            ),
          );
        }
      });

  void _go(PetSectionTab tab) {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    context.go(petSectionLocation(tab, from));
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final app = context.watch<AppState?>();
    final balance = app != null && app.petLoaded ? app.points : state?.balance;
    final title = switch (widget.page) {
      PetCollectionPage.store => 'Pet Store',
      PetCollectionPage.packs => 'My Packs',
      PetCollectionPage.wardrobe => 'Customize',
    };
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PetSectionHeader(
              title: title,
              trailing: balance == null
                  ? null
                  : Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: StickerPill(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const GemIcon(),
                              const SizedBox(width: 5),
                              Text('$balance gems'),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            if (_busy)
              const LinearProgressIndicator(
                color: NaviColors.gold,
                backgroundColor: NaviColors.shallows,
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                children: [
                  if (_error != null)
                    StickerCard(
                      color: NaviColors.swatchCoral,
                      radius: 16,
                      depth: 3,
                      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_error!, style: NaviText.body(14)),
                        trailing: TextButton(
                          onPressed: _busy ? null : _load,
                          style: TextButton.styleFrom(
                            foregroundColor: NaviColors.ink,
                          ),
                          child: const Text('Refresh'),
                        ),
                      ),
                    ),
                  if (_service == null)
                    Text(
                      'Sign in to access pet packs and outfits.',
                      style: NaviText.body(15),
                    ),
                  if (state != null)
                    ...switch (widget.page) {
                      PetCollectionPage.store => _store(state, balance!),
                      PetCollectionPage.packs => _packs(state),
                      PetCollectionPage.wardrobe => _wardrobe(state),
                    },
                  if (widget.page == PetCollectionPage.store) ...[
                    const SizedBox(height: 16),
                    const SizedBox(height: 4),
                    const PetGemStore(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const NaviBottomNav(active: NaviTab.pets),
    );
  }

  List<Widget> _store(PetPackState state, int balance) => [
    _packWithIndex(state.catalog),
    const SizedBox(height: 20),
    Text('Fin Style Pack', style: NaviText.display(28)),
    Text(
      'One random cosmetic per pack. Duplicates are possible.',
      style: NaviText.body(
        14,
        weight: FontWeight.w600,
        color: NaviColors.muted,
      ),
    ),
    const SizedBox(height: 12),
    if (previewPetEconomy) ...[
      Text(
        'Pack pricing preview · Purchases are disabled in this preview.',
        style: NaviText.body(
          14,
          weight: FontWeight.w600,
          color: NaviColors.muted,
        ),
      ),
      const SizedBox(height: 8),
    ],
    for (final entry in plannedPackPrices.entries)
      _packOffer(entry, state, balance),
    StickerButton.secondary(
      onPressed: _busy ? null : () => _go(PetSectionTab.pack),
      icon: Icons.backpack_rounded,
      label: 'My Packs (${state.unopened})',
      height: 52,
      fontSize: 18,
    ),
  ];

  Widget _packOffer(MapEntry<int, int> offer, PetPackState state, int balance) {
    final quantity = offer.key;
    final cost = previewPetEconomy ? offer.value : state.packPrices[quantity]!;
    return StickerCard(
      radius: 20,
      depth: 4,
      child: Row(
        children: [
          Expanded(
            child: Text(
              quantity == 1 ? '1 pack' : '$quantity packs',
              style: NaviText.display(20),
            ),
          ),
          StickerButton(
            onPressed: previewPetEconomy || _busy || balance < cost
                ? null
                : () => _buy(quantity),
            label: '$cost gems',
            height: 48,
            fontSize: 17,
            radius: 16,
            expand: false,
          ),
        ],
      ),
    );
  }

  List<Widget> _packs(PetPackState state) => [
    _packWithIndex(state.catalog),
    const SizedBox(height: 20),
    Text(
      '${state.unopened} unopened',
      textAlign: TextAlign.center,
      style: NaviText.display(28),
    ),
    const SizedBox(height: 12),
    StickerButton(
      onPressed: _busy || state.unopened == 0 ? null : () => _open(state, 1),
      icon: Icons.auto_awesome_rounded,
      label: 'Open a pack',
    ),
    const SizedBox(height: 8),
    StickerButton.secondary(
      onPressed: _busy || state.unopened == 0
          ? null
          : () => _open(state, math.min(state.unopened, 10)),
      icon: Icons.auto_awesome_motion_rounded,
      label: 'Open max (${math.min(state.unopened, 10)})',
    ),
    const SizedBox(height: 8),
    StickerButton.secondary(
      onPressed: _busy ? null : () => _go(PetSectionTab.shop),
      icon: Icons.storefront_rounded,
      label: 'Visit the store',
      height: 48,
      fontSize: 17,
    ),
    const SizedBox(height: 4),
    StickerButton.secondary(
      onPressed: _busy ? null : () => _go(PetSectionTab.customize),
      icon: Icons.checkroom_rounded,
      label: 'Customize',
      height: 48,
      fontSize: 17,
    ),
  ];

  List<Widget> _wardrobe(PetPackState state) => [
    Container(
      margin: const EdgeInsets.only(bottom: 5),
      clipBehavior: Clip.antiAlias,
      decoration: Sticker.box(color: NaviColors.ink, radius: 28),
      child: SizedBox(
        height: 252,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -1.2),
                  radius: 1.45,
                  colors: [
                    Color(0xFF3F8D9F),
                    Color(0xFF113455),
                    Color(0xFF050F27),
                  ],
                  stops: [0, .42, 1],
                ),
              ),
            ),
            const CustomPaint(painter: _DeepSeaPainter()),
            Center(
              child: SizedBox.square(
                dimension: 208,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/navipet-open.png',
                      excludeFromSemantics: true,
                    ),
                    ...petOutfitLayers(
                      state.catalog.equippedItems(state.equipped.values),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      children: [
        for (final category in PetItemCategory.values)
          Semantics(
            button: true,
            selected: _category == category,
            child: GestureDetector(
              onTap: () => setState(() => _category = category),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                margin: const EdgeInsets.only(bottom: 3),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: Sticker.box(
                  color: _category == category
                      ? NaviColors.gold
                      : NaviColors.white,
                  radius: 22,
                  depth: 3,
                ),
                child: Text(switch (category) {
                  PetItemCategory.hats => 'Hats',
                  PetItemCategory.clothes => 'Clothes',
                  PetItemCategory.accessories => 'Accessories',
                }, style: NaviText.display(16)),
              ),
            ),
          ),
      ],
    ),
    const SizedBox(height: 12),
    for (final item in _wardrobeItems(
      state,
    ).where((item) => item.category == _category))
      StickerCard(
        radius: 20,
        depth: 4,
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            SizedBox.square(dimension: 56, child: PetItemArt(item: item)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: NaviText.display(17)),
                  const SizedBox(height: 3),
                  _RarityChip(item.rarity),
                  const SizedBox(height: 3),
                  Text(
                    !state.owned.contains(item.id)
                        ? 'Find in packs'
                        : state.equipped[item.category] == item.id
                        ? 'Wearing'
                        : 'Owned',
                    style: NaviText.body(
                      13,
                      weight: FontWeight.w600,
                      color: NaviColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (state.owned.contains(item.id))
              StickerButton(
                onPressed: _busy
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        _equip(item, state);
                      },
                label: state.equipped[item.category] == item.id
                    ? 'Remove'
                    : 'Wear',
                height: 44,
                fontSize: 16,
                radius: 16,
                expand: false,
              )
            else
              const Icon(Icons.lock_rounded, color: NaviColors.ink),
          ],
        ),
      ),
  ];

  Iterable<PetItem> _wardrobeItems(PetPackState state) sync* {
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
}

class _DeepSeaPainter extends CustomPainter {
  const _DeepSeaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = const Color(0x168CF2FF);
    for (final (start, end) in [(.30, .03), (.49, .27), (.66, .82)]) {
      canvas.drawPath(
        Path()
          ..moveTo(size.width * start, 0)
          ..lineTo(size.width * (start + .035), 0)
          ..lineTo(size.width * (end + .13), size.height)
          ..lineTo(size.width * end, size.height)
          ..close(),
        light,
      );
    }
    final bubble = Paint()
      ..color = const Color(0x7290DBF3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (x, y, radius) in [
      (.12, .27, 5.0),
      (.17, .49, 3.0),
      (.10, .72, 7.0),
      (.84, .32, 4.0),
      (.91, .50, 6.0),
      (.78, .66, 3.0),
      (.89, .81, 4.0),
    ]) {
      canvas.drawCircle(
        Offset(size.width * x, size.height * y),
        radius,
        bubble,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DeepSeaPainter oldDelegate) => false;
}

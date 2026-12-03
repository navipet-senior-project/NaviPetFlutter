import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';

const _deepBlue = Color(0xFF101C40);
const _gold = Color(0xFFFFDA78);

Color rarityGlow(PetRarity rarity) => switch (rarity) {
  PetRarity.common => Colors.white,
  PetRarity.uncommon => const Color(0xFF62E88B),
  PetRarity.rare => const Color(0xFF55A8FF),
  PetRarity.epic => const Color(0xFFB478FF),
  PetRarity.legendary => const Color(0xFFFFD24A),
};

class FinStylePack extends StatelessWidget {
  const FinStylePack({super.key});

  static const width = 164.0;
  static const height = 246.0;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/csulb-golden-shark-pack.png',
    width: width,
    height: height,
    fit: BoxFit.contain,
    cacheWidth: 640,
    excludeFromSemantics: true,
  );
}

class PetItemArt extends StatelessWidget {
  const PetItemArt({super.key, required this.item});
  final PetItem item;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.contain,
    child: SizedBox.square(
      dimension: 170,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: .16,
            child: Image.asset(
              'assets/images/navipet-open.png',
              excludeFromSemantics: true,
            ),
          ),
          Image.asset(item.asset, excludeFromSemantics: true),
        ],
      ),
    ),
  );
}

class PetPackReveal extends StatefulWidget {
  const PetPackReveal({super.key, required this.opening});
  final PackOpening opening;

  @override
  State<PetPackReveal> createState() => _PetPackRevealState();
}

class _PetPackRevealState extends State<PetPackReveal> {
  int _step = 0;

  void _advance() {
    if (_step == 2) return;
    HapticFeedback.lightImpact();
    setState(() => _step++);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final opening = widget.opening;
    final rarest = opening.rewards.reduce(
      (a, b) => a.item.rarity.index >= b.item.rarity.index ? a : b,
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _deepBlue,
        foregroundColor: Colors.white,
        title: const Text('Fin Style Pack'),
      ),
      backgroundColor: _deepBlue,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: _advance,
                  onHorizontalDragEnd: _step == 0 ? (_) => _advance() : null,
                  child: SizedBox(
                    width: 288,
                    height: 330,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: Duration(
                          milliseconds: reduceMotion ? 0 : 650,
                        ),
                        transitionBuilder: (child, animation) {
                          if (reduceMotion) return child;
                          return AnimatedBuilder(
                            animation: animation,
                            child: child,
                            builder: (_, child) {
                              final progress = Curves.easeOutCubic.transform(
                                animation.value,
                              );
                              if (child?.key == const ValueKey(0)) {
                                return _TornPack(progress: 1 - progress);
                              }
                              return Opacity(
                                opacity: animation.value,
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..setEntry(3, 2, .001)
                                    ..rotateY((1 - progress) * math.pi / 2)
                                    ..translateByDouble(
                                      0,
                                      (1 - progress) * 50,
                                      0,
                                      1,
                                    ),
                                  child: child,
                                ),
                              );
                            },
                          );
                        },
                        child: switch (_step) {
                          0 => Stack(
                            key: const ValueKey(0),
                            alignment: Alignment.center,
                            children: [
                              const FinStylePack(),
                              if (opening.rewards.length > 1)
                                Positioned(
                                  bottom: 24,
                                  right: 24,
                                  child: Chip(
                                    label: Text('×${opening.rewards.length}'),
                                  ),
                                ),
                            ],
                          ),
                          1 => const _RewardCard(key: ValueKey(1)),
                          _ => _RewardCard(
                            key: const ValueKey(2),
                            reward: rarest,
                          ),
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_step == 2)
                  Text(
                    opening.rewards.length == 1
                        ? rarest.duplicate
                              ? 'Already in your wardrobe · +${rarest.refund} gems'
                              : 'Added to your wardrobe'
                        : '${opening.rewards.length} packs opened · ${opening.rarest.name.toUpperCase()} best pull',
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (_step == 2 && opening.rewards.length > 1) ...[
                  const SizedBox(height: 12),
                  for (final reward in opening.rewards)
                    ListTile(
                      dense: true,
                      leading: SizedBox.square(
                        dimension: 42,
                        child: PetItemArt(item: reward.item),
                      ),
                      title: Text(reward.item.name),
                      subtitle: Text(reward.item.rarity.name.toUpperCase()),
                      trailing: reward.duplicate
                          ? Text('+${reward.refund} gems')
                          : const Icon(Icons.check, color: Colors.white),
                      textColor: Colors.white,
                      iconColor: Colors.white,
                    ),
                  if (opening.totalRefund > 0)
                    Text(
                      '${opening.totalRefund} gems refunded for duplicates',
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _step == 2
                      ? () => Navigator.of(context).pop()
                      : _advance,
                  child: Text(switch (_step) {
                    0 => 'Tear open',
                    1 => 'Flip card',
                    _ => 'Done',
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TornPack extends StatelessWidget {
  const _TornPack({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 1 - progress,
    child: SizedBox(
      width: FinStylePack.width,
      height: FinStylePack.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: Offset(0, 62 * progress),
            child: const ClipRect(
              clipper: _PackSection(top: false),
              child: FinStylePack(),
            ),
          ),
          Transform.translate(
            offset: Offset(65 * progress, -83 * progress),
            child: Transform.rotate(
              alignment: Alignment.topCenter,
              angle: .38 * progress,
              child: const ClipRect(
                clipper: _PackSection(top: true),
                child: FinStylePack(),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _PackSection extends CustomClipper<Rect> {
  const _PackSection({required this.top});
  final bool top;

  @override
  Rect getClip(Size size) => top
      ? Rect.fromLTRB(0, 0, size.width, 19)
      : Rect.fromLTRB(0, 19, size.width, size.height);

  @override
  bool shouldReclip(_PackSection oldClipper) => oldClipper.top != top;
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({super.key, this.reward});
  final PackReward? reward;

  @override
  Widget build(BuildContext context) {
    final item = reward?.item;
    final glow = item == null ? _gold : rarityGlow(item.rarity);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 850),
      builder: (context, strength, child) => Container(
        width: 216,
        height: 298,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: glow, width: 4),
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: item == null
                ? const [Color(0xFF46328D), _deepBlue]
                : const [
                    Color(0xFFFFF3CF),
                    Color(0xFFC5F4FA),
                    Color(0xFFE5D6FF),
                  ],
          ),
          boxShadow: [
            BoxShadow(
              color: glow.withValues(alpha: .25 + strength * .5),
              blurRadius: 14 + strength * 26,
              spreadRadius: strength * 7,
            ),
          ],
        ),
        child: child,
      ),
      child: item == null
          ? const Icon(Icons.waves_rounded, size: 90, color: _gold)
          : Column(
              children: [
                const Icon(Icons.auto_awesome, color: _deepBlue, size: 22),
                Expanded(child: PetItemArt(item: item)),
                Text(
                  item.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _deepBlue,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  item.category.name.toUpperCase(),
                  style: const TextStyle(color: _deepBlue, letterSpacing: 2),
                ),
              ],
            ),
    );
  }
}

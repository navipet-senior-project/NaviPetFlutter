import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';

const _deepBlue = Color(0xFF101C40);
const _gold = Color(0xFFFFDA78);

class FinStylePack extends StatelessWidget {
  const FinStylePack({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 178,
    height: 226,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: _gold, width: 2),
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4D35A0), Color(0xFF1C568A), _deepBlue],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55332869),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned(
            top: 24,
            child: Icon(Icons.auto_awesome, color: _gold),
          ),
          Image.asset(
            'assets/images/navipet-open.png',
            width: 132,
            excludeFromSemantics: true,
          ),
          const Positioned(
            bottom: 23,
            child: Text(
              'FIN STYLE',
              style: TextStyle(
                color: _gold,
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
              ),
            ),
          ),
          const Positioned(
            top: 9,
            left: 6,
            right: 6,
            child: Divider(color: _gold, height: 1),
          ),
          const Positioned(
            bottom: 9,
            left: 6,
            right: 6,
            child: Divider(color: _gold, height: 1),
          ),
        ],
      ),
    ),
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
  const PetPackReveal({super.key, required this.reward});
  final PackReward reward;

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
    final reward = widget.reward;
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
                          0 => const FinStylePack(key: ValueKey(0)),
                          1 => const _RewardCard(key: ValueKey(1)),
                          _ => _RewardCard(
                            key: const ValueKey(2),
                            reward: reward,
                          ),
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_step == 2)
                  Text(
                    reward.duplicate
                        ? 'Already in your wardrobe'
                        : 'Added to your wardrobe',
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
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
      width: 178,
      height: 226,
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
      ? Rect.fromLTRB(0, 0, size.width, 32)
      : Rect.fromLTRB(0, 32, size.width, size.height);

  @override
  bool shouldReclip(_PackSection oldClipper) => oldClipper.top != top;
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({super.key, this.reward});
  final PackReward? reward;

  @override
  Widget build(BuildContext context) {
    final item = reward?.item;
    return Container(
      width: 216,
      height: 298,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: _gold, width: 4),
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: item == null
              ? const [Color(0xFF46328D), _deepBlue]
              : const [Color(0xFFFFF3CF), Color(0xFFC5F4FA), Color(0xFFE5D6FF)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x887E73CD), blurRadius: 25)],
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

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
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

enum _RevealPhase { sealed, tearing, arriving, ready, flipping, revealed }

class _PetPackRevealState extends State<PetPackReveal>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);
  late final _rarest = widget.opening.rewards.reduce(
    (a, b) => a.item.rarity.index >= b.item.rarity.index ? a : b,
  );
  _RevealPhase _phase = _RevealPhase.sealed;
  bool _draggingFromLeft = false;

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _startDrag(DragStartDetails details) {
    _draggingFromLeft = details.localPosition.dx < FinStylePack.width * .45;
    if (_draggingFromLeft) {
      _motion.stop();
      _motion.value = 0;
    }
  }

  void _updateDrag(DragUpdateDetails details) {
    if (!_draggingFromLeft) return;
    _motion.value = (_motion.value + details.delta.dx / FinStylePack.width)
        .clamp(0.0, 1.0);
  }

  void _endDrag() {
    final completed = _draggingFromLeft && _motion.value >= .72;
    _draggingFromLeft = false;
    if (completed) {
      _tear();
    } else if (_motion.value > 0) {
      _motion.animateTo(
        0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _tear() async {
    if (_phase != _RevealPhase.sealed) return;
    _draggingFromLeft = false;
    HapticFeedback.lightImpact();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _phase = _RevealPhase.ready);
      return;
    }
    setState(() => _phase = _RevealPhase.tearing);
    try {
      await _motion
          .animateTo(
            1,
            duration: Duration(
              milliseconds: (200 + 250 * (1 - _motion.value)).round(),
            ),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
      if (!mounted) return;
      _motion.value = 0;
      setState(() => _phase = _RevealPhase.arriving);
      await _motion
          .animateTo(1, duration: const Duration(milliseconds: 760))
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) setState(() => _phase = _RevealPhase.ready);
  }

  Future<void> _flip() async {
    if (_phase != _RevealPhase.ready) return;
    HapticFeedback.lightImpact();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _phase = _RevealPhase.revealed);
      return;
    }
    _motion.value = 0;
    setState(() => _phase = _RevealPhase.flipping);
    try {
      await _motion
          .animateTo(1, duration: const Duration(milliseconds: 980))
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) setState(() => _phase = _RevealPhase.revealed);
  }

  @override
  Widget build(BuildContext context) {
    final opening = widget.opening;
    final rarest = _rarest;
    final glow = rarityGlow(rarest.item.rarity);
    final revealed = _phase == _RevealPhase.revealed;
    final sealed = _phase == _RevealPhase.sealed;
    final ready = _phase == _RevealPhase.ready;
    final packVisible = sealed || _phase == _RevealPhase.tearing;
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
                SizedBox(
                  width: 352,
                  height: 348,
                  child: Center(
                    child: packVisible
                        ? GestureDetector(
                            key: const ValueKey('pack-tear-swipe'),
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onHorizontalDragStart: sealed ? _startDrag : null,
                            onHorizontalDragUpdate: sealed ? _updateDrag : null,
                            onHorizontalDragEnd: sealed
                                ? (_) => _endDrag()
                                : null,
                            onHorizontalDragCancel: sealed ? _cancelDrag : null,
                            child: AnimatedBuilder(
                              animation: _motion,
                              builder: (_, _) => _TornPack(
                                progress: _motion.value,
                                releasing: !sealed,
                                quantity: opening.rewards.length,
                              ),
                            ),
                          )
                        : GestureDetector(
                            onTap: ready ? _flip : null,
                            child: _CardReveal(
                              motion: _motion,
                              phase: _phase,
                              reward: rarest,
                              glow: glow,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                if (sealed)
                  const Text(
                    'Swipe left to right to tear the pack',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white),
                  ),
                if (revealed)
                  Text(
                    opening.rewards.length == 1
                        ? rarest.duplicate
                              ? 'Already in your wardrobe · +${rarest.refund} gems'
                              : 'Added to your wardrobe'
                        : '${opening.rewards.length} packs opened · ${rarest.item.rarity.name.toUpperCase()} best pull',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: glow, fontWeight: FontWeight.bold),
                  ),
                if (revealed && opening.rewards.length > 1) ...[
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
                  onPressed: switch (_phase) {
                    _RevealPhase.sealed => _tear,
                    _RevealPhase.ready => _flip,
                    _RevealPhase.revealed => () => Navigator.of(context).pop(),
                    _ => null,
                  },
                  child: Text(switch (_phase) {
                    _RevealPhase.sealed => 'Tear open',
                    _RevealPhase.tearing ||
                    _RevealPhase.arriving => 'Opening pack…',
                    _RevealPhase.ready => 'Flip card',
                    _RevealPhase.flipping => 'Revealing…',
                    _RevealPhase.revealed => 'Done',
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _cancelDrag() {
    _draggingFromLeft = false;
    _endDrag();
  }
}

class _CardReveal extends StatelessWidget {
  const _CardReveal({
    required this.motion,
    required this.phase,
    required this.reward,
    required this.glow,
  });

  final Animation<double> motion;
  final _RevealPhase phase;
  final PackReward reward;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    final back = _RewardCard(glow: glow);
    final face = _RewardCard(glow: glow, reward: reward);
    return AnimatedBuilder(
      animation: motion,
      builder: (_, _) {
        final arriving = phase == _RevealPhase.arriving;
        final flipping = phase == _RevealPhase.flipping;
        final spinning = arriving || flipping;
        final progress = spinning ? motion.value : 0.0;
        final angle = arriving
            ? (Curves.easeOutCubic.transform(progress) - 1) * math.pi * 2
            : Curves.easeInOutCubic.transform(progress) * math.pi * 3;
        // Keep the reward hidden until the last turn, then present it upright.
        final showFace =
            phase == _RevealPhase.revealed || angle >= math.pi * 2.5;
        final rotation = showFace && flipping ? angle - math.pi * 3 : angle;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _RarityLight(
                  glow,
                  progress: progress,
                  bright: spinning,
                ),
              ),
            ),
            Center(
              child: Transform.translate(
                offset: Offset(
                  0,
                  arriving
                      ? 42 * (1 - Curves.easeOutCubic.transform(progress))
                      : 0,
                ),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0015)
                    ..rotateY(rotation)
                    ..rotateZ(
                      spinning ? math.sin(progress * math.pi * 2) * .09 : 0,
                    ),
                  child: showFace ? face : back,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RarityLight extends CustomPainter {
  const _RarityLight(
    this.color, {
    required this.progress,
    required this.bright,
  });

  final Color color;
  final double progress;
  final bool bright;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * .58;
    final pulse = bright ? math.sin(progress * math.pi) : 0.0;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(1, 1.12);
    final bounds = Rect.fromCircle(center: Offset.zero, radius: radius);
    final falloff = RadialGradient(
      colors: [
        color.withValues(alpha: .75 + pulse * .2),
        color.withValues(alpha: .29 + pulse * .32),
        color.withValues(alpha: .08 + pulse * .08),
        color.withValues(alpha: 0),
      ],
      stops: const [0, .47, .76, 1],
    );
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()..shader = falloff.createShader(bounds),
    );

    final streaks = Path();
    for (var i = 0; i < 32; i++) {
      final direction = i * math.pi * 2 / 32 + progress * .33;
      final reach = radius * (.58 + .42 * ((i * 17) % 29) / 28);
      final halfWidth = .009 + .044 * ((i * 11) % 23) / 22;
      streaks
        ..moveTo(0, 0)
        ..lineTo(
          math.cos(direction - halfWidth) * reach,
          math.sin(direction - halfWidth) * reach,
        )
        ..lineTo(
          math.cos(direction + halfWidth) * reach,
          math.sin(direction + halfWidth) * reach,
        )
        ..close();
    }
    final rayFade = RadialGradient(
      colors: [
        color.withValues(alpha: .42 + pulse * .35),
        color.withValues(alpha: .21 + pulse * .30),
        color.withValues(alpha: 0),
      ],
      stops: const [0, .55, 1],
    );
    canvas.drawPath(streaks, Paint()..shader = rayFade.createShader(bounds));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RarityLight oldDelegate) =>
      color != oldDelegate.color ||
      progress != oldDelegate.progress ||
      bright != oldDelegate.bright;
}

class _TornPack extends StatelessWidget {
  const _TornPack({
    required this.progress,
    required this.releasing,
    required this.quantity,
  });

  final double progress;
  final bool releasing;
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final lift = progress * (releasing ? 1 : .35);
    final fade = releasing ? 1 - math.pow(progress, 3).toDouble() : 1.0;
    return Opacity(
      opacity: fade,
      child: SizedBox(
        width: FinStylePack.width,
        height: FinStylePack.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(0, releasing ? 58 * progress : 0),
              child: const ClipPath(
                clipper: _PackSection(top: false),
                child: FinStylePack(),
              ),
            ),
            Transform.translate(
              offset: Offset(60 * lift, -78 * lift),
              child: Transform.rotate(
                alignment: Alignment.topRight,
                angle: .48 * lift,
                child: const ClipPath(
                  clipper: _PackSection(top: true),
                  child: FinStylePack(),
                ),
              ),
            ),
            IgnorePointer(
              child: CustomPaint(
                size: const Size(FinStylePack.width, FinStylePack.height),
                painter: _TearLine(progress),
              ),
            ),
            if (quantity > 1)
              Positioned(
                bottom: 8,
                right: 4,
                child: Chip(label: Text('×$quantity')),
              ),
          ],
        ),
      ),
    );
  }
}

Path _packSeam(Size size) {
  final seam = Path()..moveTo(0, size.height * .09);
  for (var i = 1; i <= 24; i++) {
    seam.lineTo(
      size.width * i / 24,
      size.height * .09 + (i.isEven ? 0 : 2.5 + i % 3),
    );
  }
  return seam;
}

class _PackSection extends CustomClipper<Path> {
  const _PackSection({required this.top});
  final bool top;

  @override
  Path getClip(Size size) {
    final edge = top ? 0.0 : size.height;
    return _packSeam(size)
      ..lineTo(size.width, edge)
      ..lineTo(0, edge)
      ..close();
  }

  @override
  bool shouldReclip(_PackSection oldClipper) => oldClipper.top != top;
}

class _TearLine extends CustomPainter {
  const _TearLine(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final seam = _packSeam(size).computeMetrics().single;
    if (progress == 0) {
      final guide = Paint()
        ..color = Colors.white.withValues(alpha: .65)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      for (var distance = 12.0; distance < seam.length - 12; distance += 9) {
        canvas.drawPath(seam.extractPath(distance, distance + 4), guide);
      }
      return;
    }

    final end = seam.length * progress;
    final edge = seam.extractPath(0, end);
    canvas.drawPath(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .9),
    );
    final tip = seam.getTangentForOffset(end);
    if (tip != null) {
      canvas.drawCircle(tip.position, 4, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_TearLine oldDelegate) => progress != oldDelegate.progress;
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({required this.glow, this.reward});
  final Color glow;
  final PackReward? reward;

  @override
  Widget build(BuildContext context) {
    final item = reward?.item;
    return Container(
      key: const ValueKey('pack-reward-card'),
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
              ? [
                  Color.alphaBlend(glow.withValues(alpha: .23), _deepBlue),
                  _deepBlue,
                ]
              : const [Color(0xFFFFF3CF), Color(0xFFC5F4FA), Color(0xFFE5D6FF)],
        ),
        boxShadow: [
          BoxShadow(color: glow.withValues(alpha: .35), blurRadius: 25),
        ],
      ),
      child: item == null
          ? Icon(Icons.waves_rounded, size: 90, color: glow)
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

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';
import '../theme/app_theme.dart';
import '../widgets/sticker.dart';

const _backBorder = Color(0xB3FFFFFF);

Color rarityGlow(PetRarity rarity) => switch (rarity) {
  PetRarity.common => NaviColors.white,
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

enum _RevealPhase { sealed, tearing, ready, flipping, revealed }

class _PetPackRevealState extends State<PetPackReveal>
    with TickerProviderStateMixin {
  // Flip timeline (ms): others flip one by one, the rarest waits face-down.
  static const _stagger = 170;
  static const _flipMs = 360;
  static const _hold = 450;
  static const _rarestMs = 500;

  late final _motion = AnimationController(vsync: this); // drag progress
  late final _exit = AnimationController(vsync: this); // tear exit + arrival
  late final _seq = AnimationController(vsync: this); // flip timeline
  late final _rewards = widget.opening.rewards;
  late final _rarest = _rewards.reduce(
    (a, b) => a.item.rarity.index >= b.item.rarity.index ? a : b,
  );
  late final _rarestIndex = _rewards.indexOf(_rarest);
  _RevealPhase _phase = _RevealPhase.sealed;
  bool _draggingFromLeft = false;
  bool _heavyFired = false;

  int get _rarestStart =>
      (_rewards.length > 1 ? (_rewards.length - 2) * _stagger + _flipMs : 0) +
      _hold;
  int get _total => _rarestStart + _rarestMs + 150;
  bool get _big => _rarest.item.rarity.index >= PetRarity.epic.index;

  @override
  void initState() {
    super.initState();
    _seq.addListener(_heavyOnRarest);
    // The purchase snackbar must not sit on top of the tear screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  void _heavyOnRarest() {
    if (_seq.value * _total >= _rarestStart + _rarestMs * .5) _fireHeavy();
  }

  /// Heavy haptic once per opening for an epic/legendary reveal, whichever
  /// path reveals it (timeline, Skip, or reduced motion).
  void _fireHeavy() {
    if (_heavyFired || !_big) return;
    _heavyFired = true;
    HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    _motion.dispose();
    _exit.dispose();
    _seq.dispose();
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

  void _cancelDrag() {
    _draggingFromLeft = false;
    _endDrag();
  }

  Future<void> _tear() async {
    if (_phase != _RevealPhase.sealed) return;
    _draggingFromLeft = false;
    HapticFeedback.lightImpact();
    if (MediaQuery.disableAnimationsOf(context)) {
      _exit.value = 1;
      setState(() => _phase = _RevealPhase.ready);
      return;
    }
    setState(() => _phase = _RevealPhase.tearing);
    try {
      // One continuous exit: strip flies off, pack slides away, card rises.
      await _exit
          .animateTo(1, duration: const Duration(milliseconds: 640))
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
      _fireHeavy();
      setState(() => _phase = _RevealPhase.revealed);
      return;
    }
    _seq.duration = Duration(milliseconds: _total);
    setState(() => _phase = _RevealPhase.flipping);
    try {
      await _seq.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) setState(() => _phase = _RevealPhase.revealed);
  }

  void _skip() {
    _seq.stop();
    _fireHeavy();
    setState(() => _phase = _RevealPhase.revealed);
  }

  double _ms() => switch (_phase) {
    _RevealPhase.revealed => double.infinity,
    _RevealPhase.flipping => _seq.value * _total,
    _ => 0,
  };

  double _cellT(int i, double ms) {
    final t = i == _rarestIndex
        ? (ms - _rarestStart) / _rarestMs
        : (ms - (i < _rarestIndex ? i : i - 1) * _stagger) / _flipMs;
    return Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
  }

  Widget _cell(int i, double ms, {double? width}) {
    final reward = _rewards[i];
    final t = _cellT(i, ms);
    final face = t > .5;
    final rarest = i == _rarestIndex;
    final holding = rarest && ms > _rarestStart - _hold && ms < _rarestStart;
    final wiggle = holding ? math.sin(ms * .045) * .05 : 0.0;
    final scale = holding
        ? 1 + .05 * math.sin((ms - (_rarestStart - _hold)) / _hold * math.pi)
        : 1.0;
    final card = Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .0015)
        ..rotateY(t * math.pi)
        ..rotateZ(wiggle)
        ..scaleByDouble(scale, scale, 1, 1),
      child: face
          ? Transform(
              alignment: Alignment.center,
              transform: Matrix4.rotationY(math.pi),
              child: _RewardCard(
                cardKey: rarest ? const ValueKey('pack-reward-card') : null,
                reward: reward,
              ),
            )
          : _RewardCard(
              cardKey: rarest ? const ValueKey('pack-reward-card') : null,
            ),
    );
    if (width == null) return card;
    return SizedBox(
      width: width,
      height: width * _RewardCard.height / _RewardCard.width,
      child: FittedBox(child: card),
    );
  }

  Widget _content() => AnimatedBuilder(
    animation: _seq,
    builder: (context, _) {
      final ms = _ms();
      final revealed = _phase == _RevealPhase.revealed;
      final multi = _rewards.length > 1;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!multi)
            _cell(0, ms)
          else
            LayoutBuilder(
              builder: (_, c) {
                final cols = _rewards.length <= 4
                    ? _rewards.length
                    : (_rewards.length <= 6 ? 3 : 5);
                final w = math.min(104.0, (c.maxWidth - (cols - 1) * 8) / cols);
                return Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _rewards.length; i++)
                      _cell(i, ms, width: w),
                  ],
                );
              },
            ),
          if (revealed) ...[const SizedBox(height: 18), _summary()],
        ],
      );
    },
  );

  Widget _summary() {
    final opening = widget.opening;
    final n = _rewards.length;
    final dupes = _rewards.where((r) => r.duplicate).length;
    final refund = opening.totalRefund;
    final String title;
    final String line;
    if (n == 1) {
      title = _rarest.duplicate
          ? 'Already in your wardrobe'
          : 'New for your wardrobe';
      line = _rarest.duplicate
          ? '+${_rarest.refund} gems'
          : 'Added to your wardrobe';
    } else {
      title =
          '$n packs opened · ${_rarest.item.rarity.name.toUpperCase()} best pull';
      line = dupes == 0
          ? '$n new'
          : '${n - dupes} new · $dupes ${dupes == 1 ? 'duplicate' : 'duplicates'}'
                ' → +$refund gems';
    }
    return StickerCard(
      radius: 22,
      depth: 5,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, textAlign: TextAlign.center, style: NaviText.display(18)),
          const SizedBox(height: 4),
          Text(
            line,
            textAlign: TextAlign.center,
            style: NaviText.body(16, weight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _glow() => IgnorePointer(
    child: AnimatedBuilder(
      animation: Listenable.merge([_seq, _exit]),
      builder: (_, _) {
        if (_phase == _RevealPhase.sealed) return const SizedBox.shrink();
        final shown = _cellT(_rarestIndex, _ms()) > .5;
        return Opacity(
          opacity: (shown ? 1.0 : .3) * _exit.value,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _RarityLight(
                shown ? rarityGlow(_rarest.item.rarity) : Colors.white,
                progress: _seq.value,
                bright: _phase == _RevealPhase.flipping,
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _flash() => IgnorePointer(
    child: AnimatedBuilder(
      animation: _seq,
      builder: (_, _) {
        final peak = _rarestStart + _rarestMs * .5;
        final v = _phase == _RevealPhase.flipping
            ? 1 - ((_seq.value * _total - peak).abs() / 200).clamp(0.0, 1.0)
            : 0.0;
        return ColoredBox(
          color: Colors.white.withValues(alpha: v * (_big ? .9 : .35)),
          child: const SizedBox.expand(),
        );
      },
    ),
  );

  Widget _pack(bool sealed) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      GestureDetector(
        key: const ValueKey('pack-tear-swipe'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: sealed ? _startDrag : null,
        onHorizontalDragUpdate: sealed ? _updateDrag : null,
        onHorizontalDragEnd: sealed ? (_) => _endDrag() : null,
        onHorizontalDragCancel: sealed ? _cancelDrag : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_motion, _exit]),
          builder: (_, _) => _TornPack(
            drag: _motion.value,
            exit: sealed ? null : _exit.value,
            quantity: _rewards.length,
          ),
        ),
      ),
      const SizedBox(height: 22),
      Opacity(
        opacity: sealed ? 1 : 0,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.swipe_rounded, color: NaviColors.paper, size: 24),
            const SizedBox(width: 8),
            Text(
              'Swipe to tear',
              style: NaviText.display(
                18,
                weight: FontWeight.w600,
                color: NaviColors.paper,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final sealed = _phase == _RevealPhase.sealed;
    final tearing = _phase == _RevealPhase.tearing;
    final ready = _phase == _RevealPhase.ready;
    final multi = _rewards.length > 1;
    final skipping = multi && _phase == _RevealPhase.flipping;
    return Scaffold(
      backgroundColor: NaviColors.ink,
      appBar: AppBar(
        backgroundColor: NaviColors.ink,
        foregroundColor: NaviColors.paper,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Fin Style Pack',
          style: NaviText.display(18, color: NaviColors.paper),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _glow()),
                  if (!sealed)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: ready ? _flip : null,
                        child: AnimatedBuilder(
                          animation: _exit,
                          builder: (_, child) {
                            final e = Curves.easeOutCubic.transform(
                              const Interval(.2, .9).transform(_exit.value),
                            );
                            return Opacity(
                              opacity: e,
                              child: Transform.translate(
                                offset: Offset(0, 90 * (1 - e)),
                                child: Transform.scale(
                                  scale: .85 + .15 * e,
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: LayoutBuilder(
                            builder: (_, c) => SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: c.maxHeight - 24,
                                ),
                                child: Center(child: _content()),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (sealed || tearing) Center(child: _pack(sealed)),
                  Positioned.fill(child: _flash()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: skipping
                  ? StickerButton.secondary(label: 'Skip', onPressed: _skip)
                  : StickerButton(
                      label: switch (_phase) {
                        _RevealPhase.sealed => 'Tear open',
                        _RevealPhase.tearing => 'Opening pack…',
                        _RevealPhase.ready => 'Flip card',
                        _RevealPhase.flipping => 'Revealing…',
                        _RevealPhase.revealed => 'Done',
                      },
                      onPressed: switch (_phase) {
                        _RevealPhase.sealed => _tear,
                        _RevealPhase.ready => _flip,
                        _RevealPhase.revealed => () => Navigator.of(
                          context,
                        ).pop(),
                        _ => null,
                      },
                    ),
            ),
          ],
        ),
      ),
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
    required this.drag,
    required this.exit,
    required this.quantity,
  });

  final double drag;
  final double? exit; // null while sealed, else 0..1 exit progress
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final e = Curves.easeInCubic.transform(exit ?? 0);
    final lift = drag * .35;
    final tear = exit == null ? drag : drag + (1 - drag) * math.min(1, e * 5);
    final strip = Offset(60 * lift + 200 * e, -78 * lift - 150 * e);
    return SizedBox(
      width: FinStylePack.width,
      height: FinStylePack.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: 1 - e,
            child: Transform.translate(
              offset: Offset(0, 240 * e),
              child: const ClipPath(
                clipper: _PackSection(top: false),
                child: FinStylePack(),
              ),
            ),
          ),
          Opacity(
            opacity: (1 - e * 1.3).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: strip,
              child: Transform.rotate(
                alignment: Alignment.topRight,
                angle: .48 * lift + 1.1 * e,
                child: const ClipPath(
                  clipper: _PackSection(top: true),
                  child: FinStylePack(),
                ),
              ),
            ),
          ),
          Opacity(
            opacity: 1 - e,
            child: IgnorePointer(
              child: CustomPaint(
                size: const Size(FinStylePack.width, FinStylePack.height),
                painter: _TearLine(tear),
              ),
            ),
          ),
          if (quantity > 1)
            Positioned(
              right: -10,
              top: 78,
              child: Opacity(
                opacity: 1 - e,
                child: Transform.rotate(
                  angle: .14,
                  child: Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: Sticker.box(
                      color: NaviColors.gold,
                      radius: 26,
                      depth: 4,
                    ),
                    child: Text('×$quantity', style: NaviText.display(20)),
                  ),
                ),
              ),
            ),
        ],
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
  const _RewardCard({this.cardKey, this.reward});
  final PackReward? reward; // null = face-down
  /// Keys the outlined face so tests can read its border; one key, one element.
  final Key? cardKey;

  static const width = 216.0;
  static const height = 298.0;

  @override
  Widget build(BuildContext context) {
    final reward = this.reward;
    final item = reward?.item;
    // Face-down cards glow neutral white so the rarity is not spoiled.
    final rarity = item == null ? _backBorder : rarityGlow(item.rarity);
    return Container(
      width: width,
      height: height,
      decoration: Sticker.box(color: NaviColors.ink, radius: 26, depth: 5),
      child: Container(
        key: cardKey,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: rarity, width: 4),
          borderRadius: BorderRadius.circular(22),
          gradient: item == null
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF2F5099),
                    Color(0xFF15295F),
                    Color(0xFF0E1B42),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFEAF7FF), Color(0xFFF3ECFF)],
                ),
          boxShadow: [
            BoxShadow(
              color: (item == null ? Colors.white : rarity).withValues(
                alpha: .35,
              ),
              blurRadius: 25,
            ),
          ],
        ),
        child: item == null
            ? const Center(
                child: Icon(Icons.waves_rounded, size: 80, color: Colors.white),
              )
            : Stack(
                children: [
                  Column(
                    children: [
                      Expanded(child: PetItemArt(item: item)),
                      Text(
                        item.name,
                        textAlign: TextAlign.center,
                        style: NaviText.display(22, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: rarity,
                          border: Border.all(color: NaviColors.ink, width: 2),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          item.rarity.name.toUpperCase(),
                          style: NaviText.display(13),
                        ),
                      ),
                    ],
                  ),
                  if (reward!.duplicate)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 96,
                      child: Transform.rotate(
                        angle: -.2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: NaviColors.paper.withValues(alpha: .95),
                            border: Border.all(
                              color: NaviColors.danger,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'ALREADY OWNED',
                                style: NaviText.display(
                                  17,
                                  color: NaviColors.danger,
                                ),
                              ),
                              Text(
                                '+${reward.refund} gems',
                                style: NaviText.display(16),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

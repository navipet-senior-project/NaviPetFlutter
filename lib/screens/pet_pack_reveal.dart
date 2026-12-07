import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pet_item_image.dart';
import '../widgets/sticker.dart';

part 'pet_pack_effects.dart';

const _revealBackground = Color(0xFF0F1B3D);
const _backBorder = Color(0xB3FFFFFF);
const _summaryMuted = Color(0xFF6B7A90);
const _summaryGreen = Color(0xFF1E9E55);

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
  static const height = 205.0;

  @override
  Widget build(BuildContext context) => Image.asset(
    _sealedPack,
    width: width,
    height: height,
    fit: BoxFit.contain,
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
          PetItemImage(item: item),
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

class _PetPackRevealState extends State<PetPackReveal>
    with TickerProviderStateMixin {
  late final _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1395),
  );
  late final _motion = AnimationController(vsync: this);
  late final _timeline = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _multi
          ? 12000
          : _duplicate
          ? 8000
          : 9000,
    ),
  )..addListener(_heavyOnRarest);
  late final _seam = _packSeam(
    Size(_packWidth, _packWidth * 1.25),
  ).computeMetrics().single;

  late final _rewards = widget.opening.rewards;
  late final _rarest = _rewards.reduce(
    (a, b) => a.item.rarity.index >= b.item.rarity.index ? a : b,
  );
  late final _rarestIndex = _rewards.indexOf(_rarest);
  late final _dupes = [
    for (var i = 0; i < _rewards.length; i++)
      if (_rewards[i].duplicate) i,
  ];

  bool _opened = false;
  bool _draggingFromLeft = false;
  bool _heavyFired = false;
  bool _preloaded = false;

  bool get _multi => _rewards.length > 1;
  bool get _duplicate => !_multi && _rarest.duplicate;
  bool get _big => _rarest.item.rarity.index >= PetRarity.epic.index;
  double get _ripStart => _multi
      ? 11.7
      : _duplicate
      ? 11
      : 15.5;
  double get _ripEnd => _multi
      ? 16.7
      : _duplicate
      ? 17
      : 21;
  double get _dropStart => _multi || _duplicate ? _ripEnd : 22;
  double get _dropEnd => _multi
      ? 22
      : _duplicate
      ? 24
      : 29;
  double get _flipStart => _multi
      ? 62.5
      : _duplicate
      ? 38
      : 51.5;
  double get _flipEnd => _multi
      ? 64.5
      : _duplicate
      ? 41
      : 54;
  double get _done => _multi
      ? 92
      : _duplicate
      ? 75
      : 96;

  Offset get _hero => _multi
      ? const Offset(195, 400)
      : _duplicate
      ? const Offset(195, 296)
      : const Offset(195, 377);
  static const _gemTarget = Offset(282, 33);

  @override
  void initState() {
    super.initState();
    // The purchase snackbar must not sit on top of the tear screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_preloaded) {
      _preloaded = true;
      for (final asset in {
        _sealedPack,
        _bodyPack,
        _stripPack,
        'assets/images/navipet-open.png',
        for (final reward in _rewards) ?reward.item.asset,
      }) {
        precacheImage(AssetImage(asset), context);
      }
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _opened = true;
      _idle.stop();
      _motion.stop();
      _timeline.stop();
      _timeline.value = _done / 100;
    } else if (!_opened &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      if (!_idle.isAnimating) _idle.repeat();
    } else {
      _idle.stop();
    }
  }

  void _heavyOnRarest() {
    if (_timeline.value * 100 >= (_flipStart + _flipEnd) / 2) _fireHeavy();
  }

  void _fireHeavy() {
    if (_heavyFired || !_big) return;
    _heavyFired = true;
    HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    _idle.dispose();
    _motion.dispose();
    _timeline.dispose();
    super.dispose();
  }

  double get _packWidth => _duplicate ? 190 : 220;

  double get _dragProgress {
    final seamWidth = _seamPoints.last.dx - _seamPoints.first.dx;
    return (_motion.value / seamWidth).clamp(0, 1);
  }

  void _startDrag(DragStartDetails details) {
    _draggingFromLeft = details.localPosition.dx < _packWidth * .45;
    if (_draggingFromLeft) {
      _idle.stop();
      _motion.stop();
    }
  }

  void _updateDrag(DragUpdateDetails details) {
    if (!_draggingFromLeft) return;
    _motion.value = (_motion.value + details.delta.dx / _packWidth).clamp(0, 1);
  }

  void _endDrag() {
    final completed = _draggingFromLeft && _motion.value >= .72;
    _draggingFromLeft = false;
    if (completed) {
      _tear();
    } else {
      if (!_opened && !_idle.isAnimating) _idle.repeat();
      if (_motion.value > 0) {
        _motion.animateBack(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
        );
      }
    }
  }

  void _cancelDrag() {
    _draggingFromLeft = false;
    _endDrag();
  }

  void _tear() {
    if (_opened) return;
    _draggingFromLeft = false;
    _idle.stop();
    _motion.stop();
    HapticFeedback.lightImpact();
    setState(() => _opened = true);
    _timeline.value = ui.lerpDouble(_ripStart, _ripEnd, _dragProgress)! / 100;
    _timeline.animateTo(_done / 100);
  }

  void _skip() {
    _timeline.stop();
    _timeline.value = _done / 100;
  }

  Offset _fanCenter(int i) {
    final count = _rewards.length;
    final columns = count <= 4
        ? count
        : count <= 6
        ? 3
        : 5;
    final row = i ~/ columns;
    final rowCount = math.min(columns, count - row * columns);
    final slot = i % columns - (rowCount - 1) / 2;
    return Offset(
      195 + slot * _fanSpacing(columns),
      (count <= 4 ? 315 : 185) + row * 155 + slot * slot * 4.25,
    );
  }

  double _fanSpacing(int columns) => columns == 5 ? 65 : 86;

  double _fanAngle(int i) => (_fanCenter(i).dx - 195) * math.pi / 1560;

  double get _stampStart => _multi ? 75 : 46.5;

  double _gemStart(int i) {
    if (!_multi) return 56;
    final step = _dupes.length <= 4 ? .4 : 1.2 / (_dupes.length - 1);
    return 80.5 + _dupes.indexOf(i) * step;
  }

  double _gemDelay(int gem) => _multi ? gem * 1.3 : gem * .5;

  double get _gemFlight => _multi ? 8 : 11;

  int _balance(double t) {
    final opening = widget.opening;
    var earned = 0;
    for (final i in _dupes) {
      final arrival = _gemStart(i) + _gemFlight;
      earned +=
          (_rewards[i].refund *
                  _progress(
                    t,
                    arrival,
                    arrival + _gemDelay(_multi ? 1 : 7) + .4,
                  ))
              .round();
    }
    return opening.balance - opening.totalRefund + earned;
  }

  double _cardFlip(int i, double t) {
    if (i == _rarestIndex) {
      return _progress(t, _flipStart, _flipEnd, Curves.ease);
    }
    final slot = i < _rarestIndex ? i : i - 1;
    final start = 28.5 + slot * 2;
    return _progress(t, start, start + 1.8, Curves.ease);
  }

  Widget _cell(int i, double t, {bool stampOnly = false}) {
    final rarest = i == _rarestIndex;
    final reward = _rewards[i];
    final flip = _cardFlip(i, t);
    final face = flip > .5;
    final stamp = _stampStart;
    final conversion = _gemStart(i);
    final vanish = reward.duplicate
        ? _progress(t, conversion, _multi ? conversion + 3 : 60)
        : 0.0;
    if (vanish >= 1) return const SizedBox.shrink();

    double scale;
    double angle;
    double rise;
    Offset center;
    var dim = 0.0;
    var rim = 0.0;
    if (_multi) {
      final lift = _progress(t, 17.5, 21, Curves.ease);
      final fan = _progress(t, 22.5, 28.5, Curves.ease);
      final focus =
          _progress(t, 46.5, 50.5, Curves.ease) *
          (1 - _progress(t, 70, 74.5, Curves.ease));
      rise = _progress(t, 16.7, 17.5);
      final stagger = Offset((i - (_rewards.length - 1) / 2) * 2, 0);
      final origin = const Offset(195, 399) + stagger;
      final raised = origin - Offset(0, 190 * lift);
      center = Offset.lerp(raised, _fanCenter(i), fan)!;
      scale = _keys(t, [(17.5, .55), (21, .7), (22.5, .7), (28.5, 1)]);
      angle = _fanAngle(i) * fan;
      if (rarest) {
        center = Offset.lerp(center, _hero, focus)!;
        scale *= _keys(t, [
          (46.5, 1),
          (50.5, 1.9),
          (62.5, 2),
          (64, 2.25),
          (66, 2),
          (70, 2),
          (74.5, 1),
        ]);
        angle =
            angle * (1 - focus) +
            _keys(t, [(66, 0), (68, 2.5), (70, -2.5), (74.5, 0)]) *
                math.pi /
                180;
        rim = _keys(t, [
          (50.5, 0),
          (53, .4),
          (55.5, .2),
          (58, .7),
          (60, .3),
          (62.5, 1),
        ]);
      } else {
        dim = focus;
      }
    } else {
      final arrive = _duplicate ? 18.0 : 23.0;
      final landed = _duplicate ? 26.0 : 31.0;
      rise = _progress(t, arrive - 1, arrive);
      center =
          _hero +
          Offset(
            0,
            (_duplicate ? 22 : 43) *
                (1 - _progress(t, arrive, landed, Curves.ease)),
          );
      scale = _duplicate
          ? _keys(t, [(18, .62), (26, 1), (37, 1.06), (39, 1.18), (42, 1)])
          : _keys(t, [(23, .62), (31, 1), (50, 1.08), (52.5, 1.2), (56, 1)]);
      rim = _duplicate
          ? _keys(t, [(26, 0), (29, .5), (32, .25), (35, .85), (38, 1)])
          : _keys(t, [(31, 0), (36, .5), (41, .25), (46, .85), (51, 1)]);
      angle = 0;
      if (_duplicate) {
        center += Offset(
          _keys(t, [(52, 0), (53, -5), (54, 5), (55, -4), (56, 0)]),
          0,
        );
      } else {
        angle =
            _keys(t, [(56, 0), (66, 2.5), (76, -2.5), (86, 2), (96, 0)]) *
            math.pi /
            180;
        center += Offset(
          0,
          _keys(t, [(56, 0), (66, -7), (76, 2), (86, -6), (96, 0)]),
        );
      }
    }

    if (reward.duplicate) {
      scale *= _keys(t, [
        (conversion - 2, 1),
        (conversion, _multi ? 1.08 : 1.06),
        (_multi ? conversion + 3 : 60, _multi ? .3 : .7),
      ]);
    }
    final width = _multi
        ? 96.0
        : _duplicate
        ? 200.0
        : 220.0;
    final height = _multi
        ? 134.0
        : _duplicate
        ? 262.0
        : 290.0;
    final showStamp = reward.duplicate && face && t > stamp;
    if (stampOnly && !showStamp) return const SizedBox.shrink();
    final holo = !_big || !rarest
        ? null
        : _multi
        ? _sweep(t, 64.5, 71)
        : _duplicate
        ? _sweep(t, 40.5, 48)
        : _sweep(t, 54, 64) ?? _sweep(t, 77, 86);
    Widget card = stampOnly
        ? const SizedBox.shrink()
        : Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / 900)
              ..rotateY((face ? flip - 1 : flip) * math.pi),
            child: _RewardCard(
              cardKey: rarest ? const ValueKey('pack-reward-card') : null,
              size: Size(width, height),
              compact: _multi,
              reward: face ? reward : null,
              rim: rim,
              holo: holo,
            ),
          );
    if ((showStamp && !_multi) || stampOnly) {
      card = SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            card,
            Positioned(
              left: _multi ? 4 : -30,
              right: _multi ? 4 : -30,
              top: _multi ? 46 : 108,
              child: Transform.rotate(
                angle: _multi ? -.20944 : -.17453,
                child: Transform.scale(
                  scale: _keys(t, [
                    (stamp, _multi ? 2.2 : 2.4),
                    (stamp + 2, .92),
                    (stamp + 3.5, 1),
                  ]),
                  child: Opacity(
                    opacity: _progress(t, stamp, stamp + 2),
                    child: _stamp(reward),
                  ),
                ),
              ),
            ),
            if (_duplicate && t >= 54)
              Positioned.fill(child: CustomPaint(painter: const _CardCrack())),
          ],
        ),
      );
    }
    if (reward.duplicate && !stampOnly && t > conversion - 2) {
      final light = _keys(t, [
        (conversion - 2, 1),
        (conversion, _multi ? 1.8 : 2.4),
      ]);
      card = ColorFiltered(
        colorFilter: ColorFilter.matrix([
          light,
          0,
          0,
          0,
          0,
          0,
          light,
          0,
          0,
          0,
          0,
          0,
          light,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: card,
      );
    }
    if (dim > 0) {
      card = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 2 * dim, sigmaY: 2 * dim),
        child: card,
      );
    }
    return Positioned(
      left: center.dx - width / 2,
      top: center.dy - height / 2,
      child: Opacity(
        opacity: rise * (1 - vanish) * (1 - .65 * dim),
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(scale: scale, child: card),
        ),
      ),
    );
  }

  Widget _stamp(PackReward reward) {
    const red = Color(0xFFE5484D);
    return DecoratedBox(
      decoration: _multi
          ? BoxDecoration(
              color: const Color(0xF0FFF9EC),
              border: Border.all(color: red, width: 2),
              borderRadius: BorderRadius.circular(8),
            )
          : Sticker.box(color: NaviColors.gold, radius: 10, depth: 4),
      child: Padding(
        padding: _multi
            ? const EdgeInsets.fromLTRB(4, 5, 4, 6)
            : const EdgeInsets.fromLTRB(8, 9, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _multi ? 'DUPLICATE' : 'ALREADY OWNED',
                style: _multi
                    ? NaviText.display(
                        11,
                        color: red,
                        height: 12 / 11,
                      ).copyWith(letterSpacing: .3)
                    : NaviText.display(
                        21,
                        height: 24 / 21,
                      ).copyWith(letterSpacing: 1.5),
              ),
            ),
            if (_multi)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '+${reward.refund} gems',
                  style: NaviText.display(10, height: 1.2),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _summary(double t) {
    final start = _multi ? 85.0 : 60.0;
    final progress = _progress(t, start, _multi ? 90 : 64, Curves.ease);
    if (progress == 0) return const SizedBox.shrink();
    return Positioned(
      left: _multi ? 24 : 20,
      right: _multi ? 24 : 20,
      top: _multi ? 470 : 580,
      bottom: 0,
      child: Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * (_multi ? 16 : 14)),
          child: Transform.scale(
            scale: _multi ? 1 : _keys(t, [(start, .9), (64, 1.06), (67, 1)]),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: _multi ? 342 : 350,
                child: _multi ? _multiSummary() : _singleSummary(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _singleSummary() => Center(
    child: StickerCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: -.07,
            child: DecoratedBox(
              decoration: Sticker.box(
                color: NaviColors.gold,
                radius: 16,
                depth: 0,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Text('NEW!', style: NaviText.display(20)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              'Added to your wardrobe',
              style: NaviText.body(17, weight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _multiSummary() {
    final count = _rewards.length;
    final dupes = _dupes.length;
    final rarity = _rarest.item.rarity;
    final refund = widget.opening.totalRefund;
    return StickerCard(
      padding: const EdgeInsets.fromLTRB(19, 15, 19, 17),
      child: Column(
        children: [
          Text(
            '$count packs opened',
            textAlign: TextAlign.center,
            style: NaviText.display(20, height: 1.2),
          ),
          const SizedBox(height: 9),
          _summaryChip(
            '${rarity.name.toUpperCase()} best pull',
            background: rarityGlow(rarity),
          ),
          const SizedBox(height: 9),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _summaryChip('${count - dupes} new', color: _summaryGreen),
              _summaryChip(
                '$dupes ${dupes == 1 ? 'duplicate' : 'duplicates'}',
                color: _summaryMuted,
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: NaviColors.ink,
                  size: 30,
                  semanticLabel: 'Refund total',
                ),
                const SizedBox(width: 8),
                Text(
                  '+$refund gems',
                  style: NaviText.display(30, height: 34 / 30),
                ),
                const SizedBox(width: 8),
                const GemIcon(size: 30),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(
    String text, {
    Color background = NaviColors.white,
    Color color = NaviColors.ink,
  }) => DecoratedBox(
    decoration: Sticker.box(
      color: background,
      radius: 14,
      depth: 0,
      borderWidth: 2,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: NaviText.display(14, color: color, height: 16 / 14),
      ),
    ),
  );

  List<Widget> _duplicateEnding(double t) {
    final labelProgress = _progress(t, 60, 64, Curves.ease);
    final captionProgress = _progress(t, 65, 69, Curves.ease);
    final refund = '+${_rarest.refund} gems';
    return [
      if (labelProgress > 0)
        Positioned(
          left: 20,
          right: 20,
          top: 300,
          child: Opacity(
            opacity: labelProgress,
            child: Transform.translate(
              offset: Offset(
                0,
                _keys(t, [(60, 30), (64, 0), (67, -14), (80, -40)]),
              ),
              child: Transform.scale(
                scale: _keys(t, [(60, .8), (64, 1.1), (67, 1)]),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StickerCard(
                    color: NaviColors.gold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 21,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Text(
                          refund,
                          style: NaviText.display(36, height: 42 / 36),
                        ),
                        const SizedBox(width: 8),
                        const GemIcon(size: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (captionProgress > 0) ...[
        Positioned(
          left: 20,
          right: 20,
          top: 450,
          bottom: 200,
          child: Opacity(
            opacity: captionProgress,
            child: Transform.translate(
              offset: Offset(0, (1 - captionProgress) * 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Text.rich(
                  TextSpan(
                    text: 'Duplicate! Converted to ',
                    children: [
                      TextSpan(
                        text: refund,
                        style: NaviText.display(
                          20,
                          color: const Color(0xFFFFD24A),
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                  style: NaviText.display(
                    20,
                    weight: FontWeight.w600,
                    color: NaviColors.paper,
                    height: 1.2,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 520,
          bottom: 0,
          child: Opacity(
            opacity: captionProgress,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(width: 350, child: _refundTable()),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _refundTable() => StickerCard(
    radius: 22,
    padding: const EdgeInsets.fromLTRB(15, 15, 15, 17),
    child: Column(
      children: [
        Text(
          'Duplicates turn into gems',
          textAlign: TextAlign.center,
          style: NaviText.display(17, height: 20 / 17),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final PetPackTier(:rarity, :duplicateRefund)
                in (widget.opening.catalog ?? const PetPackCatalog.bundled())
                    .tiers)
              DecoratedBox(
                decoration: Sticker.box(
                  color: NaviColors.white,
                  radius: 14,
                  depth: 0,
                  borderWidth: 2,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: rarityGlow(rarity),
                          shape: BoxShape.circle,
                          border: Border.all(color: NaviColors.ink, width: 2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${rarity.name[0].toUpperCase()}${rarity.name.substring(1)}',
                          style: NaviText.body(
                            13,
                            weight: FontWeight.w800,
                            height: 16 / 13,
                            color: switch (rarity) {
                              PetRarity.common => _summaryMuted,
                              PetRarity.uncommon => _summaryGreen,
                              PetRarity.rare => const Color(0xFF2F7FE0),
                              PetRarity.epic => const Color(0xFF8A4DE0),
                              PetRarity.legendary => const Color(0xFFC99400),
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '+$duplicateRefund',
                        style: NaviText.display(14, height: 16 / 14),
                      ),
                      const SizedBox(width: 2),
                      const GemIcon(size: 13),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _pack(double t) {
    final sealed = !_opened;
    final width = _packWidth;
    return Positioned(
      left: (390 - width) / 2,
      top: (_duplicate ? 318.5 : 403) - width * 1.25 / 2,
      child: GestureDetector(
        key: const ValueKey('pack-tear-swipe'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: sealed ? _startDrag : null,
        onHorizontalDragUpdate: sealed ? _updateDrag : null,
        onHorizontalDragEnd: sealed ? (_) => _endDrag() : null,
        onHorizontalDragCancel: sealed ? _cancelDrag : null,
        child: Semantics(
          label: 'Fin Style Pack. Swipe to tear',
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _motion,
              builder: (context, _) => _TornPack(
                width: width,
                drag: sealed ? _dragProgress : _progress(t, _ripStart, _ripEnd),
                drop: _progress(t, _dropStart, _dropEnd, Curves.easeIn),
                toss: _progress(t, _ripEnd, _ripEnd + 3.5, Curves.ease),
                quantity: _rewards.length,
                idle: _idle,
                seam: _seam,
                head: 1 - _progress(t, _ripEnd, _ripEnd + 1.2),
                trail: 1 - _progress(t, _ripEnd, _ripEnd + 3),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gemFlights(double t) => Positioned.fill(
    child: IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final i in _dupes)
            for (var gem = 0; gem < (_multi ? 2 : 8); gem++)
              if (t > _gemStart(i) + _gemDelay(gem) &&
                  t < _gemStart(i) + _gemDelay(gem) + _gemFlight)
                _FlyingGem(
                  start: _multi ? _fanCenter(i) : _hero,
                  target: _gemTarget,
                  index: _multi ? i * 2 + gem : gem,
                  progress: _progress(
                    t,
                    _gemStart(i) + _gemDelay(gem),
                    _gemStart(i) + _gemDelay(gem) + _gemFlight,
                  ),
                  single: !_multi,
                ),
        ],
      ),
    ),
  );

  Widget _glow(double t) {
    final color = rarityGlow(_rarest.item.rarity);
    final glowStart = _multi
        ? 62.5
        : _duplicate
        ? 38.0
        : 51.0;
    final glowPeak = _multi
        ? 64.0
        : _duplicate
        ? 40.0
        : 53.0;
    final glowEnd = _multi
        ? 74.5
        : _duplicate
        ? 60.0
        : 100.0;
    final spot = _multi
        ? _keys(t, [(17.5, 0), (21, .85), (28.5, .45), (46.5, 0)])
        : _duplicate
        ? _keys(t, [(18, 0), (26, .85), (36, .85), (42, 0)])
        : _keys(t, [(23, 0), (31, .85), (50, .85), (55, 0)]);
    final glow = _keys(t, [
      (glowStart, 0),
      (glowPeak, 1),
      (glowPeak + 6, .85),
      (_multi || _duplicate ? glowEnd - 4 : 96, .8),
      (glowEnd, _multi || _duplicate ? 0 : .8),
    ]);
    final rays = _big
        ? _keys(t, [
            (glowStart, 0),
            (glowPeak + 1, .9),
            (
              _multi
                  ? 72
                  : _duplicate
                  ? 55
                  : 70,
              .55,
            ),
            (glowEnd, _multi || _duplicate ? 0 : .4),
          ])
        : 0.0;
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _RarityLight(
            center: _hero,
            color: color,
            spotlight: spot,
            glow: glow,
            spread: _keys(t, [
              (glowStart, .5),
              (glowPeak, 1.5),
              (glowPeak + 7, 1.1),
            ]),
            rays: rays,
            rotation: _progress(t, glowStart, glowEnd) * math.pi / 3,
          ),
        ),
      ),
    );
  }

  double _flash(double t) {
    final opacity = _multi
        ? _keys(t, [(61, 0), (63, 1), (66, 0)])
        : _duplicate
        ? _keys(t, [(36.5, 0), (39, 1), (43, 0)])
        : _keys(t, [(50, 0), (52.5, 1), (57, 0)]);
    return opacity * (_big ? 1 : .35);
  }

  Widget _scene(double t, double flash) {
    final pillBump = _multi
        ? _keys(t, [(86, 1), (88, 1.14), (90, 1.02), (92, 1)])
        : _keys(t, [(66, 1), (68, 1.15), (70, 1.02), (72, 1.10), (75, 1)]);
    final cardStart = _multi
        ? 16.7
        : _duplicate
        ? 17.0
        : 22.0;
    final burstAt = _multi
        ? 63.5
        : _duplicate
        ? 39.5
        : 53.0;
    final fireworks = _progress(t, burstAt, burstAt + (_multi ? 9.5 : 21));
    final openingHint = _keys(t, [(_ripStart, 1), (72, 1), (76, 0)]);
    return SizedBox(
      width: 390,
      height: 710,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: ColoredBox(color: _revealBackground)),
          if (t > cardStart) ...[
            _glow(t),
            for (var i = 0; i < _rewards.length; i++)
              if (i != _rarestIndex) _cell(i, t),
            _cell(_rarestIndex, t),
          ],
          if (_multi && t > 75)
            for (final i in _dupes) _cell(i, t, stampOnly: true),
          if (t < _dropEnd) _pack(t),
          if (!_opened)
            Positioned(
              top: _duplicate ? 455 : 552,
              left: 20,
              right: 20,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    const Icon(
                      Icons.swipe_rounded,
                      color: NaviColors.paper,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Swipe to tear',
                      style: NaviText.display(18, color: NaviColors.paper),
                    ),
                  ],
                ),
              ),
            )
          else if (_multi && openingHint > 0)
            Positioned(
              top: 70,
              left: 20,
              right: 20,
              child: Opacity(
                opacity: openingHint,
                child: Text(
                  'Opening ${_rewards.length} packs…',
                  textAlign: TextAlign.center,
                  style: NaviText.display(
                    16,
                    weight: FontWeight.w600,
                    color: const Color(0xFFCFE0FF),
                  ),
                ),
              ),
            ),
          if (_big && fireworks > 0 && fireworks < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _BurstParticles(
                    _hero,
                    fireworks,
                    rarityGlow(_rarest.item.rarity),
                    confetti: !_multi,
                  ),
                ),
              ),
            ),
          if (_dupes.isNotEmpty) _gemFlights(t),
          if (_duplicate) ..._duplicateEnding(t) else _summary(t),
          if (flash > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.white.withValues(alpha: flash)),
              ),
            ),
          Positioned(
            left: 8,
            right: 139,
            top: 9,
            child: Row(
              children: [
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const BackButtonIcon(),
                  color: NaviColors.paper,
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Fin Style Pack',
                      style: NaviText.display(18, color: NaviColors.paper),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 263,
            right: 14,
            top: 14,
            child: Transform.scale(
              scale: _dupes.isNotEmpty ? pillBump : 1,
              child: Semantics(
                label: 'Gems',
                child: Container(
                  height: 40,
                  decoration: Sticker.box(
                    color: NaviColors.paper,
                    radius: 22,
                    depth: 4,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      const GemIcon(size: 22),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${_balance(t)}',
                            style: NaviText.display(20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _revealBackground,
    body: AnimatedBuilder(
      animation: _timeline,
      builder: (context, _) {
        final t = _opened ? _timeline.value * 100 : 0.0;
        final done = t >= _done - .001;
        final flash = _flash(t);
        return ColoredBox(
          color: Color.alphaBlend(
            Colors.white.withValues(alpha: flash),
            _revealBackground,
          ),
          // Inside the colour so the flash also covers the screen edges.
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ClipRect(
                    child: SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        alignment: Alignment.topCenter,
                        child: _scene(t, flash),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: !_opened
                      ? StickerButton(label: 'Tear open', onPressed: _tear)
                      : !_multi || done
                      ? StickerButton(
                          label: done ? 'Done' : 'Opening pack…',
                          onPressed: done
                              ? () => Navigator.of(context).pop()
                              : null,
                        )
                      : Row(
                          children: [
                            Expanded(
                              flex: 1,
                              child: StickerButton.secondary(
                                label: 'Skip',
                                onPressed: _skip,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              flex: 2,
                              child: StickerButton(
                                label: 'Done',
                                onPressed: null,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({
    this.cardKey,
    this.reward,
    required this.size,
    required this.compact,
    required this.rim,
    this.holo,
  });

  final PackReward? reward;

  /// Keys the outlined face so tests can read its border; one key, one element.
  final Key? cardKey;
  final double rim;
  final double? holo;

  final Size size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final item = reward?.item;
    // Face-down cards glow neutral white so the rarity is not spoiled.
    final rarity = item == null ? _backBorder : rarityGlow(item.rarity);
    final borderRadius = BorderRadius.circular(compact ? 12 : 22);
    return Container(
      key: cardKey,
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        border: Border.all(color: rarity, width: compact ? 3 : 4),
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: item == null
              ? const [Color(0xFF2F5099), Color(0xFF15295F), Color(0xFF0E1B42)]
              : const [Color(0xFFEAF7FF), Color(0xFFF3ECFF)],
        ),
        boxShadow: [
          BoxShadow(
            color: item == null
                ? Colors.white.withValues(alpha: rim)
                : rarity.withValues(alpha: .65),
            blurRadius: item == null ? 44 * rim : 16,
            spreadRadius: item == null ? 14 * rim : 0,
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item == null)
            Semantics(
              label: 'Face-down NaviPet card',
              excludeSemantics: true,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CustomPaint(
                    size: Size.square(compact ? 34 : 80),
                    painter: const _CardFin(),
                  ),
                  SizedBox(height: compact ? 4 : 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'NAVIPET',
                      style: NaviText.display(
                        compact ? 8 : 15,
                        color: const Color(0xFFDCE8FF),
                      ).copyWith(letterSpacing: 2),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: EdgeInsets.all(compact ? 6 : 10),
              child: Column(
                children: [
                  Expanded(child: PetItemArt(item: item)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.name,
                      style: NaviText.display(
                        compact ? 11 : 22,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(height: compact ? 3 : 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: rarity,
                      border: Border.all(color: NaviColors.ink, width: 2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 7 : 12,
                        vertical: compact ? 1 : 3,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.rarity.name.toUpperCase(),
                          style: NaviText.display(compact ? 8.5 : 13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (item != null && holo != null)
            ClipRRect(
              borderRadius: borderRadius,
              child: CustomPaint(painter: _HoloSheen(holo!)),
            ),
        ],
      ),
    );
  }
}

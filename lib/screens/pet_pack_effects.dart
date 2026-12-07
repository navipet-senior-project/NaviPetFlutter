part of 'pet_pack_reveal.dart';

const _sealedPack = 'assets/images/csulb-pack.png';
const _bodyPack = 'assets/images/csulb-pack-body.png';
const _stripPack = 'assets/images/csulb-pack-strip.png';
const _cyan = Color(0xFF7FE8FF);

double _progress(
  double time,
  double start,
  double end, [
  Curve curve = Curves.linear,
]) => curve.transform(((time - start) / (end - start)).clamp(0, 1));

double _keys(double time, List<(double, double)> frames) {
  if (time <= frames.first.$1) return frames.first.$2;
  for (var i = 1; i < frames.length; i++) {
    final (end, value) = frames[i];
    if (time <= end) {
      final (start, previous) = frames[i - 1];
      return ui.lerpDouble(
        previous,
        value,
        _progress(time, start, end, Curves.ease),
      )!;
    }
  }
  return frames.last.$2;
}

double? _sweep(double time, double start, double end) =>
    time >= start && time < end
    ? _progress(time, start, end, Curves.ease)
    : null;

const _seamPoints = [
  Offset(.166, .283),
  Offset(.201, .314),
  Offset(.236, .294),
  Offset(.272, .286),
  Offset(.308, .296),
  Offset(.344, .277),
  Offset(.379, .299),
  Offset(.414, .309),
  Offset(.450, .292),
  Offset(.485, .319),
  Offset(.520, .323),
  Offset(.556, .303),
  Offset(.591, .342),
  Offset(.628, .327),
  Offset(.662, .337),
  Offset(.698, .355),
  Offset(.734, .376),
  Offset(.769, .359),
  Offset(.804, .363),
  Offset(.840, .398),
  Offset(.875, .380),
  Offset(.911, .404),
];

Path _packSeam(Size size) {
  final path = Path()
    ..moveTo(
      _seamPoints.first.dx * size.width,
      _seamPoints.first.dy * size.height,
    );
  for (final point in _seamPoints.skip(1)) {
    path.lineTo(point.dx * size.width, point.dy * size.height);
  }
  return path;
}

// Locate the moving tear head by x along the jagged seam.
double _seamDistance(ui.PathMetric seam, double x) {
  var left = 0.0;
  var right = seam.length;
  for (var i = 0; i < 14; i++) {
    final middle = (left + right) / 2;
    if (seam.getTangentForOffset(middle)!.position.dx < x) {
      left = middle;
    } else {
      right = middle;
    }
  }
  return (left + right) / 2;
}

class _TornPack extends StatelessWidget {
  const _TornPack({
    required this.width,
    required this.drag,
    required this.drop,
    required this.toss,
    required this.quantity,
    required this.idle,
    required this.seam,
    required this.head,
    required this.trail,
  });

  final double width;
  final double drag;
  final double drop;
  final double toss;
  final int quantity;
  final Animation<double> idle;
  final ui.PathMetric seam;
  final double head;
  final double trail;

  @override
  Widget build(BuildContext context) {
    final size = Size(width, width * 1.25);
    final tear = drag.clamp(0.0, 1.0);
    final tip = tear == 0
        ? 0.0
        : tear == 1
        ? seam.length
        : _seamDistance(
            seam,
            ui.lerpDouble(_seamPoints.first.dx, _seamPoints.last.dx, tear)! *
                width,
          );
    final shake = math.sin(tear * math.pi);
    final idleWeight = 1 - _progress(tear, 0, .25, Curves.easeOut);
    // The parts and sealed art have different edge shading. Blend the whole
    // sealed image out at the start of the pull to keep the transition smooth.
    final sealedOpacity = 1 - _progress(tear, 0, .1);
    return SizedBox.fromSize(
      size: size,
      child: AnimatedBuilder(
        animation: idle,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            if (tear > 0)
              Transform.translate(
                offset: Offset(0, 680 * drop),
                child: Transform.rotate(
                  angle: drop * math.pi / 30,
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      Image.asset(_bodyPack, excludeFromSemantics: true),
                      if (drop > 0 && quantity > 1) _badge(),
                    ],
                  ),
                ),
              ),
            if (tear > 0 && toss < 1)
              Opacity(
                opacity: 1 - toss,
                child: Transform.translate(
                  offset: Offset(190 * toss, -380 * toss),
                  child: Transform.rotate(
                    angle: (9 * tear + 46 * toss) * math.pi / 180,
                    alignment: const Alignment(.822, -.192),
                    child: Image.asset(_stripPack, excludeFromSemantics: true),
                  ),
                ),
              ),
            if (sealedOpacity > 0)
              Opacity(
                opacity: sealedOpacity,
                child: AnimatedBuilder(
                  animation: idle,
                  child: Image.asset(_sealedPack, excludeFromSemantics: true),
                  builder: (context, child) {
                    if (idle.value >= .75) return child!;
                    final sweep = ui.lerpDouble(-3.4, 3.4, idle.value / .75)!;
                    return ShaderMask(
                      blendMode: BlendMode.srcATop,
                      shaderCallback: (rect) => LinearGradient(
                        begin: Alignment(sweep - 1, -.4),
                        end: Alignment(sweep + 1, .4),
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: .5 * idleWeight),
                          Colors.transparent,
                        ],
                        stops: const [.4, .5, .6],
                      ).createShader(rect),
                      child: child,
                    );
                  },
                ),
              ),
            if (drop == 0 && quantity > 1) _badge(),
            IgnorePointer(
              child: Transform.translate(
                offset: Offset(0, 680 * drop),
                child: Transform.rotate(
                  angle: drop * math.pi / 30,
                  child: CustomPaint(
                    painter: _TearLine(seam, tear, tip, head, trail),
                  ),
                ),
              ),
            ),
          ],
        ),
        builder: (context, child) {
          final phase = idle.value * 100;
          final sway = _keys(phase, [
            (0, -8),
            (30, 8),
            (60, -6),
            (85, 5),
            (100, -8),
          ]);
          final tilt = _keys(phase, [
            (0, 3),
            (30, -3),
            (60, 2),
            (85, -2),
            (100, 3),
          ]);
          final lift = _keys(phase, [
            (0, 0),
            (30, -8),
            (60, 0),
            (85, -5),
            (100, 0),
          ]);
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / 900)
              ..translateByDouble(3 * shake, lift * idleWeight, 0, 1)
              ..rotateY(sway * idleWeight * math.pi / 180)
              ..rotateX(tilt * idleWeight * math.pi / 180)
              ..rotateZ(.8 * math.pi / 180 * shake),
            child: child,
          );
        },
      ),
    );
  }

  Widget _badge() => Positioned(
    right: -10,
    top: 32.5,
    child: Transform.rotate(
      angle: .14,
      child: Container(
        width: 58,
        height: 58,
        alignment: Alignment.center,
        decoration: Sticker.box(color: NaviColors.gold, radius: 29, depth: 4),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('×$quantity', style: NaviText.display(24)),
        ),
      ),
    ),
  );
}

class _TearLine extends CustomPainter {
  const _TearLine(this.seam, this.progress, this.tip, this.head, this.trail);

  final ui.PathMetric seam;
  final double progress;
  final double tip;
  final double head;
  final double trail;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (progress == 0) {
      stroke
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = 1.5;
      for (var d = 0.0; d < seam.length; d += 9) {
        canvas.drawPath(seam.extractPath(d, d + 4), stroke);
      }
      return;
    }
    if (trail > 0) {
      final path = seam.extractPath(0, tip);
      stroke
        ..color = _cyan.withValues(alpha: .88 * trail)
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawPath(path, stroke);
      stroke
        ..color = const Color(0xFFAAF2FF).withValues(alpha: .95 * trail)
        ..strokeWidth = 2
        ..maskFilter = null;
      canvas.drawPath(path, stroke);
    }
    if (head > 0) {
      final point = seam.getTangentForOffset(tip)!.position;
      final tail = math.max(0.0, tip - 36);
      final tailPoint = seam.getTangentForOffset(tail)!.position;
      if (tailPoint != point) {
        canvas.drawPath(
          seam.extractPath(tail, tip),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(tailPoint, point, [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: head),
            ]),
        );
      }
      canvas.drawCircle(
        point,
        9,
        Paint()
          ..color = _cyan.withValues(alpha: .95 * head)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(
        point,
        3.6,
        Paint()..color = Colors.white.withValues(alpha: head),
      );
    }
  }

  @override
  bool shouldRepaint(_TearLine oldDelegate) =>
      tip != oldDelegate.tip ||
      progress != oldDelegate.progress ||
      head != oldDelegate.head ||
      trail != oldDelegate.trail ||
      seam.length != oldDelegate.seam.length;
}

class _RarityLight extends CustomPainter {
  const _RarityLight({
    required this.center,
    required this.color,
    required this.spotlight,
    required this.glow,
    required this.spread,
    required this.rays,
    required this.rotation,
  });

  final Offset center;
  final Color color;
  final double spotlight;
  final double glow;
  final double spread;
  final double rays;
  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (spotlight > 0) {
      final bounds = Rect.fromCenter(
        center: Offset.zero,
        width: 310,
        height: 360,
      );
      canvas.drawOval(
        bounds,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: .5 * spotlight),
              const Color(0xFF96AFE6).withValues(alpha: .22 * spotlight),
              Colors.transparent,
            ],
            stops: const [0, .6, 1],
          ).createShader(bounds),
      );
    }
    if (glow > 0) {
      final bounds = Rect.fromCenter(
        center: Offset.zero,
        width: 330 * spread,
        height: 380 * spread,
      );
      canvas.drawOval(
        bounds,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .8 * glow),
              color.withValues(alpha: .28 * glow),
              color.withValues(alpha: 0),
            ],
            stops: const [0, .65, 1],
          ).createShader(bounds),
      );
    }
    if (rays > 0) {
      canvas.rotate(rotation);
      const bounds = Rect.fromLTWH(-200, -200, 400, 400);
      final sectors = Path();
      for (var i = 0; i < 15; i++) {
        final angle = i * math.pi * 2 / 15;
        sectors
          ..moveTo(0, 0)
          ..arcTo(bounds, angle, math.pi * 8 / 180, false)
          ..close();
      }
      canvas.drawPath(
        sectors,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .55 * rays),
              color.withValues(alpha: 0),
            ],
            stops: const [.25, 1],
          ).createShader(bounds),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RarityLight oldDelegate) =>
      center != oldDelegate.center ||
      color != oldDelegate.color ||
      spotlight != oldDelegate.spotlight ||
      glow != oldDelegate.glow ||
      spread != oldDelegate.spread ||
      rays != oldDelegate.rays ||
      rotation != oldDelegate.rotation;
}

class _HoloSheen extends CustomPainter {
  const _HoloSheen(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final x = ui.lerpDouble(-1.6, 1.6, progress)!;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.overlay
        ..shader = LinearGradient(
          begin: Alignment(x - .7, -.25),
          end: Alignment(x + .7, .25),
          colors: const [
            Colors.transparent,
            Color(0x8AFF3CA0),
            Color(0x99FFE13C),
            Color(0x993CFFC8),
            Color(0x93468CFF),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_HoloSheen oldDelegate) =>
      progress != oldDelegate.progress;
}

class _CardFin extends CustomPainter {
  const _CardFin();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(3, 19)
      ..cubicTo(8, 18, 12, 13, 12.5, 3)
      ..cubicTo(16.5, 7, 19.5, 12, 21, 19)
      ..cubicTo(18, 17.5, 15, 17.5, 12, 19)
      ..cubicTo(9, 20.5, 6, 20.5, 3, 19)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFDCE8FF));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CardFin oldDelegate) => false;
}

class _CardCrack extends CustomPainter {
  const _CardCrack();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 262);
    final path = Path()
      ..moveTo(104, 0)
      ..lineTo(92, 52)
      ..lineTo(116, 92)
      ..lineTo(88, 140)
      ..lineTo(112, 186)
      ..lineTo(96, 262)
      ..moveTo(116, 92)
      ..lineTo(150, 110)
      ..moveTo(88, 140)
      ..lineTo(56, 160);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 6
      ..color = NaviColors.ink;
    canvas.drawPath(path, stroke);
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CardCrack oldDelegate) => false;
}

class _BurstParticles extends CustomPainter {
  const _BurstParticles(
    this.center,
    this.progress,
    this.color, {
    required this.confetti,
  });

  final Offset center;
  final double progress;
  final Color color;

  final bool confetti;

  static const _confetti = [
    Offset(117, -17),
    Offset(136, 52),
    Offset(116, 135),
    Offset(22, 77),
    Offset(-32, 121),
    Offset(-117, 134),
    Offset(-100, 26),
    Offset(-161, -9),
    Offset(-205, -81),
    Offset(-99, -107),
    Offset(-91, -177),
    Offset(-40, -246),
    Offset(23, -157),
    Offset(92, -176),
    Offset(175, -156),
    Offset(117, -62),
  ];

  static const _sparkles = [
    Offset(130, 0),
    Offset(91, 120),
    Offset(0, 170),
    Offset(-91, 120),
    Offset(-130, 0),
    Offset(-91, -120),
    Offset(0, -170),
    Offset(91, -120),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [
      color,
      NaviColors.gold,
      NaviColors.paper,
      const Color(0xFFFFE9A3),
    ];
    final launch = Curves.easeOut.transform(progress);
    final alpha = 1 - _progress(progress, .8, 1);
    for (var i = 0; confetti && i < _confetti.length; i++) {
      final point =
          center + _confetti[i] * launch + Offset(0, 130 * progress * progress);
      final edge =
          (9 + i % 3 * 2) * ui.lerpDouble(.3, 1, _progress(progress, 0, .14))!;
      final shape = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: edge, height: edge),
        Radius.circular(i % 4 == 1 ? edge / 2 : 3),
      );
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate((180 + i * 37) * math.pi / 180 * launch);
      canvas.drawRRect(
        shape,
        Paint()..color = colors[i % colors.length].withValues(alpha: alpha),
      );
      canvas.drawRRect(
        shape,
        Paint()
          ..color = NaviColors.ink.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.restore();
    }
    const sparklePeak = (66 - 63.5) / (73 - 63.5);
    final spark = _progress(progress, 0, .8);
    final twinkle = confetti
        ? math.sin(spark * math.pi)
        : _keys(progress, [(0, 0), (sparklePeak, 1), (1, 0)]);
    final spread = _keys(progress, [(0, 0), (sparklePeak, .6), (1, 1)]);
    final arm =
        7 *
        (confetti
            ? .3 + .7 * twinkle
            : _keys(progress, [(0, .3), (sparklePeak, 1), (1, .4)]));
    for (var i = 0; i < _sparkles.length; i++) {
      final angle = i * math.pi / 4;
      final point =
          center +
          (confetti
              ? Offset(140 * math.cos(angle), 160 * math.sin(angle) - 10) *
                    spark
              : _sparkles[i] * spread -
                    Offset(0, 24 * _progress(progress, sparklePeak, 1)));
      final waist = arm * .24;
      final star = Path()
        ..moveTo(point.dx, point.dy - arm)
        ..lineTo(point.dx + waist, point.dy - waist)
        ..lineTo(point.dx + arm, point.dy)
        ..lineTo(point.dx + waist, point.dy + waist)
        ..lineTo(point.dx, point.dy + arm)
        ..lineTo(point.dx - waist, point.dy + waist)
        ..lineTo(point.dx - arm, point.dy)
        ..lineTo(point.dx - waist, point.dy - waist)
        ..close();
      canvas.drawPath(
        star,
        Paint()..color = Colors.white.withValues(alpha: twinkle),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstParticles oldDelegate) =>
      center != oldDelegate.center ||
      progress != oldDelegate.progress ||
      color != oldDelegate.color ||
      confetti != oldDelegate.confetti;
}

class _FlyingGem extends StatelessWidget {
  const _FlyingGem({
    required this.start,
    required this.target,
    required this.index,
    required this.progress,
    required this.single,
  });

  final Offset start;
  final Offset target;
  final int index;
  final double progress;
  final bool single;

  static const _burst = [
    Offset(85, 16),
    Offset(41, 69),
    Offset(-26, 75),
    Offset(-79, 31),
    Offset(-85, -36),
    Offset(-41, -89),
    Offset(26, -95),
    Offset(79, -51),
  ];
  static const _mid = [
    Offset(156, -112),
    Offset(34, -86),
    Offset(100, -83),
    Offset(-25, -105),
    Offset(71, -139),
    Offset(-6, -165),
    Offset(127, -168),
    Offset(53, -146),
  ];

  @override
  Widget build(BuildContext context) {
    final burst = single ? _burst[index] : _burst[index % 8] * .43;
    final middle = single
        ? start + _mid[index]
        : Offset.lerp(start + burst, target, .48)! + Offset(burst.dx, 0);
    final point =
        Offset.lerp(
          start,
          start + burst,
          _progress(progress, 0, .27, Curves.easeOut),
        )! +
        (middle - start - burst) * _progress(progress, .27, .64, Curves.ease) +
        (target - middle) * _progress(progress, .64, 1, Curves.easeIn);
    final scale = _keys(progress, [(0, .2), (.27, 1.2), (.64, .95), (1, .5)]);
    return Positioned(
      left: point.dx - 11,
      top: point.dy - 11,
      child: Transform.scale(scale: scale, child: const GemIcon(size: 22)),
    );
  }
}

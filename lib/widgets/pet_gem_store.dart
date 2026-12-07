import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'sticker.dart';

class PetGemStore extends StatelessWidget {
  const PetGemStore({super.key});

  static const _offers = [
    ('50', '0.99'),
    ('300', '4.99'),
    ('700', '9.99'),
    ('1,500', '19.99'),
    ('3,500', '49.99'),
    ('8,000', '99.99'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Gems', style: NaviText.display(26)),
        const SizedBox(height: 4),
        Text(
          'Preview · Gem purchases are coming soon',
          style: NaviText.body(
            14,
            weight: FontWeight.w600,
            color: NaviColors.muted,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final columns = (constraints.maxWidth / (100 * textScale))
                .floor()
                .clamp(1, 3);
            const gap = 8.0;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (index, (quantity, price)) in _offers.indexed)
                  SizedBox(
                    width: width,
                    child: StickerCard(
                      radius: 20,
                      depth: 4,
                      padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                      child: Semantics(
                        label: '$quantity gems, $price US dollars',
                        excludeSemantics: true,
                        child: Column(
                          children: [
                            _GemBundleArt(tier: index),
                            const SizedBox(height: 3),
                            Text(quantity, style: NaviText.display(18)),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: NaviColors.gold,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: NaviColors.ink,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                r'$'
                                '$price',
                                style: NaviText.display(14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _GemBundleArt extends StatelessWidget {
  const _GemBundleArt({required this.tier});

  final int tier;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 74,
    height: 56,
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (tier >= 3)
          Positioned(
            bottom: 1,
            child: CustomPaint(
              size: Size(46 + (tier - 3) * 9, 35 + (tier - 3) * 3),
              painter: const _GemChest(),
            ),
          ),
        for (var i = 0; i < math.min(tier + 1, 5); i++)
          Positioned(
            left: 22 + (i == 0 ? 0 : (i.isOdd ? -1 : 1) * (7.5 + i * 2)),
            top: (tier < 3 ? 11.0 : 1.0) + (i == 0 ? 0 : 9 + i * 1.5),
            child: Transform.rotate(
              angle: i.isEven ? .12 * i : -.18 * i,
              child: Icon(
                Icons.diamond,
                color: i == 0 ? NaviColors.sharkBlue : const Color(0xFF4E8ED4),
                size: i == 0 ? 30 : 20,
              ),
            ),
          ),
      ],
    ),
  );
}

class _GemChest extends CustomPainter {
  const _GemChest();

  static const _wood = Color(0xFF6D4431);
  static const _lid = Color(0xFF996344);
  static const _trim = Color(0xFFF2BD58);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 70, size.height / 42);
    final paint = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(5, 13, 65, 41),
        const Radius.circular(6),
      ),
      paint..color = _wood,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTRB(2, 2, 68, 22),
        topLeft: const Radius.circular(9),
        topRight: const Radius.circular(9),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
      paint..color = _lid,
    );
    for (final x in [11.0, 54.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 3, 5, 35),
          const Radius.circular(2),
        ),
        paint..color = _trim,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(29, 18, 41, 32),
        const Radius.circular(3),
      ),
      paint..color = _trim,
    );
    canvas.drawCircle(const Offset(35, 24), 1.75, paint..color = _wood);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GemChest oldDelegate) => false;
}

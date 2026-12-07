import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shared "Sticker Arcade" building blocks. Every card and button is a
/// sticker: ink outline, rounded corners and a hard ink drop shadow.

/// A paper card with the sticker outline.
class StickerCard extends StatelessWidget {
  const StickerCard({
    super.key,
    required this.child,
    this.color = NaviColors.paper,
    this.radius = 24,
    this.depth = 5,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final Color color;
  final double radius;
  final double depth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: depth),
      padding: padding,
      decoration: Sticker.box(color: color, radius: radius, depth: depth),
      child: child,
    );
  }
}

/// Primary (gold) or secondary (white) sticker button. 56px tall by default.
/// The shadow collapses while pressed so the sticker "clicks" down.
class StickerButton extends StatefulWidget {
  const StickerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = NaviColors.gold,
    this.height = 56,
    this.fontSize = 20,
    this.radius = 22,
    this.expand = true,
  });

  const StickerButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 56,
    this.fontSize = 20,
    this.radius = 22,
    this.expand = true,
  }) : color = NaviColors.white;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final double height;
  final double fontSize;
  final double radius;
  final bool expand;

  @override
  State<StickerButton> createState() => _StickerButtonState();
}

class _StickerButtonState extends State<StickerButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final depth = _down || !enabled ? 1.0 : 5.0;
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, color: NaviColors.ink, size: widget.fontSize + 2),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: NaviText.display(widget.fontSize),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onPressed,
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            height: widget.height,
            margin: EdgeInsets.only(top: 5 - depth, bottom: depth),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: Sticker.box(
              color: widget.color,
              radius: widget.radius,
              depth: depth,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Small rounded pill (level, gems, counters).
class StickerPill extends StatelessWidget {
  const StickerPill({
    super.key,
    required this.child,
    this.color = NaviColors.paper,
    this.height = 34,
    this.depth = 3,
  });

  final Widget child;
  final Color color;
  final double height;
  final double depth;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      margin: EdgeInsets.only(bottom: depth),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: Sticker.box(color: color, radius: height / 2, depth: depth),
      child: DefaultTextStyle(
        style: NaviText.display(15, weight: FontWeight.w600),
        child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
      ),
    );
  }
}

/// The blue gem from the design system.
class GemIcon extends StatelessWidget {
  const GemIcon({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _GemPainter()),
    );
  }
}

class _GemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final path = Path()
      ..moveTo(6 * s, 3 * s)
      ..lineTo(18 * s, 3 * s)
      ..lineTo(22 * s, 9 * s)
      ..lineTo(12 * s, 21 * s)
      ..lineTo(2 * s, 9 * s)
      ..close();
    canvas.drawPath(path, Paint()..color = NaviColors.sharkBlue);
    canvas.drawPath(
      path,
      Paint()
        ..color = NaviColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * s
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Gem pill: gem icon + amount.
class GemPill extends StatelessWidget {
  const GemPill({super.key, required this.amount, this.prefix = ''});

  final int amount;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$prefix$amount gems',
      excludeSemantics: true,
      child: StickerPill(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GemIcon(),
            const SizedBox(width: 5),
            Text('$prefix$amount'),
          ],
        ),
      ),
    );
  }
}

/// White speech bubble with an ink outline, pointing left at the shark.
class SharkBubble extends StatelessWidget {
  const SharkBubble({super.key, required this.text, this.fontSize = 14});

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: NaviColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NaviColors.ink, width: Sticker.border),
      ),
      child: Text(text, style: NaviText.body(fontSize, height: 1.3)),
    );
  }
}

/// Shark avatar next to a speech bubble.
class SharkTip extends StatelessWidget {
  const SharkTip({super.key, required this.text, this.sharkSize = 52});

  final String text;
  final double sharkSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Image.asset(
          'assets/images/navipet-open.png',
          width: sharkSize,
          height: sharkSize,
          fit: BoxFit.contain,
          semanticLabel: 'Your shark',
        ),
        const SizedBox(width: 10),
        Expanded(child: SharkBubble(text: text)),
      ],
    );
  }
}

/// XP / level progress bar: shallows track, kelp fill, ink outline.
class XpBar extends StatelessWidget {
  const XpBar({super.key, required this.value, this.height = 20, this.label});

  final double value;
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(v * 100).round()}%',
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: NaviColors.shallows,
          borderRadius: BorderRadius.circular(height / 2),
          border: Border.all(color: NaviColors.ink, width: 2.5),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v,
          heightFactor: 1,
          child: Container(
            decoration: BoxDecoration(
              color: NaviColors.kelp,
              border: v > 0 && v < 1
                  ? const Border(
                      right: BorderSide(color: NaviColors.ink, width: 2.5),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon-only sticker button (back, close, profile). 44px target.
class StickerIconButton extends StatelessWidget {
  const StickerIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.color = NaviColors.white,
    this.size = 44,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            margin: const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: NaviColors.ink, width: Sticker.border),
              boxShadow: Sticker.shadow(3),
            ),
            child: Icon(icon, color: NaviColors.ink, size: size * 0.48),
          ),
        ),
      ),
    );
  }
}

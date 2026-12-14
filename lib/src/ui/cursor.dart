import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/pointer.dart';
import 'copilot_theme.dart';

/// A small pointer arrow that glides to whatever the copilot is about to tap or fill,
/// presses it (a dip and a ring at its tip), with a tag beside it saying what it does.
class CopilotCursor extends StatefulWidget {
  const CopilotCursor({super.key, required this.theme});
  final CopilotTheme theme;

  @override
  State<CopilotCursor> createState() => _CopilotCursorState();
}

class _CopilotCursorState extends State<CopilotCursor> {
  static const _glide = Duration(milliseconds: 260);
  static const _arrow = Size(10, 14);
  Offset? _at;
  String _note = '';
  bool _press = true;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ValueListenableBuilder<PointerTarget?>(
          valueListenable: pointer,
          builder: (context, target, _) {
            final size = MediaQuery.sizeOf(context);
            if (target != null) {
              final r = target.rect;
              if (r != null) _at = Offset(r.center.dx, r.center.dy + r.height * 0.15);
              _note = target.note;
              _press = target.press;
            }
            final safe = MediaQuery.paddingOf(context);
            final raw = _at ??= Offset(size.width / 2, size.height / 2);
            final at = Offset(
              raw.dx.clamp(8, math.max(8, size.width - 24)),
              raw.dy.clamp(safe.top + 8, math.max(safe.top + 8, size.height - safe.bottom - 24)),
            );
            return AnimatedOpacity(
              opacity: target == null ? 0 : 1,
              duration: const Duration(milliseconds: 220),
              child: TweenAnimationBuilder<Offset>(
                tween: Tween(end: at),
                duration: _glide,
                curve: Curves.easeInOutCubic,
                builder: (context, p, _) => Stack(children: [
                  if (_note.isEmpty) Positioned(left: p.dx - 14, top: p.dy - 14, child: _Pulse(widget.theme.accent)),
                  Positioned(
                    left: p.dx - 10,
                    top: p.dy - 10,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(target),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 760),
                      builder: (_, t, __) => _cursor(target == null || !_press ? 1 : t, ring: _press),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomSingleChildLayout(
                      delegate: _BesideTip(p, MediaQuery.paddingOf(context)),
                      child: _tag(math.min(_press ? 180 : 230, size.width - 24)),
                    ),
                  ),
                ]),
              ),
            );
          },
        ),
      );

  /// [t]: 0 → 0.45 gliding, then the press.
  Widget _cursor(double t, {required bool ring}) {
    final press = !ring || t < 0.45 ? 0.0 : (t - 0.45) / 0.55;
    final dip = press < 0.25 ? press / 0.25 : 1 - (press - 0.25) / 0.75;
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(clipBehavior: Clip.none, children: [
        if (press > 0)
          Positioned(
            left: 10 - 9 * press,
            top: 10 - 9 * press,
            child: Container(
              width: 18 * press,
              height: 18 * press,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.theme.accent.withValues(alpha: 0.18 * (1 - press)),
                border: Border.all(color: widget.theme.accent.withValues(alpha: 1 - press), width: 1.5),
              ),
            ),
          ),
        Positioned(
          left: 10,
          top: 10,
          child: Transform.scale(
            scale: 1 - 0.18 * dip,
            alignment: Alignment.topLeft,
            child: CustomPaint(size: _arrow, painter: _ArrowPainter(widget.theme.accent, widget.theme.onAccent)),
          ),
        ),
      ]),
    );
  }

  Widget _tag(double maxWidth) => AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topLeft,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: _note.isEmpty
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(_note),
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.theme.accent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [BoxShadow(color: widget.theme.shadow, blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  child: Text(
                    _note,
                    maxLines: _press ? 1 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: widget.theme.onAccent,
                        decoration: TextDecoration.none),
                  ),
                ),
        ),
      );
}

class _Pulse extends StatefulWidget {
  const _Pulse(this.color);
  final Color color;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 28,
        child: AnimatedBuilder(
          animation: _beat,
          builder: (_, __) {
            final v = Curves.easeOut.transform(_beat.value);
            return Center(
              child: Container(
                width: 28 * (0.3 + 0.7 * v),
                height: 28 * (0.3 + 0.7 * v),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.22 * (1 - v)),
                  border: Border.all(color: widget.color.withValues(alpha: 0.6 * (1 - v)), width: 1.2),
                ),
              ),
            );
          },
        ),
      );
}

/// Puts the tag just below and right of the cursor's tip, kept inside the screen:
/// left of the tip near the right edge, above it near the bottom.
class _BesideTip extends SingleChildLayoutDelegate {
  _BesideTip(this.tip, this.safe);
  final Offset tip;
  final EdgeInsets safe;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    const margin = 8.0;
    final right = tip.dx + 10;
    final x = right + child.width <= size.width - margin ? right : tip.dx - 6 - child.width;
    final below = tip.dy + 14;
    final y = below + child.height <= size.height - safe.bottom - margin ? below : tip.dy - 8 - child.height;
    return Offset(
      x.clamp(margin, math.max(margin, size.width - margin - child.width)),
      y.clamp(safe.top + margin, math.max(safe.top + margin, size.height - safe.bottom - margin - child.height)),
    );
  }

  @override
  bool shouldRelayout(_BesideTip old) => old.tip != tip || old.safe != safe;
}

/// A slim pointer arrow; its tip is the top-left corner.
class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.fill, this.outline);
  final Color fill;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, h * 0.62)
      ..lineTo(w * 0.52, h * 0.7)
      ..lineTo(w * 0.28, h)
      ..close();
    canvas.drawShadow(path, const Color(0xFF000000), 2, false);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.fill != fill || old.outline != outline;
}

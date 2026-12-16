import 'dart:math' as math;
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';

/// The three first-run tips on the camera screen, in order.
enum Tip { shutter, sticker, save }

/// Which tip shows now, or none: tips follow what's on screen, so each one
/// appears once the step before it is done. Nothing shows once [tipsDone],
/// while the camera is off, during a scan, or when a scan found nothing.
Tip? tipFor({
  required bool tipsDone,
  required bool cameraOn,
  required bool frozen,
  required bool busy,
  required int stickers,
  required bool cardOpen,
}) {
  if (tipsDone || busy) return null;
  if (!frozen) return cameraOn ? Tip.shutter : null;
  if (stickers == 0) return null;
  return cardOpen ? Tip.save : Tip.sticker;
}

/// A photo was scanned and has no stickers.
bool nothingFound({
  required bool frozen,
  required bool busy,
  required bool scanned,
  required int stickers,
}) => frozen && !busy && scanned && stickers == 0;

/// A paper bubble pointing at [target], with a white halo around [halo]
/// (or [target], unless [haloed] is false). It sits above the target when there is room, else below.
/// [step] is "Tip 1 of 3"; with [onSkip] the footer offers "Skip tips".
/// It measures the targets after each frame, so it follows them when the
/// screen rebuilds.
class CoachMark extends StatefulWidget {
  const CoachMark({
    super.key,
    required this.target,
    required this.text,
    this.halo,
    this.circle = false,
    this.sub,
    this.step,
    this.onSkip,
    this.width = 280,
    this.haloed = true,
  });

  final bool haloed;

  final GlobalKey target;
  final GlobalKey? halo;

  /// Draws the halo as a circle (the shutter) instead of a rounded rect.
  final bool circle;
  final String text;
  final String? sub, step;
  final VoidCallback? onSkip;
  final double width;

  @override
  State<CoachMark> createState() => _CoachMarkState();
}

class _CoachMarkState extends State<CoachMark> {
  Rect? _target, _halo;

  static const _gap = 6.0, _arrow = 10.0, _maxBubble = 140.0;

  Rect? _measure(GlobalKey? key) {
    final me = context.findRenderObject() as RenderBox?;
    final it = key?.currentContext?.findRenderObject() as RenderBox?;
    if (me == null || it == null || !it.attached || !it.hasSize) return null;
    return MatrixUtils.transformRect(
      it.getTransformTo(me),
      Offset.zero & it.size,
    );
  }

  void _remeasure(Duration _) {
    if (!mounted) return;
    final target = _measure(widget.target);
    final halo = widget.haloed ? _measure(widget.halo ?? widget.target) : null;
    if (target != _target || halo != _halo) {
      setState(() {
        _target = target;
        _halo = halo;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback(_remeasure);
    final target = _target, halo = _halo;
    if (target == null) return const SizedBox.shrink();
    final top = MediaQuery.paddingOf(context).top;
    final above = target.top - _gap - _arrow - _maxBubble > top;
    final tip = above
        ? Offset(target.center.dx, target.top - _gap)
        : Offset(target.center.dx, target.bottom + _gap);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: CustomPaint(
            painter: _HaloPainter(
              halo,
              widget.circle,
              Colors.white,
              Theme.of(context).colorScheme.surface,
              tip,
              above,
            ),
          ),
        ),
        CustomSingleChildLayout(
          delegate: _BubbleLayout(tip, above, _arrow),
          child: SizedBox(width: widget.width, child: _bubble()),
        ),
      ],
    );
  }

  Widget _bubble() {
    final step = widget.step, sub = widget.sub, onSkip = widget.onSkip;
    final footer = step != null || onSkip != null;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 10,
      shadowColor: Colors.black87,
      borderRadius: BorderRadius.circular(Lume.radius),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 14, 12, footer ? 4 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.text,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            if (sub != null) ...[
              const SizedBox(height: 4),
              Text(
                sub,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
            ],
            if (footer)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      step ?? '',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onSkip != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onSurfaceVariant,
                        textStyle: const TextStyle(
                          fontFamily: Lume.font,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: onSkip,
                      child: const Text('Skip tips'),
                    )
                  else
                    const SizedBox(height: 40),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Puts the bubble's arrow edge at [tip], inside the screen sideways.
class _BubbleLayout extends SingleChildLayoutDelegate {
  _BubbleLayout(this.tip, this.above, this.arrow);

  final Offset tip;
  final bool above;
  final double arrow;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (tip.dx - child.width / 2).clamp(
      16.0,
      math.max<double>(16.0, size.width - 16 - child.width),
    );
    final y = above ? tip.dy - arrow - child.height + 1 : tip.dy + arrow - 1;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BubbleLayout old) =>
      old.tip != tip || old.above != above;
}

/// The halo around the highlighted control, and the bubble's arrow.
class _HaloPainter extends CustomPainter {
  _HaloPainter(
    this.target,
    this.circle,
    this.color,
    this.bubble,
    this.tip,
    this.above,
  );

  final Rect? target;
  final bool circle;
  final Color color, bubble;
  final Offset tip;
  final bool above;

  @override
  void paint(Canvas canvas, Size size) {
    final t = target;
    if (t != null) {
      final r = t.inflate(5);
      final shape = circle
          ? (Path()..addOval(r))
          : (Path()..addRRect(
              RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
            ));
      canvas.save();
      // Glow outside only, so the control keeps its own look.
      canvas.clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          shape,
        ),
      );
      canvas.drawPath(
        shape,
        Paint()
          ..color = color.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.restore();
      canvas.drawPath(
        shape,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    final x = tip.dx.clamp(36.0, math.max<double>(36.0, size.width - 36));
    final base = above ? tip.dy - 10 : tip.dy + 10;
    canvas.drawPath(
      Path()
        ..moveTo(x - 11, base)
        ..lineTo(x + 11, base)
        ..lineTo(x, tip.dy)
        ..close(),
      Paint()..color = bubble,
    );
  }

  @override
  bool shouldRepaint(_HaloPainter old) =>
      old.target != target ||
      old.tip != tip ||
      old.above != above ||
      old.bubble != bubble;
}

/// After a scan with nothing in it: advice, and a sample photo to try.
class NothingFoundCard extends StatelessWidget {
  const NothingFoundCard({super.key, required this.onSample});

  final VoidCallback onSample;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 10,
      shadowColor: Colors.black87,
      borderRadius: BorderRadius.circular(Lume.radius),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Nothing to name here',
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try a single object up close, like a cup or a plant, then tap the shutter again.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                textStyle: const TextStyle(
                  fontFamily: Lume.font,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: onSample,
              icon: const Icon(Icons.image_outlined, size: 20),
              label: const Text('Try a sample photo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The first saved word: a small card above the word card, not a takeover.
class FirstWordCard extends StatelessWidget {
  const FirstWordCard({
    super.key,
    required this.word,
    required this.picture,
    required this.onClose,
  });

  final String word;

  /// The word's cut-out, if it has one.
  final File? picture;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = this.picture;
    return Material(
      color: scheme.surface,
      elevation: 10,
      shadowColor: Colors.black,
      borderRadius: BorderRadius.circular(Lume.radius),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: picture == null
                      ? null
                      : Image.file(
                          picture,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                ),
                const Positioned(
                  right: -3,
                  bottom: -3,
                  child: SavedDot(size: 12),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Your first word!',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: word,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        const TextSpan(text: '  ·  saved to My words'),
                      ],
                    ),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 16,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              color: scheme.onSurfaceVariant,
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

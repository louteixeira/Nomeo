import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../engine/mirage_result.dart';
import '../words/word_store.dart';
import 'cut_out.dart';
import 'label_overlay.dart';
import 'theme.dart';

/// A kept photo with one object lit under a [sticker], as on the camera
/// screen, in the space that [top] and [bottom] leave free.
class ObjectInPhoto extends StatefulWidget {
  const ObjectInPhoto({
    super.key,
    required this.file,
    required this.object,
    required this.sticker,
    this.top = 0,
    this.bottom = 0,
    this.fill = false,
    this.onTap,
    this.onUnreadable,
  });

  final File file;
  final MirageObject object;

  /// What the sticker says: the word, or "?".
  final String sticker;
  final double top, bottom;

  /// Fills the box with the photo and doesn't zoom, for small ones.
  final bool fill;

  /// A tap on the object or its sticker.
  final VoidCallback? onTap;

  /// The file is no picture (any more).
  final VoidCallback? onUnreadable;

  @override
  State<ObjectInPhoto> createState() => _ObjectInPhotoState();
}

class _ObjectInPhotoState extends State<ObjectInPhoto> {
  late final _image = FileImage(widget.file);
  late final ImageStream _stream;
  late final _listener = ImageStreamListener(
    (info, _) {
      final size = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      );
      info.dispose();
      if (mounted) setState(() => _size = size);
    },
    onError: (e, _) {
      debugPrint('NOMEO could not read photo: $e');
      if (mounted) widget.onUnreadable?.call();
    },
  );

  /// The photo's size in pixels, which places the object; null until read.
  Size? _size;

  @override
  void initState() {
    super.initState();
    _stream = _image.resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    if (size == null) return const ColoredBox(color: Lume.night);
    final o = widget.object;
    final labels = [
      MirageObject(
        name: widget.sticker,
        box: o.box,
        outline: o.outline,
        score: o.score,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest;
        final map = CoverMapping(size, box);
        final view = Rect.fromLTRB(
          0,
          widget.top,
          box.width,
          // Large text or the keyboard may leave next to nothing free.
          math.max(widget.top + 80, box.height - widget.bottom),
        );
        return ClipRect(
          child: TweenAnimationBuilder<Matrix4>(
            tween: Matrix4Tween(
              end: zoomOnto(o.box, map, view, fill: widget.fill),
            ),
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            builder: (context, zoom, _) => Stack(
              fit: StackFit.expand,
              children: [
                // Laid out whole: zoomed out, no part may be missing.
                Transform(
                  transform: zoom,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fromRect(
                        rect: map.offset & map.shown,
                        child: Image(
                          image: _image,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ],
                  ),
                ),
                LabelOverlay(
                  labels: labels,
                  frameSize: size,
                  selected: 0,
                  onTap: (_) => widget.onTap?.call(),
                  zoom: zoom,
                  stickerArea: view.deflate(4),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Pans and zooms a photo, shown by [map], so that [object] sits centred in
/// [view]. Unlike the camera screen's zoom it goes out as far as the whole
/// photo, so a wide object is never cut off; with [fill] it only pans.
/// A photo smaller than [view] is centred in it; of a larger one no edge is
/// pulled inside.
Matrix4 zoomOnto(
  Rect object,
  CoverMapping map,
  Rect view, {
  bool fill = false,
}) {
  final r = map.rect(object), off = map.offset, shown = map.shown;
  final s = fill
      ? 1.0
      : math.max(
          math.min(view.width / shown.width, view.height / shown.height),
          math.min(
            1.6,
            math.min(view.width * 0.88 / r.width, view.height * 0.8 / r.height),
          ),
        );
  double along(double want, double off, double length, double from, double to) =>
      length * s <= to - from
      ? (from + to - length * s) / 2 - off * s
      : math.min(math.max(want, to - (off + length) * s), from - off * s);
  return Matrix4.identity()
    ..translateByDouble(
      along(view.center.dx - r.center.dx * s, off.dx, shown.width, view.left,
          view.right),
      along(view.center.dy - r.center.dy * s, off.dy, shown.height, view.top,
          view.bottom),
      0,
      1,
    )
    ..scaleByDouble(s, s, 1, 1);
}

/// [card] in its photo on a small tile, under [sticker]; without the photo,
/// its cut-out on white.
class SmallPhoto extends StatefulWidget {
  const SmallPhoto({
    super.key,
    required this.store,
    required this.card,
    required this.sticker,
    this.onTap,
  });

  final WordStore store;
  final WordCard card;
  final String sticker;
  final VoidCallback? onTap;

  @override
  State<SmallPhoto> createState() => _SmallPhotoState();
}

class _SmallPhotoState extends State<SmallPhoto> {
  /// The scene file that turned out to be no picture.
  String? _unreadable;

  @override
  Widget build(BuildContext context) {
    final store = widget.store, card = widget.card;
    final found = store.inPhoto(card);
    if (found != null && found.scene.file != _unreadable) {
      return ObjectInPhoto(
        key: ValueKey(found.scene.file),
        file: store.file(found.scene.file),
        object: found.object,
        sticker: widget.sticker,
        fill: true,
        onTap: widget.onTap,
        onUnreadable: () => setState(() => _unreadable = found.scene.file),
      );
    }
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.sticker,
                style: const TextStyle(
                  color: Lume.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: CutOut(store: store, picture: store.cutout(card))),
          ],
        ),
      ),
    );
  }
}

import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../words/word_store.dart';

/// One cut-out, or a quiet placeholder if the word has none.
class CutOut extends StatelessWidget {
  const CutOut({
    super.key,
    required this.store,
    required this.picture,
  });

  final WordStore store;
  final WordPicture? picture;

  @override
  Widget build(BuildContext context) {
    final picture = this.picture;
    if (picture == null) {
      return Icon(
        Icons.image_not_supported_outlined,
        color: Theme.of(context).colorScheme.outline,
      );
    }
    Widget image({Color? tint}) => Image.file(
      store.file(picture.file),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      color: tint,
      colorBlendMode: tint == null ? null : BlendMode.srcIn,
      errorBuilder: (context, _, _) => tint != null
          ? const SizedBox.shrink()
          : Icon(
              Icons.broken_image_outlined,
              color: Theme.of(context).colorScheme.outline,
            ),
    );
    // A soft shadow the shape of the cut-out, so it sits on the paper like
    // a sticker, and white things (a wall) don't vanish into it.
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.translate(
          offset: const Offset(0, 2),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
            child: image(tint: const Color(0x47000000)),
          ),
        ),
        image(),
      ],
    );
  }
}

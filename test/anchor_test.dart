import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/engine/anchor.dart';
import 'package:nomeo/engine/mirage_result.dart';

MirageObject obj(String name, Rect box) =>
    MirageObject(name: name, box: box, outline: const [], score: 1);

void main() {
  test('a desk sticker avoids the mouse sitting on the desk centre', () {
    final desk = obj('desk', const Rect.fromLTRB(0, 0, 1, 1));
    final mouse = obj('mouse', const Rect.fromLTRB(0.3, 0.3, 0.7, 0.7));
    final [deskAt, mouseAt] =
        stickerAnchors([desk, mouse], const Size(1000, 1000));
    expect(mouse.box.contains(deskAt), isFalse);
    expect(mouse.box.contains(mouseAt), isTrue);
  });

  test('anchor stays inside an L-shaped outline', () {
    // L shape: bottom bar plus left column; the box centre is outside it.
    final l = MirageObject(
      name: 'sofa',
      box: const Rect.fromLTRB(0, 0, 1, 1),
      outline: const [
        Offset(0, 0), Offset(0.3, 0), Offset(0.3, 0.7), Offset(1, 0.7),
        Offset(1, 1), Offset(0, 1),
      ],
      score: 1,
    );
    final at = stickerAnchors([l], const Size(100, 100)).single;
    expect(at.dx < 0.3 || at.dy > 0.7, isTrue);
  });
}

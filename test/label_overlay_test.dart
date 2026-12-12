import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/ui/label_overlay.dart';

void main() {
  /// The bookmark in the visible detail row (an invisible copy sits above).
  Finder icon(IconData i) => find.descendant(
      of: find.byKey(const ValueKey('details')).last, matching: find.byIcon(i));

  Future<void> pump(WidgetTester tester, Widget sticker) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: sticker))));

  testWidgets('tapping a sticker does not save; the bookmark does',
      (tester) async {
    var taps = 0, saves = 0;
    await pump(
      tester,
      WordSticker(
        name: 'Tasse',
        details: const ['weiß'],
        selected: true,
        onTap: () => taps++,
        onSave: () => saves++,
      ),
    );
    await tester.tap(find.text('Tasse'));
    expect((taps, saves), (1, 0));
    expect(icon(Icons.bookmark_border), findsOneWidget);
    await tester.tap(icon(Icons.bookmark_border));
    expect((taps, saves), (1, 1));
  });

  testWidgets('a saved word shows a filled bookmark', (tester) async {
    await pump(
      tester,
      WordSticker(
        name: 'Tasse',
        selected: true,
        saved: true,
        onTap: () {},
        onSave: () {},
      ),
    );
    expect(icon(Icons.bookmark), findsOneWidget);
    expect(icon(Icons.bookmark_border), findsNothing);
  });

  testWidgets('no bookmark until selected', (tester) async {
    await pump(
      tester,
      WordSticker(name: 'Tasse', selected: false, onTap: () {}, onSave: () {}),
    );
    expect(find.byIcon(Icons.bookmark_border), findsNothing);
  });
}

import 'dart:ui';

import '../engine/mirage_result.dart';

/// The photo that ships with the app (a cat asleep on a sofa, CC0, from
/// Wikimedia Commons): the welcome screen shows it already labelled, and
/// "Try a sample photo" scans it for real.
const sampleAsset = 'assets/onboarding/cat_sofa.jpg';

/// The proportions the outlines below were drawn on.
const sampleFrame = Size(1280, 1707);

/// What the cat is called in each language, for the language list.
String sampleWord(String language) => _names[language]![0];

/// The welcome screen's stickers in [language]. Mirage isn't loaded yet when
/// it shows, so the outlines and names are stored here.
List<MirageObject> sampleObjects(String language) {
  final names = _names[language] ?? _names['fr']!;
  return [
    for (var i = 0; i < _outlines.length; i++) _object(names[i], _outlines[i]),
  ];
}

/// Cat, sofa, cushion, paw, tail.
const _names = {
  'de': ['die Katze', 'das Sofa', 'das Kissen', 'die Pfote', 'der Schwanz'],
  'fr': ['le chat', 'le canapé', 'le coussin', 'la patte', 'la queue'],
  'es': ['el gato', 'el sofá', 'el cojín', 'la pata', 'la cola'],
  'it': ['il gatto', 'il divano', 'il cuscino', 'la zampa', 'la coda'],
  'nl': ['de kat', 'de bank', 'het kussen', 'de poot', 'de staart'],
  'pl': ['kot', 'kanapa', 'poduszka', 'łapa', 'ogon'],
  'en': ['the cat', 'the sofa', 'the cushion', 'the paw', 'the tail'],
};

/// Outlines in [sampleFrame] pixels, as flat x, y lists.
const _outlines = [
  [
    110, 980, 160, 880, 260, 800, 400, 720, 560, 680, 760, 690, 950, 760, //
    1080, 880, 1140, 1050, 1100, 1150, 950, 1200, 800, 1240, 700, 1290,
    560, 1290, 430, 1310, 370, 1280, 380, 1220, 300, 1220, 200, 1200,
    190, 1130, 130, 1040,
  ],
  [0, 195, 900, 190, 990, 130, 1280, 240, 1280, 1707, 0, 1707],
  [
    0, 430, 120, 450, 300, 560, 470, 700, 300, 780, 170, 880, 110, 990, //
    130, 1100, 60, 1200, 0, 1260,
  ],
  [360, 1210, 450, 1150, 560, 1160, 600, 1250, 480, 1300, 380, 1290],
  [760, 1150, 850, 1080, 950, 1110, 940, 1200, 850, 1250, 770, 1240],
];

MirageObject _object(String name, List<int> px) {
  final points = [
    for (var i = 0; i + 1 < px.length; i += 2)
      Offset(px[i] / sampleFrame.width, px[i + 1] / sampleFrame.height),
  ];
  var box = Rect.fromPoints(points.first, points.first);
  for (final p in points) {
    box = box.expandToInclude(Rect.fromPoints(p, p));
  }
  return MirageObject(name: name, box: box, outline: points, score: 1);
}

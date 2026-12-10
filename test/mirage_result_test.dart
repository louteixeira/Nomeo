import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/engine/mirage_result.dart';

void main() {
  test('parses Mirage output (0–1000 corners, flat mask)', () {
    const raw = '''{
      "scene": {"setting": "kitchen", "lighting": "daylight"},
      "objects": [
        {"id": 1, "name": "mug", "bbox": [100, 200, 300, 600], "score": 0.5,
         "mask": [100,200, 300,200, 300,600, 100,600]},
        {"id": 2, "name": "table", "bbox": [0, 500, 1000, 1000], "score": 0.9},
        {"name": "", "bbox": [1, 2, 3, 4]}
      ]
    }''';
    final s = parseMirage(raw);
    expect(s.objects.map((o) => o.name), ['table', 'mug']); // by score
    final mug = s.objects[1];
    expect(mug.box.left, closeTo(0.1, 1e-9));
    expect(mug.box.bottom, closeTo(0.6, 1e-9));
    expect(mug.outline, hasLength(4));
    expect(mug.outline[1].dx, closeTo(0.3, 1e-9));
    expect(s.objects[0].outline, isEmpty);
    expect(s.caption, 'kitchen · daylight');
  });

  test('stickers: one per name, best score, low scores hidden', () {
    MirageObject o(String n, double s) => MirageObject(
        name: n, box: const Rect.fromLTWH(0, 0, 0.1, 0.1), outline: const [], score: s);
    final picked = pickStickers([
      o('button', 0.33), o('button', 0.42), o('Button', 0.40),
      o('toy dog', 0.65), o('logo', 0.30),
    ]);
    expect(picked.map((p) => '${p.name} ${p.score}'), ['toy dog 0.65', 'button 0.42']);
  });

  test('non-object JSON gives an empty scan', () {
    expect(parseMirage('[]').objects, isEmpty);
  });

  test('detail words: description values then position, empty ones dropped', () {
    // Shape of a German scan from branch #250 (COCO 000000039769).
    const raw = '''{
      "scene": {"setting": "innen", "surface": "rosa Decke"},
      "objects": [
        {"id": 3, "name": "Hund", "bbox": [535, 78, 981, 776], "score": 0.72,
         "position": "links",
         "description": {"color": "grau und weiß", "pattern": "gefleckt",
                         "posture": "liegend"}},
        {"id": 1, "name": "Etikett", "bbox": [59, 149, 267, 242], "score": 0.579,
         "position": "auf dem Hund", "description": null},
        {"id": 5, "name": "Decke", "bbox": [2, 7, 998, 1000], "score": 0.674,
         "position": " ", "description": {"color": "rosa", "material": ""}},
        {"id": 6, "name": "Schüssel", "bbox": [1, 2, 3, 4], "score": 0.5}
      ]
    }''';
    final d = {for (final o in parseMirage(raw).objects) o.name: o.details};
    expect(d['Hund'], ['grau und weiß', 'gefleckt', 'liegend', 'links']);
    expect(d['Etikett'], ['auf dem Hund']);
    expect(d['Decke'], ['rosa']);
    expect(d['Schüssel'], isEmpty);
  });
}

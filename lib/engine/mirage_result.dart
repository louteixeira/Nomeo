import 'dart:convert';
import 'dart:ui';

/// One object Mirage found. Coordinates are normalised to 0..1 of the image.
class MirageObject {
  const MirageObject({
    required this.name,
    required this.box,
    required this.outline,
    required this.score,
    this.details = const [],
  });

  final String name;
  final Rect box;

  /// Outline as normalised points; empty if Mirage sent no mask.
  final List<Offset> outline;
  final double score;

  /// Detail words in the target language, as Mirage wrote them: the
  /// description values (colour, material, pattern, posture…) then the
  /// position. Empty fields are left out.
  final List<String> details;
}

/// What the parser hands the app: the objects plus a caption.
class MirageScan {
  const MirageScan({
    required this.objects,
    required this.caption,
    required this.raw,
  });

  final List<MirageObject> objects;
  final String? caption;

  /// The engine's JSON, kept for the debug sheet.
  final String raw;
}

/// Parses `cactus_describe` output:
/// `{"scene": {...}, "objects": [{"name", "bbox": [x1,y1,x2,y2], "score",
/// "mask": [x,y,x,y,...], "position": "links",
/// "description": {"color": "grau und weiß", "pattern": "gefleckt"}}]}`,
/// coordinates on a 0–1000 scale; position and description may be null.
MirageScan parseMirage(String raw) {
  final json = jsonDecode(raw);
  if (json is! Map<String, dynamic>) {
    return MirageScan(objects: const [], caption: null, raw: raw);
  }
  final objects = [
    for (final o in json['objects'] as List? ?? const [])
      ?_object(o),
  ]..sort((a, b) => b.score.compareTo(a.score));
  final scene = json['scene'];
  final caption = scene is Map && scene.isNotEmpty ? scene.values.join(' · ') : null;
  return MirageScan(objects: objects, caption: caption, raw: raw);
}

MirageObject? _object(Object? o) {
  if (o is! Map) return null;
  final name = '${o['name'] ?? ''}'.trim();
  final b = o['bbox'];
  if (name.isEmpty || b is! List || b.length != 4) return null;
  final [x1, y1, x2, y2] = [for (final v in b) (v as num) / 1000];
  final mask = o['mask'];
  return MirageObject(
    name: name,
    box: Rect.fromLTRB(x1, y1, x2, y2),
    outline: [
      if (mask is List)
        for (var i = 0; i + 1 < mask.length; i += 2)
          Offset((mask[i] as num) / 1000, (mask[i + 1] as num) / 1000),
    ],
    score: (o['score'] as num? ?? 1).toDouble(),
    details: [
      if (o['description'] case final Map d)
        for (final v in d.values) ?_word(v),
      ?_word(o['position']),
    ],
  );
}

String? _word(Object? v) {
  final w = v is String ? v.trim() : '';
  return w.isEmpty ? null : w;
}

/// Mirage scores below this are mostly small parts and guesses
/// (buttons, logos, stray text at 0.32–0.38 in our test scans).
const double kMinStickerScore = 0.35;

/// Which objects get a sticker: score at least [minScore], and one per name
/// (the highest-scoring), since a learner needs "button" once, not six times.
/// The debug sheet still lists everything Mirage returned.
List<MirageObject> pickStickers(List<MirageObject> objects,
    {double minScore = kMinStickerScore}) {
  final seen = <String>{};
  final sorted = [...objects]..sort((a, b) => b.score.compareTo(a.score));
  return [
    for (final o in sorted)
      if (o.score >= minScore && seen.add(o.name.trim().toLowerCase())) o,
  ];
}

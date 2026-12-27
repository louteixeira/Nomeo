import 'dart:async';
import 'dart:typed_data';

import 'glossary.dart';

// Plain Dart (no Flutter): tool/benchmark/rules.dart scores these exact
// rules on labelled photos, so the app and the benchmark can't drift.

/// A box in normalised image coordinates (0..1, or any one scale).
typedef Box = ({double left, double top, double right, double bottom});

/// One object of the second scan: its name in the main language and box.
typedef Named = ({String name, Box box});

/// Boxes at least this similar (intersection over union) are the same
/// object in both scans.
const matchIou = 0.5;

/// Intersection over union of two boxes: 1 for the same box, 0 apart.
double iou(Box a, Box b) {
  final ix =
      (a.right < b.right ? a.right : b.right) -
      (a.left > b.left ? a.left : b.left);
  final iy =
      (a.bottom < b.bottom ? a.bottom : b.bottom) -
      (a.top > b.top ? a.top : b.top);
  final i = (ix > 0 ? ix : 0) * (iy > 0 ? iy : 0);
  final u =
      (a.right - a.left) * (a.bottom - a.top) +
      (b.right - b.left) * (b.bottom - b.top) -
      i;
  return u > 0 ? i / u : 0;
}

/// The object of [others] whose box overlaps [box] most (the first on a
/// tie), with its IoU; null with 0 when none overlaps.
(Named?, double) bestMatch(Box box, List<Named> others) {
  Named? best;
  var score = 0.0;
  for (final o in others) {
    final s = iou(box, o.box);
    if (s > score) (best, score) = (o, s);
  }
  return (best, score);
}

/// The second scan's [name] (in [into]) as the translation of [word], when
/// the glossary, as the referee, agrees they mean the same; else null. In
/// English the name must be one of the word's Wiktionary senses; in another
/// language either its English (from [main], the glossary of [into]) is, or
/// it is the glossary's own translation of [word] into [into].
///
/// Knowing only the name's head is no agreement: Schranktür is a door (≈),
/// but porte doesn't mean Schranktür. When only the head of [word] is known
/// (red chair → chair), a name can agree with no more than that head, so the
/// translation stays partial ("≈ Stuhl").
Translation? referee({
  required Glossary learn,
  required Glossary? main,
  required String into,
  required String word,
  required String name,
}) {
  final Translation? en = into == 'en'
      ? Translation(name)
      : main?.translate(name, 'en');
  if (en != null &&
      !en.partial &&
      learn.senses(word).contains(norm(en.text))) {
    // For English, the sense is the whole word itself, never its head.
    final head =
        learn.language != 'en' &&
        (learn.translate(word, 'en')?.partial ?? false);
    return Translation(name, partial: head);
  }
  final mine = learn.translate(word, into);
  if (mine != null && !mine.english && norm(mine.text) == norm(name)) {
    return Translation(name, partial: mine.partial);
  }
  return null;
}

/// What the word card shows for one object, and how it was chosen.
class Choice {
  const Choice(
    this.translation,
    this.level, {
    this.scanName,
    this.agreed = false,
  });

  /// Null: nothing known, only "Look up".
  final Translation? translation;
  final Level level;

  /// The second scan's name at the same spot, when a box matched.
  final String? scanName;
  final bool agreed;
}

/// The card's translation of [word] (at [box]) into [into]: the second
/// scan's name at the same spot when the referee agrees, else the glossary
/// chain (exact → plural's word → ≈ head → EN → nothing). [second] empty or
/// null means there was no second scan.
Choice chooseTranslation({
  required Glossary learn,
  required Glossary? main,
  required String into,
  required String word,
  required Box box,
  List<Named>? second,
}) {
  final (m, s) = bestMatch(box, second ?? const []);
  final name = m != null && s >= matchIou ? m.name : null;
  if (name != null) {
    final agreed = referee(
      learn: learn,
      main: main,
      into: into,
      word: word,
      name: name,
    );
    if (agreed != null) {
      return Choice(agreed, Level.scan, scanName: name, agreed: true);
    }
  }
  final (t, level) = learn.lookup(word, into);
  return Choice(t, level, scanName: name);
}

/// What the second scan asks Mirage for: only names and boxes, the same
/// options tool/benchmark/scan.py uses.
const secondScanOptions = <String, Object?>{
  'sections': ['objects'],
  'fields': ['bbox', 'score'],
  'max_objects': 24,
};

/// One photo's second scan and the glossaries that referee it: started
/// once the first scan's stickers are up, [ready] once all are in. A failed
/// scan counts as no second scan, so the glossary answers alone.
class SecondScan {
  SecondScan({
    required this.into,
    required Future<List<Named>> scan,
    required Future<Glossary> learn,
    Future<Glossary>? main,
  }) {
    done = () async {
      final (objects, l, m) = await (
        scan.then<List<Named>?>((v) => v, onError: (_) => null),
        learn.then<Glossary?>((v) => v, onError: (_) => null),
        (main ?? Future<Glossary?>.value()).then<Glossary?>(
          (v) => v,
          onError: (_) => null,
        ),
      ).wait;
      _objects = objects ?? const [];
      _learn = l;
      _main = m;
      _ready = true;
    }();
  }

  /// The main language, the second scan's.
  final String into;
  late final Future<void> done;

  bool _ready = false;
  List<Named> _objects = const [];
  Glossary? _learn, _main;

  bool get ready => _ready;

  /// The second scan's objects, once [ready].
  List<Named> get objects => _objects;

  /// [word]'s card translation; null while not [ready].
  Choice? choose(String word, Box box) {
    if (!_ready) return null;
    final learn = _learn;
    if (learn == null) return const Choice(null, Level.lookup);
    return chooseTranslation(
      learn: learn,
      main: _main,
      into: into,
      word: word,
      box: box,
      second: _objects,
    );
  }
}

/// The two scans of one frozen photo, newest run wins: the first in the
/// learning language (its result gives the stickers), then the second in
/// the main language (its [second] gives the card's translation). A run
/// started meanwhile (a language change, another photo) makes an older
/// run's results drop out. Until a run's first scan succeeds, [second] stays
/// the one that goes with the stickers still on screen.
class PhotoScans<T> {
  PhotoScans({
    required this.firstScan,
    required this.secondScan,
    required this.glossary,
  });

  final Future<T> Function(Uint8List jpeg, String learn) firstScan;
  final Future<List<Named>> Function(Uint8List jpeg, String into) secondScan;
  final Future<Glossary> Function(String code) glossary;

  int _run = 0;

  /// The second scan that goes with the latest first scan that succeeded.
  SecondScan? get second => _second;
  SecondScan? _second;

  /// Scans [jpeg] in [learn], then starts the second scan in [into]. Null
  /// when a newer run started before the first scan finished or failed. When
  /// the newest run's first scan fails, [second] stays as it was.
  Future<T?> run(Uint8List jpeg, String learn, String into) async {
    final run = ++_run;
    final T result;
    try {
      result = await firstScan(jpeg, learn);
    } catch (_) {
      if (run != _run) return null;
      rethrow;
    }
    if (run != _run) return null;
    _second = SecondScan(
      into: into,
      scan: secondScan(jpeg, into),
      learn: glossary(learn),
      main: into == 'en' ? null : glossary(into),
    );
    return result;
  }

  /// Drops the current run (the photo is gone).
  void clear() {
    _run++;
    _second = null;
  }
}

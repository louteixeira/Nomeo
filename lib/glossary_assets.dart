import 'dart:isolate';

import 'package:flutter/services.dart';

import 'glossary.dart';

final _cache = <String, Future<Glossary>>{};

/// The glossary for [language], read once from the app's assets in the
/// background and kept.
Future<Glossary> loadGlossary(String language) =>
    _cache[language] ??= () async {
      final data = await rootBundle.load('assets/glossary/$language.tsv.gz');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      return Isolate.run(() => Glossary.decode(language, bytes));
    }();

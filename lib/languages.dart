class Language {
  const Language(this.code, this.name, this.english, this.ttsLocales);

  /// Passed to Mirage's `language` option.
  final String code;

  /// Name in the language itself.
  final String name;

  /// Name in English, under [name] on the language list.
  final String english;

  /// Preferred text-to-speech locales, best first.
  final List<String> ttsLocales;
}

/// The languages Mirage describes images in.
const languages = [
  Language('de', 'Deutsch', 'German', ['de-DE']),
  Language('fr', 'Français', 'French', ['fr-FR']),
  Language('es', 'Español', 'Spanish', ['es-ES', 'es-MX']),
  Language('it', 'Italiano', 'Italian', ['it-IT']),
  Language('nl', 'Nederlands', 'Dutch', ['nl-NL', 'nl-BE']),
  Language('pl', 'Polski', 'Polish', ['pl-PL']),
  Language('en', 'English', 'English', ['en-US', 'en-GB']),
];

/// The languages a translation can be shown in, the reader's own ("I
/// speak…"): Mirage's, plus Portuguese (Portugal), which it can't write.
const mainLanguages = [
  Language('pt', 'Português', 'Portuguese', ['pt-PT']),
  Language('en', 'English', 'English', ['en-GB', 'en-US']),
  Language('de', 'Deutsch', 'German', ['de-DE']),
  Language('fr', 'Français', 'French', ['fr-FR']),
  Language('es', 'Español', 'Spanish', ['es-ES']),
  Language('it', 'Italiano', 'Italian', ['it-IT']),
  Language('nl', 'Nederlands', 'Dutch', ['nl-NL']),
  Language('pl', 'Polski', 'Polish', ['pl-PL']),
];

/// The languages to offer someone who speaks [ownLanguage]: all but their
/// own, which they don't need to learn.
List<Language> learnable(String ownLanguage) => [
  for (final l in languages)
    if (l.code != ownLanguage) l,
];

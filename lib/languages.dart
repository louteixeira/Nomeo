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

/// The languages to offer someone whose phone speaks [phoneLanguage]: all
/// but their own, which they don't need to learn.
List<Language> learnable(String phoneLanguage) => [
  for (final l in languages)
    if (l.code != phoneLanguage) l,
];

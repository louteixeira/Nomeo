class Language {
  const Language(this.code, this.name, this.ttsLocales);

  /// Passed to Mirage's `language` option.
  final String code;

  /// Name in the language itself.
  final String name;

  /// Preferred text-to-speech locales, best first.
  final List<String> ttsLocales;
}

/// The languages Mirage describes images in.
const languages = [
  Language('de', 'Deutsch', ['de-DE']),
  Language('fr', 'Français', ['fr-FR']),
  Language('es', 'Español', ['es-ES', 'es-MX']),
  Language('it', 'Italiano', ['it-IT']),
  Language('nl', 'Nederlands', ['nl-NL', 'nl-BE']),
  Language('pl', 'Polski', ['pl-PL']),
  Language('en', 'English', ['en-US', 'en-GB']),
];

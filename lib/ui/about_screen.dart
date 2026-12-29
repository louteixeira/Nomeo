import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// What Nomeo is built from: the credits the data's licences ask for, and
/// the licence page.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _body = TextStyle(
    color: Lume.graphite,
    fontSize: 16,
    height: 1.45,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            const Wordmark(),
            const SizedBox(height: 24),
            const Text(
              'Nomeo names and translates on your phone, with no account and no network. Only “Look up” opens the web.',
              style: _body,
            ),
            const SizedBox(height: 28),
            const Text(
              'Translations',
              style: TextStyle(
                color: Lume.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(wiktionaryCredit, style: _body),
            const SizedBox(height: 28),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'Nomeo',
                ),
                child: const Text('Licences'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The attribution Wiktionary's licence asks for, on the About screen and
/// the licence page.
const wiktionaryCredit =
    'Translations are checked with Wiktionary (en.wiktionary.org), by its '
    'contributors, via Kaikki.org. Its data is used and adapted under the '
    'Creative Commons Attribution-ShareAlike 4.0 licence (CC BY-SA 4.0); '
    'the word lists in the app stay under that licence.';

/// Lists the glossary's licence on the app's licence page.
void registerGlossaryLicence() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['Wiktionary (translations)'],
        '$wiktionaryCredit\n\nhttps://creativecommons.org/licenses/by-sa/4.0/');
  });
}

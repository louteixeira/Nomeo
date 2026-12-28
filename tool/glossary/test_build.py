"""python3 -m unittest discover tool/glossary: build.py's choice of words, on
a few entries as Wiktionary has them."""
import json
import os
import tempfile
import unittest

from build import MAIN, Tables, entry

GERMAN = {
    "Bäcker": ["agent noun of backen: one who bakes"],
    "Bäckerin": ["baker (female)"],
    "Königin": ["queen (monarch)"],
    "Pokal": ["goblet", "trophy"],
    "Tasse": ["cup"],
}
ENGLISH = [
    ["baker", "person who bakes", {"de": ["Bäcker", "Bäckerin"], "fr": ["boulanger", "boulangère"]}],
    ["queen", "female monarch", {"de": ["Königin"], "fr": ["reine"]}],
    ["cup", "vessel", {"de": ["Pokal", "Tasse"], "fr": ["tasse"]}],
]


class Choice(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        for lang in MAIN:
            nouns = {w: [[g, []] for g in gs] for w, gs in GERMAN.items()} if lang == "de" else {}
            self.write(f"nouns-{lang}.json", {"nouns": nouns, "forms": {}})
        self.write("en-tr.json", ENGLISH)
        self.tables = Tables(self.dir.name)

    def write(self, name, value):
        with open(os.path.join(self.dir.name, name), "w", encoding="utf-8") as f:
            json.dump(value, f)

    def german(self, french, gloss):
        return entry("fr", french, {french: [[gloss, []]]}, self.tables, {})[1]["de"]

    def test_the_general_word_not_its_female_form(self):
        self.assertEqual(self.german("boulanger", "baker"), "Bäcker")

    def test_a_female_meaning_keeps_its_word(self):
        self.assertEqual(self.german("reine", "queen"), "Königin")

    def test_the_word_whose_own_entry_agrees(self):
        self.assertEqual(self.german("tasse", "cup"), "Tasse")


if __name__ == "__main__":
    unittest.main()

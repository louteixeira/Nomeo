"""python3 -m unittest discover tool/glossary: build.py on a few entries as
Wiktionary has them."""
import unittest

from build import build, key, meanings, read


def noun(word, *glosses, **more):
    return {"word": word, "senses": [{"glosses": [g]} for g in glosses], **more}


def translation(code, word, sense):
    return {"code": code, "word": word, "sense": sense}


class Build(unittest.TestCase):
    def setUp(self):
        self.lines = build({
            "de": read([
                noun("Boden", "ground, soil", "floor", "attic, garret, loft",
                     forms=[{"form": "B\u00f6den", "tags": ["plural"]},
                            {"form": "B\u00f6dens", "tags": ["genitive", "plural"]}]),
                noun("Fu\u00dfboden", "synonym of Boden"),
            ]),
            "fr": read([{"word": "sols", "senses": [
                {"glosses": ["plural of sol"], "tags": ["form-of", "plural"], "form_of": [{"word": "sol"}]}]}]),
            "en": read([noun("floor", "bottom of a room", translations=[
                translation("de", "Boden", "bottom"), translation("fr", "sol", "bottom"),
                translation("fr", "\u00e9tage", "storey")])]),
        })

    def test_every_meaning_in_wiktionarys_order_then_the_tables(self):
        self.assertIn("Boden\tground|soil|floor|attic|garret|loft|#1", self.lines["de"])

    def test_a_synonym_means_what_its_word_does(self):
        self.assertIn("Fu\u00dfboden\tground|soil|floor|attic|garret|loft", self.lines["de"])

    def test_a_table_joins_its_words_and_only_those(self):
        self.assertEqual(self.lines["fr"], ["sol\t#1", "\u00e9tage\t#2", "=sols\tsol"])
        self.assertEqual(self.lines["en"], ["floor\tfloor|#1|#2"])

    def test_plurals_but_not_of_other_cases(self):
        self.assertEqual([l for l in self.lines["de"] if l.startswith("=")], ["=B\u00f6den\tBoden"])

    def test_meanings_are_the_short_parts_of_a_definition(self):
        self.assertEqual(meanings("bench (which people sit on); a pew, etc."), ["bench", "pew"])
        self.assertEqual(meanings("a large vessel used for carrying water"), [])
        self.assertEqual(key("A street-light"), key("streetlight"))


if __name__ == "__main__":
    unittest.main()

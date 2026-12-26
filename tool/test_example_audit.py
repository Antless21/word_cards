import copy
import unittest

if __package__:
    from .example_audit import audit
else:
    from example_audit import audit


def word(en, text=None, pos="noun", suffix=""):
    return dict(id=en+suffix, en=en, pos=pos, ru=["слово"],
                examples=[dict(en=text, ru="Текст.")] if text else [])


class ExampleChecks(unittest.TestCase):
    def test_phrase_or_noun_or_hyphen_only_when_adjacent(self):
        for target, sentence in [("pal", "I want a PEN pal."),
                                 ("ice", "Ice cream is cold."),
                                 ("bus", "Which bus stop?"),
                                 ("bus", "There are two bus stops."),
                                 ("ice", "An ice-cold drink."),
                                 ("free", "Sugar‑free.")]:
            nouns = [word("cream"), word("stop")]
            report = audit([word(target, sentence), *nouns], ["pen pal"])
            self.assertEqual(len(report), 1, sentence)
            self.assertEqual(report[0]["type"], "example_uses_idiom")
            self.assertIn("пример-идиома", report[0]["reason"])

    def test_no_substrings_or_punctuation_crossing(self):
        self.assertEqual(audit([word("pal", "Hi, pal! Stop there, Paul."),
                                word("stop"), word("pen")], ["pen pal"]), [])
        self.assertEqual(audit([word("car", "A cartoon, a car.")], ["a cartoon"]), [])

    def test_missing_and_shared_examples_across_ids_are_distinct(self):
        a = dict(id="x", en="run", senses=[
            dict(pos="noun", primary=True, ru=["бег"], example=dict(en="Run!", ru="Беги!")),
            dict(pos="verb", ru=["бежать"], example=None)])
        b = dict(id="y", en="run", senses=[
            dict(pos="verb", primary=True, ru=["бегать"], example=dict(en="run.", ru="Бегать."))])
        before = copy.deepcopy([a, b])
        report = audit([a, b], [])
        self.assertEqual([r["type"] for r in report], ["missing_example", "duplicate_example"])
        self.assertEqual(before, [a, b])

    def test_nested_and_legacy_examples_are_not_reported_twice(self):
        ex = dict(en="My pen pal.", ru="Друг по переписке.")
        w = dict(id="pal", en="pal", examples=[ex], senses=[
            dict(pos="noun", primary=True, ru=["друг"], example=ex)])
        self.assertEqual(len(audit([w], ["pen pal"])), 1)

    def test_phrase_files_and_nested_examples_in_read_only_audit(self):
        import json
        from pathlib import Path
        from tempfile import TemporaryDirectory
        if __package__:
            from .example_audit import audit_assets
        else:
            from example_audit import audit_assets
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "words").mkdir()
            (root / "phrases").mkdir()
            (root / "phrases.json").write_text('[{"en":"pen pal"}]', encoding="utf-8")
            (root / "phrases" / "travel.json").write_text('[{"en":"get rid of"}]', encoding="utf-8")
            rows = [word("pal", "He is my pen pal."), word("rid", "I want to get rid of it.", "verb")]
            rows.append(dict(id="art_n", en="art", senses=[
                dict(pos="noun", primary=True, ru=["искусство"],
                     example=dict(en="A cart.", ru="Телега."))]))
            (root / "words" / "a1.json").write_text(json.dumps(rows), encoding="utf-8")
            before = {p: p.read_bytes() for p in root.rglob("*.json")}
            report = audit_assets(root)
            self.assertEqual([(r["id"], r["type"]) for r in report], [
                ("pal", "example_uses_idiom"), ("rid", "example_uses_idiom"),
                ("art_n", "example_does_not_match_sense")])
            self.assertEqual(before, {p: p.read_bytes() for p in root.rglob("*.json")})

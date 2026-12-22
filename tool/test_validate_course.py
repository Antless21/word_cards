"""Run with python3 -m unittest tool.test_validate_course."""
import json
import tempfile
import unittest
from pathlib import Path

if __package__:
    from .validate_course import ASSETS, Validator, validate
else:
    from validate_course import ASSETS, Validator, validate


CHOICE = dict(type="cloze_choice", sentence="I drink ___.", ru="Я пью воду.",
              options=["water", "tea", "hungry"], answer="water")


class CourseChecks(unittest.TestCase):
    def check(self, item):
        check = Validator()
        check.pos.update(water={"noun"}, tea={"noun"}, hungry={"adjective"})
        check.translations.update(water={"вода"}, tea={"чай"})
        check.exercise(item, "урок 1, задание 3")
        return check

    def test_only_shared_pos_is_flagged_for_known_options(self):
        check = self.check(CHOICE)
        self.assertEqual(check.errors, [])
        self.assertEqual(len(check.warnings), 1)
        self.assertIn("I drink tea.", check.warnings[0])
        self.assertIn("задание 3", check.warnings[0])

    def test_grammar_choice(self):
        form = dict(type="choose_form", sentence="I ___ ready.", options=["is", "am"], answer="am")
        self.assertFalse(self.check(form).errors)
        self.assertTrue(self.check(dict(form, sentence="___ ___")).errors)
        fix = dict(type="fix_mistake", sentence="He tired.", answer="He is tired.",
                   options=["He is tired.", "He are tired.", "He am tired."])
        self.assertFalse(self.check(fix).errors)
        self.assertTrue(self.check(dict(fix, sentence=fix["answer"])).errors)
        self.assertTrue(self.check(dict(fix, options=fix["options"][:2])).errors)

    def test_sentence_multiset(self):
        item = dict(type="build_sentence", ru="Я делаю.", words=["I", "do", "do", "it"],
                    answers=["I do do it."])
        self.assertFalse(self.check(item).errors)
        self.assertTrue(self.check(dict(item, answers=["I do it."])).errors)
        self.assertTrue(self.check(dict(item, answers=["I do do it.", "I do do it"])).errors)

    def test_listening(self):
        item = dict(type="listen_choose", audio="water", translation=True, answer="вода",
                    options=["вода", "хлеб", "молоко", "сыр"])
        self.assertFalse(self.check(item).errors)
        self.assertTrue(self.check(dict(item, options=item["options"][:3])).errors)
        self.assertTrue(self.check(dict(item, translation=False)).errors)
        self.assertTrue(self.check(dict(type="listen_type", audio="water", answer="tea")).errors)
        self.assertFalse(self.check(dict(type="listen_type", audio="tea", answer="tea")).errors)

    def test_false_friends(self):
        file = ASSETS / "false_friends.json"
        items = json.loads(file.read_text())
        self.assertEqual(len(items), 30)
        for change in ({"tip": " "}, {"looksLike": None}, {"falseMeaning": ""},
                       {"example": {"en": "Actually, yes.", "ru": "Вообще-то да."}}):
            check = Validator()
            check.practice([dict(items[0], **change)], file)
            self.assertTrue(check.errors)
            self.assertIn("actual", check.errors[0])

    def test_bad_fields_and_options(self):
        for change in [
            {"type": "x"}, {"type": []}, {"sentence": None}, {"explain": " "},
            {"ru": 42}, {"options": "water"}, {"options": ["water"]},
            {"options": ["water", None]}, {"options": ["water", " WATER  "]},
            {"options": ["water", "мёд", " МЕД "]}, {"options": ["tea", "hungry"]},
            {"answer": "Water"}, {"answer": "nope", "options": ["nope", "water"]},
        ]:
            with self.subTest(change=change):
                self.assertTrue(self.check({**CHOICE, **change}).errors)

    def test_gaps_in_both_cloze_types(self):
        for kind in ("cloze_choice", "cloze_typed"):
            for sentence in ("I drink tea.", "I ___ ___.", "I drink ____.", "__", "___ or _"):
                with self.subTest(kind=kind, sentence=sentence):
                    self.assertTrue(self.check(dict(CHOICE, type=kind, sentence=sentence)).errors)
        typed = dict(type="cloze_typed", sentence="I drink ___.", answer="tea", ru="Я пью чай.")
        self.assertFalse(self.check(typed).errors)
        self.assertTrue(self.check(dict(typed, answer="unknown")).errors)

    def test_answers_are_checked_in_the_correct_language(self):
        translation = dict(type="choose_translation", word="tea", answer="чай",
                           options=["вода", "чай", "рис", "кофе"])
        self.assertFalse(self.check(translation).errors)
        self.assertTrue(self.check(dict(translation, answer="вода")).errors)
        meaning = dict(translation, type="context_meaning", sentence="Tea is hot.")
        self.assertFalse(self.check(meaning).errors)
        self.assertTrue(self.check(dict(meaning, sentence="Our team.")).errors)
        for key in ("answer", "word", "options", "sentence"):
            self.assertTrue(self.check({k: v for k, v in meaning.items() if k != key}).errors)

    def test_pairs(self):
        for pairs in (None, {}, {"tea": "чай"}, {"tea": "чай", "water": "ЧАЙ"},
                      {"tea": "вода", "water": "чай"}, {"tea": "чай", "x": "вода"}):
            self.assertTrue(self.check(dict(type="match_pairs", pairs=pairs)).errors)
        self.assertFalse(self.check(dict(type="match_pairs", pairs={"tea": "чай", "water": "вода"})).errors)

    def test_files_aliases_and_error_locations(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "words").mkdir()
            (root / "course").mkdir()
            words = [dict(id="color_n", en="color", aliases=["colour"], pos="noun", ru=["цвет"]),
                     dict(id="tea_n", en="tea", pos="noun", ru=["чай"])]
            (root / "words/a1.json").write_text(json.dumps(words))
            batch = [dict(CHOICE, sentence="A nice ___.", ru="Красивый цвет.",
                          answer="colour", options=["colour", "tea"])]
            (root / "course/batch.json").write_text(json.dumps(batch))
            self.assertFalse(validate(root).errors)
            lesson = dict(id="l1", title="Test", unit="u", intro_words=["missing"],
                          exercises=[{"type": "bad"}])
            unit = dict(id="u", title="Unit", lessons=[lesson])
            (root / "course/main.json").write_text(json.dumps(dict(id="c", title="C", units=[unit])))
            (root / "course/bad.json").write_text("{")
            (root / "course/duplicate.json").write_text('{"id":"a","id":"b"}')
            check = validate(root)
            self.assertEqual(check.count, 2)
            self.assertTrue(any("l1, задание 1" in e for e in check.errors))
            self.assertTrue(any("missing" in e for e in check.errors))
            self.assertTrue(any("bad.json" in e for e in check.errors))
            self.assertTrue(any("duplicate.json" in e for e in check.errors))

    def test_invalid_exam(self):
        for changes in ({"sourceLessons": ["unknown"]}, {"questionCount": 11},
                        {"questionCount": 16}, {"passPercent": 101}, {"passPercent": True},
                        {"sourceLessons": ["u1_l1"]}):
            course = json.loads((ASSETS / "course/course.json").read_text())
            course["units"][0]["lessons"][-1].update(changes)
            check = Validator()
            check.load_words(ASSETS / "words")
            check.course(course, "course")
            self.assertTrue(check.errors, changes)

    def test_food_cloze_lesson_in_real_course(self):
        check = validate()
        self.assertEqual(check.errors, [])
        words = json.loads((ASSETS / "words/a1.json").read_text(encoding="utf-8"))
        allowed = {w["en"] for w in words if w["level"] == "A1" and "food_drinks" in w["topics"]}
        course = json.loads((ASSETS / "course/course.json").read_text(encoding="utf-8"))
        unit = next(u for u in course["units"] if u["id"] == "food_drinks")
        lesson = next(item for item in unit["lessons"] if item["id"] == "u1_l3")
        items = lesson["exercises"]
        by_id = {w["id"]: w["en"] for w in words}
        self.assertEqual({by_id[key] for key in lesson["intro_words"]},
                         {item["answer"] for item in items})
        self.assertEqual(len(items), 10)
        self.assertEqual(len({item["answer"] for item in items}), 10)
        for item in items:
            self.assertEqual(item["type"], "cloze_choice")
            self.assertTrue(set(item["options"]) <= allowed)
            self.assertEqual(len(item["explain"].splitlines()), 1)
            self.assertTrue(item["explain"].strip())


if __name__ == "__main__":
    unittest.main()

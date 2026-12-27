"""Small synthetic fixtures for the streaming reader, no network or data dump needed."""

import gzip
import json
from pathlib import Path
import tempfile
import unittest

if __package__:
    from . import kaikki_review as k
else:
    import kaikki_review as k


def record(**fields):
    return {"lang_code": "en", "word": "home", "pos": "noun", **fields}


def ru(word="дом", **fields):
    return {"code": "ru", "word": word, "sense": "dwelling", **fields}


class KaikkiTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "sample.jsonl.gz"

    def load(self, *records, selection=None):
        with gzip.open(self.path, "wt", encoding="utf8") as stream:
            for entry in records:
                print(json.dumps(entry), file=stream)
        return k.collect(self.path, ["home"], selection)["home"]

    def test_only_english_and_target_and_russian(self):
        result = self.load(
            record(lang_code="de", translations=[ru()]),
            record(word="other", translations=[ru()]),
            record(translations=[ru(code="uk")]),
            record(translations=[ru()]),
        )
        self.assertEqual([4], [s["sourceLine"] for s in result])

    def test_embedded_data_and_other_gloss(self):
        result = self.load(
            record(
                senses=[
                    dict(
                        glosses=["dwelling"],
                        translations=[dict(lang_code="ru", word="дом")],
                        synonyms=[
                            dict(word="house"),
                            dict(word="homeward", sense="direction"),
                        ],
                    )
                ]
            )
        )
        self.assertEqual(result[0]["enSynonyms"], ["house"])

    def test_tags_and_limits(self):
        result = self.load(
            record(
                translations=[
                    *[
                        ru("отбросить", tags=[t])
                        for t in ["vulgar", "slang", "rare", "archaic", "derogatory"]
                    ],
                    *[ru(x) for x in ["ё", "е", "а́", "б", "в", "г", "д"]],
                ],
                synonyms=[
                    dict(word=x, sense="dwelling")
                    for x in ["home", "a", "a", "b", "c", "d", "e"]
                ],
            )
        )
        self.assertEqual(result[0]["ru"], ["ё", "а", "б", "в", "г"])
        self.assertEqual(result[0]["enSynonyms"], ["a", "b", "c", "d"])

    def test_keep_pos_separate(self):
        result = self.load(
            record(translations=[ru()]),
            record(pos="adv", translations=[ru("домо́й", sense="direction")]),
        )
        self.assertEqual(
            [(x["pos"], x["ru"]) for x in result],
            [("noun", ["дом"]), ("adverb", ["домой"])],
        )

    def test_no_unverified_links_across_homographs(self):
        selection = {
            "home": [
                dict(
                    pos="noun", sense="dwelling", ru=["дом"], links=[["place", "house"]]
                )
            ]
        }
        with self.assertRaises(ValueError):
            self.load(
                record(translations=[ru()]),
                record(
                    translations=[ru("дома", sense="other")],
                    synonyms=[dict(word="house", sense="place")],
                ),
                selection=selection,
            )

    def test_absent_russian_is_empty(self):
        self.assertEqual(self.load(record(translations=[])), [])

    def test_short_prefix_fails(self):
        self.load(record(translations=[ru()]))
        with self.assertRaises(ValueError):
            k.collect(self.path, ["home"], {"home": []}, limit=0)

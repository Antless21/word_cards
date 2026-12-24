"""Regression tests for the word migration and the editor's CSV."""
import csv
import json
import tempfile
import unittest
from pathlib import Path

if __package__:
    from .migrate_senses import migrate_folder
    from .validate_translations import validate, suspect
else:
    from migrate_senses import migrate_folder
    from validate_translations import validate, suspect


def record(*ru, **extra):
    return dict(id='light_n', en='light', level='A1',
                senses=[dict(pos='noun', ru=list(ru), primary=True)], **extra)


class TranslationChecks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.words = self.folder / 'a1.json'
        self.csv = self.folder / 'review.csv'

    def check(self, *rows):
        self.words.write_text(json.dumps(rows), encoding='utf-8')
        return validate(self.folder, self.csv)

    def test_old_string_and_array_keep_all_fields_and_second_run_is_a_noop(self):
        old = [dict(id='air', en='air', pos='noun', ru='воздух', note='слово'),
               dict(id='hand', en='hand', pos='noun', ru=['рука', 'кисть'], topics=['body'])]
        self.words.write_text(json.dumps(old), encoding='utf-8')
        self.assertEqual(migrate_folder(self.folder), 2)
        first = self.words.read_bytes()
        self.assertEqual(migrate_folder(self.folder), 0)
        self.assertEqual(first, self.words.read_bytes())
        for row, original in zip(json.loads(first), old):
            ru = original.pop('ru')
            sense = dict(pos=original.pop('pos'), ru=ru if isinstance(ru, list) else [ru],
                         primary=True)
            self.assertEqual(row, dict(**original, senses=[sense]))

    def test_bad_second_file_keeps_first_intact(self):
        data = json.dumps([dict(id='air', en='air', pos='noun', ru='воздух')])
        self.words.write_text(data, encoding='utf-8')
        (self.folder / 'a2.json').write_text('[{}]', encoding='utf-8')
        with self.assertRaises(ValueError):
            migrate_folder(self.folder)
        self.assertEqual(self.words.read_text(encoding='utf-8'), data)

    def test_invalid_senses_are_reported_with_id(self):
        for row in [record(), record(' '), record('лёд', '  ЛЕД '), record(*'abcdef'),
                    dict(record('свет'), senses=[]), dict(record('свет'), uncertain=1),
                    dict(record('свет'), senses=[dict(pos='noun', ru=['свет'])]),
                    dict(record('свет'), senses=record('свет')['senses'] + record('луч')['senses']),
                    dict(record('свет'), senses=[dict(pos='bad', ru=['свет'], primary=True)])]:
            with self.subTest(row=row):
                errors, _, _ = self.check(row)
                self.assertIn('[light_n]', errors[0])

    def test_total_and_duplicates_across_ids(self):
        for extra in ['Свет', 'лампа']:
            other = dict(record(extra), en='Light', id='other')
            errors, _, _ = self.check(record('свет', 'луч', 'огонь', 'фонарь', 'освещение'), other)
            if extra == 'Свет':
                self.assertIn('[other]', errors[0])
            else:
                self.assertFalse(errors)

    def test_limit_applies_per_meaning(self):
        item = record('а', 'б', 'в', 'г', 'д')
        item['senses'].append(dict(pos='verb', ru=['лететь']))
        self.assertFalse(self.check(item)[0])
        item['senses'][1]['enSynonyms'] = ['a', 'b', 'c', 'd', 'e']
        self.assertTrue(self.check(item)[0])

    def test_morphological_warnings_do_not_block_the_build(self):
        row = record('читать')
        row['senses'].append(dict(pos='verb', ru=['читаешь', 'читает']))
        errors, warnings, _ = self.check(row)
        self.assertFalse(errors)
        self.assertEqual(len(warnings), 3)
        self.assertTrue(all('[light_n]' in text for text in warnings))
        self.assertIsNone(suspect('verb', 'читать'))
        self.assertIsNone(suspect('noun', 'книга'))

    def test_csv_contains_only_uncertain_records_and_is_refreshed(self):
        row = record('свет', 'освещение', uncertain=True)
        other = dict(record('рука'), en='hand', id='hand_n')
        self.assertEqual(self.check(row, other)[2], 1)
        with self.csv.open(encoding='utf-8-sig', newline='') as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual([r['id'] for r in rows], ['light_n'])
        self.assertEqual(rows[0]['translations'], 'свет, освещение')
        self.assertEqual(self.check(other)[2], 0)
        self.assertEqual(len(self.csv.read_text(encoding='utf-8-sig').splitlines()), 1)

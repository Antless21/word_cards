#!/usr/bin/env python3
"""Offline dictionary importer. Default output is a proposal, never the app's assets."""
import argparse
from collections import defaultdict
import copy
import csv
import gzip
import json
from pathlib import Path
import re
import sqlite3
import unicodedata
import xml.etree.ElementTree as ET

from translations import normal, senses_of

ROOT = Path(__file__).resolve().parents[1]
POS = dict(adj='adjective', adv='adverb', conj='conjunction', name='proper',
           intj='interjection', num='number', det='determiner', prep='preposition')
WN = dict(n='noun', v='verb', a='adjective', s='adjective', r='adverb')
AVOID = re.compile(r'\b(rare|archaic|obsolete|slang|vulgar|derogatory|dated|offensive|dialectal|'
                   r'informal|historical|colloquial|figuratively|poetic|pejorative|uncommon|'
                   r'chiefly|humorous|literary|regional|nonstandard|profanity|euphemistic)\b', re.I)


def clean(text):
    return unicodedata.normalize('NFC', text).replace('\u0301', '').strip()


def gloss(text):
    return re.sub(r'^\d+\. +', '', text.split(' — see also')[0].casefold().rstrip('.'))


def wordnet(path, heads):
    """Keep actual synset membership, including adjective satellites."""
    members = defaultdict(list)
    wanted = set()
    with gzip.open(path) as stream:
        for _, entry in ET.iterparse(stream):
            if entry.tag == 'LexicalEntry':
                lemma = entry.find('Lemma').get('writtenForm')
                for s in entry.findall('Sense'):
                    sid = s.get('synset')
                    members[sid].append(lemma)
                    if lemma in heads:
                        wanted.add(sid)
                entry.clear()
            elif entry.tag == 'Synset':
                sid = entry.get('id')
                if sid in wanted:
                    yield sid, members[sid], entry.findtext('Definition') or ''
                entry.clear()


def wikdict(path, heads):
    db = sqlite3.connect(path.resolve().as_uri() + '?mode=ro', uri=True)
    for row, lex, sense, en, translations, score, good in db.execute(
        'SELECT rowid,lexentry,sense,written_rep,trans_list,score,is_good FROM translation ORDER BY rowid'
    ):
        if en not in heads or not sense or not good or score < 60 or AVOID.search(sense):
            continue
        pos = lex.split('__')[1].lower()
        for raw in translations.split(' | '):
            yield en, pos, clean(raw), gloss(sense), row, score
    db.close()


def kaikki(path, heads):
    # Filter before JSON decoding. The postprocessed English dump is several GB.
    names = {w.encode() for w in heads}
    pattern = re.compile(rb'"word":\s*"([^"]+)"\s*,\s*"lang":\s*"English"')
    with path.open('rb') as stream:
        for line_no, line in enumerate(stream, 1):
            if b'"translations"' not in line:
                continue
            match = pattern.search(line)
            if match and match[1] not in names and b'\\' not in match[1]:
                continue
            obj = json.loads(line)
            en = obj['word']
            if en not in heads or obj.get('lang_code') != 'en':
                continue
            pos = POS.get(obj['pos'], obj['pos'])
            translations = list(obj.get('translations', []))
            for sense in obj.get('senses', []):
                translations.extend(sense.get('translations', []))
            for n, term in enumerate(translations, 1):
                if term.get('lang_code', term.get('code')) != 'ru' or not term.get('word'):
                    continue
                sense = term.get('sense', '')
                if sense and not AVOID.search(sense+' '+' '.join(term.get('tags', []))):
                    yield en, pos, clean(term['word']), gloss(sense), f'{line_no}.{n}'


def dump(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2)+'\n', encoding='utf8')


def prepare(folder, heads):
    synsets = list(wordnet(folder/'oewn.xml.gz', heads))
    terms = heads | {x for _, members, _ in synsets for x in members}
    dump(folder/'wn_index.json', synsets)
    dump(folder/'wd_index.json', list(wikdict(folder/'en-ru.sqlite3', terms)))


def load_indexes(folder):
    def read(name):
        return json.loads((folder/(name+'_index.json')).read_text(encoding='utf8'))
    wn = defaultdict(list)
    wd = defaultdict(dict)
    ka = defaultdict(list)
    for sid, members, definition in read('wn'):
        for en in members:
            wn[en, WN[sid[-1]]].append((sid, members, definition))
    for en, pos, ru, meaning, row, score in read('wd'):
        wd[en, pos, normal(ru)][meaning] = (row, score)
    for en, pos, ru, meaning, row in read('ka'):
        ka[en, pos, normal(ru)].append((meaning, row, ru))
    return wn, wd, ka


def write_table(path, header, rows):
    with path.open('w', encoding='utf-8-sig', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(header)
        writer.writerows(rows)


def example_for(word, spec, corpus, single):
    # Manual bindings take priority. Never treat the first example as proof
    # of a particular meaning just because the English spelling is the same.
    if isinstance(spec.get('example'), dict):
        return spec['example']
    if 'example' in spec:
        if not spec['example']:
            return None
        if not re.search(r'\b'+re.escape(word['en'])+r'\b', spec['example'], re.I):
            raise ValueError(f"{word['id']}: пример без искомого слова")
        return next((e for e in word['examples'] if e['en'] == spec['example']),
                    corpus[spec['example']][0])
    terms = spec['ru'] + (word.get('ruForms', []) if single else [])
    for ex in word['examples']:
        if any(re.search(r'(?<!\w)' + re.escape(normal(t)) + r'(?!\w)', normal(ex['ru']))
               for t in terms):
            return ex
    return None


def build(files, choices, indexes, out):
    wn, wd, ka = indexes
    rows = [w for words in files.values() for w in words]
    corpus = defaultdict(list)
    for word in rows:
        for ex in word['examples']:
            corpus[ex['en']].append(ex)
    reports, sources, synonyms, missing, missing_syn, changes = [], [], [], [], [], []
    found = {(w, p) for w, p, _ in set(wd) | set(ka)}
    for word in rows:
        wid, en = word['id'], word['en']
        old = copy.deepcopy(senses_of(word))
        old_ru = {normal(x) for s in old for x in s['ru']}
        plan = choices.get(wid, old)
        new = []
        if not any((en, s['pos']) in found for s in plan):
            missing.append(f'{wid} — {en}')
        if not any(s.get('syn') for s in plan):
            missing_syn.append(f'{wid} — {en}')
        for i, spec in enumerate(plan):
            pos = spec['pos']
            old_group = next((g for g in old if g['pos'] == pos and
                              any(x in g['ru'] for x in spec['ru'])), {})
            synonyms_map = spec.get('syn', {})
            sense = dict(old_group, pos=pos, ru=spec['ru'], hint=spec.get('hint', ''),
                         enSynonyms=list(synonyms_map) if wid in choices else spec.get('enSynonyms', []),
                         example=example_for(word, spec, corpus, len(plan) == 1))
            for field in ('transcription', 'transcriptionUS'):
                if field in spec:
                    sense[field] = spec[field]
            sense.pop('primary', None)
            if not i:
                sense['primary'] = True
            new.append(sense)
            flags, added, refs = [], [], []
            for term in sense['ru']:
                key = en, pos, normal(term)
                # Prefer two witnesses for the same gloss, then Kaikki alone.
                ws = wd.get(key, {})
                candidates = ka.get(key, [])
                pair = next((t for t in candidates if t[0] in ws), None)
                k = pair or (candidates[0] if candidates else None)
                w = ws.get(k[0]) if k else next(iter(ws.values()), None)
                origin = ' + '.join(n for n, ok in [('WikDict', w), ('Kaikki', k)] if ok)
                refs.append(origin or 'База')
                fresh = normal(term) not in old_ru
                if fresh:
                    if not k or not any(z == term for _, _, z in candidates):
                        raise ValueError(f'{wid}: нет подтверждения для {term}')
                    added.append(term)
                    if not pair:
                        flags.append('Только Kaikki — '+term)
                if not origin:
                    flags.append('Сохранено из базы без подтверждения — '+term)
                sources.append([wid, en, i+1, pos, term, 'новый' if fresh else 'было',
                                origin or 'База', w[0] if w else '', k[1] if k else '',
                                'https://en.wiktionary.org/wiki/'+en.replace(' ', '_')+'#English'])
            for term, sid in synonyms_map.items():
                if not any(s == sid and term in group for s, group, _ in wn[en, pos]):
                    raise ValueError(f'{wid}: {term} отсутствует в {sid}')
                synonyms.append([wid, en, i+1, pos, sense['ru'][0], term, sid])
            if not i and sense['ru'][0] != old[0]['ru'][0]:
                flags.append('Новый основной вариант')
            if word.get('uncertain'):
                flags.append('Проверить исходную запись')
            ex = sense['example'] or {}
            row = [wid, en, word['level'], i+1, pos, ' | '.join(', '.join(s['ru']) for s in old),
                   ', '.join(sense['ru']), ', '.join(added), ', '.join(sense['enSynonyms']),
                   ex.get('en', ''), ex.get('ru', ''), ', '.join(refs),
                   'да' if flags else 'нет', '. '.join(flags)]
            reports.append(row)
            if added or synonyms_map or 'Новый основной вариант' in flags:
                changes.append(row)
        if not {x for s in old for x in s['ru']} <= {x for s in new for x in s['ru']}:
            raise ValueError(f'{wid}: потеря существующего перевода')
        word['senses'] = new
        word.pop('ru', None)
        word.pop('pos', None)
        senses_of(word, legacy=False)
    out.mkdir(parents=True, exist_ok=True)
    header = ['ID', 'Слово', 'Уровень', 'Значение', 'Часть речи', 'Было у слова',
              'Предлагается для значения', 'Новые переводы', 'Синонимы', 'Пример', 'Перевод примера',
              'Источники по порядку', 'Сомнительно', 'Проверить']
    write_table(out/'review.csv', header, reports)
    write_table(out/'changes.csv', header, changes)
    write_table(out/'russian.csv', ['ID', 'Слово', 'Группа', 'Часть речи', 'Перевод', 'Статус',
                                    'Источник', 'WikDict rowid', 'Kaikki строка.номер', 'Статья'], sources)
    write_table(out/'synonyms.csv', ['ID', 'Слово', 'Группа', 'Часть речи', 'Перевод',
                                     'Синоним', 'Open English WordNet 2026'], synonyms)
    for name, entries in [('not_found', missing), ('no_synonyms', missing_syn)]:
        (out/(name+'.txt')).write_text('\n'.join(entries)+'\n', encoding='utf8')
    (out/'words').mkdir(exist_ok=True)
    for name, words in files.items():
        dump(out/'words'/name, words)
    print(f'{len(rows)} записей, {len(reports)} значений, {len(sources)} переводов, '
          f'{len(synonyms)} синонимов, {len(missing)} без совпадений по слову и части речи')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sources', type=Path, required=True, help='Папка словарей')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--input', type=Path, default=ROOT/'assets/words')
    parser.add_argument('--selection', type=Path, default=ROOT/'tool/lexicon_selection.json')
    args = parser.parse_args()
    if any((args.output/'words').resolve() == p.resolve()
           for p in (args.input, ROOT/'assets/words')):
        parser.error('Для проверки нужна отдельная папка вывода')
    if args.output.resolve().is_relative_to((ROOT/'assets').resolve()):
        parser.error('Отчёты нельзя сохранять в assets')
    files = {f.name: json.loads(f.read_text(encoding='utf8')) for f in sorted(args.input.glob('*.json'))}
    heads = {w['en'] for words in files.values() for w in words}
    if not heads:
        parser.error('Нет исходных слов')
    prepare(args.sources, heads)
    dump(args.sources/'ka_index.json', list(kaikki(args.sources/'English.jsonl', heads)))
    choices = json.loads(args.selection.read_text(encoding='utf8'))
    build(files, choices, load_indexes(args.sources), args.output)


if __name__ == '__main__':
    main()

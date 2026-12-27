#!/usr/bin/env python3
"""Stream English Wiktionary into an offline review folder. Never writes assets."""

import argparse
import csv
import gzip
import html
from itertools import islice
import json
import re
import unicodedata
from collections import defaultdict
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
SAMPLE = ROOT / "tool/kaikki_sample.json"
SOURCE = "https://kaikki.org/dictionary/raw-wiktextract-data.jsonl.gz"
LICENSE = "https://creativecommons.org/licenses/by-sa/4.0/"
POS = {
    "adj": "adjective",
    "adv": "adverb",
    "prep": "preposition",
    "pron": "pronoun",
    "conj": "conjunction",
    "det": "determiner",
    "intj": "interjection",
    "num": "number",
    "noun": "noun",
    "verb": "verb",
    "phrase": "phrase",
    "article": "article",
}
BAD = re.compile(
    r"\b(rare(?:ly)?|uncommon|obsolete|archaic|dated|slang|vulgar|obscene|"
    r"derogatory|offensive|profanity|pejorative|dialectal|historical|regional|"
    r"nonstandard|poetic|euphemistic|humorous|slur|insult|taboo|"
    r"disused|form-of|alt-of|abbreviation|chiefly|outdated)\b",
    re.I,
)
RU = re.compile(r"[А-Яа-яЁё]+(?:[ -][А-Яа-яЁё]+)*")
EN = re.compile(r"[a-zA-Z]+(?:[ ’'-][a-zA-Z]+)*")


def clean(s):
    # Preserve й and ё, including decomposed input.
    return " ".join(unicodedata.normalize("NFC", s or "").replace("\u0301", "").split())


def key(s):
    return clean(s).casefold().replace("ё", "е")


def restricted(obj, reviewed=False):
    labels = " ".join(
        str(obj.get(k, ""))
        for k in ("tags", "raw_tags", "qualifier", "note", "english")
    )
    return (
        BAD.search(labels)
        or "literary" in labels.lower()
        or BAD.search(obj.get("sense") or "")
        or (
            not reviewed
            and re.search(r"\b(colloquial|informal|familiar|formal)\b", labels, re.I)
        )
    )


def rows(path, wanted, limit=None):
    # Only decode candidate records. The substring filter doesn't assume field order.
    with (gzip.open if path.suffix == ".gz" else open)(path, "rb") as f:
        for i, line in enumerate(islice(f, limit), 1):
            if b'"translations"' not in line or (limit is None and b'"ru"' not in line):
                continue
            obj = json.loads(line)
            if (
                obj.get("lang_code") == "en"
                and obj.get("word") in wanted
                and obj.get("pos") in POS
            ):
                yield i, obj


def groups(obj, reviewed=False):
    """Translations and linkages can be on the entry or individual senses."""
    rus = defaultdict(list)
    syn = defaultdict(list)
    for part in [obj, *obj.get("senses", [])]:
        if restricted(part, reviewed):
            continue
        gloss = clean((part.get("glosses") or [""])[-1])
        for item in part.get("translations", []):
            if (item.get("lang_code") or item.get("code")) != "ru" or restricted(
                item, reviewed
            ):
                continue
            label = clean(item.get("sense") or gloss)
            value = clean(item.get("word"))
            if label and not BAD.search(label) and RU.fullmatch(value):
                rus[label].append(value)
        for item in part.get("synonyms", []):
            value = clean(item.get("word"))
            if (
                key(value) == key(obj["word"])
                or not EN.fullmatch(value)
                or restricted(item, reviewed)
            ):
                continue
            label = clean(item.get("sense") or gloss)
            if not BAD.search(label):
                syn[label].append(value)
    return rus, syn


def unique(items, limit):
    result, seen = [], set()
    for item in items:
        if key(item) not in seen:
            seen.add(key(item))
            result.append(item)
            if len(result) == limit:
                break
    return result


def collect(path, wanted, selection=None, limit=None):
    return select(rows(path, set(wanted), limit), wanted, selection, limit)


def select(records, wanted, selection=None, limit=None):
    data = defaultdict(list)
    # A reviewed match is confined to ONE source record, never another homograph.
    found = set()
    seen_entries = set()
    for line, obj in records:
        seen_entries.add(obj["word"])
        en, pos = obj["word"], POS[obj["pos"]]
        rus, syn = groups(obj, selection is not None)
        for label, terms in rus.items():
            if selection is not None:
                picks = [
                    s for s in selection[en] if s["pos"] == pos and s["sense"] == label
                ]
                if not picks:
                    continue
                (pick,) = picks
                if not set(pick["ru"]).issubset(terms):
                    continue
                if any(v not in syn[g] for g, v in pick["links"]):
                    continue
                terms = pick["ru"]
                links = pick["links"]
                found.add((en, pos, label))
            else:
                # A similar word in a gloss is not proof of synonymy.
                links = [[label, v] for v in unique(syn[label], 4)]
            ru = unique(terms, 5)
            synonyms = unique([v for _, v in links], 4)
            if not ru or any(
                s["pos"] == pos
                and set(map(key, s["ru"])) == set(map(key, ru))
                and s["enSynonyms"] == synonyms
                for s in data[en]
            ):
                continue
            data[en].append(
                dict(
                    pos=pos,
                    sense=label,
                    ru=ru,
                    enSynonyms=synonyms,
                    sourceLine=line,
                    links=links,
                )
            )
    if selection is not None:
        if limit is not None and set(wanted) - seen_entries:
            raise ValueError(f"Sample too short: {set(wanted) - seen_entries}")
        expected = {(en, s["pos"], s["sense"]) for en in wanted for s in selection[en]}
        if expected - found:
            raise ValueError(
                f"Check source version or changed entries: {expected - found}"
            )
        for en in wanted:
            order = [(s["pos"], s["sense"]) for s in selection[en]]
            data[en].sort(key=lambda s: order.index((s["pos"], s["sense"])))
    return {en: data[en] for en in wanted}


def school():
    words = defaultdict(list)
    for file in sorted((ROOT / "assets/words").glob("*.json")):
        for w in json.loads(file.read_text(encoding="utf8")):
            words[w["en"]].append(w)
    return words


def write_json(path, obj):
    path.write_text(
        json.dumps(obj, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )


def source(en):
    return (
        "https://en.wiktionary.org/wiki/"
        + quote(en.replace(" ", "_"), safe="")
        + "#English"
    )


def report(out, data, reviewed):
    out.mkdir(parents=True, exist_ok=True)
    words = school()
    write_json(out / "review.json", data)
    missing = [en for en, senses in data.items() if not senses]
    (out / "not_found.txt").write_text(
        "".join(en + "\n" for en in missing), encoding="utf8"
    )
    headings = [
        "Слово",
        "Часть речи",
        "В учебной базе",
        "Kaikki",
        "Новые переводы",
        "Синонимы EN",
        "Значение в источнике",
        "Строка JSONL",
        "Проверка",
        "Источник",
    ]
    table = []
    missing_pos = []
    for en, senses in data.items():
        old = defaultdict(list)
        for word in words[en]:
            for s in word["senses"]:
                old[s["pos"]].extend(s["ru"])
        seen = set()
        for s in senses:
            pos = s["pos"]
            new = [t for t in s["ru"] if key(t) not in set(map(key, old[pos]))]
            status = "На согласование" if reviewed else "Нужна проверка"
            table.append(
                [
                    en,
                    pos,
                    ", ".join(unique(old[pos], 100)),
                    ", ".join(s["ru"]),
                    ", ".join(new),
                    ", ".join(s["enSynonyms"]),
                    s["sense"],
                    str(s["sourceLine"]),
                    status,
                    source(en),
                ]
            )
            seen.add(pos)
        for pos in [p for p in old if p not in seen] or ([] if senses else [""]):
            if pos:
                missing_pos.append(en + "\t" + pos)
            table.append(
                [
                    en,
                    pos,
                    ", ".join(old[pos]),
                    "",
                    "",
                    "",
                    "",
                    "",
                    "Нет перевода" if not senses else "Только учебная база",
                    source(en),
                ]
            )
    (out / "missing_pos.tsv").write_text(
        "".join(x + "\n" for x in missing_pos), encoding="utf8"
    )
    with (out / "review.csv").open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(headings)
        for row in table:
            # Treat source glosses such as "-OH" as text in spreadsheet apps.
            writer.writerow(
                "'" + cell if cell.lstrip().startswith(("=", "+", "-", "@")) else cell
                for cell in row
            )
    write_html(out, data, table, headings, missing)
    print(
        f"{len(data)} headwords, {sum(map(len, data.values()))} senses, missing: {missing}"
    )


def write_html(out, data, table, headings, missing):
    esc = html.escape
    labels = {
        "noun": "сущ.",
        "verb": "глагол",
        "adverb": "нареч.",
        "adjective": "прил.",
        "interjection": "междом.",
    }
    page = [
        """<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Словотрек · Проверка словаря</title>
<style>
body{background:#f5f6fb;color:#202239;font:16px/1.5 system-ui;margin:0 auto;padding:24px;max-width:1220px}
h1{font-size:clamp(24px,4vw,36px);margin:8px 0} a{color:#454baf} nav{display:flex;flex-wrap:wrap;gap:6px;margin:20px 0}
nav a{background:#e6e8fe;border-radius:8px;padding:5px 10px;text-decoration:none}
section{background:white;border:1px solid #e0e1ed;border-radius:16px;padding:18px;margin:16px 0}
section:target{border-color:#646ee1} h2{margin:0 0 10px} small,details{font-size:13px;color:#535970}
.row{display:grid;grid-template-columns:1fr 2fr 2fr 1.5fr;gap:12px;padding:12px 0;border-top:1px solid #e4e6f4}
b{color:#087356} summary{cursor:pointer} .label{font-size:13px;color:#535970} .missing{color:#944900}
@media(max-width:680px){body{padding:10px}.row{grid-template-columns:1fr}.label{display:block}}
</style><main id="top">СЛОВОТРЕК &nbsp; / &nbsp; ПРОВЕРКА ДАННЫХ""",
        f"<h1>Словарные статьи · {len(data)} слов</h1>",
        f"<p>Значений из Kaikki — {sum(map(len, data.values()))}. Без переводов Kaikki — {len(missing)}.</p>",
        "<p>Каждая строка — одно значение. В учебной колонке собраны переводы той же части речи. "
        "<b>Зелёным</b> выделены дополнения. Все учебные переводы сохраняются.</p>",
        "<nav>"
        + "".join(f'<a href="#w{i}">{esc(w)}</a>' for i, w in enumerate(data))
        + "</nav>",
    ]
    grouped = defaultdict(list)
    for row in table:
        grouped[row[0]].append(row)
    for i, en in enumerate(data):
        page.append(
            f'<section id="w{i}"><h2>{esc(en)} &nbsp; <small><a href="{source(en)}">Викисловарь ↗</a></small></h2>'
        )
        for row in grouped[en]:
            fields = [
                esc(labels.get(row[1], row[1])),
                esc(row[2] or "—"),
                ", ".join(
                    f"<b>{esc(t)}</b>" if t in row[4].split(", ") else esc(t)
                    for t in row[3].split(", ")
                )
                or f'<span class="missing">{esc(row[8])}</span>',
                esc(row[5] or "—"),
            ]
            page.append(
                '<div class="row">'
                + "".join(
                    f'<div><div class="label">{headings[j]}</div>{v}</div>'
                    for j, v in zip((1, 2, 3, 5), fields)
                )
                + "</div>"
            )
            if row[6]:
                page.append(
                    f"<details><summary>Источник · строка {row[7]}</summary>{esc(row[6])}</details>"
                )
        page.append('<p><small><a href="#top">К списку ↑</a></small></p></section>')
    page.append(
        f'<p>Авторы английского Викисловаря · <a href="{SOURCE}">Kaikki.org</a> · '
        f'Wiktextract, Tatu Ylonen и соавторы · <a href="{LICENSE}">CC BY-SA 4.0</a>. '
        "Переводы и синонимы отобраны, очищены и сгруппированы. Авторы статей указаны в истории правок по ссылкам выше.</p></main></html>"
    )
    (out / "review.html").write_text("\n".join(page), encoding="utf8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dump", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument(
        "--sample-lines", type=int, help="Read a prefix for the sample only"
    )
    parser.add_argument(
        "--words", type=Path, help="One headword per line, automatic candidates only"
    )
    args = parser.parse_args()
    if args.out.resolve().is_relative_to(ROOT / "assets"):
        parser.error("Choose an output outside assets")
    if args.sample_lines is not None and (args.sample_lines < 1 or args.words):
        parser.error("A positive line limit is supported only for the 30-word sample")
    selection = None if args.words else json.loads(SAMPLE.read_text(encoding="utf8"))
    wanted = (
        list(selection)
        if selection is not None
        else list(
            dict.fromkeys(
                x.strip()
                for x in args.words.read_text(encoding="utf8").splitlines()
                if x.strip()
            )
        )
    )
    data = collect(args.dump, wanted, selection, args.sample_lines)
    report(args.out, data, selection is not None)
    write_json(
        args.out / "source.json",
        dict(
            source=SOURCE,
            license=LICENSE,
            sampleLines=args.sample_lines,
            authors="English Wiktionary contributors, Kaikki.org / Wiktextract (Tatu Ylonen et al.)",
            changes="Selection, grouping, stress removal, duplicate removal and synonym alignment",
            links={en: source(en) for en in wanted},
        ),
    )


if __name__ == "__main__":
    main()

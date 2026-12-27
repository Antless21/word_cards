"""Generate the optional lookup dictionary. Requires wordfreq==3.1.1."""

import argparse
import gzip
import json
import re
from collections import defaultdict
from pathlib import Path

from wordfreq import top_n_list, get_frequency_dict
import kaikki_review as k


MONTHS = set(
    "January February March April May June July August September October November December".split()
)
k.POS["name"] = "noun"


def candidates(school):
    heads = {w.casefold(): w for w in school}
    for w in top_n_list("en", 150000):
        if (
            re.fullmatch("[a-z]{3,}(?:-[a-z]+)?", w)
            or w
            in "a an as am at be by do so go he if in is it me my no of on or ox to up us we".split()
        ):
            heads.setdefault(w, w)
    return list(heads.values())


def extract(path, cache, heads):
    """Reusable compact intermediate, kept outside the project. Verify gzip through EOF."""
    tmp = cache.with_suffix(".tmp")
    with gzip.open(tmp, "wt", encoding="utf8", compresslevel=2) as output:
        for i, obj in k.rows(path, set(heads)):
            if obj["pos"] == "name" and obj["word"] not in MONTHS:
                continue

            def slim(s):
                part = {
                    x: s[x]
                    for x in ("word", "pos", "tags", "glosses", "raw_tags", "synonyms")
                    if x in s
                }
                part["translations"] = [
                    t
                    for t in s.get("translations", [])
                    if (t.get("lang_code") or t.get("code")) == "ru"
                ]
                return part

            entry = slim(obj)
            entry["senses"] = [slim(s) for s in obj.get("senses", [])]
            if entry["translations"] or any(s["translations"] for s in entry["senses"]):
                output.write(json.dumps([i, entry], ensure_ascii=False) + "\n")
    tmp.replace(cache)


def records(cache):
    with gzip.open(cache, "rt", encoding="utf8") as stream:
        for line in stream:
            yield json.loads(line)


SPECIAL = re.compile(
    r"\b(anatomy|heraldry|slang|vulgar|technical|archaic|familiar|idiomatic|"
    r"pejorative|regional|in dialect|informal|dated|dialect|obsolete|obscure|"
    r"archaic|historical|colloquial|offensive|impolite|insulting|derogatory|"
    r"rare|chiefly|baseball|cricket|poker|chess|zoology|botany|heraldic|"
    r"euphemism|pornography|sexual|prostitute|genitals|species of|figuratively|"
    r"orgasm|urine|genitalia|excrement|buttocks|expletive|ejaculat\w*|feces|penis|vagina|"
    r"insult|obscenity|exclamation of surprise|abusive|offence|clicking sound|"
    r"variant of|plural of|alternative form|initialism|abbreviation|acronym)\b",
    re.I,
)
BLOCK = re.compile(
    r"\b(fuck\w*|shit\w*|bullshit|asshole|bitch|bastard|dick|pussy|cunt|faggot|nigger|"
    r"motherfucker|whore|slut|cock|douchebag|porn\w*|blowjob|piss|crap|"
    r"хуй\w*|хер\w*|еба\w*|ёба\w*|бля\w*|пизд\w*|муда\w*|г[ао]вно\w*|"
    r"дерьм\w*|жоп\w*|сука|шлюх\w*|дроч\w*|задница|срать|жбан|козёл|мразь|ублюдок|ублюдки|говнюк|лайкать|лайкнуть|кайф|балдёж|лох|гондон|дрянь|придурок|тупица|жрать|морда|бляд\w*)\b",
    re.I,
)


def align(label):
    # Compare labels within one POS/etymology only. Never copy unscoped
    # synonyms to every translation of a polysemous word.
    label = label.lower().split(" — see also")[0].strip(" .")
    return re.sub(r"^(?:(?:in)?transitive: |to |a |an |the )+", "", label)


def accepted(obj, en_freq, ru_freq):
    if BLOCK.search(obj["word"]) or k.restricted(obj):
        return
    head = obj["word"]
    pos = k.POS[obj["pos"]]
    if (head, pos) in {
        ("it", "noun"),
        ("high", "noun"),
        ("as", "noun"),
        ("bad", "noun"),
        ("see", "noun"),
        ("do", "noun"),
        ("man", "interjection"),
        ("must", "noun"),
        ("used", "verb"),
        ("very", "adjective"),
        ("may", "noun"),
    }:
        return
    definitions = obj.get("senses", [])
    if definitions and all(
        k.restricted(s) or SPECIAL.search(str(s.get("tags", []))) for s in definitions
    ):
        return
    for part in [obj, *definitions]:
        # Thesaurus expansions frequently contain terms from unrelated
        # senses. Unlabelled entries are not assigned automatically.
        part["synonyms"] = [
            item for item in part.get("synonyms", []) if not item.get("source")
        ]
    rus, syn = k.groups(obj)
    blocked = set()
    for sense in obj.get("senses", []):
        if k.restricted(sense) or SPECIAL.search(str(sense.get("tags", []))):
            blocked.update(align(g) for g in sense.get("glosses", []))
    by_label = defaultdict(list)
    for gloss, terms in syn.items():
        if gloss and align(gloss) not in blocked and not SPECIAL.search(gloss):
            for t in terms:
                if (
                    t not in {"bonnie", "espy", "behold", "wee"}
                    and not BLOCK.search(t)
                    and len(t.split()) <= 3
                    and all(en_freq.get(x.lower(), 0) >= 5e-7 for x in t.split())
                ):
                    by_label[align(gloss)].append((gloss, t))
    for label, terms in rus.items():
        if (head == "very" and label != "to a high degree") or (
            head == "dog" and "негодяй" in terms
        ):
            continue
        if head in MONTHS and "month" not in label.lower():
            continue
        if (
            not align(label)
            or align(label) in blocked
            or SPECIAL.search(label)
            or BLOCK.search(label)
        ):
            continue

        def common(term):
            tokens = term.lower().split()
            if (
                len(tokens) > 5
                or BLOCK.search(term)
                or (
                    len(term) < 2
                    and pos
                    not in ("preposition", "conjunction", "pronoun", "interjection")
                )
            ):
                return False
            if (
                pos == "adjective"
                and len(tokens) == 1
                and not re.search(r"(ый|ой|ий|ая|ее|ие|ые|ен|ов|ин)$", tokens[0])
            ):
                return False
            if pos == "verb" and not any(
                re.search(r"(?:ть|чь|ти)(?:ся|сь)?$", x) for x in tokens
            ):
                return False
            if (
                pos in ("noun", "adjective")
                and re.search(r"(?:ться|ить|ать|ять|еть)$", tokens[0])
                and len(tokens) == 1
                and not any(
                    t in ("masculine", "feminine", "neuter")
                    for item in obj["translations"]
                    if k.clean(item.get("word")) == term
                    for t in item.get("tags", [])
                )
            ):
                return False
            return all(ru_freq.get(x, 0) >= 2e-8 for x in tokens)

        ru = k.unique([x for x in terms if common(x)], 5)
        if not ru:
            continue
        links = by_label[align(label)]
        synonyms = k.unique([v for _, v in links], 4)
        yield dict(
            pos=pos,
            sense=label,
            ru=ru,
            enSynonyms=synonyms,
            links=[[next(g for g, v in links if v == t), t] for t in synonyms],
        )


def select_all(cache, heads, school):
    sample = json.loads(k.SAMPLE.read_text())
    checked = []
    data = defaultdict(list)
    en_freq, ru_freq = (get_frequency_dict(lang) for lang in ("en", "ru"))
    for i, entry in records(cache):
        en = entry["word"]
        if en in sample:
            checked.append((i, entry))
            continue
        for sense in accepted(entry, en_freq, ru_freq):
            sense["sourceLine"] = i
            previous = data[en]
            if any(
                s["pos"] == sense["pos"]
                and set(map(k.key, sense["ru"])) <= set(map(k.key, s["ru"]))
                for s in previous
            ):
                continue
            previous.append(sense)
    data.update(k.select(checked, list(sample), sample))
    selected = {en: data.get(en, []) for en in school}
    for en in heads:
        if len(selected) == 20000:
            break
        if data.get(en):
            selected[en] = data[en]
    if len(selected) != 20000:
        raise ValueError(f"Only {len(selected)} eligible entries")
    return selected


def words_in_label(gloss):
    # A secondary clause may describe a different meaning of the word.
    main = re.split(r"[;(]", align(gloss), maxsplit=1)[0]
    return set(re.findall(r"[a-z]{3,}", main)) - {
        "other",
        "through",
        "another",
        "place",
        "more",
        "also",
        "and",
        "the",
        "for",
        "with",
        "that",
        "one",
        "from",
        "being",
        "used",
        "something",
        "person",
        "having",
        "which",
        "such",
    }


def enrich_synonyms(data, cache):
    # A second path for missing/mismatched sense labels: require a direct
    # English linkage AND a shared translation under the same POS in Kaikki.
    # Never infer synonyms from the Russian translation alone.
    reviewed = json.loads(k.SAMPLE.read_text())
    freq = get_frequency_dict("en")
    for line, obj in records(cache):
        head = obj["word"]
        if head not in data or head in reviewed:
            continue
        selected = [s for s in data[head] if s["sourceLine"] == line]
        if not selected:
            continue
        for part in [obj, *obj["senses"]]:
            if k.restricted(part) or SPECIAL.search(str(part.get("tags", []))):
                continue
            for item in part.get("synonyms", []):
                t = k.clean(item.get("word"))
                if (
                    not t
                    or t == head
                    or t not in data
                    or freq.get(t, 0) < 5e-7
                    or k.restricted(item)
                    or BLOCK.search(t)
                ):
                    continue
                gloss = k.clean(item.get("sense") or (part.get("glosses") or [""])[-1])
                if SPECIAL.search(gloss) or BLOCK.search(gloss):
                    continue
                matches = [
                    s
                    for s in selected
                    if any(
                        other["pos"] == s["pos"]
                        and set(other["ru"]).intersection(s["ru"])
                        for other in data[t]
                    )
                ]
                if len(matches) != 1:
                    continue
                s = matches[0]
                if s["pos"] not in {"noun", "verb", "adjective"}:
                    continue
                if gloss and not words_in_label(gloss).intersection(
                    words_in_label(s["sense"])
                ):
                    continue
                if not gloss and not any(
                    other["pos"] == s["pos"] and other["ru"][0] == s["ru"][0]
                    for other in data[t]
                ):
                    continue
                if t in {"bonnie", "gay", "espy", "behold", "wee"}:
                    continue
                if len(s["enSynonyms"]) >= 4 or t in s["enSynonyms"]:
                    continue
                s["enSynonyms"].append(t)
                s["links"].append([gloss, t])


def bucket(en):
    # Same bounded arithmetic in Dart on web, Android and iOS.
    n = 0
    for char in k.key(en):
        n = (n * 31 + ord(char)) % 128
    return n


def export(data, school, out):
    shards = defaultdict(dict)
    index = defaultdict(dict)
    for en, senses in data.items():
        # Keep course content in its original assets. For absent articles the
        # application will fall back to those, with no manufactured translations.
        key = k.key(en)
        shards[bucket(en)][key] = [[s["pos"], s["ru"], s["enSynonyms"]] for s in senses]
        school_senses = [s for w in school.get(en, []) for s in w["senses"]]
        all_senses = school_senses + senses
        if not all_senses:
            raise ValueError(en)
        index[key[0]][key] = [en, all_senses[0]["ru"][0]]
        for s in all_senses:
            for term in s["ru"]:
                ru = k.key(term)
                item = index[ru[0]].setdefault(ru, {"ru": term, "words": {}})
                positions = item["words"].setdefault(en, [])
                if s["pos"] not in positions:
                    positions.append(s["pos"])
    out.mkdir(exist_ok=True, parents=True)

    def write(name, obj):
        (out / name).write_text(
            json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "\n",
            encoding="utf8",
        )

    if sum(map(len, shards.values())) != len(data):
        raise ValueError("Duplicate English headword")
    for n, shard in shards.items():
        write(f"a{n}.json", shard)
    for c, values in index.items():
        write(f"i{ord(c)}.json", values)
    print(
        len(data),
        sum(map(len, shards.values())),
        len(shards),
        len(index),
        "".join(sorted(index)),
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dump", type=Path)
    parser.add_argument("--review", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument(
        "--reuse", action="store_true", help="Use local cache for the same dump only"
    )
    args = parser.parse_args()
    school = k.school()
    heads = candidates(school)
    cache = args.dump.with_suffix(".filtered.gz")
    if not args.reuse:
        extract(args.dump, cache, heads)
    data = select_all(cache, heads, school)
    enrich_synonyms(data, cache)
    k.report(args.review, data, False)
    k.write_json(
        args.review / "source.json",
        dict(
            dump=k.SOURCE,
            frequency="wordfreq 3.1.1",
            license=k.LICENSE,
            attribution="English Wiktionary contributors, Kaikki.org, Wiktextract, Robyn Speer et al. See assets/sources.json",
        ),
    )
    export(data, school, args.output)


if __name__ == "__main__":
    main()

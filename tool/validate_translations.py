#!/usr/bin/env python3
"""Check senses, export uncertain entries and flag Russian forms for editorial review."""
import argparse
import csv
import json
import re
from collections import defaultdict
from pathlib import Path

if __package__:
    from .translations import filled, normal, senses_of
else:
    from translations import filled, normal, senses_of

ROOT = Path(__file__).resolve().parents[1]
VERB = re.compile(r"(?:[еи]шь|[еи]те|[еи]тся|[еи]шься|[еуияю]т|[еи]м|[еи]тесь|[еиу]тся|[яю]тся)$")
INFINITIVE = re.compile(r"(?:ть|ти|чь)(?:ся|сь)?$")
ADJECTIVE = re.compile(r"(?:ый|[нкгхчшщ]ий)$")
TAGS = {
    "noun": {"NOUN"}, "verb": {"INFN"}, "adjective": {"ADJF", "ADJS", "PRTF", "PRTS", "COMP"},
    "adverb": {"ADVB", "PRED"}, "pronoun": {"NPRO", "ADJF"},
}
COLUMNS = ["id", "en", "level", "pos", "primary", "translations"]


def suspect(pos, translation, morph=None):
    value = normal(translation)
    if pos not in TAGS or not re.fullmatch("[а-я-]+", value):
        return None
    if morph is not None:
        parses = [p for p in morph.parse(value) if p.is_known]
        if not parses:
            return None
        candidates = [p for p in parses if p.tag.POS in TAGS[pos]]
        if not candidates:
            if any(p.tag.POS == "VERB" and p.tag.person for p in parses):
                return "возможна личная форма глагола"
            return "проверьте часть речи"
        if pos == "noun" and not any(p.tag.case == "nomn" for p in candidates):
            return "возможна косвенная форма существительного"
        if pos == "adjective" and not any(
                p.tag.POS in {"ADJS", "COMP", "PRTS"} or
                (p.tag.case == "nomn" and p.tag.gender == "masc") for p in candidates):
            return "проверьте форму прилагательного"
    elif pos == "verb" and not INFINITIVE.search(value):
        return "возможна личная форма глагола" if VERB.search(value) else "ожидается инфинитив"
    elif pos == "adjective" and not re.search(r"(?:ый|ий|ой|ее|ше|ей|ов|ен|ан|ат|им)$", value):
        return "проверьте форму прилагательного"
    elif pos == "noun" and (ADJECTIVE.search(value) or
                            re.search(r"(?:[аеи]ть(?:ся)?|ться)$", value)):
        return "проверьте часть речи"
    return None


def validate(folder, csv_path, morph=None):
    errors, warnings, review = [], [], []
    headwords = defaultdict(dict)
    paths = sorted(folder.glob("*.json"))
    if not paths:
        errors.append(f"{folder}: нет файлов слов")
    for path in paths:
        try:
            rows = json.loads(path.read_text(encoding="utf-8"))
        except (ValueError, OSError) as exc:
            errors.append(f"{path}: {exc}")
            continue
        if not isinstance(rows, list) or not rows:
            errors.append(f"{path}: нужен массив слов")
            continue
        for index, row in enumerate(rows, 1):
            where = f"{path.name} #{index}"
            if not isinstance(row, dict) or not filled(row.get("id")) or not filled(row.get("en")):
                errors.append(f"{where}: нужны id и en")
                continue
            where += f" [{row['id']}]"
            try:
                senses = senses_of(row, legacy=False)
            except ValueError as exc:
                errors.append(f"{where}: {exc}")
                senses = []
            if row.get("uncertain") is True:
                review.append([row["id"], row["en"], row.get("level", ""),
                               ", ".join(s["pos"] for s in senses),
                               senses[0]["ru"][0] if senses else "",
                               " | ".join(", ".join(s["ru"]) for s in senses)])
            values = headwords[normal(row["en"])]
            for sense in senses:
                for ru in sense["ru"]:
                    key = normal(ru)
                    if key in values:
                        errors.append(f"{where}: перевод «{ru}» уже есть в {values[key]}")
                    values[key] = row["id"]
                    reason = suspect(sense["pos"], ru, morph)
                    if reason:
                        warnings.append(f"{where} {row['en']} ({sense['pos']}) «{ru}» — {reason}")
            if len(values) > 5:
                errors.append(f"{where}: больше пяти переводов с учётом всех значений")
    csv_path.parent.mkdir(parents=True, exist_ok=True)
    with csv_path.open("w", encoding="utf-8-sig", newline="") as out:
        writer = csv.writer(out)
        writer.writerow(COLUMNS)
        writer.writerows(review)
    return errors, warnings, len(review)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", nargs="?", type=Path, default=ROOT / "assets/words")
    parser.add_argument("--csv", type=Path, default=ROOT / "build/uncertain.csv")
    parser.add_argument("--morphology", action="store_true", help="использовать pymorphy3")
    args = parser.parse_args()
    morph = None
    if args.morphology:
        try:
            import pymorphy3
        except ImportError:
            parser.error("Установите pymorphy3 для расширенной проверки.")
        morph = pymorphy3.MorphAnalyzer()
    errors, warnings, count = validate(args.folder, args.csv, morph)
    for problem in errors:
        print("ОШИБКА", problem)
    for warning in warnings:
        print("ПРОВЕРИТЬ", warning)
    print(f"Ошибок: {len(errors)}. Подозрительных вариантов: {len(warnings)}. "
          f"Записей uncertain: {count} ({args.csv})")
    return int(bool(errors))


if __name__ == "__main__":
    raise SystemExit(main())

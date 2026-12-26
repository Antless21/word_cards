#!/usr/bin/env python3
"""python3 tool/validate_words.py [папка assets]"""
import argparse
import json
import re
import sys
from pathlib import Path

LEVELS = set("A1 A2 B1 B2 C1 C2".split())
if __package__:
    from .example_audit import audit_assets
    from .translations import filled, normal, senses_of
else:
    from example_audit import audit_assets
    from translations import filled, normal, senses_of


def validate(root):
    errors, ids, pairs, topics = [], {}, {}, set()
    count = 0

    def rows(path):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeError, ValueError) as exc:
            errors.append(f"{path.name}: {exc}")
            return []
        if not isinstance(data, list) or not data:
            errors.append(f"{path.name}: нужен непустой массив")
            return []
        return data

    subs = {}
    for idx, topic in enumerate(rows(root / "topics.json"), 1):
        where = f"topics.json #{idx}"
        if not isinstance(topic, dict) or not all(filled(topic.get(k)) for k in ("id", "name", "icon")):
            errors.append(f"{where}: нужны id, name и icon")
            continue
        key = topic["id"]
        if key in topics or key.startswith("custom_"):
            errors.append(f"{where}: повторный или зарезервированный id темы {key}")
        topics.add(key)
        for sub in topic.get("subtopics", []):
            if not all(filled(sub.get(k)) for k in ("id","name","icon")) or sub["id"] in subs:
                errors.append(f"{where}: неверная подтема")
            else:
                subs[sub["id"]] = key

    files = sorted((root / "words").glob("*.json"))
    if not files:
        errors.append("words/: нет файлов слов")
    for path in files:
        for idx, w in enumerate(rows(path), 1):
            count += 1
            if not isinstance(w, dict):
                errors.append(f"{path.name} #{idx}: ожидался объект слова")
                continue
            key = w.get("id")
            where = f"{path.name} #{idx} [{key if filled(key) else 'нет id'}]"

            def error(message):
                errors.append(f"{where}: {message}")

            for field in ("id", "en", "level", "transcription", "transcriptionUS"):
                if not filled(w.get(field)):
                    error(f"нет или пустое поле {field}")
            if "ruForms" in w and (not isinstance(w["ruForms"], list) or not all(filled(v) for v in w["ruForms"])):
                error("ruForms должен быть списком непустых словоформ")
            if "ruHint" in w and (not filled(w["ruHint"]) or w["ruHint"].count("____") != 1):
                error("в ruHint нужен один пропуск")
            if filled(key):
                if key in ids:
                    error(f"дубликат id, уже есть {ids[key]}")
                ids[key] = where
            level = w.get("level")
            if not filled(level) or level not in LEVELS or level != path.stem.upper():
                error(f"неверный уровень или файл уровня {level}")
            try:
                translations = [term for sense in senses_of(w) for term in sense["ru"]]
            except ValueError as exc:
                error(str(exc))
                translations = None
            if "note" in w and not filled(w["note"]):
                error("note должна быть непустой строкой")
            if "frequency" in w and (type(w["frequency"]) is not int or w["frequency"] < 0):
                error("неверная частотность")
            selected = w.get("subtopics", [])
            parents = w.get("topics")
            if not isinstance(parents, list) or not isinstance(selected, list) or any(
                    not filled(s) or s not in subs or subs[s] not in parents for s in selected):
                error("неверное поле subtopics")
            elif any(sum(subs[s] == parent for s in selected) != 1
                     for parent in set(subs.values()) if parent in parents):
                error("нужна одна подтема в каждой большой теме")
            en = w.get("en")
            for field in ("ru", "topics", "aliases"):
                if field == "aliases" and field not in w:
                    continue
                if field == "ru" and translations is None:
                    continue
                values = translations if field == "ru" else w.get(field)
                if not isinstance(values, list) or not values:
                    error(f"{field}: нужен непустой массив")
                    continue
                seen = set()
                for value in values:
                    if not filled(value):
                        error("пустой перевод" if field == "ru" else f"пустое значение {field}")
                        continue
                    if normal(value) in seen:
                        error(f"повтор в {field}: {value}")
                    seen.add(normal(value))
                    if field == "topics" and value not in topics:
                        error(f"неизвестная тема {value}")
                    if field == "ru" and filled(en):
                        pair = (normal(en), normal(value))
                        if pair in pairs:
                            error(f"дубликат en+ru {en} / {value}, уже есть {pairs[pair]}")
                        pairs[pair] = where

            examples = w.get("examples")
            if not isinstance(examples, list) or not examples:
                error("нет примеров examples")
                continue
            for number, ex in enumerate(examples, 1):
                if not isinstance(ex, dict) or not all(filled(ex.get(k)) for k in ("en", "ru")):
                    error(f"пример {number}: нужны en и ru")
                    continue
                if filled(en) and not re.search(r"(?<!\w)" + re.escape(normal(en)) + r"(?!\w)",
                                                normal(ex["en"])):
                    error(f"пример {number}: нет слова {en}")
                if "source" in ex:
                    source = ex["source"]
                    if (not isinstance(source, dict)
                            or not all(filled(source.get(k)) for k in ("enAuthor", "ruAuthor"))
                            or not all(str(source.get(k)).isdigit() for k in ("enId", "ruId"))):
                        error(f"пример {number}: неполная атрибуция")
    return count, len(topics), errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("assets", type=Path, nargs="?",
                        default=Path(__file__).resolve().parents[1] / "assets")
    parser.add_argument("--report", type=Path, default=Path("build/example_audit.json"))
    args = parser.parse_args()
    total, themes, issues = validate(args.assets)
    for issue in issues:
        print(issue)
    print(f"Карточек: {total}. Тем: {themes}. Ошибок: {len(issues)}.")
    if issues:
        sys.exit(1)
    if args.report.resolve().is_relative_to(args.assets.resolve()):
        parser.error("Отчёт нужно сохранить за пределами assets")
    notices = audit_assets(args.assets)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(notices, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Примеры на проверку: {len(notices)}. Отчёт: {args.report}")

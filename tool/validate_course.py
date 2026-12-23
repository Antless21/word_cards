#!/usr/bin/env python3
"""Check all course files or individual exercise batches against the local word bank."""
import argparse
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

if __package__:
    from .translations import filled, normal, senses_of
else:
    from translations import filled, normal, senses_of


ASSETS = Path(__file__).resolve().parents[1] / "assets"
FIELDS = {
    "listen_choose": ("audio", "answer"),
    "listen_type": ("audio", "answer"),
    "choose_form": ("sentence", "answer"),
    "fix_mistake": ("sentence", "answer"),
    "build_sentence": ("ru",),
    "choose_translation": ("word", "answer"),
    "context_meaning": ("word", "sentence", "answer"),
    "cloze_choice": ("sentence", "ru", "answer"),
    "cloze_typed": ("sentence", "ru", "answer"),
    "match_pairs": (),
}
CHOICES = {"listen_choose", "choose_form", "fix_mistake", "choose_translation", "context_meaning", "cloze_choice"}


def unique_keys(items):
    result = {}
    for key, value in items:
        if key in result:
            raise ValueError(f"повтор ключа JSON {key!r}")
        result[key] = value
    return result


class Validator:
    def __init__(self):
        self.errors = []
        self.warnings = []
        self.ids = set()
        self.pos = defaultdict(set)
        self.translations = defaultdict(set)
        self.count = 0
        self.practice_count = 0

    def read(self, path):
        try:
            return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)
        except (OSError, ValueError) as exc:
            self.errors.append(f"{path}: {exc}")
            return None

    def load_words(self, folder):
        self.names = {}
        paths = sorted(folder.glob("*.json"))
        if not paths:
            self.errors.append(f"{folder}: нет файлов слов")
        for path in paths:
            rows = self.read(path)
            if not isinstance(rows, list) or not rows:
                self.errors.append(f"{path}: нужен непустой массив слов")
                continue
            for i, row in enumerate(rows, 1):
                try:
                    senses = senses_of(row)
                    if (not all(filled(row.get(k)) for k in ("id", "en"))
                            or not isinstance(row.get("aliases", []), list)
                            or not all(filled(s) for s in row.get("aliases", []))):
                        raise ValueError("проверьте id, en и aliases")
                except ValueError as exc:
                    self.errors.append(f"{path} #{i}: {exc}")
                    continue
                self.ids.add(row["id"])
                self.names[row["id"]] = row["en"]
                for sense in senses:
                    names = [row["en"]]
                    if sense.get("primary"):
                        names.extend(row.get("aliases", []))
                    for word in names:
                        self.pos[normal(word)].add(sense["pos"])
                        self.translations[normal(word)].update(map(normal, sense["ru"]))

    def text(self, obj, key, where):
        value = obj.get(key)
        if not filled(value):
            self.errors.append(f"{where}: поле {key} должно быть непустой строкой")
            return ""
        return value

    def strings(self, values, field, where, minimum=1):
        if not isinstance(values, list) or len(values) < minimum:
            self.errors.append(f"{where}: {field} — нужен массив, минимум {minimum}")
        valid, seen = [], set()
        for value in values if isinstance(values, list) else []:
            if not filled(value):
                self.errors.append(f"{where}: {field} содержит пустое значение или не строку")
                continue
            if normal(value) in seen:
                self.errors.append(f"{where}: повтор в {field} — {value!r}")
                continue
            valid.append(value)
            seen.add(normal(value))
        return valid

    def translation(self, word, answer, where):
        if word and normal(word) not in self.translations:
            self.errors.append(f"{where}: в базе нет слова {word!r}")
        elif word and answer and normal(answer) not in self.translations[normal(word)]:
            self.errors.append(f"{where}: в базе нет перевода {word!r} → {answer!r}")

    def check_distractors(self, sentence, options, answer, where):
        # A shared POS is a reason for review, not proof that both readings work.
        for option in options:
            if normal(option) == normal(answer):
                continue
            tags = self.pos.get(normal(option))
            if not tags:
                reason = "часть речи неизвестна"
            else:
                common = tags & self.pos[normal(answer)]
                if not common:
                    continue
                reason = "совпадает часть речи " + "/".join(sorted(common))
            example = sentence.replace("___", option)
            self.warnings.append(
                f"{where}: {option!r} вместо {answer!r} ({reason}). Проверьте: {example}"
            )

    def exercise(self, obj, where):
        self.count += 1
        if not isinstance(obj, dict):
            self.errors.append(f"{where}: нужен объект задания")
            return
        kind = self.text(obj, "type", where)
        if not kind:
            return
        if kind not in FIELDS:
            self.errors.append(f"{where}: неизвестный type {kind!r}")
            return
        where += f" [{kind}]"
        fields = {key: self.text(obj, key, where) for key in FIELDS[kind]}
        if obj.get("explain") is not None:
            self.text(obj, "explain", where)
        if kind == "match_pairs":
            pairs = obj.get("pairs")
            if not isinstance(pairs, dict) or len(pairs) < 2:
                self.errors.append(f"{where}: pairs должен содержать минимум две пары")
                return
            self.strings(list(pairs.keys()), "pairs (слова)", where)
            self.strings(list(pairs.values()), "pairs (переводы)", where)
            for word, answer in pairs.items():
                if filled(word) and filled(answer):
                    self.translation(word, answer, where)
            return

        if kind == "build_sentence":
            words = obj.get("words")
            answers = self.strings(obj.get("answers"), "answers", where)
            if (not isinstance(words, list) or len(words) < 2 or
                    any(not filled(w) or len(w.split()) != 1 for w in words)):
                self.errors.append(f"{where}: нужны отдельные слова в words")
                return
            bag = Counter(map(normal, words))
            seen = set()
            for variant in answers:
                clean = normal(variant).rstrip(".?!")
                if clean in seen or Counter(clean.split()) != bag:
                    self.errors.append(f"{where}: повтор или несовпадение words и answers — {variant}")
                seen.add(clean)
            return
        answer = fields["answer"]
        sentence = fields.get("sentence", "")
        options = []
        if kind in CHOICES:
            raw = obj.get("options")
            options = self.strings(raw, "options", where, minimum=2)
            # Dart compares the selected option and answer literally.
            if answer and isinstance(raw, list) and answer not in raw:
                self.errors.append(f"{where}: answer {answer!r} не входит в options")
        if kind in ("listen_choose", "listen_type"):
            audio = fields["audio"]
            if kind == "listen_choose":
                if len(options) != 4 or type(obj.get("translation")) is not bool:
                    self.errors.append(f"{where}: нужны четыре варианта и флаг translation")
                if obj.get("translation"):
                    if len(audio.split()) == 1:
                        self.translation(audio, answer, where)
                    return
            if audio != answer or (kind == "listen_type" and len(audio.split()) != 1):
                self.errors.append(f"{where}: проверьте audio и answer")
            if len(audio.split()) == 1 and normal(audio) not in self.pos:
                self.errors.append(f"{where}: слова {audio!r} нет в базе")
            return
        if kind == "fix_mistake":
            if len(options) != 3 or normal(sentence) == normal(answer):
                self.errors.append(f"{where}: нужны три варианта и исправленный ответ")
            return
        if kind in ("choose_translation", "context_meaning"):
            word = fields["word"]
            self.translation(word, answer, where)
            if kind == "context_meaning" and word and sentence and not re.search(
                    r"\b" + re.escape(word) + r"\b", sentence, re.IGNORECASE | re.ASCII):
                self.errors.append(f"{where}: в sentence нет слова {word!r}")
            return

        if kind == 'cloze_typed' and not isinstance(obj.get('showTranslation',False),bool):
            self.errors.append(f"{where}: showTranslation должен быть логическим")
        valid_gap = re.findall(r"_+", sentence) == ["___"]
        if sentence and not valid_gap:
            self.errors.append(f"{where}: в sentence нужен ровно один пропуск ___")
        if kind == "choose_form":
            return
        if answer and normal(answer) not in self.pos:
            self.errors.append(f"{where}: answer {answer!r} отсутствует в базе слов")
        elif kind == "cloze_choice" and valid_gap and answer in options:
            self.check_distractors(sentence, options, answer, where)

    def exercises(self, items, where):
        if not isinstance(items, list) or not items:
            self.errors.append(f"{where}: нужен непустой массив exercises")
            return
        for i, obj in enumerate(items, 1):
            self.exercise(obj, f"{where}, задание {i}")

    def children(self, obj, field, where, seen):
        items = obj.get(field)
        if not isinstance(items, list) or not items:
            self.errors.append(f"{where}: нужен непустой массив {field}")
            return
        for i, child in enumerate(items, 1):
            location = f"{where} / {field}[{i}]"
            if not isinstance(child, dict):
                self.errors.append(f"{location}: нужен объект")
                continue
            key = self.text(child, "id", location)
            if key:
                if normal(key) in seen:
                    self.errors.append(f"{location}: дубликат id {key!r}")
                seen.add(normal(key))
                location = f"{where} / {key}"
            self.text(child, "title", location)
            yield child, location

    def grammar(self, lesson, loc):
        if lesson.get("level") not in ("A1", "A2"):
            self.errors.append(f"{loc}: нужен уровень A1 или A2")
        blocks = lesson.get("explanation")
        if not isinstance(blocks, list) or not blocks:
            self.errors.append(f"{loc}: нет explanation")
            return
        kinds = set()
        for block in blocks:
            kind = block.get("type") if isinstance(block, dict) else None
            if kind not in ("text", "tip", "table", "examples"):
                self.errors.append(f"{loc}: неизвестный блок {kind}")
                continue
            kinds.add(kind)
            if kind in ("text", "tip"):
                self.text(block, "text", loc)
            elif kind == "table":
                rows = block.get("rows")
                if not isinstance(rows, list) or not rows or any(
                        not isinstance(r, list) or len(r) != 2 or not all(map(filled, r)) for r in rows):
                    self.errors.append(f"{loc}: в таблице нужны строки по две ячейки")
            else:
                items = block.get("items")
                if not isinstance(items, list) or len(items) != 3:
                    self.errors.append(f"{loc}: нужны три примера")
                    continue
                for item in items:
                    if (not isinstance(item, dict) or
                            not all(filled(item.get(k)) for k in ("en", "ru", "form")) or
                            item["form"] not in item["en"]):
                        self.errors.append(f"{loc}: проверьте en, ru и form примера")
        if len(kinds) != 4:
            self.errors.append(f"{loc}: нужны text, table, examples и tip")

    def practice(self, data, file):
        name = file.stem
        keys = set()
        if not isinstance(data, list) or not data:
            self.errors.append(f"{file}: нужен непустой список")
            return keys
        self.practice_count += len(data)
        for n, row in enumerate(data, 1):
            where = f"{file} #{n}"
            if not isinstance(row, dict):
                self.errors.append(f"{where}: нужен объект")
                continue
            field = {"phrases": "en", "dialogues": "id"}.get(name, "word")
            key = self.text(row, field, where)
            where += f" / {key}"
            if normal(key) in keys:
                self.errors.append(f"{where}: дубликат {field}")
            keys.add(normal(key))
            if name in ("phrases", "false_friends"):
                required = ("ru", "topic") if name == "phrases" else (
                    "looksLike", "realMeaning", "falseMeaning", "tip")
                for attr in required:
                    self.text(row, attr, where)
                ex = row.get("example")
                if not isinstance(ex, dict):
                    self.errors.append(f"{where}: нужен example")
                else:
                    en = self.text(ex, "en", where + " / example")
                    self.text(ex, "ru", where + " / example")
                    if not re.search(r"\b" + re.escape(key) + r"\b", en, re.I):
                        self.errors.append(f"{where}: в example нет {key!r}")
            if name in ("phrases", "dialogues") and row.get("level") not in ("A1", "A2", "B1"):
                self.errors.append(f"{where}: неверный level")
            if name == "traps":
                prompt = self.text(row, "sentence", where)
                if not re.fullmatch(r"[^\[\]]*\[[^\[\]]+\][^\[\]]*", prompt):
                    self.errors.append(f"{where}: выделите слово в квадратных скобках")
                answer = self.text(row, "answer", where)
                extras = self.strings(row.get("distractors"), "distractors", where)
                self.strings([key, answer, *extras], "варианты", where, minimum=3)
            if name == "dialogues":
                self.text(row, "title", where)
                lines = row.get("lines")
                if not isinstance(lines, list) or not lines:
                    self.errors.append(f"{where}: нет реплик")
                    continue
                for i, line in enumerate(lines, 1):
                    loc = f"{where} / реплика {i}"
                    if not isinstance(line, dict):
                        self.errors.append(f"{loc}: нужен объект")
                        continue
                    en = self.text(line, "en", loc)
                    self.text(line, "ru", loc)
                    self.text(line, "speaker", loc)
                    words = line.get("highlights")
                    if not isinstance(words, dict) or any(
                            not filled(w) or w != w.lower() or not filled(ru) or
                            not re.search(r"\b" + re.escape(w) + r"\b", en, re.I)
                            for w, ru in words.items()):
                        self.errors.append(f"{loc}: проверьте highlights")
                questions = row.get("questions")
                if not isinstance(questions, list) or len(questions) != 3:
                    self.errors.append(f"{where}: нужны три вопроса")
                    continue
                for q in questions:
                    if not isinstance(q, dict):
                        self.errors.append(f"{where}: нужен объект вопроса")
                        continue
                    self.text(q, "sentence", where)
                    if self.text(q, "answer", where) not in self.strings(
                            q.get("options"), "options", where, minimum=2):
                        self.errors.append(f"{where}: ответ отсутствует в options")
        return keys

    def course(self, data, where):
        # A bare array is a batch for review before insertion into a lesson.
        if isinstance(data, list):
            self.exercises(data, where)
            return
        if not isinstance(data, dict):
            self.errors.append(f"{where}: нужен объект курса или массив заданий")
            return
        self.text(data, "id", where)
        self.text(data, "title", where)
        lessons_seen = set()
        for unit, place in self.children(data, "units", where, set()):
            pools = {}
            for lesson, loc in self.children(unit, "lessons", place, lessons_seen):
                if self.text(lesson, "unit", loc) != unit.get("id"):
                    self.errors.append(f"{loc}: unit не совпадает с id раздела")
                if lesson.get("type") == "unit_test":
                    refs = self.strings(lesson.get("sourceLessons"), "sourceLessons", loc)
                    if lesson is not unit["lessons"][-1] or any(ref not in pools for ref in refs):
                        self.errors.append(f"{loc}: контрольная должна быть последней и ссылаться на уроки раздела")
                    questions = set().union(*(pools.get(ref, set()) for ref in refs))
                    count, threshold = lesson.get("questionCount"), lesson.get("passPercent", 80)
                    if type(count) is not int or not 12 <= count <= 15 or len(questions) < count:
                        self.errors.append(f"{loc}: проверьте questionCount и число разных вопросов")
                    if type(threshold) is not int or not 1 <= threshold <= 100:
                        self.errors.append(f"{loc}: неверный passPercent")
                    continue
                grammar = lesson.get("type") == "grammar"
                if grammar:
                    self.grammar(lesson, loc)
                elif lesson.get("type", "lesson") != "lesson":
                    self.errors.append(f"{loc}: неизвестный тип урока")
                pool = set()
                if filled(lesson.get("id")):
                    pools[lesson["id"]] = pool
                for item in lesson.get("exercises") if isinstance(lesson.get("exercises"), list) else []:
                    if isinstance(item, dict):
                        prompt = item.get("sentence") or item.get("word") or item.get("ru")
                        if filled(prompt):
                            pool.add(normal(prompt))
                for key in [] if grammar else self.strings(lesson.get("intro_words"), "intro_words", loc):
                    if key in self.ids:
                        pool.add(normal(self.names[key]))
                    if key not in self.ids:
                        self.errors.append(f"{loc}: в базе нет intro_words id {key!r}")
                self.exercises(lesson.get("exercises"), loc)
                if "listening" in lesson:
                    items = lesson["listening"]
                    self.exercises(items, loc + " / listening")
                    if isinstance(items, list) and any(not isinstance(e, dict) or
                            e.get("type") not in ("listen_choose", "listen_type") for e in items):
                        self.errors.append(f"{loc}: неверный тип в listening")


def validate(assets=ASSETS, paths=()):
    check = Validator()
    check.load_words(assets / "words")
    names = ("false_friends", "traps", "phrases", "dialogues")
    if not paths and (assets == ASSETS or (assets / "false_friends.json").exists()):
        groups = {}
        for name in names:
            file = assets / (name + ".json")
            groups[name] = check.practice(check.read(file), file)
        if groups["traps"] != groups["false_friends"] or len(groups["traps"]) < 10:
            check.errors.append("Нужны задания для каждого ложного друга и минимум 10 ловушек")
    for path in paths or [assets / "course"]:
        files = sorted(path.rglob("*.json")) if path.is_dir() else [path]
        if not files:
            check.errors.append(f"{path}: нет JSON-файлов курса")
        for file in files:
            before = len(check.errors)
            data = check.read(file)
            if len(check.errors) == before:
                if file.stem in names:
                    check.practice(data, file)
                else:
                    check.course(data, str(file))
    return check


def main():
    parser = argparse.ArgumentParser(description="Проверка курса и отдельных массивов заданий")
    parser.add_argument("paths", type=Path, nargs="*", help="JSON-файлы или каталоги курса")
    parser.add_argument("--assets", type=Path, default=ASSETS, help="каталог assets")
    args = parser.parse_args()
    check = validate(args.assets, args.paths)
    for problem in check.errors:
        print("ОШИБКА", problem)
    for warning in check.warnings:
        print("ПРЕДУПРЕЖДЕНИЕ", warning)
    print(f"Заданий курса: {check.count}. Записей практики: {check.practice_count}. "
          f"Ошибок: {len(check.errors)}. Предупреждений: {len(check.warnings)}.")
    return 1 if check.errors else 0


if __name__ == "__main__":
    raise SystemExit(main())

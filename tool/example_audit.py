"""Non-blocking example review. A compound candidate is not proof of an error."""
from collections import Counter, defaultdict
import json
import re

if __package__:
    from .translations import normal, senses_of
else:
    from translations import normal, senses_of

DASH = r"[-‐‑]"
TOKEN = re.compile(r"[a-z]+(?:['’][a-z]+)?", re.I)


def _forms(noun):
    # Regular plurals are enough for a warning. Avoid treating every word
    # ending in s as a plural.
    yield noun
    if re.search(r"[^aeiou]y$", noun):
        yield noun[:-1] + "ies"
    elif noun.endswith(("ss", "x", "sh", "ch")):
        yield noun + "es"
    elif not noun.endswith("s"):
        yield noun + "s"


def _phrase_patterns(phrases):
    by_token = defaultdict(list)
    for phrase in phrases:
        phrase = normal(phrase).replace("’", "'")
        tokens = TOKEN.findall(phrase)
        if len(tokens) < 2:
            continue
        pattern = re.compile(r"(?<!\w)" + re.escape(phrase) + r"(?!\w)")
        for t in set(tokens):
            by_token[t].append((phrase, pattern))
    return by_token


def _compounds(en, sentence, phrases, nouns):
    text = normal(sentence).replace("’", "'")
    target = normal(en).replace("’", "'")
    found = set()
    for occurrence in re.finditer(r"(?<!\w)" + re.escape(target) + r"(?!\w)", text):
        start, end = occurrence.span()
        for phrase, pattern in phrases.get(target, []):
            if any(m.start() <= start and m.end() >= end for m in pattern.finditer(text)):
                found.add("фраза «" + phrase + "»")
        left, right = text[:start], text[end:]
        if re.search(DASH + "$", left) or re.match(DASH, right):
            found.add("дефис")
        before = re.search(r"\b([a-z]+) $", left)
        after = re.match(r" ([a-z]+)\b", right)
        if before and before[1] in nouns:
            found.add("сочетание «" + before[1] + " " + target + "»")
        if after and after[1] in nouns:
            found.add("сочетание «" + target + " " + after[1] + "»")
    return sorted(found)


def audit(words, phrases):
    """Check all uses, including separate records with the same spelling."""
    nouns, counts = set(), Counter()
    groups = []
    for word in words:
        senses = senses_of(word)
        en = normal(word["en"])
        counts[en] += len(senses)
        groups.append((word, en, senses))
        if any(s["pos"] == "noun" for s in senses):
            nouns.update(_forms(en))
    patterns = _phrase_patterns(phrases)
    messages, owners = [], {}
    for word, en, senses in groups:
        key = word["id"]
        examples = {normal(ex["en"]): ex["en"] for ex in word.get("examples", [])}
        for i, sense in enumerate(senses, 1):
            ex = sense.get("example")
            info = dict(id=key, en=en, sense=i, pos=sense["pos"], ru=sense["ru"])
            if not ex:
                if counts[en] > 1:
                    messages.append(dict(info, type="missing_example", reason="нет своего примера"))
                continue
            sentence = normal(ex["en"])
            examples[sentence] = ex["en"]
            identity = (en, sentence.rstrip(".!?"))
            if not re.search(r"(?<!\w)" + re.escape(en) + r"(?!\w)", sentence):
                messages.append(dict(info, type="example_does_not_match_sense",
                                     example=ex["en"], reason="в примере нет слова"))
            if identity in owners:
                messages.append(dict(info, type="duplicate_example", example=ex["en"],
                                     reason="пример повторяет " + owners[identity]))
            owners[identity] = f"{key} #{i}"
        for sentence in examples.values():
            reasons = _compounds(en, sentence, patterns, nouns)
            if reasons:
                messages.append(dict(id=key, en=en, type="example_uses_idiom",
                                     example=sentence, reason="пример-идиома — " + ", ".join(reasons),
                                     uncertain=True))
    return messages


def audit_assets(root):
    def read(path):
        return json.loads(path.read_text(encoding="utf-8"))

    words = [w for path in sorted((root / "words").glob("*.json")) for w in read(path)]
    paths = sorted((root / "phrases").rglob("*.json"))
    if (root / "phrases.json").exists():
        paths.append(root / "phrases.json")
    return audit(words, [p["en"] for path in paths for p in read(path)])

"""Common reader for the original ru records and the sense-based format."""
POS = set(("noun adjective verb adverb phrase number preposition pronoun "
           "conjunction determiner interjection auxiliary modal numeral article").split())


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def normal(value):
    return " ".join(value.casefold().replace("ё", "е").split())


def senses_of(record, *, legacy=True):
    if not isinstance(record, dict):
        raise ValueError("ожидался объект слова")
    if "senses" in record:
        if "ru" in record:
            raise ValueError("одновременно заданы ru и senses")
        senses = record["senses"]
    elif legacy:
        ru = record.get("ru")
        senses = [{"pos": record.get("pos"), "ru": [ru] if isinstance(ru, str) else ru,
                   "primary": True}]
    else:
        raise ValueError("нет senses")
    if not isinstance(senses, list) or not senses:
        raise ValueError("нужен непустой массив senses")
    if type(record.get("uncertain", False)) is not bool:
        raise ValueError("uncertain должен быть логическим")
    seen = set()
    for index, sense in enumerate(senses, 1):
        if not isinstance(sense, dict):
            raise ValueError(f"неверное значение {index}")
        if not filled(sense.get("pos")) or sense["pos"] not in POS:
            raise ValueError(f"значение {index}: неизвестная часть речи {sense.get('pos')}")
        if type(sense.get("primary", False)) is not bool:
            raise ValueError(f"значение {index}: primary должен быть логическим")
        if not isinstance(sense.get("ru"), list) or not sense["ru"]:
            raise ValueError(f"значение {index}: нет переводов")
        for value in sense["ru"]:
            if not filled(value):
                raise ValueError(f"значение {index}: пустой перевод")
            if normal(value) in seen:
                raise ValueError(f"повтор перевода «{value}»")
            seen.add(normal(value))
        if len(sense["ru"]) > 5:
            raise ValueError(f"значение {index}: больше пяти переводов")
        synonyms = sense.get("enSynonyms", [])
        if (not isinstance(synonyms, list) or len(synonyms) > 4 or
                not all(filled(v) for v in synonyms) or
                len(set(map(normal, synonyms))) != len(synonyms) or
                normal(record.get("en", "")) in map(normal, synonyms)):
            raise ValueError(f"значение {index}: неверный список синонимов")
        if not isinstance(sense.get("hint", ""), str):
            raise ValueError(f"значение {index}: неверное пояснение")
        example = sense.get("example")
        if example is not None and (not isinstance(example, dict) or
                                    not all(filled(example.get(k)) for k in ("en", "ru"))):
            raise ValueError(f"значение {index}: неполный пример")
    if sum(s.get("primary", False) for s in senses) != 1:
        raise ValueError("нужно ровно одно значение primary: true")
    return sorted(senses, key=lambda s: not s.get("primary", False))

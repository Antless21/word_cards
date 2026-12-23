"""Migrate all word lists in place. Validate the whole input before writing."""
import argparse
import json
from pathlib import Path

if __package__:
    from .translations import senses_of
else:
    from translations import senses_of


def migrate(record):
    senses = senses_of(record)
    if "senses" in record:
        return record
    result = {}
    for key, value in record.items():
        if key == "ru":
            result["senses"] = senses
        elif key != "pos":
            result[key] = value
    return result


def migrate_folder(folder):
    changes = {}
    records = 0
    paths = sorted(folder.glob("*.json"))
    if not paths:
        raise ValueError(f"{folder}: нет файлов слов")
    for path in paths:
        items = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(items, list):
            raise ValueError(f"{path}: нужен массив слов")
        output = []
        for i, record in enumerate(items, 1):
            try:
                output.append(migrate(record))
            except ValueError as exc:
                key = record.get("id", i) if isinstance(record, dict) else i
                raise ValueError(f"{path} [{key}]: {exc}") from exc
            records += int("senses" not in record)
        if output != items:
            changes[path] = output
    for path, output in changes.items():
        temp = path.with_suffix(".json.tmp")
        temp.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        temp.replace(path)
    return records


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, nargs="?",
                        default=Path(__file__).resolve().parents[1] / "assets/words")
    try:
        print("Перенесено записей:", migrate_folder(parser.parse_args().folder))
    except (OSError, ValueError) as error:
        parser.error(str(error))

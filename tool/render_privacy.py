"""Generate public HTML pages using the same content as the app."""
from html import escape
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]
HEADER = """<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$title</title>
<meta name="description" content="$description">
<link rel="canonical" href="https://slovotrek.ru/$filename">
<link rel="icon" href="favicon.png">
<style>
body{font:17px/1.6 system-ui;max-width:42em;margin:40px auto;padding:0 20px;overflow-wrap:anywhere;color:#171829}
h1,h2{line-height:1.2}h1{font-size:1.65rem}h2{font-size:1.24rem;margin-top:2rem}a{color:#454bba}
@media(prefers-color-scheme:dark){body{background:#14151c;color:#f5f5ff}a{color:#b3baff}}
</style>
</head>
<body><main>
<p><a href="./">Словотрек</a> · Английские карточки</p>"""


def header(filename, title, description):
    return (HEADER.replace('$filename', filename)
            .replace('$title', escape(title))
            .replace('$description', escape(description)))


def render_faq(entries):
    parts = [header('faq.html', 'Как учить английские слова по карточкам — Словотрек',
                    'Как повторять слова, использовать подсказки, добавлять свои темы и сохранять прогресс в Словотреке.'),
             '<h1>Как заниматься в Словотреке</h1>',
             '<p>Откройте «Практику», выберите уровень или тему и направление перевода. '
             'Начните с десяти карточек. Если не помните ответ, нажмите «Не знаю» и посмотрите примеры.</p>']
    for entry in entries:
        parts.append(f'<h2>{escape(entry["question"])}</h2>')
        parts.extend(f'<p>{escape(paragraph)}</p>' for paragraph in entry['answer'].split('\n\n'))
    parts.append('<p><a href="./">Открыть тренажёр</a> · <a href="privacy.html">Конфиденциальность</a></p>')
    return '\n'.join(parts + ['</main></body></html>', ''])


def render(source):
    parts = [header('privacy.html', 'Конфиденциальность — Словотрек',
                    'Где хранятся ваши слова и прогресс, как сохранить или удалить данные и связаться с разработчиком.')]
    for block in re.split(r'\n\s*\n', source.strip()):
        link = re.fullmatch(r'\[([^\]]+)\]\((https://[^\s]+)\)', block)
        if block.startswith('# '):
            parts.append(f'<h1>{escape(block[2:])}</h1>')
        elif block.startswith('## '):
            parts.append(f'<h2>{escape(block[3:])}</h2>')
        elif block.startswith('- '):
            parts.append('<ul>')
            parts.extend(f'<li>{escape(line[2:])}</li>' for line in block.splitlines())
            parts.append('</ul>')
        elif link:
            parts.append(f'<a href="{escape(link[2])}">{escape(link[1])}</a>')
        else:
            body = re.sub(r'[\w.+-]+@[\w.-]+\.[a-z]+', r'<a href="mailto:\g<0>">\g<0></a>', escape(block))
            parts.append(f'<p>{body}</p>')
    return '\n'.join(parts + ['</main></body></html>', ''])


if __name__ == '__main__':
    text = (ROOT / 'assets/privacy.md').read_text(encoding='utf-8')
    (ROOT / 'web/privacy.html').write_text(render(text), encoding='utf-8')
    faq = json.loads((ROOT / 'assets/faq.json').read_text(encoding='utf-8'))
    (ROOT / 'web/faq.html').write_text(render_faq(faq), encoding='utf-8')

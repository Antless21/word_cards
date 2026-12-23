"""Check the Flutter release as served under the GitHub Pages base path."""

import json
import struct
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin

if __package__:
    from .render_privacy import render
else:
    from render_privacy import render

WEB = Path('build/web')


class Head(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = {}
        self.meta = {}
        self.base = None
        self.title = ''
        self.in_title = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'base':
            self.base = attrs['href']
        elif tag == 'meta' and 'name' in attrs:
            self.meta[attrs['name']] = attrs['content']
        elif tag == 'link':
            self.links[attrs['rel']] = attrs['href']
        elif tag == 'title':
            self.in_title = True

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title += data


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def check(base):
    head = Head()
    head.feed((WEB / 'index.html').read_text(encoding='utf-8'))
    require(head.base == base, f'Expected base href {base!r}, got {head.base!r}')
    root = 'https://owner.github.io' + base

    def asset(ref):
        url = urljoin(root, ref)
        require(url.startswith(root), f'Outside site scope: {ref}')
        path = WEB / url[len(root):]
        require(path.is_file() and path.stat().st_size, f'Missing asset: {path}')
        return path

    def png(ref, size):
        header = asset(ref).read_bytes()[:24]
        require(header[:8] == b'\x89PNG\r\n\x1a\n' and header[12:16] == b'IHDR',
                f'Invalid PNG: {ref}')
        require(struct.unpack('>II', header[16:]) == (size, size), f'Wrong size: {ref}')

    for path in ('flutter_bootstrap.js', 'main.dart.js', 'assets/assets/course/course.json'):
        asset(path)
    policy = asset('assets/assets/privacy.md').read_text(encoding='utf-8')
    require(render(policy) == asset('privacy.html').read_text(encoding='utf-8'),
            'Run python3 tool/render_privacy.py before building')
    for path in ('pubspec.yaml', 'assets/config.json', 'assets/faq.json', 'assets/changelog.json'):
        asset('assets/' + path)
    require(head.links['manifest'] == 'manifest.json', 'Expected manifest.json next to index.html')
    manifest = json.loads(asset(head.links['manifest']).read_text(encoding='utf-8'))
    for key in ('start_url', 'scope'):
        require(manifest.get(key) and urljoin(root, manifest[key]) == root, f'{key} must point to {root}')
    require(manifest['display'] == 'standalone', 'Expected standalone display')
    require(manifest['name'] == head.title == 'Английские карточки', 'Wrong app name')
    require(manifest['short_name'] == head.meta['apple-mobile-web-app-title'] == 'Карточки',
            'Wrong home screen title')
    require(manifest['theme_color'] == head.meta['theme-color'], 'Inconsistent theme color')
    png(head.links['icon'], 48)
    png(head.links['apple-touch-icon'], 180)
    expected = {(purpose, n) for purpose in ('any', 'maskable') for n in (192, 512)}
    for icon in manifest['icons']:
        size = int(icon['sizes'].split('x')[0])
        require(icon['type'] == 'image/png' and icon['sizes'] == f'{size}x{size}',
                f'Invalid icon entry: {icon}')
        png(icon['src'], size)
        expected.discard((icon.get('purpose', 'any'), size))
    require(not expected, f'Missing PWA icons: {sorted(expected)}')
    print(f'Web release OK: {base} • {head.title} • {manifest["short_name"]}')


if __name__ == '__main__':
    try:
        check(sys.argv[1] if len(sys.argv) > 1 else '/')
    except (OSError, KeyError, ValueError, TypeError) as error:
        raise SystemExit(f'Invalid web release ({type(error).__name__}): {error}') from error

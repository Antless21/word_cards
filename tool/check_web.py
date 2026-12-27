"""Check the Flutter release as served under the GitHub Pages base path."""

import json
import struct
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin
from urllib.robotparser import RobotFileParser
from xml.etree import ElementTree

if __package__:
    from .render_privacy import render, render_faq
else:
    from render_privacy import render, render_faq

WEB = Path('build/web')


class Head(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = {}
        self.meta = {}
        self.base = None
        self.title = ''
        self.in_title = False
        self.headings = 0
        self.anchors = set()
        self.website = None
        self.in_json = False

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
        elif tag == 'h1':
            self.headings += 1
        elif tag == 'a' and 'href' in attrs:
            self.anchors.add(attrs['href'])
        elif tag == 'script' and attrs.get('type') == 'application/ld+json':
            self.in_json = True

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False
        if tag == 'script':
            self.in_json = False

    def handle_data(self, data):
        if self.in_title:
            self.title += data
        if self.in_json:
            self.website = json.loads(data)


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def check_search(asset, home):
    domain = 'https://slovotrek.ru/'
    pages = {'': home, 'faq.html': Head(), 'privacy.html': Head()}
    robots = RobotFileParser()
    robots.parse(asset('robots.txt').read_text(encoding='utf-8').splitlines())
    require(robots.site_maps() == [domain + 'sitemap.xml'], 'Wrong sitemap in robots.txt')
    ns = '{http://www.sitemaps.org/schemas/sitemap/0.9}'
    sitemap = ElementTree.parse(asset('sitemap.xml')).getroot()
    urls = [entry.findtext(ns + 'loc') for entry in sitemap]
    require(sitemap.tag == ns + 'urlset' and all(e.tag == ns + 'url' for e in sitemap)
            and len(urls) == len(pages) and set(urls) == {domain + path for path in pages},
            'Sitemap must contain each public URL exactly once')
    for path, page in pages.items():
        if path:
            require(path in home.anchors, f'Missing link to {path}')
            page.feed(asset(path).read_text(encoding='utf-8'))
        url = domain + path
        require(page.links.get('canonical') == url, f'Wrong canonical URL for {url}')
        require(page.headings == 1 and page.title and page.meta.get('description'),
                f'Missing heading or search metadata for {url}')
        for bot in ('Googlebot', 'YandexBot'):
            require(robots.can_fetch(bot, url), f'{bot} blocked on {url}')
    require(home.website and home.website.get('@type') == 'WebSite'
            and home.website.get('url') == domain and home.website.get('name') in home.title,
            'Invalid WebSite metadata')
    faq = json.loads(asset('assets/assets/faq.json').read_text(encoding='utf-8'))
    require(render_faq(faq) == asset('faq.html').read_text(encoding='utf-8'),
            'Run python3 tool/render_privacy.py to refresh faq.html')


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
    check_search(asset, head)
    require(manifest['name'] == 'Английские карточки', 'Wrong app name')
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
    except (OSError, KeyError, ValueError, TypeError, ElementTree.ParseError) as error:
        raise SystemExit(f'Invalid web release ({type(error).__name__}): {error}') from error

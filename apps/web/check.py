#!/usr/bin/env python3
"""Checks the download page: links point at real files, sizes match, basics present.

Usage: python3 apps/web/check.py   -> prints OK (exit 0) or one problem per line (exit 1)
"""
import os
import sys
from html.parser import HTMLParser

ROOT = os.path.dirname(os.path.abspath(__file__))
BN = str.maketrans('0123456789', '০১২৩৪৫৬৭৮৯')


def mb_text(path):
    """File size as Bangla whole megabytes (1 MB = 1,000,000 bytes), e.g. '২৮ MB'."""
    return f"{round(os.path.getsize(path) / 1_000_000)}".translate(BN) + ' MB'


class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.lang = None
        self.viewport = False
        self.refs = []          # (attr, value, all attrs)
        self.sizes = []         # [file, text]
        self._size = None

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == 'html':
            self.lang = a.get('lang')
        if tag == 'meta' and a.get('name') == 'viewport':
            self.viewport = True
        for key in ('href', 'src'):
            if key in a and a[key] is not None:
                self.refs.append((tag, a[key], a))
        if 'data-size-of' in a:
            self._size = [a['data-size-of'], '']
            self.sizes.append(self._size)

    def handle_endtag(self, tag):
        if tag == 'span':
            self._size = None

    def handle_data(self, data):
        if self._size is not None:
            self._size[1] += data


def main():
    problems = []
    index = os.path.join(ROOT, 'index.html')
    if not os.path.isfile(index):
        print('index.html নেই')
        return 1
    page = Page()
    with open(index, encoding='utf-8') as f:
        page.feed(f.read())

    if page.lang != 'bn':
        problems.append('<html lang="bn"> নেই')
    if not page.viewport:
        problems.append('<meta name="viewport"> নেই')

    for tag, ref, attrs in page.refs:
        if ref.startswith(('http://', 'https://', '#', 'mailto:', 'tel:')):
            continue
        if ref.startswith('/'):
            problems.append(f'"/" দিয়ে শুরু লিংক Pages-এ ভাঙবে: {ref}')
            continue
        path = os.path.join(ROOT, ref.split('#')[0].split('?')[0])
        if not os.path.isfile(path):
            problems.append(f'ফাইল নেই: {ref}')
        elif ref.endswith('.apk') and tag == 'a' and 'download' not in attrs:
            problems.append(f'APK লিংকে download attribute নেই: {ref}')

    for ref, text in page.sizes:
        path = os.path.join(ROOT, ref)
        if not os.path.isfile(path):
            problems.append(f'সাইজের ফাইল নেই: {ref}')
            continue
        want = mb_text(path)
        if text.strip() != want:
            problems.append(f'সাইজ ভুল: {ref} লেখা "{text.strip()}", আসল "{want}"')

    if problems:
        print('\n'.join(problems))
        return 1
    print('OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())

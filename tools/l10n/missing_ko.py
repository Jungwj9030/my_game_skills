#!/usr/bin/env python3
"""Lists Korean text in the game (src/**/*.gd string literals and
assets/data/*.json values) that assets/data/lang/en.json does not cover yet.

Run from the repo root:  python3 tools/l10n/missing_ko.py
It prints one JSON string per line, ready to translate. Format strings
("%s 쓰러짐!") are matched as written; lines the game builds from pieces
show up here only as their pieces. For text the game builds at run time,
play with --lang=en --lang-dump=/tmp/missing.txt (see src/core/lang.gd).
"""
import glob
import json
import re

HANGUL = re.compile(r'[\uac00-\ud7a3]')
NAMED = re.compile(r'\{(?!k:)([a-z_]+)\}')


def found():
    out = {}
    for f in glob.glob('src/**/*.gd', recursive=True):
        for i, line in enumerate(open(f, encoding='utf-8')):
            if line.lstrip().startswith('#'):
                continue
            for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', line):
                s = m.group(1)
                s = s.replace('\\n', '\n').replace('\\"', '"').replace('\\t', '\t')
                if HANGUL.search(s):
                    out.setdefault(s, '%s:%d' % (f, i + 1))

    def walk(o, f):
        if isinstance(o, dict):
            for k, v in o.items():
                if not k.startswith('_'):
                    walk(v, f)
        elif isinstance(o, list):
            for x in o:
                walk(x, f)
        elif isinstance(o, str) and HANGUL.search(o):
            out.setdefault(o, f)

    for f in glob.glob('assets/data/*.json'):
        walk(json.load(open(f, encoding='utf-8')), f)
    return out


def main():
    cat = json.load(open('assets/data/lang/en.json', encoding='utf-8'))
    for s, where in sorted(found().items(), key=lambda kv: kv[1]):
        key = NAMED.sub('%s', s)
        if key not in cat:
            print(json.dumps(s, ensure_ascii=False), ' #', where)


if __name__ == '__main__':
    main()

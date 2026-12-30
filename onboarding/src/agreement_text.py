#!/usr/bin/env python3
"""The agreement's own words, from its own PDF, for the appraisal's sign-up page (Tim, 28 December 2026: folded, "with the actual wording" on
inspection). Writes assets/agreement-<version>.json: { version, clauses: [{ n, title, items: [{ n, t }] }] }, word for word and in the printed order.
Never edit the JSON by hand: a changed agreement is a new PDF and a new version. It stops unless every word of the terms comes out once, in order.
Run: python3 onboarding/src/agreement_text.py    (needs pdftotext)"""
import json, os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); VERSION = 'v3.15-26102026'
PDF, OUT = [os.path.join(HERE, '..', 'assets', f'agreement-{VERSION}.{x}') for x in ('pdf', 'json')]
raw = subprocess.run(['pdftotext', '-f', '3', '-layout', PDF, '-'], capture_output=True, text=True, check=True).stdout   # the terms: the third page on
FOOT = re.compile(r'^\s*\d of 7 Pages\s+v e r.*Licensed REA 2008\s*$')
lines = [l for l in raw.replace('\f', '\n').split('\n') if l.strip() and not FOOT.match(l) and l.strip() != 'SAMPLE ONLY']
assert lines[0].strip() == 'Terms and Conditions'
intro, lines = lines[1].strip(), lines[2:]
words = lambda s: s.split()
clauses = []
for l in lines:
    t = l.strip(); head = re.match(r'^(\d{1,2}\.0)\s{2,}(\S.*)$', l); item = re.match(r'^(\d{1,2}\.\d{1,2}(?:\.\d{1,2})?)\s+(\S.*)$', t)
    if head: clauses.append({'n': head[1], 'title': head[2].strip(), 'items': []})
    elif item: clauses[-1]['items'].append({'n': item[1], 't': item[2]})
    elif re.match(r'^(Note:|FURTHER NOTE|i\.|ii\.|iii\.|iv\.)', t) or not clauses[-1]['items']: clauses[-1]['items'].append({'n': '', 't': t})
    else: clauses[-1]['items'][-1]['t'] += ' ' + t
for c in clauses:
    for i in c['items']: i['t'] = re.sub(r'\s+', ' ', i['t'])
got = [w for c in clauses for w in words(c['n']) + words(c['title']) + [x for i in c['items'] for x in words(i['n']) + words(i['t'])]]
want = [w for l in lines for w in words(l)]
if got != want: sys.exit('Some of the words did not come out as printed')
if [c['n'] for c in clauses] != [f'{n}.0' for n in range(1, 24)]: sys.exit('Not clauses 1 to 23: ' + ', '.join(c['n'] for c in clauses))
json.dump({'version': VERSION, 'intro': intro, 'clauses': clauses}, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
print(len(clauses), 'clauses,', len(want), 'words')

#!/usr/bin/env python3
# The Dunedin market report's page (140, onboarding/MARKET-REPORT-PLAN.md): market-report/index.html, one small page for the link Tim sends sellers, for part
# two of the dunnerstunner report, and for his own view of it. build.py runs this last. It also runs by itself. The portal's colours, fonts and chart
# rules, the theme line, and the public address and key of the database are taken from area-report/index.html, which build.py has just built, so
# they stay one and nothing is copied by hand.
import os, re
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.join(here, '..', '..')
read = lambda f: open(os.path.join(here, f), encoding='utf-8').read()
area = open(os.path.join(root, 'area-report', 'index.html'), encoding='utf-8').read()
def one(pat, what, flags=0):
    m = re.search(pat, area, flags); assert m, 'market report: area-report/index.html no longer has ' + what
    return m.group(1)
shared = one(r'(:root \{.*?)\n\* \{ box-sizing: border-box', 'the shared styles', re.S)
for need in ['--accent-fill', "font-family: 'Barlow'", '.mk-legend', '.mk-spread', '.mk-band-bar']: assert need in shared, 'market report: the shared styles lost ' + need
no_notes = lambda js: '\n'.join(l for l in js.split('\n') if not re.match(r'\s*(?://|/\* ─.*\*/\s*$)', l))
page = read('market-report.html')
for k, v in [('__SHARED_CSS__', shared), ('__THEME_JS__', one(r'(<script>try\{.*?</script>)', 'the theme line', re.S)), ('__SB_URL__', one(r"url: '(https://[a-z0-9]+\.supabase\.co)'", 'the address')), ('__SB_KEY__', one(r"key: '(sb_publishable_[A-Za-z0-9_-]+)'", 'the public key')),
             ('__LOGO_LIGHT__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-light.png'), ('__LOGO_DARK__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-dark.png'),
             ('__MKT__', no_notes(read('market-core.js'))), ('__DEEP__', no_notes(read('market-deep.js'))), ('__STATS__', no_notes(read('market-stats.js'))), ('__CBAR__', no_notes(read('contact-bar.js'))), ('__WRITE__', no_notes(read('market-write.js'))), ('__PAGE_JS__', no_notes(read('market-report.js')))]:
    assert k in page, 'market report: no ' + k
    page = page.replace(k, v)
left = re.findall(r'__[A-Z_]{3,}__', page); assert not left, 'market report: a placeholder is left: ' + str(left)
a = page.index('<style>'); b = page.index('</style>', a); page = page[:a] + re.sub(r'\s*/\*.*?\*/', '', page[a:b], flags=re.S) + page[b:]
os.makedirs(os.path.join(root, 'market-report'), exist_ok=True)
out = os.path.join(root, 'market-report', 'index.html'); open(out, 'w', encoding='utf-8').write(page)
print('built', os.path.normpath(out), len(page), 'bytes')

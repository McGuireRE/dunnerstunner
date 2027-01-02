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
# the fun look (Tim, 3 Jan 2027: the page follows the look a reader has chosen): the switch, its colours, fonts, sky, scenes and weather, from the sales report
# just built, and the few lines of script that set the scene, from its source. One look, one place
sales = open(os.path.join(root, 'sales-report', 'index.html'), encoding='utf-8').read(); sales_js = read('sales-report.js')
def cut(s, a, b, what):
    assert s.count(a) == 1 and b in s[s.index(a):], 'market report: the sales report no longer has ' + what
    return s[s.index(a):s.index(b, s.index(a))]
look = cut(sales, '<script data-default="elegant">', '</script>', 'the look switch').split('>', 1)[1].strip()
fun = cut(sales, "@font-face { font-family: 'Anybody'", '[data-look="fun"] .logo,', 'the fun colours') + cut(sales, '[data-look="fun"] .wmk {', '[data-look="fun"] header.top {', 'the fun name') \
    + cut(sales, '[data-look="fun"] .mood-btn {', '[data-look="fun"] .lede {', 'the fun header') + cut(sales, '[data-look="fun"] .pw {', '.mg-a {', 'the fun mark') + '[data-look="fun"] .pw-a { display: block; width: max-content; }\n' \
    + ''.join(l + '\n' for l in sales.split('\n') if l.startswith('[data-look="fun"] .cbar'))
for need in ['.mood-btn', '#heroScene', '#poster .scene.on', '.wxs', '--accent-fill: #EB4A33', '.hs {', 'html:not([data-look="fun"]) .lk-fun']: assert need in fun, 'market report: the fun look lost ' + need
scenes = cut(sales, '<svg class="scene" data-n="0"', '<div class="grow">', 'the scenes'); sun = re.search(r'<svg width="0" height="0"[^>]*><defs><path id="hsSun".*?</defs></svg>', sales, re.S).group(0)
powered = re.search(r'<a class="pw-a".*?</a>', sales, re.S).group(0); wx = re.search(r"wx: '(https://[^']+)'", sales).group(1)
scene_js = cut(sales_js, '  const skyNow = ', '  function heroMedia() {', 'the scene script')
no_notes = lambda js: '\n'.join(l for l in js.split('\n') if not re.match(r'\s*(?://|/\* ─.*\*/\s*$)', l))
page = read('market-report.html')
for k, v in [('__SHARED_CSS__', shared), ('__THEME_JS__', one(r'(<script>try\{.*?</script>)', 'the theme line', re.S)), ('__SB_URL__', one(r"url: '(https://[a-z0-9]+\.supabase\.co)'", 'the address')), ('__SB_KEY__', one(r"key: '(sb_publishable_[A-Za-z0-9_-]+)'", 'the public key')),
             ('__LOGO_LIGHT__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-light.png'), ('__LOGO_DARK__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-dark.png'),
             ('__LOOK_JS__', no_notes(look)), ('__FUN_CSS__', fun), ('__SCENES__', sun + scenes), ('__POWERED__', powered), ('__WX__', wx),
             ('__MKT__', no_notes(read('market-core.js'))), ('__DEEP__', no_notes(read('market-deep.js'))), ('__STATS__', no_notes(read('market-stats.js'))), ('__CBAR__', no_notes(read('contact-bar.js'))), ('__WRITE__', no_notes(read('market-write.js'))), ('__PAGE_JS__', no_notes(read('market-report.js').replace('  /* the scene script */\n', scene_js)))]:
    assert k in page, 'market report: no ' + k
    page = page.replace(k, v)
left = re.findall(r'__[A-Z_]{3,}__', page); assert not left, 'market report: a placeholder is left: ' + str(left)
a = page.index('<style>'); b = page.index('</style>', a); page = page[:a] + re.sub(r'\s*/\*.*?\*/', '', page[a:b], flags=re.S) + page[b:]
os.makedirs(os.path.join(root, 'market-report'), exist_ok=True)
out = os.path.join(root, 'market-report', 'index.html'); open(out, 'w', encoding='utf-8').write(page)
print('built', os.path.normpath(out), len(page), 'bytes')

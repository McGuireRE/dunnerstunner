# Builds onboarding/index.html from the files in this folder. Run: python3 onboarding/src/build.py
# It also writes the portal (Tim's own pages, with an address for each page):
#   onboarding/portal.js  the same app as index.html in one script (styles, page markup and code), for the portal shell
#   portal/index.html     the portal shell, served at packages.dunnerstunner.co.nz/portal/
#   404.html              the same shell at the root: GitHub Pages serves it for any missing address, so a deep portal
#                         address such as /portal/properties/<id> opens the portal; any other missing address says "not found"
# The shell is the same file for portal.dunnerstunner.co.nz (copy it there as index.html and 404.html, with a CNAME).
import base64, json, os, re
here = os.path.dirname(os.path.abspath(__file__))
read = lambda f: open(os.path.join(here, f)).read()
css, body, js = read('styles.html'), read('body.html'), read('app.js')
# 100: the Diary's screens are kept in their own file and go into app.js where its marker is, so they share everything app.js has
DIARY_MARK = '  /* __DIARY_APP__ */\n'
assert js.count(DIARY_MARK) == 1, 'app.js: expected one __DIARY_APP__ marker, found ' + str(js.count(DIARY_MARK))
js = js.replace(DIARY_MARK, read('diary-app.js'))
strings, i18n, repo = read('strings.js'), read('i18n.js'), read('repo-core.js')
offers, qr, draft, sign, nego, mail = read('offers-core.js'), read('qr.js'), read('draft-core.js'), read('sign-core.js'), read('nego-core.js'), read('mail-core.js')
appr = read('appraisal-core.js')   # appraisal views (032): draws an appraisal record
lbx = read('lightbox-core.js')
drg = read('drag-order-core.js')   # the shared drag-to-reorder engine (Tim, 15 December 2026)
addr = read('add-core.js')   # the one Add button: a card's + and its short menu (Tim, 28 December 2026)
stp = read('step-scale-core.js')   # the shared step scale (066, Tim, 16 December 2026: the seven-step comparison on the comparables)
warmc, warmui = read('warm-core.js'), read('warm-ui.js')   # 133: insulation, heating and windows: the answers and the agreement's words, then the questions on a page
twoh = read('two-hands-core.js')   # an agreement Tim and an owner change at the same moment: whose change goes where
keepc, keepui = read('keep-core.js'), read('keep-ui.js')   # 113: pages that save as Tim types (the rules, then the one copy of the store, line, undo and marks)
uns = read('unsaved-core.js')   # what is typed on a page and not saved yet (Tim, 26 December 2026), for the question asked on leaving
qa = read('qa-core.js')   # the question engine (050): Your priorities, and later presentation mode and appointment confirmations   # the shared photo viewer (Tim, 30 November 2026): any page's photos open full screen
mkt = read('market-core.js')   # LW3 phase C (034): the price dots and the market charts, shared with the Quarterly market update
plists, fvcore = read('property-lists.js'), read('fv-core.js')
tiles = read('tiles-core.js')   # 099: Leads and People tiles: the source list, signs, search, filters, order and suggestions
cpn = read('campaign-core.js')   # Your campaign: the four pickers, the lengths to plan back with, the programme by week
shp = read('share-core.js')   # 082: the sales report's link picture, the screen Tim picks its photo on
byd = read('buyers-core.js')   # 085: Buyer development (the story, the words that can't go in advertising, what an appraisal or agreement carries)
arc = read('area-report-core.js')   # 086: the area report's one drawing, for Tim's preview and for the public page (area-report/index.html)
pipe, pipeui = read('pipeline-core.js'), read('pipeline-ui.js')   # 107: the pipeline map, suburbs, What's nearby and LockedOn (rules, then the pages)
ltag, profui = read('lead-tag-core.js'), read('profile-ui.js')   # 105: the Lead tag's rules; 106: the circle picture and header on a person's or a home's page
prosc, prosui = read('pros-core.js'), read('pros-ui.js')   # 115: Professionals beside People: lawyers, agents and trades (rules, then the pages)
aplc, packui, planui = read('plan-core.js'), read('pack-ui.js'), read('plan-ui.js')   # (pack-ui: the open list with the packages as buttons, on every screen) the marketing plan sellers build on page two of an appraisal: the rules and the money, then the pages
feec, feeg, sgnc, sgnui = read('fee-core.js'), read('fee-graph.js'), read('signup-core.js'), read('signup-ui.js')   # 119: the fee's rules, then the appraisal's last page (the sign-up page): its rules and words, then the screens
evid = read('evid-core.js')   # the written appraisal an agreement names, in words (the PDF uses it too)
cool = read('cool-core.js')   # how long owners have to change their mind, and the words for it (the PDF uses it too)
askc, askui = read('asks-core.js'), read('asks-ui.js')   # 128: the questions between an appraisal's pages: the rules and the standard questions, then the popups and where Tim prepares them
wayui = read('sell-ui.js')   # 120: the way of selling: what a seller picks on page two, and Tim's "Use this"
qkc, qkui = read('quick-core.js'), read('quick-ui.js')   # 122: the quick listing: which sales first, and its words; then its pages (List a home, the basic appraisal, At the table, Sign) and the list of agreements
rlc, rlui = read('report-links-core.js'), read('report-links-ui.js')   # the dunnerstunner reports page: every link to the public report, and the QR codes
docc, docui = read('doc-core.js'), read('doc-ui.js')   # 123: Doc signer: its rules and words, then its pages (the list, Start, Home and sellers)
boxui, docany = read('box-ui.js'), read('doc-any.js')   # 123: the page boxes are put on (the draft review's and Doc signer's), then any other document's own pages
apst, stepui = read('steps-core.js'), read('steps-ui.js')   # the appraisal's set-up as seven steps: which boxes are where, what is still needed, how far he is
shic, shiui = read('sharein-core.js'), read('sharein-ui.js')   # Share to Portal: a listing's link or photos from the phone's Share button (rules, then the page)
clu = read('claude-ui.js')   # 111: Tell Claude, Tim's side: Home's part, the pages' part, the page "Claude", the photo link
ptime = read('pipeline-time.js')   # 108: touch points and ties on a home's timeline, and every home's timeline on Leads
ptc, pptime = read('people-time-core.js'), read('people-time.js')   # 121: Leads, Timeline, one row a person (rules, then the drawing)
tlc = read('timeline-core.js')   # 073: the shared timeline engine (stages, dates, plan from a date, the one-home Gantt, the seller's words)
srch, srchui = read('search-core.js'), read('search-ui.js')   # 114: one search bar: its rules, and the bar itself
dyc = read('diary-core.js')   # 100: the Diary's shared rules (days and times, headings, who and where from his words)
lck = read('lock-core.js')   # portal security (100): the lock and the sign-in code, shared with the Quiet List's page (which loads this file itself)
for k, f in [('__LOGO_LIGHT__', 'logo-light.png'), ('__LOGO_DARK__', 'logo-dark.png')]:
    body = body.replace(k, 'data:image/png;base64,' + base64.b64encode(open(os.path.join(here, f), 'rb').read()).decode())
# The light/dark switch (Tim, 30 November 2026, 1:53pm: "a sitewide light/darkmode switch please"): the choice remembered on this
# device (localStorage mreTheme), applied before the first paint so there is no flash; no choice: the device's own setting. A blocked
# store falls back to the device setting. app.js draws and wires the switch itself.
theme_js = "<script>try{var mt=localStorage.getItem('mreTheme');if(mt==='dark'||mt==='light')document.documentElement.setAttribute('data-theme',mt)}catch(e){}</script>"
# the price list's number goes on its address, so a phone that kept an older list never adds up a newer one with it
book = re.search(r'var BOOK = (\d+);', open(os.path.join(here, '..', '..', 'catalogue.js'), encoding='utf-8').read()).group(1)
html = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex, nofollow">
<title>Your agency agreement · McGuire Real Estate</title>
{theme_js}
{css}
<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js"></script>
<script src="../catalogue.js?v={book}"></script>
</head>
<body>
{body}
<script>
{strings}
</script>
<script>
{i18n}
</script>
<script>
{repo}
</script>
<script>
{offers}
</script>
<script>
{qr}
</script>
<script>
{draft}
</script>
<script>
{sign}
</script>
<script>
{nego}
</script>
<script>
{mail}
</script>
<script>
{lbx}
</script>
<script>
{drg}
</script>
<script>
{addr}
</script>
<script>
{stp}
</script>
<script>
{uns}
</script>
<script>
{qa}
</script>
<script>
{mkt}
</script>
<script>
{appr}
</script>
<script>
{plists}
</script>
<script>
{fvcore}
</script>
<script>
{tlc}
</script>
<script>
{tiles}
</script>
<script>
{shp}
</script>
<script>
{byd}
{cpn}
</script>
<script>
{arc}
</script>
<script>
{dyc}
</script>
<script>
{pipe}
</script>
<script>
{pipeui}
</script>
<script>
{ltag}
</script>
<script>
{apst}
</script>
<script>
{stepui}
</script>
<script>
{aplc}
</script>
<script>
{packui}
{planui}
</script>
<script>
{feec}
{cool}
{evid}
{feeg}
</script>
<script>
{sgnc}
</script>
<script>
{sgnui}
</script>
<script>
{askc}
</script>
<script>
{askui}
</script>
<script>
{wayui}
</script>
<script>
{qkc}
</script>
<script>
{qkui}
</script>
<script>
{docc}
</script>
<script>
{docui}
</script>
<script>
{rlc}
</script>
<script>
{rlui}
</script>
<script>
{boxui}
</script>
<script>
{docany}
</script>
<script>
{profui}
</script>
<script>
{prosc}
</script>
<script>
{prosui}
</script>
<script>
{shic}
</script>
<script>
{shiui}
</script>
<script>
{clu}
</script>
<script>
{keepc}
{warmc}
</script>
<script>
{warmui}
</script>
<script>
{twoh}
</script>
<script>
{keepui}
</script>
<script>
{ptime}
</script>
<script>
{ptc}
</script>
<script>
{pptime}
</script>
<script>
{srch}
</script>
<script>
{srchui}
</script>
<script>
{lck}
</script>
<script>
{js}
</script>
</body>
</html>
'''
root = os.path.normpath(os.path.join(here, '..', '..'))
out = os.path.join(here, '..', 'index.html')
open(out, 'w').write(html)
print('built', os.path.normpath(out), len(html), 'bytes')

# The portal bundle: the styles and page markup go in first, then each script runs as its own script element, in the same
# order as index.html, so the app behaves the same. It runs only after the shell has said it is the portal (window.MRE_PORTAL).
parts = [strings, i18n, repo, offers, qr, draft, sign, nego, mail, lbx, drg, addr, stp, uns, qa, mkt, appr, plists, fvcore, tlc, tiles, shp, byd, arc, cpn, pipe, pipeui, ltag, apst, stepui, aplc, packui, planui, feec, cool, evid, feeg, sgnc, sgnui, askc, askui, wayui, qkc, qkui, docc, docui, rlc, rlui, boxui, docany, profui, prosc, prosui, shic, shiui, clu, keepc, warmc, warmui, twoh, keepui, ptime, ptc, pptime, srch, srchui, lck, dyc, js]   # every script of index.html, in its order (the signing and negotiation cores too)
bundle = ('/* McGuire Real Estate portal: built by onboarding/src/build.py from onboarding/src. Do not edit by hand. */\n'
          '(function () {\n'
          '  if (!window.MRE_PORTAL) return;\n'
          f'  document.head.insertAdjacentHTML("beforeend", {json.dumps(css)});\n'
          f'  document.body.insertAdjacentHTML("afterbegin", {json.dumps(body)});\n'
          f'  var parts = {json.dumps(parts)};\n'
          '  parts.forEach(function (t) { var s = document.createElement("script"); s.textContent = t; document.body.appendChild(s); });\n'
          '})();\n')
bout = os.path.join(here, '..', 'portal.js')
open(bout, 'w').write(bundle)
print('built', os.path.normpath(bout), len(bundle), 'bytes')

# The shell. Its script and styles come from absolute packages.dunnerstunner.co.nz addresses, so the same file works at
# /portal/ here, at any depth below it (a relative address would break at /portal/properties/<id>), and at the root of
# portal.dunnerstunner.co.nz. It is the portal only on portal.dunnerstunner.co.nz or under /portal/; anywhere else (this
# file is also the 404 page of packages.dunnerstunner.co.nz) it just says the page isn't there. Its raw title is "Page not found",
# so a link preview of a missing address never says "Portal"; the portal title is set only once it knows it is the portal.
shell = '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex, nofollow">
<title>Page not found</title>
__THEME_JS__
<style>
  /* the fonts are the site's own (onboarding/assets/fonts), on every page, never Google's; these two cover this holding message, and
     the page's own styles bring the rest */
  @font-face { font-family: 'Barlow'; font-style: normal; font-weight: 400; font-display: swap; src: url('https://packages.dunnerstunner.co.nz/onboarding/assets/fonts/barlow-latin-400-normal.woff2') format('woff2'); }
  @font-face { font-family: 'Cormorant Garamond'; font-style: normal; font-weight: 500; font-display: swap; src: url('https://packages.dunnerstunner.co.nz/onboarding/assets/fonts/cormorant-garamond-latin-500-normal.woff2') format('woff2'); }
  html { color-scheme: light dark; }
  body { margin: 0; font-family: Barlow, system-ui, sans-serif; background: #FAF8F5; color: #1A1A18; }
  /* :where() keeps these as weak as a plain "body" rule, so the portal's own styles (print included) always win once loaded */
  @media (prefers-color-scheme: dark) { :where(:root:not([data-theme="light"])) body { background: #181716; color: #F2EEE9; } }
  :where(:root[data-theme="dark"]) body { background: #181716; color: #F2EEE9; }
  :root[data-theme="dark"] { color-scheme: dark; } :root[data-theme="light"] { color-scheme: light; }
  .shell-msg { max-width: 440px; margin: 12vh auto 0; padding: 0 16px; font-size: 17px; line-height: 1.5; }
  .shell-msg h1 { font-family: "Cormorant Garamond", Georgia, serif; font-weight: 500; font-size: 34px; margin: 0 0 10px; }
  .shell-msg a { color: inherit; }
</style>
</head>
<body>
<noscript><div class="shell-msg"><h1>Please switch on JavaScript</h1><p>This page needs JavaScript to run.</p></div></noscript>
<script>
(function () {
  var host = location.hostname, path = location.pathname;
  // 068: the Dunedin Sales Report is its own small page (sales-report/), never the portal. An address under it that isn't the page
  // itself (/portal/sales-report/, or the portal's address before the page is copied there) goes to the page, with its tag and link.
  // 078: and the sale texts' own page (sale-texts/), the same way.
  // 086: an area report's link, /area/<words>-<code>, opens the area report's own page (area-report/) with its last part after the #,
  // which no server is ever sent; the page then puts the link's own address back. Its page is its own too, like the two above.
  // Any address under /area/ goes there, badly typed ones too: that page says "This link isn't working", never the portal's sign-in.
  var area = /^\\/(?:portal\\/)?area(?:\\/([^\\/]*).*)?$/.exec(path);
  if (area) { location.replace('/area-report/#' + (area[1] || '').slice(0, 200)); return; }
  // 140: the Dunedin market report's link, /market/<code>, opens its own page (market-report/) the same way.
  var market = /^\\/(?:portal\\/)?market(?:\\/([^\\/]*).*)?$/.exec(path);
  if (market) { location.replace('/market-report/#' + (market[1] || 'none').slice(0, 200)); return; }
  var own = /^\\/(?:portal\\/)?(sales-report|sale-texts|area-report|market-report)(?:\\/|$)/.exec(path);
  if (own) {
    location.replace((host.indexOf('portal.') === 0 ? 'https://packages.dunnerstunner.co.nz' : '') + '/' + own[1] + '/' + location.search + location.hash);
    return;
  }
  var portal = host.indexOf('portal.') === 0 || /^\\/portal(\\/|$)/.test(path);
  if (!portal) {
    document.body.insertAdjacentHTML('beforeend', '<div class="shell-msg"><h1>Page not found</h1><p>There is no page at this address.</p><p><a href="/">Go to the home page</a></p></div>');
    return;
  }
  window.MRE_PORTAL = true;
  document.title = 'Portal · McGuire Real Estate';
  // 060 (Tim, 7 December 2026): the portal installs as an app and opens with no signal. Its app label (manifest) and its offline
  // helper (sw.js, in portal/ beside this file) are added here, in the portal branch only: never on the vendors' pages, and never
  // on a "Page not found" address. Its scope is the portal's own base, so it controls nothing else on the site.
  var base = host.indexOf('portal.') === 0 ? '/' : '/portal/';
  [['link', { rel: 'manifest', href: base + 'manifest.webmanifest' }], ['meta', { name: 'theme-color', content: '#F7F5F2' }], ['link', { rel: 'apple-touch-icon', href: base + 'icon-192.png' }]]
    .forEach(function (x) { var el = document.createElement(x[0]); for (var k in x[1]) el.setAttribute(k, x[1][k]); document.head.appendChild(el); });
  if ('serviceWorker' in navigator) {
    // registered only when the helper file is really there (where it isn't yet, the address gives the not-found page, and the browser
    // would log a failed registration); with no signal the check fails and the helper already installed carries on as it is
    fetch(base + 'sw.js', { method: 'HEAD', cache: 'no-store' }).then(function (r) {
      if (r.ok && /javascript/.test(r.headers.get('content-type') || '')) return navigator.serviceWorker.register(base + 'sw.js', { scope: base });
    }).catch(function () { });
    // the kept copy was used because the newest was slow to arrive, and the newest has now come: one line offers it
    navigator.serviceWorker.addEventListener('message', function (e) {
      if (!e.data || e.data.type !== 'portal-updated' || document.getElementById('swNew')) return;
      var d = document.createElement('div'); d.id = 'swNew'; d.setAttribute('role', 'status');
      d.style.cssText = 'position:fixed;left:8px;right:8px;top:8px;z-index:9999;display:flex;gap:10px;align-items:center;justify-content:space-between;padding:8px 12px;border-radius:10px;font-size:15px;background:var(--surface,#fff);color:var(--ink,#2B2A28);border:1px solid var(--line,#E4E0DA);box-shadow:0 2px 10px rgba(0,0,0,.15)';
      d.innerHTML = '<span>A new version is ready.</span><button type="button" style="font:inherit;padding:6px 14px;border-radius:8px;border:0;background:var(--accent-fill,#C23A25);color:#fff">Reload</button>';
      d.querySelector('button').addEventListener('click', function () { location.reload(); });
      document.body.appendChild(d);
    });
  }
  var failed = false;
  var fail = function () { if (failed) return; failed = true; document.body.insertAdjacentHTML('beforeend', '<div class="shell-msg" id="shellFail"><h1>Something went wrong</h1><p>The portal could not load. Check your connection and try again.</p><p><a href="">Try again</a></p></div>'); };
  var src = ['https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js',
    'https://packages.dunnerstunner.co.nz/catalogue.js',
    'https://packages.dunnerstunner.co.nz/onboarding/portal.js'];
  // 060 (after the review): once the offline helper looks after this page, each open asks it afresh (a once-only mark on the address), so
  // the browser's in-page memory can never hand back an older build on a reload; the helper strips the mark, asks the server whether the
  // build has changed (an unchanged build is not downloaded again) and keeps one copy. Without the helper the addresses are as before.
  var fresh = navigator.serviceWorker && navigator.serviceWorker.controller ? '?open=' + Date.now() : '';
  src.forEach(function (s) { var e = document.createElement('script'); e.src = s + fresh; e.async = false; e.onerror = fail; document.body.appendChild(e); });
})();
</script>
</body>
</html>
'''
shell = shell.replace('__THEME_JS__', theme_js)
os.makedirs(os.path.join(root, 'portal'), exist_ok=True)
for f in [os.path.join(root, 'portal', 'index.html'), os.path.join(root, '404.html')]:
    open(f, 'w').write(shell)
    print('built', os.path.normpath(f), len(shell), 'bytes')

# The Dunedin Sales Report (068, onboarding/SALES-REPORT-PLAN.md): one small page of its own at /sales-report/ (sales-report/index.html),
# never the portal: no portal bundle, no offline helper, no sign-in. The same file works on packages.dunnerstunner.co.nz now, on
# portal.dunnerstunner.co.nz once copied there (its public address, the permalink), and on one domain later, because everything it
# loads is an absolute address. Its colours, fonts, photo viewer and chart styles are taken from styles.html, and the photo viewer and
# charts are the shared lightbox-core.js and market-core.js, so they stay one. It talks only to the sales-report edge function.
import re
sb_url = re.search(r"const SB_URL = '(https://[a-z0-9]+\.supabase\.co)';", js).group(1)
sb_key = re.search(r"const SB_KEY = '(sb_publishable_[A-Za-z0-9_-]+)';", js).group(1)
def shared_css(src):
    # the colour variables (light, dark by the device, dark by the switch): from ":root {" to the end of the ':root[data-theme="dark"]' block
    a = src.index(':root {'); b = src.index('}', src.index(':root[data-theme="dark"] {')) + 1
    out = [src[a:b]]
    # the site's own fonts, the photo viewer's rules and the charts' rules (each rule with any lines that continue it)
    take = False
    for line in src.split('\n'):
        if line[:1] not in (' ', '\t'):
            # a chart opened full size (.lbx.chart, .lbx-panel, .mk-big) and the pale dots (.mk-other) are the appraisal's alone
            only = any(x in line for x in ('.lbx.chart', '.lbx-panel', '.lbx-chart', '.lbx-sub', '.mk-big', '.mk-other', '.mk-tip', '.mk-key.other'))
            take = not only and (line.startswith('@font-face') or line.startswith('.lbx') or (line.startswith('.mk-') and '.apv-doc' not in line) \
                or (line.startswith('@media') and ('.lbx' in line or '.mk-' in line) and '.apv-doc' not in line))
        if take: out.append(line)
    css_out = '\n'.join(out)
    for need in ['--accent-fill', '.lbx-img', '.mk-year .mk-sale', '.mk-dots .mk-v.w', "font-family: 'Barlow'", '.mk-legend']:
        assert need in css_out, 'sales report: the shared styles lost ' + need
    return css_out
PERMALINK = 'https://portal.dunnerstunner.co.nz/sales-report/'
# The picture a shared link shows (082, PHOTOS-PLAN part 4). 0: the page's own share.jpg, as it always was. 1 or more: the picture Tim saves in
# the portal, at its one fixed public address. A link preview can't run a script or try a second picture, so the page may name that address only
# once a picture is really there: apply 082, put the portal live, Tim saves one, `node onboarding/tests/share-picture-check.js` says yes, and only
# then set this to 1, build, and publish sales-report/index.html (here and in McGuireRE/portal). To go back: 0, build, publish.
# The number goes on the end of the address. Facebook keeps a picture by its address, so if it holds on to an old photo, add 1, build, publish.
SHARE_PICTURE = 1
SHARE_IMAGE = PERMALINK + 'share.jpg' if not SHARE_PICTURE else sb_url + '/storage/v1/object/public/site-public/share/sales-report.jpg?v=' + str(SHARE_PICTURE)
SHARE_ALT = 'Dunedin Sales Report: every home sold in Dunedin, suburb by suburb, beside ' + ('an aerial photo of the city and harbour' if not SHARE_PICTURE else 'a photo of Dunedin')
srp = read('sales-report.html')
cbar = read('contact-bar.js')   # his contact details along the foot, one file for this page and the area reports
# The look switch (Tim, 19 Dec 2026): the one switch script (front/look.js) is built in, never copied; the three scenes of the hour (the fun
# look's header) and the Powered by McGuire mark are taken from the front page, so they stay one.
front_dir = os.path.join(root, 'front')
look_js = open(os.path.join(front_dir, 'look.js')).read()
front_html = open(os.path.join(front_dir, 'index.html')).read()
scene_re = re.compile(r'<svg class="scene" data-n="([012])" viewBox="[^"]*" role="img" aria-label="[^"]*">(.*?)</svg>', re.S)
found = scene_re.findall(front_html)
assert [n for n, _ in found] == ['0', '1', '2'], 'sales report: expected the three scenes in front/index.html, found ' + str([n for n, _ in found])
# cropped to the sun with both heads, the house and the water; the ground carries on past the edges (the drawing is overflow: visible)
# the cut-out sun mark is the same drawing in all three (about 8 KB each): kept once and used three times, so the page stays light
sun_re = re.compile(r'<path transform="(translate\(640 300\) scale\(0\.98\))" d="([^"]*)" fill="(#[0-9A-Fa-f]{6})" fill-rule="evenodd"/>')
suns = {m.group(2) for _, b_ in found for m in sun_re.finditer(b_)}
assert len(suns) == 1 and all(len(sun_re.findall(b_)) == 1 for _, b_ in found), 'sales report: the three scenes no longer share one sun mark'
sun_d = suns.pop()
found = [(n, sun_re.sub(r'<use href="#hsSun" transform="\1" fill="\3"/>', b_)) for n, b_ in found]
sun_defs = '<svg width="0" height="0" style="position:absolute" aria-hidden="true" focusable="false"><defs><path id="hsSun" d="' + sun_d + '" fill-rule="evenodd"/></defs></svg>'
# the whole drawing of each scene (Tim, 20 Dec 2026: the Riviera weather in the header too): the page lays it exactly over the crop
# (240 190 800 430) that #heroScene keeps room for, so the front page's weather layer finds the drawing it knows
scenes = ''.join('<svg class="scene" data-n="%s" viewBox="0 0 1280 800" aria-hidden="true" focusable="false">%s</svg>' % (n, body_) for n, body_ in found)
# the weather layer's own rules (the drawing over the scene, the falling weather, the pause and fast forward buttons) are built in from the
# front page, never copied; the layer itself (front/weather.js) is loaded from the front page's folder only once a visitor is in fun, so
# there is one weather and the elegant page stays as light as it was
wx_js = open(os.path.join(front_dir, 'weather.js')).read()
wx_css = re.search(r'^\.wxs \{.*?^@media \(max-width: 700px\) \{ \.wxpause[^\n]*\n', front_html, re.S | re.M)
assert wx_css and '.wxff' in wx_css.group(0), 'sales report: the weather rules moved in front/index.html'
wx_css = wx_css.group(0).rstrip('\n')
assert "getElementById('poster')" in wx_js and "querySelector('.grow')" in wx_js, 'sales report: front/weather.js no longer looks for #poster and .grow'
pw = re.search(r'<footer class="foot"><a class="pw-a"[^>]*>(<svg aria-label="Powered by McGuire Real Estate".*?</svg>)</a>', front_html, re.S)
assert pw, 'sales report: no Powered by McGuire mark in front/index.html'
powered = pw.group(1).replace('<svg ', '<svg class="pw" ', 1)
# the pinned bar's McGuire logo: the same mark, without "Powered by", its words in the page's ink (currentColor), so it reads on light,
# dark, and on phones that darken pages themselves (Tim, 20 Dec 2026: "Not enough contrast on the mcguire logo here").
pin_g = re.search(r'<g transform="translate\(35\.94 -1\.60\)">.*?</g>', powered, re.S)
assert pin_g and pin_g.group(0).count('fill="#FFF6E0"') == 1, 'sales report: the McGuire mark in the Powered by svg changed'
pin_logo = ('<svg class="pin-svg" viewBox="35.94 0 70.73 19.66" role="img" aria-hidden="true" focusable="false">'
            + pin_g.group(0).replace('fill="#FFF6E0"', 'fill="currentColor"') + '</svg>')
assert 'look.js' in look_js or 'ds-look' in look_js
# The builders' own notes (whole lines that start with //) stay in the source and are not sent to a reader's phone. The
# sign-up form is left word for word, because this page and /sales/texts are checked to carry the very same one.
# market-core.js marks the part only an appraisal draws (the price evidence and the market report): it stays out of this light page
mkt_sr, cut_n = re.subn(r'  // <appraisal only>.*?// </appraisal only>\n', '', mkt, flags=re.S)
assert cut_n == 2 and 'function yearSales' in mkt_sr and 'const dayMs' in mkt_sr and 'function scatter' not in mkt_sr, 'sales report: the appraisal only part of market-core.js moved'
def no_notes(js):
    js = re.sub(r'<!--.*?-->', '', js) if js.startswith('<svg') else js   # (090) and the notes inside the drawings
    return '\n'.join(l for l in js.split('\n') if not re.match(r'\s*(?://|/\* ─.*\*/\s*$)', l))   # (090) and the headings of its parts
for k, v in [('__SHARED_CSS__', shared_css(css)), ('__THEME_JS__', theme_js), ('__SHARE_IMAGE__', SHARE_IMAGE), ('__SHARE_ALT__', SHARE_ALT), ('__PERMALINK__', PERMALINK), ('__SB_URL__', sb_url), ('__SB_KEY__', sb_key),
             ('__LOGO_LIGHT__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-light.png'), ('__LOGO_DARK__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-dark.png'),
             ('__LOOK_JS__', look_js), ('__SCENES__', scenes), ('__WX_CSS__', wx_css), ('__SUNDEFS__', sun_defs), ('__POWERED__', powered), ('__PIN_LOGO__', pin_logo), ('__LBX__', lbx), ('__MKT__', mkt_sr), ('__CBAR__', cbar), ('__FORM_JS__', read('sale-texts-form.js')), ('__PAGE_JS__', read('sales-report.js'))]:
    assert k in srp, 'sales report: no ' + k
    if k.endswith('JS__') and k != '__FORM_JS__' or k in ('__SCENES__', '__LBX__', '__MKT__', '__CBAR__'):
        v = no_notes(v)
    srp = srp.replace(k, v)
assert '__' + 'SB_' not in srp
# (079) the same for the notes in its styles: they stay in the source
s0 = srp.index('<style>'); s1 = srp.index('</style>', s0)
srp = srp[:s0] + re.sub(r'\s*/\*.*?\*/', '', srp[s0:s1], flags=re.S) + srp[s1:]
os.makedirs(os.path.join(root, 'sales-report'), exist_ok=True)
sout = os.path.join(root, 'sales-report', 'index.html')
open(sout, 'w').write(srp)
print('built', os.path.normpath(sout), len(srp), 'bytes')

# The sale texts' own page (078, onboarding/TEXT-SIGNUP-PLAN.md): sale-texts/index.html, a sign-up on its own (suburbs, a name and a mobile), in
# the report's look. Its styles and its top bar's marks are the report's own, taken from sales-report.html, and its form is sale-texts-form.js,
# the same file the report has, so there is one of each. dunnerstunner.co.nz/texts (front/texts/) forwards here.
TX_PERMALINK = 'https://portal.dunnerstunner.co.nz/sale-texts/'
src = read('sales-report.html')
rcss = src[src.index('<style>') + 7:src.index('</style>')]
brand = re.search(r'<div class="hd-brand">.*?</div>\n', src, re.S).group(0).rstrip('\n')
assert 'wmk' in brand and '__LOGO_DARK__' in brand, 'sale texts: the top bar moved in sales-report.html'
# "report" after the name belongs to the report alone: this page keeps the name by itself
assert brand.count(' <span class="wmk-r">report</span>') == 1 and 'dunnerstunner report (opens' in brand, 'sale texts: the name moved in sales-report.html'
brand = brand.replace(' <span class="wmk-r">report</span>', '').replace('dunnerstunner report (opens', 'dunnerstunner (opens')
rcss, cut_name = re.subn(r'/\* "dunnerstunner report".*?/\* \(the name, end\) \*/\n', '', rcss, flags=re.S)
assert cut_name == 1, 'sale texts: the name\'s rules moved in sales-report.html'
rcss = rcss[rcss.index('__SHARED_CSS__'):]
# the parts only the report draws (its header picture and scenes, the weather, the pinned bar, tiles, tables, suburb list) are left out
drop = re.compile(r'^(?:\[data-look="(?:fun|elegant)"\] )?(?:\.hero|\.own|\.early|#hero|#poster|\.hs|\.pin|\.parts|\.tq|\.tile|\.subs|\.find|\.figs|\.fg|table\.t|\.who|\.scroll|\.saleat|\.me-pic|\.note|\.two|\.more-steps|\.upd-first|\.vbtn|details|\.seg|fieldset|legend|\.chk|#callWords)')
keep, taking = [], True
for line in rcss.split('\n'):
    if line[:1] not in (' ', '\t'): taking = not (drop.match(line) and line.count('{') == line.count('}') and ',' not in line.split('{')[0]) if '{' in line else True
    if taking and line.strip() != '__WX_CSS__': keep.append(line)
rcss = '\n'.join(keep)
for need in ['.tx-list', '.wall', '.split', '.hp', '.mood-btn', '.ask', 'input.t', '.wmk']:
    assert need in rcss, 'sale texts: the report\'s styles lost ' + need
txp = read('sale-texts.html')
for k, v in [('__REPORT_CSS__', rcss), ('__BRAND__', brand), ('__SHARED_CSS__', shared_css(css)), ('__THEME_JS__', theme_js), ('__PERMALINK__', TX_PERMALINK),
             ('__SB_URL__', sb_url), ('__SB_KEY__', sb_key), ('__LOGO_LIGHT__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-light.png'),
             ('__LOGO_DARK__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-dark.png'), ('__LOOK_JS__', look_js), ('__POWERED__', powered),
             ('__FORM_JS__', read('sale-texts-form.js')), ('__PAGE_JS__', read('sale-texts.js'))]:
    assert k in txp, 'sale texts: no ' + k
    txp = txp.replace(k, v)
assert not re.search(r'__[A-Z_]{3,}__', txp), 'sale texts: a placeholder is left: ' + str(re.findall(r'__[A-Z_]{3,}__', txp))
os.makedirs(os.path.join(root, 'sale-texts'), exist_ok=True)
tout = os.path.join(root, 'sale-texts', 'index.html')
open(tout, 'w').write(txp)
print('built', os.path.normpath(tout), len(txp), 'bytes')

# An area report's page (086, onboarding/AREA-REPORTS-PLAN.md): area-report/index.html, one small page for every link Tim sends, opened by the
# shell's /area/ rule above. It holds nobody's name and no address: it asks the area-report edge function for the one sealed copy its link opens.
arp = read('area-report.html')
for k, v in [('__SHARED_CSS__', shared_css(css)), ('__THEME_JS__', theme_js), ('__SB_URL__', sb_url), ('__SB_KEY__', sb_key),
             ('__LOGO_LIGHT__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-light.png'), ('__LOGO_DARK__', 'https://packages.dunnerstunner.co.nz/onboarding/src/logo-dark.png'),
             ('__LBX__', no_notes(lbx)), ('__MKT__', no_notes(mkt)), ('__CBAR__', no_notes(cbar)), ('__CORE_JS__', no_notes(arc)), ('__PAGE_JS__', no_notes(read('area-report.js')))]:
    assert k in arp, 'area report: no ' + k
    arp = arp.replace(k, v)
assert not re.search(r'__[A-Z_]{3,}__', arp), 'area report: a placeholder is left'
os.makedirs(os.path.join(root, 'area-report'), exist_ok=True)
aout = os.path.join(root, 'area-report', 'index.html')
open(aout, 'w').write(arp)
print('built', os.path.normpath(aout), len(arp), 'bytes')

# The Dunedin market report's page (140): market-report/index.html, last, because it takes the shared parts from the page just built
import subprocess, sys
subprocess.run([sys.executable, os.path.join(here, 'build-market-report.py')], check=True)

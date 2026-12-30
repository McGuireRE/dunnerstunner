// The area report's public page (086). It reads the link's code from the address, asks the area-report door once for the copy (that call, and
// nothing else, is the visit Tim hears about), and draws it with area-report-core.js. The link is /area/<words>-<code>: the shell sends
// that address here with the last part after #, and this page puts the link's own address back, so a reload, a bookmark or a share is
// the same link. The code is never kept on the device. Unknown, turned off or badly shaped: one plain page, the same for all three.
(function () {
  'use strict';
  const C = window.AREA_CFG, box = document.getElementById('area');
  const raw = (/\/area\/([^/?#]+)\/?$/.exec(location.pathname) || [])[1] || location.hash.replace(/^#/, '');
  const m = /^(?:[a-z0-9]+(?:-[a-z0-9]+)*-)([A-Za-z0-9]{14})$/.exec(raw), code = m ? m[1] : '';
  if (code && !/\/area\//.test(location.pathname)) try { history.replaceState(null, '', '/area/' + raw); } catch (_) { }
  const plain = (h, p, again) => { box.innerHTML = '<div class="plain" role="status"><h1>' + h + '</h1><p>' + p + '</p>' + (again ? '<p><button type="button" id="again">Try again</button></p>' : '') + '</div>'; if (again) document.getElementById('again').addEventListener('click', open); };
  const dead = () => plain('This link isn\'t working', 'Ask Tim for a new one.');
  const call = async body => { const r = await fetch(C.url + '/functions/v1/area-report', { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: C.key }, body: JSON.stringify(body), referrerPolicy: 'no-referrer' }); return r.json(); };
  let going = false;
  async function open() {
    if (going) return; going = true;
    let j = null; try { j = await call({ action: 'open', code }); } catch (_) { j = null; }
    going = false;
    if (!j || j.reason === 'error') return plain('Something went wrong', 'Check your connection, then try again.', true);
    if (j.reason === 'busy_network') return plain('Very busy just now', 'Please try again in an hour.', true);
    if (j.ok !== true || !j.content) return dead();
    const st = document.createElement('style'); st.textContent = window.AREA.css; document.head.appendChild(st);
    box.innerHTML = '<div class="arp">' + window.AREA.html(j.content, { header: j.header, logos: C.logos, pub: C.pub }) + '</div>';
    const k = j.content.contact || {}, name = k.name || 'Tim McGuire';   // his details, always in view (Tim, 30 Dec 2026)
    window.CBAR.show({ name, company: 'McGuire Real Estate', phone: k.phone, email: k.email, pic: /^profile\/[A-Za-z0-9._-]{1,80}$/.test(String(k.photo_path || '')) ? C.pub + k.photo_path : '', href: window.CBAR.href(C.url + '/functions/v1', name) });
    window.AREA.wire(box.firstElementChild, j.content, { photos: async tiles => { const r = await call({ action: 'photos', code, version: j.version, tiles }); return r && r.ok ? r.photos : null; } });
  }
  if (!code) return dead();
  // a page a browser opens ahead of time, in case, is not a visit until it is looked at
  if (document.prerendering) document.addEventListener('prerenderingchange', open, { once: true }); else open();
})();

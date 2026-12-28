// Not a test itself: opens what a card's + opens (onboarding/src/add-core.js), by real taps. sel: the fold's or the button's own selector, as the
// + holds it; n: which of the choices that share that selector (Notes has three)
module.exports = async (p, sel, n) => {
  const i = await p.evaluate(([sel, n]) => { document.querySelectorAll('[data-t-add]').forEach(x => x.removeAttribute('data-t-add'));
    for (const b of document.querySelectorAll('[data-adder]')) { const L = JSON.parse(b.dataset.adder), hit = L.map((x, i) => i).filter(i => L[i][1] === sel);
      if (hit.length) { b.setAttribute('data-t-add', '1'); return L.length === 1 ? -1 : hit[n || 0]; } } return null; }, [sel, n]);
  if (i == null) throw new Error('No + opens ' + sel);
  await p.click('[data-t-add]'); if (i >= 0) await p.click(`.add-menu [data-addi="${i}"]`);
};

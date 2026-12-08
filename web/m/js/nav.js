// 탭 이동 · 별님카드로 가기. 지나온 길을 기억해서 휴대폰 뒤로 가기가 한 걸음씩 돌아간다 (Flutter shellHistory).
import { app, rerender } from './core.js';
import { pushLayer } from './ui.js';
import { closeQuick } from './quick.js';
import { cardResident, selectResident } from './card.js';

const scrollOf = [0, 0];

/// 탭 바꾸기 (기록 없이). 탭마다 스크롤 자리를 따로 기억한다.
export function setTab(t) {
  if (app.tab === t) return;
  const dir = t > app.tab ? 1 : -1;
  scrollOf[app.tab] = window.scrollY;
  app.tab = t;
  const panes = document.querySelectorAll('.tabpane');
  panes.forEach((p, i) => { p.hidden = i !== t; });
  const pane = panes[t];
  if (pane && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
    pane.animate([{ opacity: 0.5, transform: `translateX(${24 * dir}px)` }, { opacity: 1, transform: 'none' }],
      { duration: 260, easing: 'cubic-bezier(0.215, 0.61, 0.355, 1)' });
  }
  window.scrollTo(0, scrollOf[t]);
  rerender();
}

function remember() {
  const spot = { tab: app.tab, rid: cardResident() };
  pushLayer(() => {
    closeQuick(true);
    if (spot.rid) selectResident(spot.rid, true);
    setTab(spot.tab);
  });
}

export function goTab(t) {
  closeQuick();
  if (app.tab === t) return;
  remember();
  setTab(t);
}

export function goResidentCard(rid) {
  closeQuick();
  if (app.tab !== 1 || cardResident() !== rid) remember();
  selectResident(rid);
  setTab(1);
}

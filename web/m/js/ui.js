// 공통 화면 부품: 글자 이스케이프 · 아이콘 · 토스트 · 아래 시트 · 가운데 창 · 화면(페이지) · 뒤로 가기.
import { ICONS } from './icons.js';

export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

/// Material 아이콘 (SVG). size px.
export function icon(name, size = 24, cls = '') {
  const d = ICONS[name];
  if (!d) return '';
  return `<svg class="ico ${cls}" width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>`;
}

export function haptic(ms = 8) {
  try { navigator.vibrate?.(ms); } catch { /* 지원 안 함 */ }
}

// ── 토스트 (위에서 내려옴, 2.4초)
let toastTimer = null;
/// low: 화면 아래쪽에 띄운다 (위쪽의 뒤로 가기 단추를 가리지 않게).
export function toast(text, { error = false, low = false } = {}) {
  let wrap = document.querySelector('.toast-wrap');
  if (!wrap) {
    wrap = document.createElement('div');
    wrap.className = 'toast-wrap';
    wrap.setAttribute('role', 'status');
    wrap.setAttribute('aria-live', 'polite');
    document.body.append(wrap);
  }
  wrap.classList.toggle('low', low);
  wrap.innerHTML = `<div class="toast ${error ? 'err' : ''}">${icon(error ? 'error_outline' : 'check_circle', 20)}<span>${esc(text)}</span></div>`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { wrap.innerHTML = ''; }, 2400);
}

// ── 뒤로 가기: 열린 겹(시트 · 창 · 화면 · 퀵 체온)과 탭 이동을 쌓아 둔다.
// 휴대폰 뒤로 가기는 맨 위 하나만 닫고, 더 닫을 게 없으면 앱 밖으로 나가지 않는다.
const stack = [];
let ignorePop = 0;
export function pushLayer(close) {
  const entry = { close };
  stack.push(entry);
  history.pushState({ byeol: stack.length }, '');
  return () => {
    // 화면 버튼으로 닫을 때: 쌓인 기록도 하나 지운다.
    const i = stack.indexOf(entry);
    if (i < 0) return;
    stack.splice(i, 1);
    ignorePop++;
    history.back();
  };
}
export function initBack() {
  history.replaceState({ byeol: 0 }, '');
  history.pushState({ byeol: 'guard' }, '');
  window.addEventListener('popstate', () => {
    if (ignorePop > 0) { ignorePop--; return; }
    const top = stack.pop();
    if (top) { top.close(); return; }
    // 더 닫을 게 없다: 앱에 머문다 (구글 · 홈 화면으로 나가지 않게).
    history.pushState({ byeol: 'guard' }, '');
  });
}
export function closeAllLayers() {
  while (stack.length) stack.pop().close();
}

// ── 아래 시트
export function sheet(html, { tall = false, onClose, bind } = {}) {
  const scrim = document.createElement('div');
  scrim.className = 'scrim';
  const el = document.createElement('div');
  el.className = 'sheet' + (tall ? ' tall' : '');
  el.setAttribute('role', 'dialog');
  el.innerHTML = `<div class="handle" aria-hidden="true"></div><div class="body">${html}</div>`;
  document.body.append(scrim, el);
  document.body.style.overflow = 'hidden';
  requestAnimationFrame(() => { scrim.classList.add('in'); el.classList.add('in'); });
  let closed = false;
  const remove = () => {
    if (closed) return;
    closed = true;
    scrim.classList.remove('in');
    el.classList.remove('in');
    el.style.transform = '';
    setTimeout(() => { scrim.remove(); el.remove(); if (!document.querySelector('.sheet, .dialog')) document.body.style.overflow = ''; }, 280);
    onClose?.();
  };
  const back = pushLayer(remove);
  const close = () => { back(); remove(); };
  scrim.addEventListener('click', close);
  // 손잡이를 끌어 내려 닫기
  const handle = el.querySelector('.handle');
  let y0 = null;
  handle.addEventListener('pointerdown', (e) => { y0 = e.clientY; el.classList.add('dragging'); handle.setPointerCapture(e.pointerId); });
  handle.addEventListener('pointermove', (e) => { if (y0 == null) return; el.style.transform = `translateY(${Math.max(0, e.clientY - y0)}px)`; });
  const end = (e) => {
    if (y0 == null) return;
    const dy = e.clientY - y0;
    y0 = null;
    el.classList.remove('dragging');
    if (dy > 80) close(); else el.style.transform = '';
  };
  handle.addEventListener('pointerup', end);
  handle.addEventListener('pointercancel', end);
  const api = { el, body: el.querySelector('.body'), close, set: (h) => { api.body.innerHTML = h; } };
  bind?.(api);
  return api;
}

// ── 가운데 창 (확인 · 묻기). 버튼을 고르면 그 값, 바깥을 누르면 null.
export function dialog({ title, body = '', actions = [], wide = false }) {
  return new Promise((resolve) => {
    const scrim = document.createElement('div');
    scrim.className = 'scrim';
    const el = document.createElement('div');
    el.className = 'dialog' + (wide ? ' wide' : '');
    el.setAttribute('role', 'alertdialog');
    el.innerHTML = `<h3>${esc(title)}</h3>${body ? `<p>${esc(body)}</p>` : ''}<div class="acts">${actions
      .map((a, i) => `<button data-i="${i}" class="${a.primary ? `fbtn ${a.danger ? 'red' : ''}` : 'tbtn'}">${esc(a.label)}</button>`).join('')}</div>`;
    document.body.append(scrim, el);
    requestAnimationFrame(() => { scrim.classList.add('in'); el.classList.add('in'); });
    let done = false;
    const remove = (v) => {
      if (done) return;
      done = true;
      scrim.classList.remove('in');
      el.classList.remove('in');
      setTimeout(() => { scrim.remove(); el.remove(); }, 200);
      resolve(v);
    };
    const back = pushLayer(() => remove(null));
    const pick = (v) => { back(); remove(v); };
    scrim.addEventListener('click', () => pick(null));
    el.addEventListener('click', (e) => {
      const b = e.target.closest('[data-i]');
      if (b) pick(actions[+b.dataset.i].value);
    });
  });
}

/// 가운데 창에 직접 그린 내용 (간호쌤 호출 등). [build](el, close) 로 묶는다.
export function customDialog(html, build) {
  return new Promise((resolve) => {
    const scrim = document.createElement('div');
    scrim.className = 'scrim';
    const el = document.createElement('div');
    el.className = 'dialog wide';
    el.setAttribute('role', 'dialog');
    el.innerHTML = html;
    document.body.append(scrim, el);
    requestAnimationFrame(() => { scrim.classList.add('in'); el.classList.add('in'); });
    let done = false;
    const remove = (v) => {
      if (done) return;
      done = true;
      scrim.classList.remove('in');
      el.classList.remove('in');
      setTimeout(() => { scrim.remove(); el.remove(); }, 200);
      resolve(v);
    };
    const back = pushLayer(() => remove(null));
    const close = (v) => { back(); remove(v); };
    scrim.addEventListener('click', () => close(null));
    build(el, close);
  });
}

// ── 화면 (오른쪽에서 밀려 들어옴, 위에 제목 · 뒤로)
export function page(title, { render, onClose }) {
  const el = document.createElement('div');
  el.className = 'page';
  el.innerHTML = `<div class="pbar"><div class="in"><button class="back" aria-label="뒤로">${icon('arrow_back', 24)}</button><div class="ti ell">${esc(title)}</div></div></div><div class="pcontent"></div>`;
  document.body.append(el);
  const content = el.querySelector('.pcontent');
  requestAnimationFrame(() => el.classList.add('in'));
  let closed = false;
  const remove = () => {
    if (closed) return;
    closed = true;
    el.classList.remove('in');
    setTimeout(() => el.remove(), 320);
    pages.delete(api);
    onClose?.();
  };
  const back = pushLayer(remove);
  const close = () => { back(); remove(); };
  el.querySelector('.back').addEventListener('click', close);
  const api = { el, content, close, setTitle: (t) => { el.querySelector('.ti').textContent = t; }, refresh: () => render(api) };
  pages.add(api);
  render(api);
  return api;
}
/// 자료가 바뀌면 열린 화면도 다시 그린다.
export const pages = new Set();
export function refreshPages() { for (const p of pages) p.refresh(); }

// ── 작은 메뉴 (복약 가이드 [편집])
export function popMenu(anchor, items) {
  return new Promise((resolve) => {
    const r = anchor.getBoundingClientRect();
    const scrim = document.createElement('div');
    scrim.style.cssText = 'position:fixed;inset:0;z-index:101';
    const el = document.createElement('div');
    el.className = 'popmenu';
    el.innerHTML = items.map((it, i) => `<button data-i="${i}" style="${it.danger ? 'color:var(--red)' : ''}">${esc(it.label)}</button>`).join('');
    el.style.top = `${Math.min(r.bottom + 4, innerHeight - items.length * 48 - 24)}px`;
    el.style.right = `${Math.max(8, innerWidth - r.right)}px`;
    document.body.append(scrim, el);
    requestAnimationFrame(() => el.classList.add('in'));
    let done = false;
    const remove = (v) => {
      if (done) return;
      done = true;
      scrim.remove();
      el.remove();
      resolve(v);
    };
    const back = pushLayer(() => remove(null));
    const pick = (v) => { back(); remove(v); };
    scrim.addEventListener('click', () => pick(null));
    el.addEventListener('click', (e) => { const b = e.target.closest('[data-i]'); if (b) pick(items[+b.dataset.i].value); });
  });
}

/// 목록을 열쇠(key)별로 다시 그린다: 바뀐 칸만 새로 만들고 나머지는 그대로 둔다 (스크롤 · 사진이 깜빡이지 않게).
export function renderList(container, items) {
  const old = new Map();
  for (const c of container.children) if (c.dataset.key) old.set(c.dataset.key, c);
  let prev = null;
  const keep = new Set();
  for (const { key, html } of items) {
    let el = old.get(key);
    if (!el || el._html !== html) {
      const t = document.createElement('template');
      t.innerHTML = html.trim();
      const fresh = t.content.firstElementChild;
      fresh.dataset.key = key;
      fresh._html = html;
      if (el) el.replaceWith(fresh);
      el = fresh;
    }
    keep.add(key);
    const want = prev ? prev.nextElementSibling : container.firstElementChild;
    if (want !== el) container.insertBefore(el, want);
    prev = el;
  }
  for (const [k, el] of old) if (!keep.has(k)) el.remove();
}

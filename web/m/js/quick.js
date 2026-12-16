// 03 체온 측정 (퀵): 탭 바 가운데 버튼으로 여는 층. 반 다이얼 → 별님 다이얼 → 큰 체온 → 링 다이얼(돌리기 · −/+ · 0.5초 눌러 기록) → 프리셋 → 간호쌤 호출.
// 기록은 저장소 saveMeasurement 하나 (Flutter와 같은 글 · 측정). 앱은 고온 · 저온을 판정하지 않고 평소 범위 밖일 때 색만.
import { app, mutate, photoUrl } from './core.js';
import { esc, icon, pushLayer, haptic, dialog } from './ui.js';
import { fmtTemp, minTemp, maxTemp, relTime, shortName, defaultBaseline, hhmm, ms } from './repo.js';
import { nurseCallDialog, cancelNurseCallDialog } from './pages.js';

const CLASS_CELL = 116, RES_CELL = 68;
const PRESETS = [365, 371, 378, 384, 390];
const TONES = {
  idle: { num: 'var(--g300)', bg: 'var(--g100)', fg: 'var(--g600)', arc: '#D1D6DB' },
  normal: { num: 'var(--g900)', bg: 'var(--g100)', fg: 'var(--g700)', arc: '#3182F6' },
  high: { num: 'var(--red)', bg: 'var(--red50)', fg: 'var(--red)', arc: '#F04452' },
  low: { num: 'var(--blue)', bg: 'var(--blue50)', fg: 'var(--blue)', arc: '#3182F6' },
};

const st = { open: false, classId: null, residentId: null, level: 'resident', value: defaultBaseline, replaceEntryId: null, inited: false };
let el, closeLayer = null, quickBtn = null;
let toastTimer = null;
/// 손가락이 다이얼 위에 있는 동안은 다시 그리지 않는다 (돌리기 · 누르기가 끊기지 않게). 끝나면 그린다.
let gesture = false, dirty = false;
const gestureEnd = () => { gesture = false; if (dirty && st.open) { dirty = false; render(); } };

export const quickOpen = () => st.open;

function init() {
  if (st.inited) return;
  st.inited = true;
  const repo = app.repo;
  const allowed = repo.measurableClasses(app.me);
  const cls = repo.classes.find((c) => allowed.has(c.id)) ?? repo.classes[0];
  const first = cls ? repo.residentsOf(cls.id)[0] : null;
  st.classId = cls?.id ?? null;
  st.residentId = first?.id ?? null;
  st.level = 'resident';
  st.value = first ? repo.baselineOf(first.id, Date.now()).value : defaultBaseline;
}

export function mountQuick(container, button) {
  el = container;
  quickBtn = button;
  el.innerHTML = `<div class="qt-inner"></div><div class="qt-toast" aria-live="polite"></div>`;
  app.renderers.add(() => { if (!st.open) return; if (gesture) dirty = true; else render(); });
}

function setOpen(open) {
  st.open = open;
  el.classList.toggle('open', open);
  el.setAttribute('aria-hidden', String(!open));
  quickBtn.classList.toggle('open', open);
  quickBtn.innerHTML = icon(open ? 'close_rounded' : 'thermostat_rounded', 26);
  quickBtn.setAttribute('aria-label', open ? '퀵 체온 닫기' : '퀵 체온');
  document.querySelectorAll('.tab-item').forEach((t) => t.classList.toggle('dim', open));
  document.dispatchEvent(new CustomEvent('quick', { detail: open }));
}

export function toggleQuick() {
  if (st.open) closeQuick();
  else openQuick();
}

/// 기록하려 할 때: 담당 반이 없으면 창을 띄우고 true (하던 일을 멈춘다).
export function blockedWithoutClass() {
  if (!app.repo.hasNoClass(app.me)) return false;
  dialog({ title: '담당 반이 없어요', body: '관리자에게 문의해 담당 반을 설정해 주세요.', actions: [{ label: '확인', value: true, primary: true }] });
  return true;
}

/// 연다. [residentId]가 있으면 그 별님, [replaceEntryId]면 그 체온 글을 다시 잰 값으로 덮어쓴다.
export function openQuick(residentId = null, replaceEntryId = null) {
  if (blockedWithoutClass()) return;
  init();
  if (residentId) {
    const r = app.repo.resident(residentId);
    if (r) {
      st.classId = r.classId;
      st.residentId = r.id;
      st.level = 'resident';
      st.value = app.repo.baselineOf(r.id, Date.now()).value;
    }
  }
  st.replaceEntryId = replaceEntryId;
  if (!st.open) {
    closeLayer = pushLayer(() => { closeLayer = null; closeQuick(true); });
    setOpen(true);
  }
  el.scrollTop = 0;
  render();
}

/// 닫기. [fromBack]: 뒤로 가기로 이미 기록이 빠졌다.
export function closeQuick(fromBack = false) {
  if (!st.open) return;
  st.replaceEntryId = null;
  if (!fromBack && closeLayer) { const c = closeLayer; closeLayer = null; c(); }
  setOpen(false);
}

// ── 다이얼 모양 (Flutter QtView)
function view() {
  const repo = app.repo;
  const allowed = repo.measurableClasses(app.me);
  let classes = repo.classes.filter((c) => allowed.has(c.id) || c.id === st.classId);
  if (!classes.length && repo.classes.length) classes = [repo.classes[0]];
  const ci = classes.length ? Math.max(0, Math.min(classes.length - 1, classes.findIndex((c) => c.id === st.classId))) : 0;
  const residents = classes.length ? repo.residentsOf(classes[ci].id) : [];
  const ri = residents.length ? Math.max(0, Math.min(residents.length - 1, residents.findIndex((r) => r.id === st.residentId))) : -1;
  const selected = st.level === 'resident' && ri >= 0 ? residents[ri] : null;
  const cls = classes[ci] ?? null;
  return { classes, ci, residents, ri, selected, cls, canMeasure: !!cls && allowed.has(cls.id) };
}
const baseOf = (rid) => app.repo.baselineOf(rid, Date.now()).value;

function selectClassAt(i) {
  const v = view();
  if (!v.classes.length) return;
  const next = Math.max(0, Math.min(v.classes.length - 1, i));
  if (next === v.ci) { st.classId = v.classes[next].id; st.level = 'classes'; render(); return; }
  const cls = v.classes[next];
  const first = app.repo.residentsOf(cls.id)[0];
  st.classId = cls.id; st.residentId = first?.id ?? null; st.level = 'classes'; st.replaceEntryId = null;
  render();
}
function selectResidentAt(i) {
  const v = view();
  if (!v.residents.length) return;
  const next = Math.max(0, Math.min(v.residents.length - 1, i));
  if (st.level === 'resident' && next === v.ri) return;
  const r = v.residents[next];
  st.classId = v.cls.id; st.residentId = r.id; st.level = 'resident'; st.value = baseOf(r.id);
  render();
}
function setLevel(level) {
  if (level === st.level) return;
  const v = view();
  if (level === 'resident') {
    if (v.ri < 0) return;
    st.residentId = v.residents[v.ri].id; st.level = 'resident'; st.value = baseOf(st.residentId);
  } else st.level = 'classes';
  render();
}
function step(zone, dir) {
  const v = view();
  const target = zone === 'screen' ? (st.level === 'classes' ? 'classes' : 'resident') : zone;
  if (target === 'classes') selectClassAt(v.ci + dir);
  else if (st.level === 'classes') selectResidentAt(v.ri);
  else selectResidentAt(v.ri + dir);
}
function setValue(v) {
  st.value = Math.max(minTemp, Math.min(maxTemp, v));
  updateValue();
}

function blockReason(v) {
  if (!v.cls) return '측정할 수 있는 반이 없어요';
  if (!v.canMeasure) return `${v.cls.name} 체온 측정 권한이 없어요`;
  if (!v.residents.length) return '이 반에 별님이 없어요';
  if (!v.selected) return '별님을 먼저 선택해 주세요.';
  return null;
}

function showToast(text) {
  const t = el.querySelector('.qt-toast');
  t.innerHTML = `<div>${esc(text)}</div>`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { t.innerHTML = ''; }, 2200);
}

// ── 그리기
function dialSize() {
  // 다이얼을 뺀 나머지 높이 (반 56 + 별님 93.5 + 체온 표시 141.5 + 위아래 24 + 프리셋 48 + 호출 64) — Flutter _fixedHeight
  const avail = el.clientHeight - (363 + 16 + 48) - 32;
  return Math.max(176, Math.min(240, avail));
}

/// 체온 링(띠)이 새 값으로 갈 때의 움직임. −/+ · 빠른 선택처럼 값이 한 번에 바뀔 때만 쓴다.
const ARC_MOTION = 'stroke-dasharray 300ms cubic-bezier(0.4,0,0.2,1), stroke 300ms';
/// 지금 링을 손으로 돌리는 중.
let dialTurning = false;

function render() {
  const v = view();
  const repo = app.repo;
  const inner = el.querySelector('.qt-inner');
  const size = dialSize();
  const rec = (size * 148) / 240;
  const noPermission = v.cls && !v.canMeasure;
  const n = v.classes.length;
  inner.innerHTML = `
    <div class="sel">
      <div class="dial cls-dial" data-zone="classes" aria-label="담당 반">${n === 0 ? '<div style="height:40px;display:flex;align-items:center;justify-content:center;color:var(--g500)">측정할 수 있는 반이 없어요</div>' : `<div class="track">${v.classes.map((c, i) =>
        `<div class="cls-cell"><button class="cls-btn ${i === v.ci ? 'on' : ''} ${i === v.ci && st.level === 'classes' ? 'focus' : ''}" data-act="qt-class" data-i="${i}">${esc(c.name)}</button></div>`).join('')}</div>`}</div>
      <div class="dial res-dial" data-zone="resident" aria-label="별님" style="height:98px">${!v.residents.length ? '<div style="height:98px;display:flex;align-items:center;justify-content:center;color:var(--g500)">이 반에 별님이 없어요</div>' : `<div class="track">${v.residents.map((r, i) => {
        const on = v.selected && i === v.ri;
        const p = repo.profilePhotoOf(r.id);
        return `<button class="res-cell ${on ? 'on' : (v.selected ? '' : 'idle')}" data-act="qt-resident" data-i="${i}" aria-label="${esc(r.name)}"><span class="c">${p ? `<img src="${esc(photoUrl(p.url))}" alt="" decoding="async">` : esc(shortName(r.name))}</span><span class="nm">${esc(on ? r.name : shortName(r.name))}</span></button>`;
      }).join('')}</div>`}</div>
      <div class="qt-display" data-zone="screen" aria-live="polite">
        <div class="qt-num"><span class="n"></span><span class="u">°</span></div><br>
        <div class="qt-badge"></div>
        <div class="qt-last"></div>
      </div>
    </div>
    <div class="qt-dialwrap">
      <div style="position:relative;width:${size + 8}px;height:${size}px">
        <div class="qt-dial" style="position:absolute;left:4px;top:0;width:${size}px;height:${size}px" role="slider" aria-label="체온 다이얼. 링을 돌려 조절" tabindex="0">
          <svg class="ring" viewBox="0 0 240 240" width="${size}" height="${size}"><circle cx="120" cy="120" r="102" fill="none" stroke="#F2F4F6" stroke-width="12"/><circle class="arc" cx="120" cy="120" r="102" fill="none" stroke-width="12" stroke-linecap="round" transform="rotate(-90 120 120)"/></svg>
          <div class="qt-rec" style="width:${rec}px;height:${rec}px">
            <svg class="press" viewBox="0 0 148 148" width="${rec + 2}" height="${rec + 2}"><circle class="pr" cx="74" cy="74" r="70" fill="none" stroke="#3182F6" stroke-width="4" transform="rotate(-90 74 74)" stroke-dasharray="0 440"/></svg>
            ${icon(noPermission ? 'lock_outline' : 'touch_app_outlined', 28)}
            <div class="t1" style="color:${noPermission ? 'var(--g500)' : 'var(--g900)'}">${noPermission ? '측정 권한 없음' : '길게 눌러서'}</div>
            <div class="t2">${noPermission ? '담당 반이 아니에요' : '체온 기록'}</div>
          </div>
        </div>
        <button class="stepper" style="left:0;top:${size / 2 - 22}px" data-act="qt-step" data-d="-1" aria-label="체온 감소">-</button>
        <button class="stepper" style="right:0;top:${size / 2 - 22}px" data-act="qt-step" data-d="1" aria-label="체온 증가">+</button>
      </div>
      <div class="presets">${PRESETS.map((p) => `<button class="preset" data-act="qt-preset" data-v="${p}">${fmtTemp(p)}°</button>`).join('')}</div>
      ${nurseButton(v.selected)}
    </div>`;
  // 다이얼 위치
  const W = inner.clientWidth || Math.min(innerWidth, 440);
  if (n) {
    const cx = n <= 2 ? (n * CLASS_CELL) / 2 : v.ci * CLASS_CELL + CLASS_CELL / 2;
    animateTrack(inner.querySelector('.cls-dial .track'), W / 2 - cx, 'c');
  }
  if (v.residents.length) animateTrack(inner.querySelector('.res-dial .track'), W / 2 - (Math.max(0, v.ri) * RES_CELL + RES_CELL / 2), 'r');
  bindGestures(inner, size);
  updateValue();
}

// 다이얼 줄: 지난 자리에서 새 자리로 240ms 미끄러진다.
const lastX = {};
function animateTrack(track, x, k) {
  if (!track) return;
  const from = lastX[k];
  track.style.transition = 'none';
  track.style.transform = `translate3d(${from ?? x}px,0,0)`;
  lastX[k] = x;
  if (from != null && from !== x) {
    requestAnimationFrame(() => {
      track.style.transition = '';
      track.style.transform = `translate3d(${x}px,0,0)`;
    });
  }
}

function updateValue() {
  const inner = el.querySelector('.qt-inner');
  if (!inner.querySelector('.qt-num')) return;
  const v = view();
  const repo = app.repo;
  const sel = v.selected;
  const now = Date.now();
  const base = sel ? repo.baselineOf(sel.id, now) : null;
  const diff = base ? st.value - base.value : 0;
  const side = base ? base.sideOf(st.value) : 0;
  const tone = TONES[!sel ? 'idle' : side > 0 ? 'high' : side < 0 ? 'low' : 'normal'];
  const num = inner.querySelector('.qt-num');
  num.style.color = tone.num;
  num.querySelector('.n').textContent = fmtTemp(st.value);
  const badge = inner.querySelector('.qt-badge');
  badge.style.background = tone.bg;
  badge.style.color = tone.fg;
  badge.innerHTML = !sel || !base ? '별님을 선택해 주세요'
    : `<span>${diff === 0 ? '± 0.0°' : `${diff > 0 ? '▲' : '▼'} ${(Math.abs(diff) / 10).toFixed(1)}°`}</span><i>|</i><span>평소 ${fmtTemp(base.value)}°</span>`;
  const latest = sel ? repo.latestOf(sel.id) : null;
  inner.querySelector('.qt-last').textContent = !sel ? '' : latest ? `최근 기록 ${relTime(ms(latest.measuredAt), now)} · ${fmtTemp(latest.value)}°` : '최근 기록 없음';
  const frac = Math.max(0, Math.min(1, (st.value - 340) / 70));
  const C = 2 * Math.PI * 102;
  const arc = inner.querySelector('.arc');
  // 화면을 새로 그린 직후(기록 저장 뒤 등)에는 움직임 없이 바로 그 값으로 둔다.
  // 처음부터 transition 을 걸어 두면 "꽉 찬 링 → 지금 값"으로 한 번 차오르는 것처럼 보인다.
  // 링을 손으로 돌리는 동안에도 움직임 없이 손을 바로 따라간다 (켜 두면 늦게 따라오다 확 움직인다).
  const fresh = !arc.hasAttribute('stroke-dasharray');
  if (!fresh) arc.style.transition = dialTurning ? 'none' : ARC_MOTION;
  arc.style.stroke = tone.arc;
  arc.setAttribute('stroke-dasharray', frac <= 0 ? `0 ${C}` : `${(C * frac).toFixed(1)} ${C.toFixed(1)}`);
  if (fresh) {
    arc.getBoundingClientRect(); // 지금 값을 먼저 그리게 한 뒤에 움직임을 켠다
    arc.style.transition = ARC_MOTION;
  }
  inner.querySelector('.qt-dial').setAttribute('aria-valuetext', `${fmtTemp(st.value)}도`);
  inner.querySelectorAll('.preset').forEach((p) => p.classList.toggle('on', +p.dataset.v === st.value));
}

function nurseButton(sel) {
  if (!sel) return `<button class="nurse off" disabled aria-label="간호쌤 호출 (별님을 먼저 고르세요)">${icon('medical_services_rounded', 18)}<span class="ell">별님을 고르면 간호쌤을 부를 수 있어요</span></button>`;
  const active = app.repo.openCallOf(sel.id);
  if (active) {
    return `<button class="nurse on" data-act="qt-nurse" data-rid="${esc(sel.id)}" aria-pressed="true" aria-label="${esc(sel.name)} 별님 간호쌤 호출 중. 누르면 취소">${icon('notifications_active_rounded', 18)}<span class="ell">간호쌤 호출 중 · ${hhmm(ms(active.createdAt))}</span><small>누르면 취소</small></button>`;
  }
  return `<button class="nurse" data-act="qt-nurse" data-rid="${esc(sel.id)}" aria-pressed="false" aria-label="${esc(sel.name)} 별님 간호쌤 호출">${icon('medical_services_rounded', 18)}<span class="ell">간호쌤 호출</span></button>`;
}

// ── 손가락
function bindGestures(inner, size) {
  // 위쪽 고르기 구역: 좌우 44px마다 한 칸, 아래로 32px = 별님 단계, 위로 = 반 단계.
  const selArea = inner.querySelector('.sel');
  let zone = 'screen', x0 = 0, y0 = 0, hAcc = 0, vDone = false, mode = null, pid = null, moved = false;
  selArea.addEventListener('pointerdown', (e) => {
    zone = e.target.closest('[data-zone]')?.dataset.zone ?? 'screen';
    x0 = e.clientX; y0 = e.clientY; hAcc = 0; vDone = false; mode = null; pid = e.pointerId; moved = false;
    gesture = true;
  });
  selArea.addEventListener('pointermove', (e) => {
    if (e.pointerId !== pid) return;
    const dx = e.clientX - x0, dy = e.clientY - y0;
    if (!mode) {
      if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
      mode = Math.abs(dx) >= Math.abs(dy) ? 'h' : 'v';
      moved = true;
      try { selArea.setPointerCapture(pid); } catch { /* */ }
    }
    if (mode === 'h') {
      hAcc = dx;
      if (Math.abs(hAcc) >= 44) { x0 = e.clientX; step(zone, hAcc < 0 ? 1 : -1); haptic(4); }
    } else if (!vDone && Math.abs(dy) >= 32) {
      vDone = true;
      setLevel(dy > 0 ? 'resident' : 'classes');
    }
  });
  const up = (e) => { if (e.pointerId === pid) { pid = null; gestureEnd(); } };
  selArea.addEventListener('pointerup', up);
  selArea.addEventListener('pointercancel', up);
  selArea.addEventListener('click', (e) => { if (moved) { e.stopPropagation(); e.preventDefault(); moved = false; } }, true);

  // 링 돌리기: 9°마다 0.1° (시계 방향 = 올림). 가운데를 0.5초 누르면 기록.
  const dial = inner.querySelector('.qt-dial');
  const recEl = dial.querySelector('.qt-rec');
  const pr = dial.querySelector('.pr');
  let down = null, rotating = false, lastAngle = 0, acc = 0, pressStart = 0, raf = 0, dpid = null;
  const center = () => { const r = dial.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; };
  const stopPress = () => {
    cancelAnimationFrame(raf); raf = 0;
    recEl.classList.remove('pressing');
    pr.setAttribute('stroke-dasharray', '0 440');
  };
  const startPress = () => {
    const reason = blockReason(view());
    if (reason) { showToast(reason); return; }
    recEl.classList.add('pressing');
    pressStart = performance.now();
    const C = 2 * Math.PI * 70;
    const tick = (t) => {
      const p = Math.min(1, (t - pressStart) / 500);
      pr.setAttribute('stroke-dasharray', `${(C * p).toFixed(1)} ${C.toFixed(1)}`);
      if (p >= 1) { stopPress(); record(); return; }
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
  };
  dial.addEventListener('pointerdown', (e) => {
    if (e.target.closest('.stepper')) return;
    dpid = e.pointerId;
    gesture = true;
    try { dial.setPointerCapture(dpid); } catch { /* */ }
    const [cx, cy] = center();
    down = [e.clientX, e.clientY];
    rotating = false; acc = 0;
    lastAngle = Math.atan2(e.clientY - cy, e.clientX - cx);
    if (Math.hypot(e.clientX - cx, e.clientY - cy) <= (74 * size) / 240) startPress();
  });
  dial.addEventListener('pointermove', (e) => {
    if (e.pointerId !== dpid || !down) return;
    if (!rotating) {
      if (Math.hypot(e.clientX - down[0], e.clientY - down[1]) < 8) return;
      rotating = true;
      dialTurning = true;
      stopPress();
    }
    const [cx, cy] = center();
    if (Math.hypot(e.clientX - cx, e.clientY - cy) < (24 * size) / 240) return;
    const a = Math.atan2(e.clientY - cy, e.clientX - cx);
    let da = ((a - lastAngle) * 180) / Math.PI;
    if (da > 180) da -= 360;
    if (da < -180) da += 360;
    lastAngle = a;
    acc += da;
    const steps = Math.trunc(acc / 9);
    if (steps) { acc -= steps * 9; setValue(st.value + steps); haptic(3); }
  });
  const dup = (e) => { if (e.pointerId !== dpid) return; dpid = null; down = null; dialTurning = false; stopPress(); gestureEnd(); };
  dial.addEventListener('pointerup', dup);
  dial.addEventListener('pointercancel', dup);
  dial.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowUp' || e.key === 'ArrowRight') { setValue(st.value + 1); e.preventDefault(); }
    if (e.key === 'ArrowDown' || e.key === 'ArrowLeft') { setValue(st.value - 1); e.preventDefault(); }
    if (e.key === 'Enter') { const r = blockReason(view()); if (r) showToast(r); else record(); }
  });
}

function record() {
  const v = view();
  const r = v.selected;
  if (!r || !v.canMeasure) return;
  const value = st.value, replace = st.replaceEntryId, at = Date.now();
  try {
    mutate((repo) => repo.saveMeasurement({ residentId: r.id, value, by: repo.me, at, replaceEntryId: replace }));
  } catch {
    showToast('저장하지 못했어요. 다시 눌러 주세요');
    return;
  }
  st.replaceEntryId = null;
  haptic(20);
  const recEl = el.querySelector('.qt-rec');
  recEl?.classList.add('flash');
  setTimeout(() => recEl?.classList.remove('flash'), 150);
  showToast(`체온 ${fmtTemp(value)}° 기록이 완료되었습니다.`);
}

Object.assign(app.acts, {
  'qt-class': (b) => selectClassAt(+b.dataset.i),
  'qt-resident': (b) => selectResidentAt(+b.dataset.i),
  'qt-step': (b) => { setValue(st.value + +b.dataset.d); haptic(3); },
  'qt-preset': (b) => setValue(+b.dataset.v),
  'qt-nurse': async (b) => {
    const rid = b.dataset.rid;
    haptic();
    const active = app.repo.openCallOf(rid);
    if (!active) {
      if (await nurseCallDialog(rid)) showToast('간호 선생님께 호출했어요 · 별님카드에 남겼어요');
    } else if (await cancelNurseCallDialog(active)) showToast('호출을 취소했어요');
  },
});

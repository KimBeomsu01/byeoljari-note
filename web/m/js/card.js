// 04 별님카드: 반 · 별님 다이얼 → 프로필(평소 체온 · 14일 산점도) → 검색 → 새 기록 → 타임라인(오늘, 더보기 20개씩) + [기록 남기기] · 필터.
import { app, markRead, confirmBar, deviationColor, photoUrl, ms } from './core.js';
import { esc, icon, renderList, haptic } from './ui.js';
import { fmtTemp, diffWords, hhmm, shortName, dayStart, fmtDiff } from './repo.js';
import { openEntry, showResidentWrite, showFilterSheet, openPhotoViewer } from './pages.js';
import { mutate } from './core.js';

const PAGE = 20;
const CLASS_CELL = 116, RES_CELL = 68;
const SPARK_DAYS = 14;
const WEEK = ['일', '월', '화', '수', '목', '금', '토'];

const st = { rid: null, classId: null, kind: 'all', period: 'all', older: 0, search: '' };
let root, clsDial, resDial, profileEl, bannerEl, tlEl, actionbar, searchInput;

export const cardResident = () => st.rid;

/// 다른 화면에서 이 별님으로 (오늘 기록부터 다시).
export function selectResident(rid, silent = false) {
  if (st.rid !== rid || st.classId) { st.rid = rid; st.classId = null; st.older = 0; }
  if (!silent) renderCard();
}

export function mountCard(container) {
  root = container;
  root.innerHTML = `
    <div class="rc-head">
      <div class="dial cls-dial" data-dial="class" aria-label="반"><div class="track"></div></div>
      <div class="dial res-dial" data-dial="resident" aria-label="별님"><div class="track"></div></div>
    </div>
    <div class="rc-body">
      <div class="rc-profile"></div>
      <label class="search" data-part="search">${icon('search_rounded', 20)}<input type="search" maxlength="60" enterkeyhint="search" placeholder="기록 검색 (체온, 식사, 행동)" aria-label="기록 검색"><button class="x" data-act="rc-clear" aria-label="검색어 지우기" hidden>${icon('close_rounded', 18)}</button></label>
      <div class="rc-banner"></div>
      <div class="rc-tl"></div>
    </div>
    <div class="actionbar fixed" hidden><button class="w press" data-act="rc-write">${icon('edit_outlined', 20)}<span>기록 남기기</span></button><button class="f press" data-act="rc-filter" aria-label="필터" title="필터">${icon('filter_list_rounded', 20)}<i hidden></i></button></div>`;
  clsDial = root.querySelector('.cls-dial');
  resDial = root.querySelector('.res-dial');
  profileEl = root.querySelector('.rc-profile');
  bannerEl = root.querySelector('.rc-banner');
  tlEl = root.querySelector('.rc-tl');
  actionbar = root.querySelector('.actionbar');
  searchInput = root.querySelector('.search input');
  searchInput.addEventListener('input', () => { st.search = searchInput.value; renderBody(); });
  // 글자를 치는 동안은 아래 버튼을 숨긴다 (자판에 가리지 않게).
  searchInput.addEventListener('focus', () => { actionbar.hidden = true; });
  searchInput.addEventListener('blur', () => setTimeout(renderActionbar, 150));
  bindDial(clsDial, CLASS_CELL, () => dialModel().classIndex, () => dialModel().classCount, (d) => stepClass(d));
  bindDial(resDial, RES_CELL, () => dialModel().resIndex, () => dialModel().resCount, (d) => stepResident(d));
  app.renderers.add(renderCard);
  renderCard();
  addEventListener('resize', () => positionDials(), { passive: true });
}

// ── 고른 반 · 별님 (명단이 바뀌어 없어졌으면 기본값으로)
function model() {
  const repo = app.repo, me = app.me;
  const mine = repo.myClasses(me);
  const classes = repo.classes.filter((c) => mine.has(c.id));
  let sel = st.rid ? repo.residents.find((r) => r.id === st.rid) ?? null : null;
  if (sel && !classes.some((c) => c.id === sel.classId)) sel = null;
  let classId = sel?.classId ?? (classes.some((c) => c.id === st.classId) ? st.classId : null);
  if (!sel && !classId) {
    sel = defaultResident(classes);
    classId = sel?.classId ?? classes[0]?.id ?? null;
    if (sel) st.rid = sel.id;
  }
  const residents = classId ? repo.residentsOf(classId) : [];
  return { classes, sel, classId, residents };
}
function defaultResident(classes) {
  const repo = app.repo;
  const home = repo.homeClassOf(app.me);
  for (const c of [...classes.filter((c) => c.id === home), ...classes.filter((c) => c.id !== home)]) {
    const rs = repo.residentsOf(c.id);
    if (rs.length) return rs[0];
  }
  return null;
}
function dialModel() {
  const { classes, sel, classId, residents } = model();
  return {
    classIndex: Math.max(0, classes.findIndex((c) => c.id === classId)),
    classCount: classes.length <= 2 ? 1 : classes.length,
    resIndex: Math.max(0, residents.findIndex((r) => r.id === sel?.id)),
    resCount: Math.max(1, residents.length),
  };
}
function selectClass(id) {
  const rs = app.repo.residentsOf(id);
  if (!rs.length) { st.rid = null; st.classId = id; st.older = 0; }
  else selectResident(rs[0].id, true);
  renderCard();
}
function stepClass(d) {
  const { classes, classId } = model();
  const i = classes.findIndex((c) => c.id === classId);
  if (!classes.length) return;
  const next = Math.min(classes.length - 1, Math.max(0, i + d));
  if (next !== i) selectClass(classes[next].id); else positionDials();
}
function stepResident(d) {
  const { residents, sel } = model();
  if (!residents.length) return;
  const i = Math.max(0, residents.findIndex((r) => r.id === sel?.id));
  const next = Math.min(residents.length - 1, Math.max(0, i + d));
  if (next !== i) { selectResident(residents[next].id, true); renderCard(); } else positionDials();
}

// ── 그리기
export function renderCard() {
  if (!root) return;
  const { classes, sel, classId, residents } = model();
  const repo = app.repo;
  // 반 다이얼
  const clsTrack = clsDial.querySelector('.track');
  clsTrack.innerHTML = classes.map((c) =>
    `<div class="cls-cell"><button class="cls-btn ${c.id === classId ? 'on' : ''}" data-act="rc-class" data-id="${esc(c.id)}" aria-pressed="${c.id === classId}">${esc(c.name)}</button></div>`).join('');
  // 별님 다이얼
  const resTrack = resDial.querySelector('.track');
  resTrack.innerHTML = residents.length ? residents.map((r) => {
    const p = repo.profilePhotoOf(r.id);
    const on = r.id === sel?.id;
    return `<button class="res-cell ${on ? 'on' : ''}" data-act="rc-resident" data-id="${esc(r.id)}" aria-label="${esc(r.name)}" aria-pressed="${on}">
      <span class="c">${p ? `<img src="${esc(photoUrl(p.url))}" alt="" decoding="async">` : esc(shortName(r.name))}</span>
      <span class="nm">${esc(on ? r.name : shortName(r.name))}</span></button>`;
  }).join('') : '';
  resDial.querySelector('.empty-note')?.remove();
  if (!residents.length) resDial.insertAdjacentHTML('beforeend', '<div class="empty-note" style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-size:var(--f13);color:var(--g500)">별님이 없어요</div>');
  positionDials();

  const showBody = !!sel;
  root.querySelector('[data-part="search"]').hidden = !showBody;
  if (!sel) {
    profileEl.innerHTML = classes.length ? '' : '<div class="empty">관리자 페이지에서 별님반을 먼저 만들어 주세요</div>';
    bannerEl.innerHTML = '';
    tlEl.innerHTML = '';
  } else {
    profileEl.innerHTML = profileCard(sel);
    fitSparkHead();
    renderBody();
  }
  renderActionbar();
}

function renderActionbar() {
  const { sel } = model();
  actionbar.hidden = app.tab !== 1 || !sel || document.activeElement === searchInput;
  actionbar.querySelector('i').hidden = st.kind === 'all' && st.period === 'all';
}

function positionDials() {
  const { classes, residents, sel, classId } = model();
  const W = clsDial.clientWidth || Math.min(innerWidth, 440);
  const n = classes.length;
  const ci = Math.max(0, classes.findIndex((c) => c.id === classId));
  const cx = n <= 2 ? (n * CLASS_CELL) / 2 : ci * CLASS_CELL + CLASS_CELL / 2;
  clsDial._base = W / 2 - cx;
  clsDial._locked = n <= 2;
  setX(clsDial, clsDial._base);
  const ri = Math.max(0, residents.findIndex((r) => r.id === sel?.id));
  resDial._base = W / 2 - (ri * RES_CELL + RES_CELL / 2);
  setX(resDial, resDial._base);
}
const setX = (dial, x) => { dial.querySelector('.track').style.transform = `translate3d(${x}px,0,0)`; };

/// 다이얼 밀기: 손가락을 따라오고, 놓으면 끈 거리 + 손 떼는 속도로 몇 칸 갈지 정한다. 세로는 화면 스크롤.
function bindDial(dial, cell, indexOf, countOf, onStep) {
  let x0 = 0, y0 = 0, dx = 0, mode = null, samples = [], id = null, lastTick = 0;
  dial.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    x0 = e.clientX; y0 = e.clientY; dx = 0; mode = null; samples = [{ t: e.timeStamp, x: e.clientX }]; id = e.pointerId; lastTick = 0;
    dial._moved = false;
  });
  dial.addEventListener('pointermove', (e) => {
    if (e.pointerId !== id || mode === 'v') return;
    const mx = e.clientX - x0, my = e.clientY - y0;
    if (!mode) {
      if (Math.abs(mx) < 6 && Math.abs(my) < 6) return;
      if (Math.abs(my) > Math.abs(mx)) { mode = 'v'; return; }
      if (dial._locked) { mode = 'v'; return; }
      mode = 'h';
      dial.classList.add('drag');
      try { dial.setPointerCapture(id); } catch { /* 이미 놓음 */ }
    }
    const index = indexOf(), count = countOf();
    let next = mx;
    const maxRight = index * cell, maxLeft = -(count - 1 - index) * cell;
    if (next > maxRight) next = maxRight + (next - maxRight) * 0.35;
    if (next < maxLeft) next = maxLeft + (next - maxLeft) * 0.35;
    dx = next;
    const tick = Math.round(-dx / cell);
    if (tick !== lastTick) { lastTick = tick; haptic(4); }
    samples.push({ t: e.timeStamp, x: e.clientX });
    if (samples.length > 6) samples.shift();
    setX(dial, dial._base + dx);
    dial._moved = true;
  });
  const end = (e) => {
    if (e.pointerId !== id) return;
    id = null;
    if (mode !== 'h') { mode = null; return; }
    mode = null;
    dial.classList.remove('drag');
    const a = samples[0], b = samples[samples.length - 1];
    const v = b && a && b.t > a.t ? ((b.x - a.x) / (b.t - a.t)) * 1000 : 0;
    const projected = dx + v * 0.12;
    const index = indexOf(), count = countOf();
    const steps = Math.min(count - 1 - index, Math.max(-index, Math.round(-projected / cell)));
    if (steps !== 0) onStep(steps); else setX(dial, dial._base);
  };
  dial.addEventListener('pointerup', end);
  dial.addEventListener('pointercancel', (e) => { if (e.pointerId === id) { id = null; mode = null; dial.classList.remove('drag'); setX(dial, dial._base); } });
  // 끈 뒤의 누름은 고르기로 치지 않는다.
  dial.addEventListener('click', (e) => { if (dial._moved) { e.stopPropagation(); e.preventDefault(); dial._moved = false; } }, true);
}

function profileCard(r) {
  const repo = app.repo, now = Date.now();
  const cls = repo.classOf(r.classId);
  const homeroom = repo.staff(cls.homeroomId);
  const total = repo.recordTotalOf(r.id);
  const age = ageAt(r, now);
  const ageSex = [age != null ? `만 ${age}세` : null, r.sex].filter(Boolean).join(' · ');
  const p = repo.profilePhotoOf(r.id);
  const since = total.since ? new Date(total.since) : null;
  return `<div class="card profile">
    <div class="top">
      <button class="pphoto" data-act="rc-photos" data-id="${esc(r.id)}" aria-label="${esc(r.name)} 프로필 사진 보기">
        <span class="img">${p ? `<img src="${esc(photoUrl(p.url))}" alt="" decoding="async">` : esc(shortName(r.name))}</span>
        <span class="cam">${icon('photo_camera_rounded', 13)}</span></button>
      <div class="grow"><div class="pname ell">${esc(r.name)}${ageSex ? `<small>${esc(ageSex)}</small>` : ''}</div>
        <div class="pcls ell">${esc(cls.name)} · 담임 ${esc(repo.teacherNamesOf(cls.id))}</div></div>
      <div style="margin-left:8px;display:flex;flex-direction:column;align-items:flex-end"><span class="ptotal num">총 ${total.count}건</span>
        ${since ? `<span class="psince num">${String(since.getFullYear() % 100).padStart(2, '0')}.${String(since.getMonth() + 1).padStart(2, '0')} ~</span>` : ''}</div>
    </div>
    ${sparkline(r.id, now)}
  </div>`;
}

function ageAt(r, now) {
  if (!r.birthDate) return r.age ?? null;
  const b = new Date(ms(r.birthDate)), n = new Date(now);
  let a = n.getFullYear() - b.getFullYear();
  if (n.getMonth() < b.getMonth() || (n.getMonth() === b.getMonth() && n.getDate() < b.getDate())) a--;
  return a;
}

function sparkline(rid, now) {
  const repo = app.repo;
  const base = repo.baselineOf(rid, now);
  const latest = repo.latestOf(rid);
  const from = now - SPARK_DAYS * 86400000;
  const points = repo.measurementsOf(rid).filter((m) => !m.voidedAt && ms(m.measuredAt) > from && ms(m.measuredAt) <= now)
    .map((m) => [ms(m.measuredAt), m.value]).sort((a, b) => a[0] - b[0]);
  const diff = latest ? latest.value - base.value : 0;
  const side = latest ? base.sideOf(latest.value) : 0;
  const tone = side > 0 ? ['var(--red50)', 'var(--red)'] : side < 0 ? ['var(--blue50)', 'var(--blue)'] : ['var(--g100)', 'var(--g900)'];
  const when = (t) => {
    const days = Math.round((dayStart(now) - dayStart(t)) / 86400000);
    if (days === 0) return '오늘';
    if (days === 1) return '어제';
    const d = new Date(t);
    return `${d.getMonth() + 1}/${d.getDate()}`;
  };
  const diffColor = diff >= 5 ? 'var(--red)' : diff <= -5 ? 'var(--blue)' : 'var(--g900)';
  return `<div class="spark-head">
      <div class="grow fitbox"><span class="fit"><span class="l">평소 체온</span><span class="v num">${fmtTemp(base.value)}°</span>
      ${latest ? `<span class="pill num" style="background:${tone[0]};color:${tone[1]}">${when(ms(latest.measuredAt))} ${fmtTemp(latest.value)}°<small> (${fmtDiff(diff)}°)</small></span>` : ''}</span></div>
      <span class="note">${esc(base.note)}</span></div>
    <div class="spark">${points.length ? sparkSvg(points, base, from, now) : `<div style="height:64px;display:flex;align-items:center;justify-content:center;font-size:var(--f12);color:var(--g500)">최근 ${SPARK_DAYS}일 동안 잰 체온이 없어요</div>`}</div>
    ${points.length ? `<div class="spark-foot"><span>${SPARK_DAYS}일 전</span><span class="num" style="color:var(--g600);font-weight:500">기저치 ${fmtTemp(base.value)}°</span>${latest ? `<span class="num" style="font-weight:700;color:${diffColor}">현재 ${fmtTemp(latest.value)}°</span>` : ''}</div>` : ''}`;
}

/// 산점도: 잰 시각 그대로 점, 기준선(점선), 평소 범위(기준선 ± 2SD, 옅은 띠). 범위 밖은 빨강 · 파랑.
function sparkSvg(points, base, from, now) {
  const W = Math.max(200, Math.min(innerWidth, 440) - 40 - 42), H = 64, pad = 6;
  const sd = base.sd, b = base.value;
  let lo = Math.min(...points.map((p) => p[1]), b - 2 * sd), hi = Math.max(...points.map((p) => p[1]), b + 2 * sd);
  if (hi - lo < 8) { const mid = (hi + lo) / 2; lo = mid - 4; hi = mid + 4; }
  const y = (v) => H - pad - ((v - lo) / (hi - lo)) * (H - pad * 2);
  const span = Math.max(1, now - from);
  const x = (t) => pad + Math.min(1, Math.max(0, (t - from) / span)) * (W - pad * 2);
  let dots = '';
  points.forEach(([t, v], i) => {
    const d = v - b;
    const c = d >= 2 * sd ? '#F04452' : d <= -2 * sd ? '#3182F6' : '#8B95A1';
    const last = i === points.length - 1;
    dots += `<circle cx="${x(t).toFixed(1)}" cy="${y(v).toFixed(1)}" r="${last ? 4.5 : 3}" fill="${c}" fill-opacity="${last ? 1 : 0.75}"${last ? ' stroke="#fff" stroke-width="1.5"' : ''}/>`;
  });
  return `<svg viewBox="0 0 ${W} ${H}" aria-label="최근 ${SPARK_DAYS}일 체온 추이: 기저치 ${fmtTemp(b)}도에서 현재 ${fmtTemp(points[points.length - 1][1])}도" role="img">
    <rect x="${x(from)}" y="${y(b + 2 * sd).toFixed(1)}" width="${(x(now) - x(from)).toFixed(1)}" height="${(y(b - 2 * sd) - y(b + 2 * sd)).toFixed(1)}" fill="#F1EDFE"/>
    <line x1="${x(from)}" y1="${y(b).toFixed(1)}" x2="${x(now)}" y2="${y(b).toFixed(1)}" stroke="rgba(124,92,240,0.45)" stroke-width="1.5" stroke-dasharray="4 3"/>
    ${dots}</svg>`;
}

// ── 타임라인
function buildTimeline(rid, now) {
  const repo = app.repo;
  const entries = repo.archiveEntriesOf(rid);
  const linked = new Map();
  for (const e of entries) if (e.measurementId) linked.set(e.measurementId, e);
  const since = dayStart(now) - 86400000;
  const msr = repo.measurementsOf(rid).filter((m) => ms(m.measuredAt) >= since || linked.has(m.id));
  const ids = new Set(msr.map((m) => m.id));
  const out = [
    ...msr.map((m) => ({ type: 'temp', m, entry: linked.get(m.id) ?? null, at: ms(m.measuredAt) })),
    ...entries.filter((e) => !e.measurementId || !ids.has(e.measurementId)).map((e) => ({ type: 'entry', e, at: ms(e.createdAt) })),
  ];
  return out.sort((a, b) => b.at - a.at);
}
const isNotice = (x) => x.type === 'entry' && x.e.scope === 'classScope';
const isSensory = (x) => x.type === 'entry' && x.e.kindLabel === '감각 메모';
const kindTag = (e) => e.kindLabel === '관찰 기록' ? '관찰' : e.kindLabel === '감각 메모' ? '감각 특이사항' : e.kindLabel;

function matches(x, now) {
  const repo = app.repo;
  const kindOk = st.kind === 'all' ? true : st.kind === 'temp' ? x.type === 'temp'
    : st.kind === 'observation' ? x.type === 'entry' && !isNotice(x) && !isSensory(x) : isSensory(x);
  if (!kindOk) return false;
  const from = st.period === 'today' ? dayStart(now) : st.period === 'week' ? now - 7 * 86400000 : st.period === 'month' ? now - 30 * 86400000 : null;
  if (from != null && x.at < from) return false;
  const q = st.search.trim().toLowerCase();
  if (!q) return true;
  const text = x.type === 'temp'
    ? ['체온', fmtTemp(x.m.value), diffWords(repo.diffOf(x.m)), x.m.voidedAt ? '무효 잘못 잰 값' : '', repo.staff(x.m.recordedBy).name, x.entry?.body ?? ''].join(' ')
    : [x.e.kindLabel, kindTag(x.e), x.e.title ?? '', x.e.body ?? '', repo.staff(x.e.authorId).name].join(' ');
  return text.toLowerCase().includes(q);
}

function renderBody() {
  const { sel } = model();
  if (!sel) return;
  const repo = app.repo, me = app.me, now = Date.now();
  root.querySelector('.search .x').hidden = !st.search;
  const unread = repo.archiveEntriesOf(sel.id).filter((e) => !repo.isRead(e.id, me));
  bannerEl.innerHTML = unread.length
    ? `<div class="newrec"><span class="d"></span><span class="t">새 기록 ${unread.length}건</span><button data-act="rc-readall">모두 확인</button></div>` : '';
  const all = buildTimeline(sel.id, now);
  const matched = all.filter((x) => matches(x, now));
  const today = dayStart(now);
  let todayCount = 0;
  while (todayCount < matched.length && matched[todayCount].at >= today) todayCount++;
  const shown = matched.slice(0, todayCount + st.older);
  const hidden = matched.length - shown.length;
  let html = '';
  if (!all.length) html = '<div class="empty" style="line-height:1.5">아직 남긴 기록이 없어요</div>';
  else if (!matched.length) html = '<div class="empty" style="line-height:1.5">조건에 맞는 기록이 없어요</div>';
  else {
    html = shown.length ? timeline(shown, sel.classId, now) : '<div class="empty" style="line-height:1.5">오늘 기록은 아직 없어요</div>';
    if (hidden > 0) html += `<button class="btn gray h48 full press" style="margin-top:16px" data-act="rc-more">이전 기록 더보기 (${Math.min(hidden, PAGE)}개)</button>`;
  }
  tlEl.innerHTML = html;
}

function timeline(records, classId, now) {
  const repo = app.repo;
  const groups = new Map();
  for (const r of records) {
    const d = dayStart(r.at);
    if (!groups.has(d)) groups.set(d, []);
    groups.get(d).push(r);
  }
  const days = [...groups.keys()].sort((a, b) => b - a);
  const history = repo.homeroomHistoryOf(classId).sort((a, b) => a.from - b.from);
  const dividers = history.map((h, i) => {
    const d = new Date(h.from);
    const yy = String(d.getFullYear() % 100).padStart(2, '0'), mm = String(d.getMonth() + 1).padStart(2, '0');
    const cur = repo.staff(h.staffId).name;
    return [dayStart(h.from), i > 0 ? `${yy}.${mm} 담임 변경 (${repo.staff(history[i - 1].staffId).name} → ${cur})` : `${yy}.${mm} 담임 시작 (${cur})`];
  }).sort((a, b) => b[0] - a[0]);
  let out = '';
  let afterDivider = true;
  const pending = [...dividers];
  days.forEach((d, i) => {
    if (i > 0) {
      while (pending.length && pending[0][0] > days[i - 1]) pending.shift();
      while (pending.length && d < pending[0][0]) { out += `<div class="tdiv"><span>${esc(pending[0][1])}</span></div>`; pending.shift(); afterDivider = true; }
    }
    const diff = Math.round((dayStart(now) - d) / 86400000);
    const rel = diff === 0 ? '오늘' : diff === 1 ? '어제' : null;
    const dt = new Date(d);
    const head = rel
      ? `<div class="day-h"><span class="r">${rel}</span><span class="d ell">${dt.getMonth() + 1}월 ${dt.getDate()}일 (${WEEK[dt.getDay()]})</span></div>`
      : `<div class="day-h"><span class="full">${dt.getFullYear()}년 ${dt.getMonth() + 1}월 ${dt.getDate()}일</span></div>`;
    out += `<section class="day" style="padding-top:${afterDivider ? 0 : 8}px">${head}${groups.get(d).map(item).join('')}</section>`;
    afterDivider = false;
  });
  return `<div class="tl">${out}</div>`;
}

function item(x) {
  const repo = app.repo;
  if (x.type === 'temp') {
    const m = x.m;
    const voided = !!m.voidedAt;
    const note = voided ? `${m.voidReason ?? '잘못 잰 값'} · 무효` : `${diffWords(repo.diffOf(m))}${m.correctsId ? ' · 다시 잼' : ''}`;
    const color = voided ? 'var(--g500)' : deviationColor(repo.sideOf(m));
    return `<div class="card ti-vital"><span class="grow row" style="gap:8px;overflow:hidden"><span class="v ${voided ? 'void' : ''}">${fmtTemp(m.value)}°</span><span class="note ell" style="color:${color}">${esc(note)}</span></span>
      <span class="meta"><span class="a">${esc(repo.staff(m.recordedBy).name)}</span><span style="width:2px"></span><span class="num">${hhmm(ms(m.measuredAt))}</span></span></div>`;
  }
  const e = x.e;
  const sensory = isSensory(x), notice = isNotice(x), observation = !notice && !sensory;
  return `<article class="card ti-entry tap press" data-act="rc-open" data-id="${esc(e.id)}">
    <div class="row"><span class="grow" style="display:flex"><span class="ktag ${sensory ? 'sensory' : ''}">${esc(kindTag(e))}</span></span><span style="width:8px"></span>
      <span class="meta"><span class="a">${esc(repo.staff(e.authorId).name)}</span>${observation ? `<span class="x">· 본 사람 ${repo.viewCount(e)}명</span>` : ''}<span>·</span><span class="num">${hhmm(ms(e.createdAt))}</span></span></div>
    ${e.title ? `<div class="tt">${esc(e.title)}</div>` : ''}${e.body ? `<div class="bd" ${e.title ? '' : 'style="margin-top:8px"'}>${esc(e.body)}</div>` : ''}
    ${e.photoCount > 0 ? `<div class="row" style="gap:4px;margin-top:6px;font-size:var(--f12);color:var(--g500)">${icon('photo_outlined', 14)}사진 ${e.photoCount}장</div>` : ''}
    ${e.needsConfirm ? `<div style="margin-top:12px">${confirmBar(e)}</div>` : ''}
    ${sensory ? `<div style="margin-top:8px;padding-top:8px;border-top:1px solid var(--g100);font-size:var(--f11);line-height:1.5;color:var(--g500)"><b style="color:var(--blue);font-weight:600">본 사람 ${repo.viewCount(e)}명</b> &nbsp;·&nbsp; 케어팀 공유</div>` : ''}
  </article>`;
}

// ── 누름
Object.assign(app.acts, {
  'rc-class': (el) => selectClass(el.dataset.id),
  'rc-resident': (el) => { if (st.rid !== el.dataset.id || st.classId) { selectResident(el.dataset.id, true); renderCard(); } },
  'rc-more': () => { st.older += PAGE; renderBody(); },
  'rc-clear': () => { searchInput.value = ''; st.search = ''; renderBody(); },
  'rc-readall': () => {
    const { sel } = model();
    if (!sel) return;
    const ids = app.repo.archiveEntriesOf(sel.id).filter((e) => !app.repo.isRead(e.id, app.me)).map((e) => e.id);
    if (ids.length) mutate((r) => { const at = Date.now(); for (const id of ids) r.markRead(id, r.me, at, 'archive'); });
  },
  'rc-open': (el) => { markRead(el.dataset.id); openEntry(el.dataset.id); },
  'rc-write': () => { const { sel } = model(); if (sel) showResidentWrite(sel.id); },
  'rc-filter': () => showFilterSheet(st.kind, st.period, (k, p) => { st.kind = k; st.period = p; renderBody(); renderActionbar(); }),
  'rc-photos': (el) => openPhotoViewer(el.dataset.id),
});

// 평소 체온 줄이 좁으면 줄바꿈 대신 줄여서 한 줄에 맞춘다 (Flutter FittedBox.scaleDown 과 같다).
function fitSparkHead() {
  const box = document.querySelector('.spark-head .fitbox'), inner = box?.querySelector('.fit');
  if (!inner) return;
  inner.style.transform = '';
  const k = box.clientWidth / inner.scrollWidth;
  if (k < 1) inner.style.transform = `scale(${k})`;
}
window.addEventListener('resize', fitSparkHead);

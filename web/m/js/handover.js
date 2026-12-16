// 01 인수인계: 머리(알림 · 프로필) → 복약 가이드 → 할 일 → 최신 기록 (오늘 것만, 맨 아래 [○월 ○일 기록 보기]로 하루씩 더) + [기록하기].
import { app, mutate, markRead, residentCircle, timeText, confirmBar, deviationColor, ms, fontStep, setFontStep, FONT_STEPS } from './core.js';
import { esc, icon, renderList, haptic, toast } from './ui.js';
import { relTime, fmtC, diffWords, dayStart, displayName, iso } from './repo.js';
import { openEntry, openMedGuide, showNoticeCenter, showProfile, showWriteSheet, showPostActions } from './pages.js';
import { openQuick } from './quick.js';
import { goResidentCard } from './nav.js';
import { regmedTile } from './regmeds_ui.js';

/// 이 날 0시부터 보여 준다. null 이면 오늘. [○월 ○일 기록 보기]를 누르면 그 날로 내려간다.
let from = null;
let nextDay = null;
/// 접어 둔 날 (제목 줄만 보인다)과 지금 목록에 있는 날 (최신순).
const closed = new Set();
let openDays = [];
/// 날짜 제목을 눌렀다: 접힌 날은 펴고, 펴진 날은 접는다 (Flutter _toggleDay 와 같은 규칙).
/// 맨 아래(가장 오래된) 날이 접히면 목록에서 빼고 맨 아래 단추로 돌린다. 오늘은 접혀도 남는다.
/// 선생님이 직접 접거나 편 날. 손대지 않은 날은 기본값을 따른다:
/// 오늘은 펴져 있고, 오늘이 아닌 가장 최근 날(recentDay)은 접힌 제목 줄로 보인다.
const touched = new Set();
let recentDay = null;
const isClosed = (day) => (touched.has(day) ? closed.has(day) : day === recentDay);
function toggleDay(day) {
  const was = isClosed(day);
  touched.add(day);
  if (was) closed.delete(day); else closed.add(day);
  const today = dayStart(Date.now());
  const left = [...openDays];
  while (left.length && left.at(-1) !== today && left.at(-1) !== recentDay && isClosed(left.at(-1))) { const gone = left.pop(); closed.delete(gone); touched.delete(gone); }
  from = !left.length || left.at(-1) === today || left.at(-1) === recentDay ? null : left.at(-1);
}
function dayLabel(day, now) {
  const d = new Date(day), y = new Date(now).getFullYear();
  return `${d.getFullYear() === y ? '' : d.getFullYear() + '년 '}${d.getMonth() + 1}월 ${d.getDate()}일`;
}
let root, list, badgeEl, fab;

export function mountHandover(container) {
  root = container;
  root.innerHTML = `
    <header class="appbar fixed fz0">
      <div class="bar">
        <span class="brand">별자리노트</span><span class="sep">|</span><span class="section">인수인계</span>
        <span class="grow"></span>
        <button class="iconbtn fzbtn" data-act="font-step" aria-label="글자 크기" title="글자 크기"><span>가</span><span>가</span><span>가</span></button>
        <button class="iconbtn" data-act="notices" aria-label="알림" title="알림">${icon('notifications_rounded', 23)}<span class="badge" hidden></span></button>
        <button class="me" data-act="profile" aria-label="프로필" title="프로필">${icon('person_rounded', 20)}</button>
      </div>
    </header>
    <main class="list" aria-label="인수인계"></main>
    <div class="fab fixed"><button class="btn violet press" data-act="write">${icon('edit_outlined', 19)}<span>기록하기</span></button></div>`;
  list = root.querySelector('.list');
  badgeEl = root.querySelector('.badge');
  fab = root.querySelector('.fab');
  app.renderers.add(renderHandover);
  renderHandover();
}

export function renderHandover() {
  if (!root) return;
  const repo = app.repo, me = app.me, now = Date.now();
  const n = repo.badgeCount(me);
  badgeEl.hidden = n === 0;
  badgeEl.textContent = n > 99 ? '99+' : String(n);
  fab.hidden = app.tab !== 0 || repo.classes.length === 0;

  const { todos, history: all } = repo.handover(me, now);
  const today = dayStart(now);
  // 오늘이 아닌 가장 최근 날: 기본으로 접힌 제목 줄 하나로 보인다 (누르면 펴진다)
  const firstPast = all.find((e) => ms(e.createdAt) < today);
  recentDay = firstPast ? dayStart(ms(firstPast.createdAt)) : null;
  const start = from ?? recentDay ?? today;
  let shown = 0;
  while (shown < all.length && ms(all[shown].createdAt) >= start) shown++;
  const feed = all.slice(0, shown);
  // 다음에 열 날 = 아직 안 보인 기록 가운데 가장 최근 날 (기록이 없는 날은 건너뛴다).
  nextDay = shown < all.length ? dayStart(ms(all[shown].createdAt)) : null;
  const g = repo.medGuide;
  const body = repo.medGuideBody().trim();

  const items = [{
    key: 'guide',
    html: `<div class="card guide-tile tap press" data-act="medguide" role="button" aria-label="복약 가이드 열기">
      <span class="gi">${icon('medication_rounded', 24)}</span>
      <div class="grow"><div class="t">복약 가이드</div><div class="p ell">${esc(body ? body.split('\n')[0] : '아직 작성된 복약 가이드가 없어요')}</div>
      ${g ? `<div class="m">${esc(displayName(repo.staff(g.updatedBy)))} · ${esc(relTime(ms(g.updatedAt), now))} 고침</div>` : ''}</div>
      ${icon('chevron_right_rounded', 24)}</div>`,
  }];
  // 정기약 블록: 선생님 누구에게나 (간호 선생님 · 관리자가 아니면 내 담당 별님만, 보기만)
  const reg = regmedTile();
  if (reg) items.push(reg);
  for (const e of todos) items.push({ key: 'todo-' + e.id, html: todoRow(e, now) });
  if (all.length) items.push({ key: 'title', html: '<div class="sec-title">최신 기록</div>' });
  // 날짜별로 묶는다 (최신순). 날마다 제목 줄이 있고, 누르면 접히고 펴진다.
  const byDay = new Map();
  for (const e of feed) {
    const day = dayStart(ms(e.createdAt));
    if (!byDay.has(day)) byDay.set(day, []);
    byDay.get(day).push(e);
  }
  openDays = [...byDay.keys()];
  if (all.length && !byDay.has(today)) items.push({ key: 'today-empty', html: '<div class="empty">오늘 기록은 아직 없어요</div>' });
  for (const [day, entries] of byDay) {
    const open = !isClosed(day);
    const label = (day === today ? '오늘 · ' : '') + dayLabel(day, now);
    items.push({ key: 'day-' + day, html: `<button class="dayhead" data-act="day-toggle" data-day="${day}" aria-expanded="${open}" aria-label="${esc(label)} 기록 ${open ? '접기' : '펴기'}"><span class="t">${esc(label)}</span><span class="c">${entries.length}개</span><span class="grow"></span><span class="chev">${icon('chevron_right_rounded', 24)}</span></button>` });
    if (open) for (const e of entries) items.push({ key: 'feed-' + e.id, html: feedCard(e, now) });
  }
  if (nextDay != null) items.push({ key: 'more', html: `<button class="btn gray h48 full press" data-act="feed-more">${esc(dayLabel(nextDay, now))} 기록 보기</button>` });
  if (!todos.length && !all.length) items.push({ key: 'empty', html: '<div class="empty">아직 기록이 없어요</div>' });
  renderList(list, items);
}

function nameLink(rid, size, fontPx, lh, unreadEntry) {
  const r = app.repo.resident(rid);
  if (!r) return '';
  return `<button class="namelink" data-act="open-resident" data-rid="${esc(rid)}" ${unreadEntry ? `data-id="${esc(unreadEntry)}"` : ''} aria-label="${esc(r.name)} 별님카드 열기">${residentCircle(rid, size)}<span class="n" style="font-size:var(--f${fontPx});line-height:${lh}">${esc(r.name)}</span></button>`;
}

function feedCard(e, now) {
  const repo = app.repo, me = app.me;
  const time = relTime(ms(e.createdAt), now);
  const unread = repo.isUnread(e, me);
  const rid = e.residentId;
  const cls = e.classId ? repo.classOf(e.classId) : (rid ? repo.classOf(repo.resident(rid)?.classId) : null);
  const author = repo.staff(e.authorId);
  const more = repo.canEditEntry(e, me) ? `<button class="more" data-act="post-more" data-id="${esc(e.id)}" aria-label="글 수정 · 삭제">${icon('more_horiz_rounded', 22)}</button>` : '';
  const id = esc(e.id);

  if (e.measurementId) {
    const m = repo.measurement(e.measurementId);
    const base = m ? repo.baselineBefore(m) : null;
    const diff = m ? m.value - base.value : 0;
    const judge = !m ? '' : (m.voidedAt ? '무효' : diffWords(diff));
    const color = !m || m.voidedAt ? 'var(--g500)' : deviationColor(base.sideOf(m.value));
    return `<article class="card tap press" data-act="open-entry" data-id="${id}">
      <div class="row fz1">${cls ? `<span class="tag">${esc(cls.name)}</span>` : ''}<span style="width:6px"></span>
        ${rid ? nameLink(rid, 24, 14, 1.43, e.id) : ''}<span style="width:6px"></span>
        <span class="grow ell" style="font-size:var(--f12);line-height:1.67;color:var(--g500)">${cls ? '담임 ' + esc(repo.teacherNamesOf(cls.id)) : ''}</span>${timeText(time, unread)}</div>
      <div class="vital-box"><div class="grow row" style="align-items:baseline;overflow:hidden">
        <span class="v ${m?.voidedAt ? 'void' : ''}">${m ? fmtC(m.value) : '-'}</span><span class="j" style="color:${color}">${esc(judge)}</span></div>
        <span class="s">${base ? `평소 ${fmtC(base.value)}` : ''}</span></div>
      ${rid && m && repo.latestOf(rid)?.id === m.id ? `<div class="foot right"><button class="btn h36 violet press" style="font-size:var(--f12)" data-act="remeasure" data-rid="${esc(rid)}" data-id="${id}">${icon('thermostat_rounded', 16)}<span>재측정하기</span></button></div>` : ''}
    </article>`;
  }

  if (e.scope === 'facility' || (e.scope === 'classScope' && !cls)) {
    return `<article class="card tap press notice-all" data-act="open-entry" data-id="${id}">
      <div class="row"><span class="h">${icon('campaign_outlined', 15)}전체 공지</span>${e.pinned ? `<span style="margin-left:6px;color:var(--g400)">${icon('push_pin_rounded', 13)}</span>` : ''}
        <span class="grow"></span>${timeText(time, unread)}${more}</div>
      ${e.title ? `<div class="ti">${esc(e.title)}</div>` : ''}${e.body ? `<div class="b">${esc(e.body)}</div>` : ''}</article>`;
  }

  if (e.scope === 'classScope') {
    const who = repo.teachersOf(cls.id).has(e.authorId) ? `${author.name} 담당` : displayName(author);
    const re = new RegExp(`${cls.name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(\\s?\\d+순위)?`, 'g');
    const raw = e.body ?? '';
    let bodyHtml = '', at = 0;
    for (const m of raw.matchAll(re)) {
      bodyHtml += esc(raw.slice(at, m.index)) + `<b>${esc(m[0])}</b>`;
      at = m.index + m[0].length;
    }
    bodyHtml += esc(raw.slice(at));
    return `<article class="card tap press notice-class" data-act="open-entry" data-id="${id}">
      <div class="row fz1"><span class="tag blue">${esc(cls.name)}</span><span style="width:6px"></span>
        <span class="grow ell" style="font-size:var(--f12);line-height:1.33;color:var(--g600)">${esc(who)}</span>${timeText(time, unread)}${more}</div>
      <div class="b">${bodyHtml}</div>${e.needsConfirm ? `<div class="foot">${confirmBar(e)}</div>` : ''}</article>`;
  }

  return `<article class="card tap press" data-act="open-entry" data-id="${id}">
    <div class="row fz1">${cls ? `<span class="tag">${esc(cls.name)}</span>` : ''}<span style="width:6px"></span>
      ${rid ? nameLink(rid, 24, 14, 1.43, e.id) : ''}<span style="width:6px"></span>
      <span class="grow ell" style="font-size:var(--f12);line-height:1.67;color:var(--g500)">${cls ? '담임 ' + esc(repo.teacherNamesOf(cls.id)) : esc(author.name)}</span>${timeText(time, unread)}${more}</div>
    <div class="quote">"${esc(e.body ?? '')}"</div>
    ${e.needsConfirm ? `<div class="foot">${confirmBar(e)}</div>` : ''}</article>`;
}

function todoRow(e, now) {
  const repo = app.repo;
  const rid = e.residentId;
  const body = (e.body ?? '').replace(/\n/g, ' ').trim();
  const unread = repo.isUnread(e, app.me);
  return `<article class="card tap press" style="padding:16px" data-act="open-entry" data-id="${esc(e.id)}"><div class="row">
    <div class="grow"><div class="row fz0"><span class="tag small">${esc(e.classId ? repo.classOf(e.classId).name : '전체')}</span><span style="width:6px"></span>
      ${rid ? nameLink(rid, 24, 14, 1.43, e.id) : `<span class="n" style="font-weight:700">${esc(repo.staff(e.authorId).name)}</span>`}<span style="width:6px"></span>
      ${unread ? '<span class="dot" style="margin-right:4px"></span>' : ''}<span style="font-size:var(--f11);line-height:1.5;color:var(--g500)" class="num">${esc(relTime(ms(e.createdAt), now))}</span></div>
      <div class="ell" style="margin-top:4px;font-size:var(--f12);line-height:1.33;color:var(--g600)">${esc(body || e.task.label)}</div></div>
    <span style="width:12px"></span><button class="btn h36 tonal press" style="font-size:var(--f12);font-weight:700;padding:0 14px" data-act="todo-done" data-id="${esc(e.id)}">완료</button></div></article>`;
}

// ── 누름
Object.assign(app.acts, {
  // 글자 크기: 기본 → 크게 → 더 크게 → 기본. 다이얼처럼 폭을 재서 그리는 화면이 있어 모두 다시 그린다.
  'font-step': (el) => {
    const n = (fontStep() + 1) % FONT_STEPS.length;
    setFontStep(n);
    el.setAttribute('aria-label', `글자 크기: 지금 ${FONT_STEPS[n]}`);
    for (const r of app.renderers) r();
  },
  notices: () => showNoticeCenter(),
  profile: () => showProfile(),
  write: () => showWriteSheet(),
  medguide: () => openMedGuide(),
  'feed-more': () => { if (nextDay != null) { from = nextDay; closed.delete(nextDay); touched.add(nextDay); } renderHandover(); },
  'day-toggle': (el) => { toggleDay(Number(el.dataset.day)); renderHandover(); },
  'open-entry': (el) => {
    const id = el.dataset.id;
    markRead(id);
    openEntry(id);
  },
  'open-resident': (el) => {
    const id = el.dataset.id;
    markRead(id);
    goResidentCard(el.dataset.rid);
  },
  remeasure: (el) => {
    const id = el.dataset.id;
    markRead(id);
    openQuick(el.dataset.rid, id);
  },
  confirm: (el) => {
    const id = el.dataset.id;
    haptic();
    mutate((r) => r.confirm(id, r.me));
    toast('확인했다고 알렸어요');
  },
  'post-more': (el) => showPostActions(el.dataset.id),
  'todo-done': (el) => {
    const e = app.repo.entry(el.dataset.id);
    if (!e?.task) return;
    if (e.task.kind === 'temp' && e.residentId) {
      markRead(e.id);
      openQuick(e.residentId, e.id);
      return;
    }
    mutate((r) => {
      const i = r.state.entries.findIndex((x) => x.id === e.id);
      if (i < 0 || r.state.entries[i].task?.done) return;
      const at = Date.now();
      r.state.entries[i] = { ...r.state.entries[i], task: { ...r.state.entries[i].task, done: true, doneBy: r.me, doneAt: iso(at) } };
      r.markRead(e.id, r.me, at, 'complete');
      r.touch();
    });
    toast('할 일을 완료했어요');
  },
});

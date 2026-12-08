// 01 인수인계: 머리(알림 · 프로필) → 복약 가이드 → 할 일 → 최신 기록 (오늘 것만, 더보기 20개씩) + [기록하기].
import { app, mutate, markRead, residentCircle, timeText, confirmBar, deviationColor, ms } from './core.js';
import { esc, icon, renderList, haptic, toast } from './ui.js';
import { relTime, fmtC, diffWords, dayStart, displayName, iso } from './repo.js';
import { openEntry, openMedGuide, showNoticeCenter, showProfile, showWriteSheet, showPostActions } from './pages.js';
import { openQuick } from './quick.js';
import { goResidentCard } from './nav.js';

const PAGE = 20;
let older = 0;
let root, list, badgeEl, fab;

export function mountHandover(container) {
  root = container;
  root.innerHTML = `
    <header class="appbar fixed">
      <div class="bar">
        <span class="brand">별자리노트</span><span class="sep">|</span><span class="section">인수인계</span>
        <span class="grow"></span>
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

  const { todos, feed: all } = repo.handover(me, now);
  const today = dayStart(now);
  let todayCount = 0;
  while (todayCount < all.length && ms(all[todayCount].createdAt) >= today) todayCount++;
  const shown = Math.min(all.length, todayCount + older);
  const feed = all.slice(0, shown);
  const hidden = all.length - shown;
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
  for (const e of todos) items.push({ key: 'todo-' + e.id, html: todoRow(e, now) });
  if (all.length) items.push({ key: 'title', html: '<div class="sec-title">최신 기록</div>' });
  if (!feed.length && hidden > 0) items.push({ key: 'today-empty', html: '<div class="empty">오늘 기록은 아직 없어요</div>' });
  for (const e of feed) items.push({ key: 'feed-' + e.id, html: feedCard(e, now) });
  if (hidden > 0) items.push({ key: 'more', html: `<button class="btn gray h48 full press" data-act="feed-more">이전 기록 더보기 (${Math.min(hidden, PAGE)}개)</button>` });
  if (!todos.length && !all.length) items.push({ key: 'empty', html: '<div class="empty">아직 기록이 없어요</div>' });
  renderList(list, items);
}

function nameLink(rid, size, fontPx, lh, unreadEntry) {
  const r = app.repo.resident(rid);
  if (!r) return '';
  return `<button class="namelink" data-act="open-resident" data-rid="${esc(rid)}" ${unreadEntry ? `data-id="${esc(unreadEntry)}"` : ''} aria-label="${esc(r.name)} 별님카드 열기">${residentCircle(rid, size)}<span class="n" style="font-size:${fontPx}px;line-height:${lh}">${esc(r.name)}</span></button>`;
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
      <div class="row">${cls ? `<span class="tag">${esc(cls.name)}</span>` : ''}<span style="width:8px"></span>
        <span class="grow" style="display:flex">${rid ? nameLink(rid, 28, 16, 1.5, e.id) : ''}</span>${timeText(time, unread)}</div>
      <div class="vital-box"><div class="grow row" style="align-items:baseline;overflow:hidden">
        <span class="v ${m?.voidedAt ? 'void' : ''}">${m ? fmtC(m.value) : '-'}</span><span class="j" style="color:${color}">${esc(judge)}</span></div>
        <span class="s">${base ? `평소 ${fmtC(base.value)}` : ''}</span></div>
      ${rid ? `<div class="foot right"><button class="btn h36 violet press" style="font-size:12px" data-act="remeasure" data-rid="${esc(rid)}" data-id="${id}">${icon('thermostat_rounded', 16)}<span>재측정하기</span></button></div>` : ''}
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
      <div class="row"><span class="tag blue">${esc(cls.name)}</span><span style="width:6px"></span>
        <span class="grow ell" style="font-size:12px;line-height:1.33;color:var(--g600)">${esc(who)}</span>${timeText(time, unread)}${more}</div>
      <div class="b">${bodyHtml}</div>${e.needsConfirm ? `<div class="foot">${confirmBar(e)}</div>` : ''}</article>`;
  }

  return `<article class="card tap press" data-act="open-entry" data-id="${id}">
    <div class="row">${cls ? `<span class="tag">${esc(cls.name)}</span>` : ''}<span style="width:6px"></span>
      ${rid ? nameLink(rid, 24, 14, 1.43, e.id) : ''}<span style="width:6px"></span>
      <span class="grow ell" style="font-size:12px;line-height:1.33;color:var(--g500)">${esc(author.name)}</span>${timeText(time, unread)}${more}</div>
    <div class="quote">"${esc(e.body ?? '')}"</div>
    ${e.needsConfirm ? `<div class="foot">${confirmBar(e)}</div>` : ''}</article>`;
}

function todoRow(e, now) {
  const repo = app.repo;
  const rid = e.residentId;
  const body = (e.body ?? '').replace(/\n/g, ' ').trim();
  const unread = repo.isUnread(e, app.me);
  return `<article class="card tap press" style="padding:16px" data-act="open-entry" data-id="${esc(e.id)}"><div class="row">
    <div class="grow"><div class="row"><span class="tag small">${esc(e.classId ? repo.classOf(e.classId).name : '전체')}</span><span style="width:6px"></span>
      ${rid ? nameLink(rid, 24, 14, 1.43, e.id) : `<span class="n" style="font-weight:700">${esc(repo.staff(e.authorId).name)}</span>`}<span style="width:6px"></span>
      ${unread ? '<span class="dot" style="margin-right:4px"></span>' : ''}<span style="font-size:11px;line-height:1.5;color:var(--g500)" class="num">${esc(relTime(ms(e.createdAt), now))}</span></div>
      <div class="ell" style="margin-top:4px;font-size:12px;line-height:1.33;color:var(--g600)">${esc(body || e.task.label)}</div></div>
    <span style="width:12px"></span><button class="btn h36 tonal press" style="font-size:12px;font-weight:700;padding:0 14px" data-act="todo-done" data-id="${esc(e.id)}">완료</button></div></article>`;
}

// ── 누름
Object.assign(app.acts, {
  notices: () => showNoticeCenter(),
  profile: () => showProfile(),
  write: () => showWriteSheet(),
  medguide: () => openMedGuide(),
  'feed-more': () => { older += PAGE; renderHandover(); },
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

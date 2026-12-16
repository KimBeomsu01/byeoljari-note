// 앱 전체가 같이 쓰는 것: 저장소(store) · 지금 사용자 · 누름 동작(data-act) · 작은 카드 부품.
import { esc, icon } from './ui.js';
import { shortName, ms } from './repo.js';

/// 화면에 보여 주는 버전 (프로필). Flutter lib/app.dart 의 appVersion, pubspec.yaml 의 version 과 같이 올린다.
export const APP_VERSION = '2.00';

/// 글자 크기 단계 (0 기본 · 1 크게 · 2 더 크게). 기기에 기억한다. 표는 app.css 의 --f* 변수.
const FZ_KEY = 'byeoljari_fz';
export const FONT_STEPS = ['기본', '크게', '더 크게'];
export function fontStep() { return Number(document.documentElement.dataset.fz) || 0; }
export function setFontStep(n) {
  document.documentElement.dataset.fz = String(n);
  try { localStorage.setItem(FZ_KEY, String(n)); } catch { /* 기억 못 해도 이번에는 그대로 쓴다 */ }
}
{
  let saved = 0;
  try { saved = Number(localStorage.getItem(FZ_KEY)) || 0; } catch { /* */ }
  document.documentElement.dataset.fz = String(saved >= 0 && saved < FONT_STEPS.length ? saved : 0);
}

export const app = {
  store: null,
  get repo() { return this.store.repo; },
  get me() { return this.store.repo.me; },
  /// 자료가 바뀌면 다시 그릴 것들.
  renderers: new Set(),
  /// data-act 이름 → (el, event) => void
  acts: {},
  /// 탭: 0 인수인계 · 1 별님카드
  tab: 0,
};

export function rerender() {
  for (const r of app.renderers) r();
}

/// 자료 바꾸기 (저장 예약 + 다시 그리기). op는 다시 돌려도 되게 (다른 화면과 겹치면 최신 상태에 다시 얹는다).
export const mutate = (op) => app.store.mutate(op);

/// 읽음 표시 (이미 읽었으면 저장하지 않는다).
export function markRead(entryId, source = 'feed') {
  if (!entryId || app.repo.isRead(entryId, app.me)) return;
  mutate((r) => r.markRead(entryId, r.me, Date.now(), source));
}

// 누름은 문서 하나에서 받는다 (data-act). 안쪽 단추가 먼저.
document.addEventListener('click', (e) => {
  const el = e.target.closest('[data-act]');
  if (!el || el.disabled) return;
  const f = app.acts[el.dataset.act];
  if (!f) return;
  e.preventDefault();
  f(el, e);
});

// ── 작은 부품

/// 동그란 별님 얼굴: 사진이 있으면 사진, 없으면 이름 두 글자.
export function residentCircle(rid, size) {
  const r = app.repo.resident(rid);
  if (!r) return '';
  const p = app.repo.profilePhotoOf(rid);
  const inner = p ? `<img src="${esc(photoUrl(p.url))}" alt="" loading="lazy" decoding="async">` : esc(shortName(r.name));
  return `<span class="circle" style="width:${size}px;height:${size}px;font-size:${(size * 0.36).toFixed(2)}px">${inner}</span>`;
}

/// 사진 주소 (/api/photo/..)는 이 웹 기준으로.
export function photoUrl(url) {
  if (!url) return '';
  if (url.startsWith('/')) return new URL('..' + url, document.baseURI).href;
  return url;
}

export const timeText = (text, unread) =>
  `<span class="time">${unread ? '<span class="dot" aria-label="미확인"></span>' : ''}${esc(text)}</span>`;

/// "확인해 주세요" 글의 아래 줄: 안 누른 사람 이름 + [확인했어요] (쓴 사람에게는 버튼 없음, 확인할 사람에게 노란 느낌표).
export function confirmBar(e) {
  const repo = app.repo, me = app.me;
  const targets = repo.confirmTargets(e);
  const confirmed = repo.isConfirmed(e.id, me);
  const waiting = [...targets].filter((t) => !repo.isConfirmed(e.id, t)).map((t) => repo.staff(t).name);
  const status = waiting.length ? `${waiting.join(' · ')} 확인 전` : '모두 확인했어요';
  const isTarget = targets.has(me) && !confirmed;
  let btn = '';
  // 쓴 사람과 간호 선생님에게는 [확인했어요]가 없다
  if (e.authorId !== me && repo.isHomeroomRole(me)) {
    btn = confirmed
      ? `<span class="btn h36 sm" style="margin-left:4px;color:var(--g500);background:var(--g100)">${icon('check_rounded', 15)}<span>확인함</span></span>`
      : `<span class="mark-wrap"><button class="btn h36 violet press" style="font-size:var(--f12);padding:0 16px" data-act="confirm" data-id="${esc(e.id)}">${icon('check_rounded', 16)}<span>확인했어요</span></button>${isTarget ? '<span class="mark" aria-label="확인 필요">!</span>' : ''}</span>`;
  }
  return `<div class="confirm">${icon('fact_check_outlined', 16, 'amber')}<span class="st">${esc(status)}</span>${btn}</div>`;
}

/// '평소보다 +0.6° 높아요'의 색: 평소 95% 범위 밖이면 빨강/파랑, 안이면 회색.
export const deviationColor = (side) => side > 0 ? 'var(--red)' : side < 0 ? 'var(--blue)' : 'var(--g600)';

export { ms };

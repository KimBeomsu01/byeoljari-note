// 정기약 화면: 인수인계 블록 → 목록 → 처방전 올리기 (찍기 · 확인 · 읽기 · 별님 고르기) → 상세(고치기).
// 간호 선생님 · 관리자는 모든 별님을 보고 고친다. 다른 선생님은 내 담당 별님만, 보기만 한다 (서버가 canEdit 으로 알려 준다).
// 자료와 규칙은 regmeds.js (Flutter lib/features/regmeds 와 같다). 여기는 화면만.
import { app, rerender, residentCircle, photoUrl } from './core.js';
import { esc, icon, sheet, dialog, customDialog, page, toast, haptic, pushLayer } from './ui.js';
import { request, ApiError } from './store.js';
import {
  RegStore, ymd, isYmd, addDays, daysBetween, monthDay, monthDayWeek, dotDate, slashDate,
  cleanDays, toneOf, leftWords, leftShort, matchResident, birthMismatch, MAX_DAYS,
} from './regmeds.js';

const API = new URL('../api/', document.baseURI).href;

// 이 앱의 아이콘 묶음(icons.js)에 없는 것만 여기 둔다 (Material Icons, Apache License 2.0).
const RX_ICONS = {
  event_available: 'M16.53 11.06L15.47 10l-4.88 4.88-2.12-2.12-1.06 1.06L10.59 17l5.94-5.94zM19 3h-1V1h-2v2H8V1H6v2H5c-1.11 0-1.99.9-1.99 2L3 19c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 16H5V8h14v11z',
  calendar_today: 'M20 3h-1V1h-2v2H7V1H5v2H4c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 18H4V8h16v13z',
  star: 'M12 17.27L18.18 21l-1.64-7.03L22 9.24l-7.19-.61L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21z',
  star_border: 'M22 9.24l-7.19-.62L12 2 9.19 8.62 2 9.24l5.46 4.73L5.82 21 12 17.27 18.18 21l-1.63-7.03L22 9.24zM12 15.4l-3.76 2.27 1-4.28-3.32-2.88 4.38-.38L12 6.1l1.71 4.04 4.38.38-3.32 2.88 1 4.28L12 15.4z',
};
const rxIcon = (name, size) => `<svg class="ico" width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true"><path d="${RX_ICONS[name]}"/></svg>`;

// ── 누가 · 자료

/// 정기약은 로그인한 선생님 누구에게나 보인다 (고칠 수 있는지는 canEdit()).
const signedIn = () => !!app.store?.repo;

// 로그인한 사람마다 한 번 불러온다 (인수인계 화면을 기다리게 하지 않는다: 오면 다시 그린다).
let store = null, storeFor = null;
function regStore() {
  if (!store || storeFor !== app.me) {
    store = new RegStore({ request, onChange: () => { if (app.store?.repo) rerender(); } });
    storeFor = app.me;
    store.load();
  }
  return store;
}
/// 고칠 수 있다 (간호 선생님 · 관리자). 서버에서 받아 오기 전에는 모르므로 못 고치는 것으로 친다
/// (보기만 하는 선생님에게 고치는 단추가 잠깐이라도 보이지 않게).
const canEdit = () => !!store && storeFor === app.me && store.loaded && store.canEdit === true;
/// 이 사람에게 보이는 별님: 고칠 수 있으면 모두, 보기만 하면 내 담당 반의 별님만.
function visibleResidents() {
  const repo = app.repo;
  if (canEdit()) return repo.residents;
  const mine = repo.myClasses(repo.me);
  return repo.residents.filter((r) => mine.has(r.classId));
}
const residentIds = () => visibleResidents().map((r) => r.id);
const className = (r) => app.repo.classOf(r.classId).name;
const tag = (left, { short = false, cls = '' } = {}) => `<span class="rx-tag ${toneOf(left)} ${cls}">${esc(short ? leftShort(left) : leftWords(left))}</span>`;

// ── 인수인계 블록 (복약 가이드 바로 아래). 로그인 전이면 null (서버도 부르지 않는다).
// 보기만 하는 선생님은 내 담당 별님만 센다.
export function regmedTile() {
  if (!signedIn()) return null;
  const st = regStore();
  let pill = '', preview, meta = '';
  if (!st.loaded) {
    preview = st.loadError ?? '불러오는 중…';
  } else {
    const urgent = st.rows(residentIds()).filter((r) => r.urgent);
    if (urgent.length) {
      const two = urgent.slice(0, 2);
      pill = `<span class="rx-pill">${urgent.length}명</span>`;
      preview = two.map((r) => `${app.repo.resident(r.residentId)?.name ?? ''} ${leftShort(r.refLeft)}`).join(' · ') + (two.at(-1).refLeft > 0 ? ' 남음' : '');
      meta = '2주 안에 약이 떨어져요';
    } else {
      preview = '2주 안에 떨어지는 약이 없어요';
    }
  }
  return {
    key: 'regmeds',
    html: `<div class="card guide-tile tap press" data-act="regmeds" role="button" aria-label="정기약 열기">
      <span class="gi rx-gi">${rxIcon('event_available', 24)}</span>
      <div class="grow"><div class="t rx-t"><span>정기약</span>${pill}</div><div class="p ell">${esc(preview)}</div>
      ${meta ? `<div class="m">${esc(meta)}</div>` : ''}</div>
      ${icon('chevron_right_rounded', 24)}</div>`,
  };
}

Object.assign(app.acts, { regmeds: () => openRegmeds() });

// ── 목록
/// "여유 있어요" 묶음을 접어 두었는지 (화면을 다시 열어도 기억)
let restFolded = false;

export function openRegmeds() {
  if (!signedIn()) return;
  const st = regStore();
  // 열 때마다 새로 받는다 (PC · 다른 휴대폰에서 고친 것)
  if (!st.loading) st.load();
  const p = page('정기약', {
    render: (pg) => {
      const repo = app.repo, today = st.today();
      let body;
      if (!st.loaded) {
        body = st.loadError
          ? `<div class="card" style="margin-top:16px;font-size:var(--f14);line-height:1.6;color:var(--g600)">${esc(st.loadError)}<button class="btn gray h48 full press" style="margin-top:14px" data-rx="reload">다시 불러오기</button></div>`
          : '<div style="padding:48px 0"><div class="spin"></div></div>';
      } else {
        const rows = st.rows(residentIds(), today);
        const urgent = rows.filter((r) => r.urgent), rest = rows.filter((r) => !r.urgent);
        // 오늘 약을 모두 완료한 별님: 바로 사라지지 않고 오늘 하루 맨 아래에 남는다
        const allDone = st.allDoneIds(residentIds(), today);
        const doneRow = (id) => `<button class="rx-row fz1" data-rx="open" data-rid="${esc(id)}"><span class="who"><span class="n">${esc(repo.resident(id)?.name ?? '')}</span></span>
            <span class="d">완료 ${st.doneOf(id).length}개</span></button>`;
        const row = (r) => {
          const res = repo.resident(r.residentId);
          const plan = r.plan && isYmd(r.plan.date)
            ? (r.plan.date < today ? `<span class="pl old ell">${esc(slashDate(r.plan.date))} 예약 지남</span>`
              : `<span class="pl ell">${esc(slashDate(r.plan.date))}${r.plan.hospital ? ' ' + esc(r.plan.hospital) : ''} 예약</span>`) : '';
          return `<button class="rx-row fz1" data-rx="open" data-rid="${esc(r.residentId)}"><span class="who"><span class="n">${esc(res?.name ?? '')}</span>${plan}</span>
            <span class="d num">${esc(monthDay(r.refDue))}</span>${tag(r.refLeft, { short: true, cls: 'w num' })}</button>`;
        };
        body = (!rows.length && !allDone.length ? `<div class="card" style="margin-top:16px;font-size:var(--f14);line-height:1.6;color:var(--g500);white-space:pre-line">${canEdit() ? '아직 정기약이 없어요.\n위의 [처방전 올리기]로 처방전을 찍어 올려 주세요.' : '내 담당 별님의 정기약이 아직 없어요.'}</div>` : '')
          + (urgent.length ? `<div class="rx-h urgent"><i></i><span>2주 안에 떨어져요 ${urgent.length}명</span></div><div class="rx-list">${urgent.map(row).join('')}</div>` : '')
          + (rest.length ? `<button class="rx-h" data-rx="fold" aria-expanded="${!restFolded}" aria-label="여유 있어요 ${rest.length}명 ${restFolded ? '펴기' : '접기'}"><i></i><span>여유 있어요 ${rest.length}명</span><span class="chev">${icon('chevron_right_rounded', 22)}</span></button>
            ${restFolded ? '' : `<div class="rx-list">${rest.map(row).join('')}</div>`}` : '')
          + (allDone.length ? `<div class="rx-h done"><i></i><span>모두 완료했어요 ${allDone.length}명</span></div><div class="rx-list">${allDone.map(doneRow).join('')}</div>` : '');
      }
      // [처방전 올리기]는 고칠 수 있는 사람에게만 (서버에서 받아 온 뒤에 안다)
      pg.content.innerHTML = `${canEdit() ? `<button class="btn tonal h52 full press" data-rx="upload">${icon('photo_camera_outlined', 18)}<span>처방전 올리기</span></button>` : ''}${body}`;
    },
  });
  p.el.addEventListener('click', (e) => {
    const b = e.target.closest('[data-rx]');
    if (!b) return;
    const act = b.dataset.rx;
    if (act === 'upload') startUpload();
    else if (act === 'reload') { st.load(); p.refresh(); }
    else if (act === 'fold') { restFolded = !restFolded; p.refresh(); }
    else if (act === 'open') openDetail(b.dataset.rid);
  });
}

// ── 처방전 올리기

/// 카메라로 찍기 · 사진에서 고르기
function pickSource() {
  return new Promise((resolve) => {
    let chosen = null;
    sheet(`<div style="padding:0 20px 20px"><div class="sheet-title">처방전 올리기</div>
      <div class="rx-src fz1"><button class="press cam" data-s="camera">${icon('photo_camera_outlined', 32)}<span>카메라로 찍기</span></button>
        <button class="press" data-s="gallery">${icon('image_outlined', 32)}<span>사진에서 고르기</span></button></div>
      <button class="btn gray h52 full press" style="margin-top:16px" data-s="">취소</button></div>`, {
      onClose: () => resolve(chosen),
      bind: (s) => s.el.addEventListener('click', (e) => { const b = e.target.closest('[data-s]'); if (b) { chosen = b.dataset.s || null; s.close(); } }),
    });
  });
}

/// 휴대폰의 카메라(capture) 또는 사진첩을 연다. 고른 파일, 그만두면 null.
function pickImage(camera) {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/*';
    if (camera) input.setAttribute('capture', 'environment');
    input.style.display = 'none';
    document.body.append(input);
    input.addEventListener('change', () => { resolve(input.files?.[0] ?? null); input.remove(); });
    input.addEventListener('cancel', () => { resolve(null); input.remove(); });
    input.click();
  });
}

/// 올리기 전에 줄인다: 긴 쪽 2000px JPEG (5MB를 넘지 않게). 사진의 방향(세로로 찍은 것)을 지킨다.
async function shrinkForRead(file) {
  let src, w, h, release = () => {};
  try {
    if (typeof createImageBitmap !== 'function') throw new Error('없음');
    const bmp = await createImageBitmap(file, { imageOrientation: 'from-image' });
    src = bmp; w = bmp.width; h = bmp.height; release = () => bmp.close?.();
  } catch {
    // 옛 브라우저: <img>로 읽는다 (요즘 브라우저는 여기서도 방향을 맞춰 그린다)
    const url = URL.createObjectURL(file);
    try {
      src = await new Promise((resolve, reject) => {
        const img = new Image();
        img.onload = () => resolve(img);
        img.onerror = () => reject(new Error('이미지를 읽지 못했어요.'));
        img.src = url;
      });
    } finally { setTimeout(() => URL.revokeObjectURL(url), 1000); }
    w = src.naturalWidth; h = src.naturalHeight;
  }
  try {
    if (!w || !h) throw new Error('이미지를 읽지 못했어요.');
    let side = 2000, quality = 0.85, blob = null;
    for (let i = 0; i < 4; i++) {
      const scale = Math.min(1, side / Math.max(w, h));
      const canvas = document.createElement('canvas');
      canvas.width = Math.max(1, Math.round(w * scale));
      canvas.height = Math.max(1, Math.round(h * scale));
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#fff';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.drawImage(src, 0, 0, canvas.width, canvas.height);
      blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', quality));
      if (!blob) throw new Error('사진을 줄이지 못했어요.');
      if (blob.size <= 4.5 * 1024 * 1024) break;
      side = Math.round(side * 0.8);
      quality = 0.75;
    }
    if (blob.size > 5 * 1024 * 1024) throw new Error('사진이 너무 커요.');
    return blob;
  } finally { release(); }
}

/// 처방전 사진을 올리고 읽은 값을 받는다 (store.js uploadFile 과 같은 방식, 다만 1분쯤 걸릴 수 있어 오래 기다린다).
async function readPrescription(blob) {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), 120000);
  try {
    let res;
    try {
      res = await fetch(API + 'regmeds/read', {
        method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': blob.type || 'image/jpeg' }, body: blob, cache: 'no-store', signal: ctl.signal,
      });
    } catch {
      throw new ApiError(0, ctl.signal.aborted ? '처방전을 읽는 데 너무 오래 걸려요. 다시 해 주세요.' : '서버에 연결하지 못했어요.');
    }
    const json = await res.json().catch(() => ({}));
    if (!res.ok) throw new ApiError(res.status, json.error ?? '처방전을 올리지 못했어요. 다시 해 주세요.');
    return json;
  } finally { clearTimeout(timer); }
}

async function startUpload() {
  if (!canEdit()) return;
  const src = await pickSource();
  if (src) capture(src);
}

/// 찍기(고르기) → [잘 찍혔나요?]
async function capture(src) {
  const file = await pickImage(src === 'camera');
  if (!file) return;
  let blob;
  try {
    blob = await shrinkForRead(file);
  } catch {
    toast('사진을 읽지 못했어요. 다시 해 주세요.', { error: true });
    return;
  }
  openPreview(blob, src);
}

/// 잘 찍혔나요? [다시 하기] [확인 · 올리기] → 처방전을 읽고 있어요
function openPreview(blob, src) {
  const url = URL.createObjectURL(blob);
  let busy = false, gone = false;
  const p = page('잘 찍혔나요?', {
    render: (pg) => {
      // 자료가 바뀌어 다시 그리라고 해도 그대로 둔다 (읽는 중인 화면이 깜빡이지 않게)
      if (pg.content.firstChild) return;
      pg.content.classList.add('rx-prev');
      pg.content.innerHTML = `<div class="shot"><img src="${esc(url)}" alt="찍은 처방전">
          <div class="rx-busy" role="status" hidden><div class="spin"></div><div class="t">처방전을 읽고 있어요</div><div class="s">1분쯤 걸릴 수 있어요. 화면을 닫지 말고 기다려 주세요.</div></div></div>
        <p class="hint">글자가 흐리거나 잘렸으면 다시 찍어 주세요.</p>
        <div class="acts fz1"><button class="btn h52 press again" data-rx="again">다시 하기</button><button class="btn violet h52 press" style="flex:2" data-rx="ok">확인 · 올리기</button></div>`;
    },
    onClose: () => { gone = true; setTimeout(() => URL.revokeObjectURL(url), 400); },
  });
  const setBusy = (on) => {
    busy = on;
    p.content.querySelector('.rx-busy').hidden = !on;
    p.content.querySelector('.hint').style.visibility = on ? 'hidden' : '';
    for (const b of p.content.querySelectorAll('.acts .btn')) b.disabled = on;
    p.setTitle(on ? '처방전 읽는 중' : '잘 찍혔나요?');
  };
  p.el.addEventListener('click', async (e) => {
    const b = e.target.closest('[data-rx]');
    if (!b || busy) return;
    if (b.dataset.rx === 'again') {
      p.close();
      capture(src);
      return;
    }
    if (b.dataset.rx !== 'ok') return;
    setBusy(true);
    let read;
    try {
      read = await readPrescription(blob);
    } catch (err) {
      if (gone) return;
      setBusy(false);
      toast(err.message || '처방전을 올리지 못했어요. 다시 해 주세요.', { error: true });
      return;
    }
    // 기다리다 화면을 닫았다: 올리기를 그만둔 것으로 본다
    if (gone) return;
    p.close();
    afterRead(read);
  });
}

/// 읽은 값으로 별님을 찾고 (필요하면 고르게 하고) 저장한 뒤 확인 창을 띄운다.
async function afterRead(read) {
  const st = regStore(), repo = app.repo, today = st.today();
  const all = repo.residents;
  let rid, issued, drugs;
  if (read.ai !== true) {
    // AI가 읽지 못했다: 까닭을 보여 주고, 별님을 고른 뒤 직접 적게 한다
    await dialog({ title: '처방전을 읽지 못했어요', body: read.error || '직접 적어 주세요.', actions: [{ label: '확인', value: true, primary: true }] });
    rid = await pickResident({ title: '별님을 골라 주세요', sub: '누구의 처방전인지 골라 주세요.', list: all });
    issued = today;
    drugs = [];
  } else {
    const name = String(read.name ?? '').trim(), birth6 = String(read.birth6 ?? '');
    const m = matchResident(all, name, birth6);
    const birth = /^\d{6}$/.test(birth6) ? `${birth6.slice(0, 2)}.${birth6.slice(2, 4)}.${birth6.slice(4)}생` : '';
    if (m.match) rid = m.match.id;
    else if (m.candidates === all && name) {
      // 이름은 읽었는데 그 이름의 별님이 없다: 고르게 하지 않고, 등록되어 있지 않다고 알린다
      await dialog({ title: `${name} 님은 별님으로 등록되어 있지 않아요`, body: '별님 등록은 PC 관리자 페이지에서 할 수 있어요. 등록한 뒤 처방전을 다시 올려 주세요.', actions: [{ label: '확인', value: true, primary: true }] });
      return;
    } else if (m.candidates === all) rid = await pickResident({ title: '별님을 골라 주세요', sub: name ? `처방전 이름: ${name}${birth ? ' · ' + birth : ''}` : '처방전에서 이름을 읽지 못했어요.', list: all });
    else rid = await pickResident({ title: m.sameNameAndBirth ? '이름과 생년월일이 같은 별님이 있어요' : '이름이 같은 별님이 있어요', sub: [name, birth].filter(Boolean).join(' · '), list: m.candidates });
    issued = isYmd(read.issued) ? read.issued : today;
    drugs = (Array.isArray(read.drugs) ? read.drugs : []).filter((d) => d && typeof d === 'object')
      .map((d) => ({ name: String(d.name ?? '').trim(), days: cleanDays(d.days) }));
  }
  const r = rid ? repo.resident(rid) : null;
  if (!r) { toast('처방전 올리기를 그만뒀어요'); return; }
  if (st.hasDoc(rid, issued)) {
    const ok = await dialog({ title: '이미 올린 처방전이에요. 그래도 올릴까요?', actions: [{ label: '취소', value: false }, { label: '올리기', value: true, primary: true }] });
    if (!ok) return;
  }
  const { doc, error } = await st.applyPrescription({ residentId: rid, issuedOn: issued, photoUrl: read.photoUrl ?? null, drugs, by: app.me, residentName: r.name });
  if (!doc) { toast(error || '저장하지 못했어요. 다시 해 주세요.', { error: true }); return; }
  haptic();
  // 생년월일이 다르면 알리기만 한다 (약은 이미 등록했다)
  const wrongBirth = read.ai === true ? birthMismatch(r, read.birth6) : null;
  if (wrongBirth) await dialog({ title: '약은 등록했어요. 생년월일이 달라요', body: wrongBirth, actions: [{ label: '확인', value: true, primary: true }] });
  if (read.ai !== true || !drugs.length) {
    // 읽은 약이 없다: 빈 줄 하나를 열어 바로 적게 한다
    toast('처방전을 올렸어요. 약을 적어 주세요');
    openDetail(rid, { addEmpty: true });
    return;
  }
  const fix = await confirmUploaded(r, issued, drugs);
  if (fix) openDetail(rid);
}

/// 별님 고르기 (이름 · 생년월일이 같은 별님이 여럿이거나, 이름이 맞는 별님이 없을 때). 고른 별님 id, 그만두면 null.
function pickResident({ title, sub, list }) {
  let chosen = null;
  return customDialog(`
    <div style="font-size:var(--f18);line-height:1.4;font-weight:700">${esc(title)}</div>
    ${sub ? `<div style="margin-top:6px;font-size:var(--f13);line-height:1.5;color:var(--g700)">${esc(sub)}</div>` : ''}
    <div class="rx-pick fz1">${list.map((r) => {
      const since = /^\d{4}-\d\d-\d\d/.test(String(r.admittedAt ?? '')) ? ` · ${dotDate(String(r.admittedAt).slice(0, 10))} 입소` : '';
      return `<button class="rx-cand" data-rid="${esc(r.id)}" aria-pressed="false">${residentCircle(r.id, 44)}
        <span class="grow col"><span class="n ell">${esc(r.name)}</span><span class="s ell">${esc(className(r))}${esc(since)}</span></span><span class="ck">${icon('check_rounded', 20)}</span></button>`;
    }).join('')}</div>
    <div class="row" style="margin-top:18px;gap:10px"><button class="btn gray h52 press" style="flex:1" data-x>취소</button><button class="btn violet h52 press" style="flex:2" data-ok disabled>확인</button></div>`,
  (el, close) => {
    el.addEventListener('click', (e) => {
      const c = e.target.closest('[data-rid]');
      if (c) {
        chosen = c.dataset.rid;
        for (const x of el.querySelectorAll('.rx-cand')) x.setAttribute('aria-pressed', String(x === c));
        el.querySelector('[data-ok]').disabled = false;
        return;
      }
      if (e.target.closest('[data-x]')) return close(null);
      if (e.target.closest('[data-ok]') && chosen) close(chosen);
    });
  });
}

/// 올린 뒤 확인: "○월 ○일에 28 · 30일치 받아 왔어요". [고치기]를 누르면 true.
function confirmUploaded(r, issued, drugs) {
  const days = [...new Set(drugs.map((d) => d.days))].sort((a, b) => a - b);
  const lastDue = addDays(issued, Math.max(...days));
  return customDialog(`
    <div class="row" style="gap:12px">${residentCircle(r.id, 48)}<div class="grow"><div class="ell" style="font-size:var(--f18);line-height:1.4;font-weight:700">${esc(r.name)} 별님</div>
      <div class="ell" style="font-size:var(--f13);line-height:1.5;color:var(--g700)">${esc(className(r))}</div></div></div>
    <div style="margin-top:18px;font-size:var(--f20);line-height:1.45;font-weight:700;letter-spacing:-0.5px">${esc(monthDay(issued))}에 <span style="color:var(--blue)">${esc(days.join(' · '))}일치</span> 받아 왔어요</div>
    <div class="rx-sum" style="margin-top:18px"><span class="k">가장 늦게 떨어지는 날</span><span class="v">${esc(monthDayWeek(lastDue))}</span></div>
    <div class="row fz1" style="margin-top:18px;gap:10px"><button class="btn gray h52 press" style="flex:1;padding:0 8px" data-fix>고치기</button><button class="btn violet h52 press" style="flex:2" data-ok>확인</button></div>`,
  (el, close) => {
    el.querySelector('[data-fix]').addEventListener('click', () => close(true));
    el.querySelector('[data-ok]').addEventListener('click', () => close(false));
  });
}

// ── 처방전 사진 보기 (프로필 사진과 같은 검은 화면). 사진을 누르면 크게 · 다시 누르면 맞춤.
function openRxPhoto(url, title) {
  const el = document.createElement('div');
  el.className = 'viewer rx-view';
  el.innerHTML = `<div class="pages"><div class="pg"><img src="${esc(photoUrl(url))}" alt="처방전 사진"></div></div>
    <div class="shade top"><button class="iconbtn" style="color:#fff;width:48px;height:48px" data-x aria-label="닫기">${icon('close_rounded', 26)}</button>
      <div class="grow ell" style="font-size:var(--f16);font-weight:700">${esc(title)}</div></div>`;
  document.body.append(el);
  let closed = false;
  const remove = () => {
    if (closed) return;
    closed = true;
    el.classList.remove('in');
    setTimeout(() => el.remove(), 260);
  };
  const back = pushLayer(remove);
  el.addEventListener('click', (e) => {
    if (e.target.closest('[data-x]')) { back(); remove(); return; }
    if (e.target.closest('img')) el.classList.toggle('zoom');
  });
  requestAnimationFrame(() => el.classList.add('in'));
}

// ── 상세 (고치기): 약 줄을 그 자리에서 고친다. [저장] 단추는 없고, 뒤로 가면 저장된다. 완료 · 돌려보내기는 바로 저장된다.
// 보기만 하는 선생님(ro)에게는 같은 자리에 글자로만 보여 준다: 고치는 칸 · 단추가 없다.
function openDetail(rid, { addEmpty = false } = {}) {
  const st = regStore();
  const r = app.repo.resident(rid);
  if (!r) return;
  const ro = !canEdit();
  // 보기만 하는 선생님은 내 담당 별님만
  if (ro && !visibleResidents().some((x) => x.id === rid)) return;
  if (ro) addEmpty = false;
  // 보기만 할 때 고치는 칸 대신 쓰는 글자 (같은 자리, 긴 이름은 줄을 바꾼다)
  const RO_TEXT = 'flex:1 1 0;min-width:0;font-size:var(--f14);line-height:1.5;color:var(--g900);overflow-wrap:anywhere';
  const RO_NAME = 'height:auto;min-height:44px;padding:10px 12px;display:flex;align-items:center;line-height:1.4;overflow-wrap:anywhere';
  const who = { residentName: r.name };
  /// 고치는 중인 값 (저장 전): items [{id, name, days, important, receivedOn, docId, isNew}], docs [{id, issuedOn, hospital, photoUrl}], plan {date, hospital}
  let d = null;
  let saving = false, closed = false, dropGuard = null;

  const build = () => {
    const plan = st.plans[rid];
    d = {
      items: st.activeOf(rid).map((x) => ({ id: x.id, name: x.name ?? '', days: cleanDays(x.days), important: x.important === true, receivedOn: x.receivedOn, docId: x.docId ?? null, isNew: false })),
      docs: st.docsOf(rid).map((x) => ({ id: x.id, issuedOn: x.issuedOn, hospital: x.hospital ?? '', photoUrl: x.photoUrl ?? null })),
      plan: { date: plan?.date ?? '', hospital: plan?.hospital ?? '' },
    };
  };
  const addLine = () => {
    const x = st.newManualItem(rid, { by: app.me });
    const line = { id: x.id, name: '', days: 0, important: false, receivedOn: x.receivedOn, docId: null, isNew: true, createdBy: x.createdBy, createdAt: x.createdAt };
    d.items.push(line);
    return line;
  };
  /// 아무것도 안 적은 새 줄은 없는 것으로 친다 (저장하지 않는다)
  const blank = (x) => x.isNew && !x.name.trim() && !x.days;
  const sortedDocs = () => [...d.docs].sort((a, b) => (a.issuedOn < b.issuedOn ? 1 : a.issuedOn > b.issuedOn ? -1 : 0));
  const latestDoc = () => sortedDocs()[0] ?? null;

  /// 저장하지 않은 고침이 있는지 (서버 자료와 견준다)
  const dirty = () => {
    if (!d || ro) return false;
    for (const x of d.items) {
      if (x.isNew) { if (!blank(x)) return true; continue; }
      const s = st.item(x.id);
      if (!s) continue;
      if ((s.name ?? '') !== x.name.trim() || cleanDays(s.days) !== x.days || (s.important === true) !== x.important || s.receivedOn !== x.receivedOn) return true;
    }
    for (const x of d.docs) {
      const s = st.docs.find((y) => y.id === x.id);
      if (s && (s.issuedOn !== x.issuedOn || (s.hospital ?? '') !== x.hospital.trim())) return true;
    }
    const plan = st.plans[rid];
    return d.plan.date !== (plan?.date ?? '') || d.plan.hospital.trim() !== (plan?.hospital ?? '');
  };

  // 묶음: 처방전마다 (새것부터) → 직접 추가한 약 (받은 날마다)
  const groups = () => {
    const out = [];
    const docs = sortedDocs(), latest = docs[0]?.id;
    for (const doc of docs) {
      const items = d.items.filter((x) => x.docId === doc.id);
      if (items.length) out.push({ kind: 'doc', id: doc.id, date: doc.issuedOn, label: doc.id === latest ? '처방전' : '처방전 · 남은 약', items });
    }
    const manual = d.items.filter((x) => !docs.some((doc) => doc.id === x.docId));
    for (const date of [...new Set(manual.map((x) => x.receivedOn))].sort()) {
      out.push({ kind: 'manual', id: date, date, label: '직접 추가', items: manual.filter((x) => x.receivedOn === date) });
    }
    return out;
  };
  const lineTag = (x) => x.days > 0
    ? tag(daysBetween(st.today(), addDays(x.receivedOn, x.days)), { cls: 'num' })
    : '<span class="rx-tag gray">일수 입력</span>';
  /// 맨 아래 상자: 중요한 약이 있으면 그 약이 떨어지는 가장 가까운 날, 없으면 가장 늦게 떨어지는 날
  const summary = () => {
    const items = d.items.filter((x) => !blank(x));
    if (!items.length) return null;
    const due = (x) => addDays(x.receivedOn, x.days);
    const imp = items.filter((x) => x.important).map(due).sort();
    return imp.length ? { k: '중요한 약이 떨어지는 날', v: monthDayWeek(imp[0]) } : { k: '가장 늦게 떨어지는 날', v: monthDayWeek(items.map(due).sort().at(-1)) };
  };
  const dateButton = (value, attrs, { label, big = false } = {}) => ro
    ? `<span class="rx-date ${big ? 'big' : ''}" style="cursor:default;${big ? '' : 'border-color:transparent;padding-left:0;padding-right:0'}">${big ? rxIcon('calendar_today', 15) : ''}<span class="num">${esc(label)}</span></span>`
    : `<label class="rx-date ${big ? 'big' : ''}">${big ? rxIcon('calendar_today', 15) : ''}<span class="num">${esc(label)}</span><input type="date" value="${esc(value)}" ${attrs}></label>`;

  let p = null;
  const draw = () => {
    const content = p.content;
    const gs = groups();
    const doneCount = st.doneOf(rid).length;
    const sum = summary();
    const doc = latestDoc();
    const hosp = (doc?.hospital ?? '').trim();
    p.el.querySelector('.rx-docbtn').hidden = !doc?.photoUrl;
    content.innerHTML = `
      <section class="card rx-card">
        ${ro ? (hosp ? `<div class="rx-hosp"><span class="k">병원</span><span style="${RO_TEXT}">${esc(hosp)}</span></div>` : '') : doc ? `<label class="rx-hosp"><span class="k">병원</span><input class="input" data-f="hosp" value="${esc(doc.hospital)}" placeholder="예약할 때 쓴 이름" aria-label="병원 (예약할 때 쓴 이름)" maxlength="40" autocomplete="off" enterkeyhint="done"></label>` : ''}
        ${gs.map((g, gi) => `<div class="rx-gh ${gi || (ro ? hosp : doc) ? 'next' : ''}">${dateButton(g.date, `data-g="${esc(g.kind)}" data-gid="${esc(g.id)}" aria-label="${esc(g.label)} 날짜"`, { label: dotDate(g.date) })}<span class="lb">${esc(g.label)}</span></div>
          ${g.items.map((x) => ro ? `<div class="rx-line fz1" data-id="${esc(x.id)}">
            <span class="rx-star ${x.important ? 'on' : ''}" ${x.important ? 'role="img" aria-label="중요한 약"' : 'aria-hidden="true"'}>${rxIcon(x.important ? 'star' : 'star_border', 19)}</span>
            <div class="mid"><div class="rx-name" style="${RO_NAME}">${esc(x.name.trim() || '약')}</div>
              <div class="sub"><span class="rx-days" style="cursor:default"><span class="num">${x.days}</span><span>일</span></span>${x.days > 0 ? lineTag(x) : ''}</div></div></div>` : `<div class="rx-line fz1" data-id="${esc(x.id)}">
            <button class="rx-star ${x.important ? 'on' : ''}" data-rx="star" aria-label="중요한 약" aria-pressed="${x.important}">${rxIcon(x.important ? 'star' : 'star_border', 19)}</button>
            <div class="mid"><input class="rx-name" type="text" value="${esc(x.name)}" placeholder="약품명 (안 써도 돼요)" aria-label="약품명" maxlength="60" autocomplete="off" autocapitalize="off" spellcheck="false" enterkeyhint="next">
              <div class="sub"><label class="rx-days"><input type="text" inputmode="numeric" pattern="[0-9]*" maxlength="4" value="${x.days > 0 ? x.days : ''}" placeholder="0" aria-label="투약일수" autocomplete="off" enterkeyhint="done"><span>일</span></label>${lineTag(x)}</div></div>
            <button class="rx-done" data-rx="done">완료</button></div>`).join('')}`).join('')}
        ${!gs.length ? '<div class="rx-none">지금 드시는 정기약이 없어요.</div>' : ''}
        ${ro ? '' : '<button class="rx-add" data-rx="add">+ 약 추가하기</button>'}
        ${doneCount ? `<button class="rx-donelink" data-rx="donelist">완료한 약 ${doneCount}개 보기</button>` : ''}
        <div class="rx-sum" ${sum ? '' : 'hidden'}><span class="k">${esc(sum?.k ?? '')}</span><span class="v num">${esc(sum?.v ?? '')}</span></div>
      </section>
      ${ro ? `<section class="card rx-plan">
        <div class="h">다음 예약</div>
        ${isYmd(d.plan.date) ? `<div class="when"><span class="k">예약 날짜</span>${dateButton(d.plan.date, '', { label: monthDayWeek(d.plan.date), big: true })}</div>
        ${d.plan.hospital.trim() ? `<div class="when" style="flex-wrap:nowrap;align-items:flex-start"><span class="k" style="flex:none">병원</span><span style="${RO_TEXT};flex:0 1 auto;text-align:right">${esc(d.plan.hospital.trim())}</span></div>` : ''}`
          : '<div style="font-size:var(--f14);line-height:1.5;color:var(--g500)">예약이 없어요.</div>'}
      </section>` : `<section class="card rx-plan">
        <div class="h">다음 예약</div>
        <div class="when"><span class="k">예약 날짜</span>${d.plan.date ? '<button class="clr" data-rx="planclear">예약 지우기</button>' : ''}
          ${dateButton(d.plan.date, 'data-f="plandate" aria-label="예약 날짜"', { label: isYmd(d.plan.date) ? monthDayWeek(d.plan.date) : '날짜 고르기', big: true })}</div>
        <input class="input" data-f="planhosp" value="${esc(d.plan.hospital)}" placeholder="병원 이름 (안 써도 돼요)" aria-label="병원 이름" maxlength="40" autocomplete="off" enterkeyhint="done">
      </section>`}`;
  };
  const updateSummary = () => {
    const box = p.content.querySelector('.rx-sum'), sum = summary();
    box.hidden = !sum;
    if (sum) { box.querySelector('.k').textContent = sum.k; box.querySelector('.v').textContent = sum.v; }
  };

  // ── 뒤로 가면 저장하고 나간다. 고친 것이 있는 동안만 뒤로 가기 앞에 한 겹을 둔다.
  // 저장이 안 되면 까닭을 알리고, 그냥 나갈지 묻는다.
  const saveAndLeave = async () => {
    const error = await save();
    if (closed) return false;
    if (!error) {
      // 위쪽의 뒤로 가기 단추를 가리지 않게 아래쪽에 띄운다
      toast('저장했어요', { low: true });
      return true;
    }
    return (await dialog({ title: '저장하지 못했어요', body: error, actions: [{ label: '계속 고치기', value: false }, { label: '저장하지 않고 닫기', value: true, primary: true }] })) === true;
  };
  const onBackWhileDirty = () => {
    dropGuard = null;
    // 로그아웃처럼 화면이 한꺼번에 닫힐 때는 저장하지 않는다
    setTimeout(async () => {
      if (closed) return;
      if (await saveAndLeave()) { if (!closed) p.close(); } else syncGuard();
    });
  };
  const syncGuard = () => {
    if (closed) return;
    const need = dirty();
    if (need && !dropGuard) dropGuard = pushLayer(onBackWhileDirty);
    else if (!need && dropGuard) { dropGuard(); dropGuard = null; }
  };

  /// 고친 것을 저장한다. 안 되면 까닭을 돌려준다 (되면 null). 고치던 자리는 그대로 둔다.
  const save = async () => {
    if (ro) return null;
    if (saving) return '저장하고 있어요. 잠시 뒤에 다시 해 주세요.';
    if (!d.plan.date && d.plan.hospital.trim()) return '예약 날짜를 골라 주세요.';
    saving = true;
    const error = await st.saveDetail({ residentId: rid, residentName: r.name, by: app.me, items: d.items.filter((x) => !blank(x)), docs: d.docs, plan: d.plan });
    saving = false;
    return error;
  };

  const markDone = async (x) => {
    if (ro) return;
    d.items = d.items.filter((y) => y !== x);
    draw();
    // 아직 저장하지 않은 새 줄은 그냥 뺀다
    if (!x.isNew) {
      const error = await st.markDone(x.id, { by: app.me, ...who });
      if (closed) return;
      if (error) {
        toast(error, { error: true });
        const s = st.item(x.id);
        if (s && s.doneAt == null && !d.items.some((y) => y.id === x.id)) d.items.push(x);
      } else haptic();
      draw();
    }
    syncGuard();
  };

  /// 완료한 약 N개 보기 → [돌려보내기] (보기만 할 때는 목록만)
  const showDone = () => {
    const html = () => {
      const list = st.doneOf(rid);
      return `<div style="padding:0 20px 20px"><div class="sheet-title">완료한 약 ${list.length}개</div>
        <div style="margin-top:4px;font-size:var(--f13);line-height:1.5;color:var(--g700)">새 처방전을 올리면 여기는 비워져요.</div>
        <div class="rx-donelist fz1">${list.map((x) => {
          const doc = x.docId ? st.docs.find((y) => y.id === x.docId) : null;
          return `<div class="it"><div class="grow"><div class="n ell">${esc(x.name || '약')}</div><div class="s ell">${doc ? `${esc(monthDay(doc.issuedOn))} 처방전` : '직접 추가'} · ${cleanDays(x.days)}일치</div></div>
            ${ro ? '' : `<button class="ret press" data-restore="${esc(x.id)}">돌려보내기</button>`}</div>`;
        }).join('')}</div>
        <button class="btn gray h52 full press" style="margin-top:14px" data-x>닫기</button></div>`;
    };
    sheet(html(), {
      bind: (s) => s.el.addEventListener('click', async (e) => {
        if (e.target.closest('[data-x]')) return s.close();
        const b = e.target.closest('[data-restore]');
        if (!b || b.disabled || ro) return;
        b.disabled = true;
        const id = b.dataset.restore;
        const error = await st.restore(id, who);
        if (error) { toast(error, { error: true }); s.set(html()); return; }
        const x = st.item(id);
        if (x && !closed && !d.items.some((y) => y.id === id)) {
          d.items.push({ id: x.id, name: x.name ?? '', days: cleanDays(x.days), important: x.important === true, receivedOn: x.receivedOn, docId: x.docId ?? null, isNew: false });
          draw();
        }
        toast('약을 목록으로 돌려보냈어요');
        if (st.doneOf(rid).length) s.set(html()); else s.close();
      }),
    });
  };

  build();
  const newLine = addEmpty ? addLine() : null;
  p = page(r.name, {
    // 자료가 바뀌어도 다시 그리지 않는다 (적고 있는 칸이 지워지지 않게). 이 화면이 고칠 때만 draw() 한다.
    // 보기만 할 때는 적는 칸이 없으니 새 자료로 다시 그린다.
    render: () => { if (ro && p && !closed) { build(); draw(); } },
    onClose: () => { closed = true; },
  });
  const bar = p.el.querySelector('.pbar .in');
  bar.classList.add('fz1');
  bar.insertAdjacentHTML('beforeend', `<span class="rx-cls ell">${esc(className(r))}</span><button class="rx-docbtn" data-rx="doc" hidden>처방전 보기</button>`);
  draw();
  if (newLine) setTimeout(() => { if (!closed) p.content.querySelector(`.rx-line[data-id="${CSS.escape(newLine.id)}"] .rx-name`)?.focus(); }, 360);

  // 화면의 [뒤로]: 고친 것이 있으면 먼저 저장한다 (ui.js page 의 닫기보다 먼저 받는다)
  p.el.querySelector('.pbar').addEventListener('click', async (e) => {
    if (!e.target.closest('.back') || !dirty()) return;
    e.stopPropagation();
    if (!(await saveAndLeave()) || closed) return;
    if (!dropGuard) { p.close(); return; }
    // 앞에 둔 한 겹을 먼저 걷고 (뒤로 가기 기록 하나), 그것이 끝난 뒤 화면을 닫는다
    let done = false;
    const go = () => { if (done) return; done = true; if (!closed) p.close(); };
    window.addEventListener('popstate', go, { once: true });
    setTimeout(go, 400);
    dropGuard();
    dropGuard = null;
  }, true);

  p.el.addEventListener('click', (e) => {
    const b = e.target.closest('[data-rx]');
    if (!b || b.disabled) return;
    const act = b.dataset.rx;
    const line = b.closest('.rx-line');
    const x = line ? d.items.find((y) => y.id === line.dataset.id) : null;
    // 보기만 할 때: 완료한 약 보기 · 처방전 보기만
    if (ro && act !== 'donelist' && act !== 'doc') return;
    if (act === 'star' && x) {
      x.important = !x.important;
      b.classList.toggle('on', x.important);
      b.setAttribute('aria-pressed', String(x.important));
      b.innerHTML = rxIcon(x.important ? 'star' : 'star_border', 19);
      updateSummary();
      syncGuard();
    } else if (act === 'done' && x) {
      markDone(x);
    } else if (act === 'add') {
      const n = addLine();
      draw();
      // 누른 그 자리에서 바로 커서를 둔다 (휴대폰 자판이 올라오게)
      p.content.querySelector(`.rx-line[data-id="${CSS.escape(n.id)}"] .rx-name`)?.focus();
    } else if (act === 'donelist') {
      showDone();
    } else if (act === 'planclear') {
      d.plan = { date: '', hospital: '' };
      draw();
      syncGuard();
    } else if (act === 'doc') {
      const doc = latestDoc();
      if (doc?.photoUrl) openRxPhoto(doc.photoUrl, `${r.name} 처방전 · ${dotDate(doc.issuedOn)}`);
    }
  });

  // 글자를 치는 동안에는 다시 그리지 않고 그 줄의 남은 날 · 맨 아래 상자만 고친다
  p.content.addEventListener('input', (e) => {
    const t = e.target;
    const line = t.closest('.rx-line');
    if (line) {
      const x = d.items.find((y) => y.id === line.dataset.id);
      if (!x) return;
      if (t.classList.contains('rx-name')) {
        x.name = t.value;
      } else {
        // 숫자만, 0–3660
        const digits = t.value.replace(/\D/g, '').slice(0, 4);
        x.days = digits ? Math.min(MAX_DAYS, parseInt(digits, 10)) : 0;
        const shown = digits ? String(x.days) : '';
        if (t.value !== shown) t.value = shown;
        line.querySelector('.rx-tag').outerHTML = lineTag(x);
      }
      updateSummary();
    } else if (t.dataset.f === 'hosp') {
      const doc = latestDoc();
      if (doc) doc.hospital = t.value;
    } else if (t.dataset.f === 'planhosp') {
      d.plan.hospital = t.value;
    } else return;
    syncGuard();
  });
  // 날짜를 골랐다
  p.content.addEventListener('change', (e) => {
    const t = e.target;
    if (t.type !== 'date') return;
    const v = t.value;
    if (t.dataset.f === 'plandate') {
      d.plan.date = isYmd(v) ? v : '';
    } else if (t.dataset.g && isYmd(v)) {
      if (t.dataset.g === 'doc') {
        // 처방전 날짜를 바꾸면 그 처방전의 약도 같이 옮긴다
        const doc = d.docs.find((y) => y.id === t.dataset.gid);
        if (doc) doc.issuedOn = v;
        for (const x of d.items) if (x.docId === t.dataset.gid) x.receivedOn = v;
      } else {
        const docIds = new Set(d.docs.map((y) => y.id));
        for (const x of d.items) if (!docIds.has(x.docId) && x.receivedOn === t.dataset.gid) x.receivedOn = v;
      }
    }
    draw();
    syncGuard();
  });
  // 날짜 단추: 누르면 날짜 고르는 창을 바로 연다 (PC 브라우저는 칸을 눌러도 안 열려서)
  p.content.addEventListener('click', (e) => {
    const t = e.target;
    if (t.tagName === 'INPUT' && t.type === 'date') { try { t.showPicker?.(); } catch { /* 지원 안 하면 브라우저가 알아서 연다 */ } }
  });
  // 투약일수 칸: 누르면 숫자를 모두 골라 바로 다시 적을 수 있게
  p.content.addEventListener('focusin', (e) => {
    const t = e.target;
    if (t.tagName === 'INPUT' && t.closest('.rx-days')) setTimeout(() => { try { t.select(); } catch { /* */ } });
  });
}

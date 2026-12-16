// 별자리노트 모바일 웹(/m) 시작: 로그인돼 있으면 앱, 아니면 로그인 화면.
// Flutter 앱과 같은 서버 · 같은 계정 · 같은 자료. 화면은 일반 웹(HTML)이라 휴대폰 브라우저가 직접 스크롤한다.
import { app, rerender } from './core.js';
import { Store, request, ApiError } from './store.js';
import { esc, icon, initBack, closeAllLayers, toast, pushLayer } from './ui.js';
import { mountHandover } from './handover.js';
import { mountCard } from './card.js';
import { mountQuick, toggleQuick, quickOpen } from './quick.js';
import { goTab } from './nav.js';

const root = document.getElementById('app');
let loggingIn = false;

initBack();
boot();

async function boot() {
  const store = new Store({
    onChange: () => rerender(),
    onError: (m) => toast(m, { error: true }),
    onLost: (m) => lost(m),
  });
  app.store = store;
  try {
    await store.open();
    shell();
  } catch (e) {
    login(e instanceof ApiError && e.status !== 401 ? e.message : null);
  }
}

function lost(message) {
  app.store?.stopSync();
  closeAllLayers();
  app.renderers.clear();
  login(message);
}

// ── 로그인
function login(error = null) {
  document.title = '별자리노트';
  root.innerHTML = `<div class="login"><div class="box">
    <div class="logo">${icon('auto_awesome_rounded', 26)}</div>
    <div class="row" style="justify-content:center;margin-top:16px;gap:8px"><span style="font-size:var(--f24);font-weight:700;letter-spacing:-0.6px">별자리노트</span><span style="font-size:var(--f12);color:var(--g300)">|</span><span style="font-size:var(--f12);font-weight:600;color:var(--g600)">생활관</span></div>
    <div style="margin-top:4px;text-align:center;font-size:var(--f12);color:var(--g500)">혜진원</div>
    <form class="card sh" style="margin-top:24px" autocomplete="on" novalidate>
      <div style="font-size:var(--f20);font-weight:700;letter-spacing:-0.5px">로그인</div>
      <div style="margin-top:4px;font-size:var(--f12);color:var(--g500)">가입한 아이디로 들어가요.</div>
      <label class="field" style="margin-top:20px">${icon('person_outline_rounded', 20)}<input name="username" autocomplete="username" autocapitalize="none" spellcheck="false" placeholder="아이디" aria-label="아이디" enterkeyhint="next"></label>
      <label class="field" style="margin-top:10px">${icon('lock_outline_rounded', 20)}<input name="password" type="password" autocomplete="current-password" placeholder="비밀번호" aria-label="비밀번호" enterkeyhint="go"></label>
      <div class="err" ${error ? '' : 'hidden'}>${icon('error_outline_rounded', 18)}<span>${esc(error ?? '')}</span></div>
      <button class="btn violet h52 full press" style="margin-top:20px" type="submit">로그인</button>
      <button class="linkbtn" style="margin-top:8px" type="button" data-signup>처음이세요? 회원가입</button>
    </form>
    <div style="margin-top:16px;text-align:center;font-size:var(--f12);line-height:1.6;color:var(--g500);overflow-wrap:anywhere">관리자 페이지 <a data-pc href="${esc(location.origin)}/pc" target="_blank" rel="noopener" style="color:var(--blue, #3182F6);font-weight:600;text-decoration:underline">${esc(location.origin)}/pc</a></div>
  </div></div>`;
  const form = root.querySelector('form');
  const errBox = form.querySelector('.err');
  const btn = form.querySelector('[type="submit"]');
  const showErr = (m) => { errBox.hidden = !m; errBox.querySelector('span').textContent = m ?? ''; };
  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (loggingIn) return;
    const id = form.username.value.trim(), pw = form.password.value;
    if (!id || !pw) return showErr('아이디와 비밀번호를 확인해 주세요.');
    loggingIn = true;
    btn.disabled = true;
    btn.textContent = '연결 중…';
    try {
      await request('login', 'POST', { login: id, password: pw, screen: 'mobile' });
      await app.store.open();
      shell();
    } catch (err) {
      showErr(err.message || '서버에 연결하지 못했어요.');
      btn.disabled = false;
      btn.textContent = '로그인';
    } finally {
      loggingIn = false;
    }
  });
  form.querySelector('[data-signup]').addEventListener('click', signup);
}

// ── 회원가입
async function signup() {
  const el = document.createElement('div');
  el.className = 'page';
  el.innerHTML = `<div class="pbar"><div class="in"><button class="back" aria-label="뒤로">${icon('arrow_back', 24)}</button><div class="ti">회원가입</div></div></div>
    <div class="pcontent"><form class="card sh" novalidate>
      <div style="font-size:var(--f20);font-weight:700">선생님 가입</div>
      <div style="margin-top:4px;font-size:var(--f12);color:var(--g500)">가입하면 관리자가 확인하고 승인해요.</div>
      <label class="field" style="margin-top:20px">${icon('badge_outlined', 20)}<input name="name" placeholder="이름" aria-label="이름"></label>
      <label class="field" style="margin-top:10px">${icon('person_outline_rounded', 20)}<input name="id" autocapitalize="none" spellcheck="false" autocomplete="username" placeholder="아이디 (영문 · 숫자)" aria-label="아이디"></label>
      <label class="field" style="margin-top:10px">${icon('lock_outline_rounded', 20)}<input name="pw" type="password" autocomplete="new-password" placeholder="비밀번호 (8자 이상)" aria-label="비밀번호"></label>
      <label class="field" style="margin-top:10px">${icon('lock_outline_rounded', 20)}<input name="pw2" type="password" autocomplete="new-password" placeholder="비밀번호 확인" aria-label="비밀번호 확인"></label>
      <div style="margin-top:18px;font-size:var(--f13);font-weight:700;color:var(--g800)">담당 반 (안 골라도 돼요 · 나중에 관리자 페이지에서 정해요)</div>
      <div class="chips" style="margin-top:8px" data-classes><span style="font-size:var(--f12);color:var(--g500)">반 목록을 불러오는 중…</span></div>
      <div data-err style="margin-top:12px;font-size:var(--f13);font-weight:600;color:var(--red)" hidden></div>
      <button class="btn violet h52 full press" style="margin-top:20px" type="submit">가입 신청</button>
    </form></div>`;
  document.body.append(el);
  requestAnimationFrame(() => el.classList.add('in'));
  let closed = false;
  const remove = () => { if (closed) return; closed = true; el.classList.remove('in'); setTimeout(() => el.remove(), 320); };
  const back = pushLayer(remove);
  const close = () => { back(); remove(); };
  el.querySelector('.back').addEventListener('click', close);
  const picked = new Set();
  const box = el.querySelector('[data-classes]');
  try {
    const { classes } = await request('signup/classes');
    box.innerHTML = classes.length ? classes.map((c) => `<button type="button" class="chip" data-c="${esc(c.id)}">${esc(c.name)}</button>`).join('')
      : '<span style="font-size:var(--f12);color:var(--g500)">아직 만들어진 반이 없어요.</span>';
  } catch { box.innerHTML = '<span style="font-size:var(--f12);color:var(--g500)">아직 만들어진 반이 없어요.</span>'; }
  box.addEventListener('click', (e) => {
    const c = e.target.closest('[data-c]');
    if (!c) return;
    picked.has(c.dataset.c) ? picked.delete(c.dataset.c) : picked.add(c.dataset.c);
    c.classList.toggle('on');
  });
  const form = el.querySelector('form');
  const err = form.querySelector('[data-err]');
  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const name = form.name.value.trim(), id = form.id.value.trim(), pw = form.pw.value;
    let problem = null;
    if (!name) problem = '이름을 적어 주세요';
    else if (!/^[A-Za-z0-9_.-]{3,20}$/.test(id)) problem = '아이디는 영문 · 숫자 3~20자로 적어 주세요';
    else if (pw.length < 8) problem = '비밀번호는 8자 이상으로 적어 주세요';
    else if (pw !== form.pw2.value) problem = '비밀번호 확인이 달라요';
    if (problem) { err.hidden = false; err.textContent = problem; return; }
    const btn = form.querySelector('[type="submit"]');
    btn.disabled = true; btn.textContent = '보내는 중…';
    try {
      await request('signup', 'POST', { name, id, password: pw, classIds: [...picked] });
      el.querySelector('.pcontent').innerHTML = `<div class="card sh" style="text-align:center">
        <div style="color:var(--violet);display:flex;justify-content:center">${icon('mark_email_read_rounded', 48)}</div>
        <div style="margin-top:12px;font-size:var(--f20);font-weight:700">가입 신청을 보냈어요</div>
        <div style="margin-top:8px;font-size:var(--f14);color:var(--g600)">관리자가 승인하면 로그인할 수 있어요.</div>
        <button class="btn violet h52 full press" style="margin-top:20px" data-done>로그인으로 돌아가기</button></div>`;
      el.querySelector('[data-done]').addEventListener('click', close);
    } catch (x) {
      err.hidden = false; err.textContent = x.message;
      btn.disabled = false; btn.textContent = '가입 신청';
    }
  });
}

// ── 앱 화면 (탭 두 개 + 퀵 체온 + 탭 바)
function shell() {
  document.title = '별자리노트';
  app.tab = 0;
  root.innerHTML = `<div class="screen">
    <div class="tabpane" data-tab="0"></div>
    <div class="tabpane" data-tab="1" hidden></div>
  </div>
  <section class="qt" aria-label="체온 측정" aria-hidden="true"></section>
  <nav class="tabbar fixed" aria-label="탭"><div class="inner">
    <button class="tab-item on" data-act="tab" data-t="0" aria-label="인수인계">${icon('assignment', 24)}<span>인수인계</span></button>
    <div class="tab-mid"><button class="quick" data-act="quick" aria-label="퀵 체온">${icon('thermostat_rounded', 26)}</button></div>
    <button class="tab-item" data-act="tab" data-t="1" aria-label="별님카드">${icon('badge_outlined', 24)}<span>별님카드</span></button>
  </div></nav>`;
  mountHandover(root.querySelector('[data-tab="0"]'));
  mountCard(root.querySelector('[data-tab="1"]'));
  mountQuick(root.querySelector('.qt'), root.querySelector('.quick'));
  app.renderers.add(renderTabs);
  document.addEventListener('quick', () => rerender());
  renderTabs();
}

function renderTabs() {
  const qt = quickOpen();
  document.querySelectorAll('.tab-item').forEach((b) => {
    const t = +b.dataset.t;
    const on = !qt && app.tab === t;
    b.classList.toggle('on', on);
    b.innerHTML = `${icon(t === 0 ? (on ? 'assignment' : 'assignment_outlined') : (on ? 'badge' : 'badge_outlined'), 24)}<span>${t === 0 ? '인수인계' : '별님카드'}</span>`;
  });
  // 떠 있는 버튼은 지금 탭에서만
  const fab = document.querySelector('.fab');
  if (fab) fab.hidden = app.tab !== 0 || app.repo.classes.length === 0 || qt;
  const bar = document.querySelector('.actionbar');
  if (bar && (app.tab !== 1 || qt)) bar.hidden = true;
}

Object.assign(app.acts, {
  tab: (b) => { goTab(+b.dataset.t); renderTabs(); },
  quick: () => { toggleQuick(); renderTabs(); },
  logout: async () => {
    await app.store.flush();
    try { await request('logout', 'POST', {}); } catch { /* 이미 끊김 */ }
    app.store.stopSync();
    app.renderers.clear();
    closeAllLayers();
    login();
  },
});

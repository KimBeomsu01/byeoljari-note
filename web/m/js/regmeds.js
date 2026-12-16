// 정기약 자료층: 별님마다 받아 온 약 · 처방전 · 다음 예약.
// 앱 상태(저장소)와 따로 서버의 /api/regmeds 에 둔다. 통째로 읽고 통째로 저장한다 (version 잠금).
// Flutter lib/features/regmeds/regmed_store.dart 와 같은 규칙이어야 한다.
// 이 파일은 화면(DOM)을 쓰지 않는다: 서버 요청 함수는 밖에서 넣어 준다 (화면은 regmeds_ui.js).

// ── 날짜 (YYYY-MM-DD 글자로 다룬다. 시각 · 시간대와 상관없이 "그날")
const p2 = (n) => String(n).padStart(2, '0');

/// 기기 날짜로 "YYYY-MM-DD"
export function ymd(d = new Date()) {
  return `${String(d.getFullYear()).padStart(4, '0')}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}`;
}
export const isYmd = (s) => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(dayNo(s));

// 날 번호 (UTC로 세어 서머타임이 있어도 하루가 하루다)
function dayNo(s) {
  const [y, m, d] = String(s).split('-').map(Number);
  return Math.round(Date.UTC(y, m - 1, d) / 86400000);
}
function fromDayNo(n) {
  const d = new Date(n * 86400000);
  return `${String(d.getUTCFullYear()).padStart(4, '0')}-${p2(d.getUTCMonth() + 1)}-${p2(d.getUTCDate())}`;
}
export const addDays = (s, n) => fromDayNo(dayNo(s) + n);
/// 두 날의 차이 (일)
export const daysBetween = (from, to) => dayNo(to) - dayNo(from);

const WEEKDAYS = ['일', '월', '화', '수', '목', '금', '토'];
const parts = (s) => String(s).split('-').map(Number);
/// "12월 19일"
export const monthDay = (s) => { const [, m, d] = parts(s); return `${m}월 ${d}일`; };
/// "12월 19일 (토)"
export const monthDayWeek = (s) => `${monthDay(s)} (${WEEKDAYS[new Date(dayNo(s) * 86400000).getUTCDay()]})`;
/// "2026.12.19"
export const dotDate = (s) => String(s).replace(/-/g, '.');
/// "12/19"
export const slashDate = (s) => { const [, m, d] = parts(s); return `${m}/${d}`; };

// Flutter와 같은 시각 글자 (기기 시각 그대로, 끝에 Z 없음)
function isoLocal(t) {
  const d = new Date(t);
  return `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}T${p2(d.getHours())}:${p2(d.getMinutes())}:${p2(d.getSeconds())}.${String(d.getMilliseconds()).padStart(3, '0')}`;
}
const timeOf = (s) => { const t = new Date(s).getTime(); return Number.isNaN(t) ? 0 : t; };

// ── 약 한 줄에서 나오는 값

export const MAX_DAYS = 3660;
/// 투약일수: 0–3660 정수
export function cleanDays(v) {
  const n = Math.trunc(Number(v));
  return Number.isFinite(n) ? Math.min(MAX_DAYS, Math.max(0, n)) : 0;
}

/// 약이 떨어지는 날 = 받은 날 + 투약일수
export const dueOn = (item) => addDays(item.receivedOn, cleanDays(item.days));
/// 남은 날. 0보다 작으면 지났다.
export const leftOn = (item, today = ymd()) => daysBetween(today, dueOn(item));

/// 남은 날 색: 7일 이내(지난 것 포함) 빨강 · 14일 이내 주황 · 나머지 회색
export const toneOf = (left) => left <= 7 ? 'red' : (left <= 14 ? 'orange' : 'gray');
/// "3일 남음" · "오늘까지" · "2일 지남"
export const leftWords = (left) => left > 0 ? `${left}일 남음` : (left === 0 ? '오늘까지' : `${-left}일 지남`);
/// 짧게: "3일" · "오늘" · "2일 지남"
export const leftShort = (left) => left > 0 ? `${left}일` : (left === 0 ? '오늘' : `${-left}일 지남`);

const isDone = (x) => x.doneAt != null;

// ── 자료에서 읽기 (data = {items, docs, plans})

/// 별님의 완료하지 않은 약 (떨어지는 날이 가까운 순서)
export function activeOf(data, residentId) {
  return data.items.filter((x) => x.residentId === residentId && !isDone(x))
    .sort((a, b) => daysBetween(dueOn(b), dueOn(a)));
}
/// 별님의 "완료한 약 보기" 목록 (새 처방전이 올라오면 비워진다)
export function doneOf(data, residentId) {
  return data.items.filter((x) => x.residentId === residentId && isDone(x) && !x.cleared)
    .sort((a, b) => timeOf(b.doneAt) - timeOf(a.doneAt));
}
/// 별님의 처방전 (새것부터)
export function docsOf(data, residentId) {
  return data.docs.filter((d) => d.residentId === residentId)
    .sort((a, b) => (a.issuedOn < b.issuedOn ? 1 : a.issuedOn > b.issuedOn ? -1 : 0));
}
export const latestDocOf = (data, residentId) => docsOf(data, residentId)[0] ?? null;
/// 같은 날짜의 처방전을 이미 올렸는지
export const hasDoc = (data, residentId, issuedOn) => data.docs.some((d) => d.residentId === residentId && d.issuedOn === issuedOn);

/// 목록의 한 줄 (별님 한 명). 완료하지 않은 약이 없으면 null.
export function rowOf(data, residentId, today = ymd()) {
  const active = activeOf(data, residentId);
  if (!active.length) return null;
  // 남은 날 표시: 떨어지는 날이 같은 약은 하나로 (가까운 순서)
  const byDue = new Map();
  for (const x of active) {
    const due = dueOn(x);
    byDue.set(due, (byDue.get(due) ?? false) || x.important === true);
  }
  const tags = [...byDue].map(([due, important]) => {
    const left = daysBetween(today, due);
    return { dueOn: due, left, important, tone: toneOf(left) };
  });
  const important = active.filter((x) => x.important === true);
  const lastDue = dueOn(active[active.length - 1]);
  // 기준 날짜: 중요한 약이 떨어지는 가장 가까운 날. 중요한 약이 없으면 가장 늦게 떨어지는 날.
  const refDue = important.length ? dueOn(important[0]) : lastDue;
  const refLeft = daysBetween(today, refDue);
  const received = [
    ...data.docs.filter((d) => d.residentId === residentId).map((d) => d.issuedOn),
    ...active.map((x) => x.receivedOn),
  ].sort();
  return {
    residentId, items: active, tags, refDue, refLeft, lastDue,
    lastReceived: received[received.length - 1],
    plan: data.plans[residentId] ?? null,
    urgent: refLeft <= 14,
    tone: toneOf(refLeft),
  };
}

/// 목록 (기준 날짜가 가까운 순서). [residentIds]: 지금 있는 별님 (퇴소한 별님은 빼고 넘긴다).
export function rowsOf(data, residentIds, today = ymd()) {
  const out = [];
  for (const id of residentIds) {
    const row = rowOf(data, id, today);
    if (row) out.push(row);
  }
  return out.sort((a, b) => daysBetween(b.refDue, a.refDue));
}

/// 처방전의 이름 · 생년월일로 별님을 찾는다.
///  - 이름이 같은 별님이 한 명이면 그 별님.
///  - 여럿이면 생년월일(YYMMDD)까지 같은 별님. 한 명이면 그 별님.
///  - 그래도 여럿이면 candidates 에서 고르게 한다. 이름이 맞는 별님이 없으면 candidates 는 모든 별님.
/// 처방전에서 읽은 생년월일(YYMMDD)이 별님 정보와 다르면 알릴 글. 같거나, 어느 한쪽이 없으면 null.
export function birthMismatch(resident, birth6) {
  const m = /^(\d{4})-(\d\d)-(\d\d)/.exec(String(resident?.birthDate ?? ''));
  const b = String(birth6 ?? '');
  if (!m || !/^\d{6}$/.test(b)) return null;
  const mine = m[1].slice(2) + m[2] + m[3];
  if (mine === b) return null;
  const dots = (s) => `${s.slice(0, 2)}.${s.slice(2, 4)}.${s.slice(4)}`;
  return `처방전은 ${dots(b)}생, ${resident.name} 별님 정보는 ${dots(mine)}생이에요. 맞는 별님인지 확인해 주세요.`;
}

export function matchResident(residents, name, birth6) {
  const clean = (s) => String(s ?? '').replace(/\s/g, '');
  const wanted = clean(name);
  const byName = wanted ? residents.filter((r) => clean(r.name) === wanted) : [];
  if (byName.length === 1) return { match: byName[0], candidates: byName, sameNameAndBirth: false };
  if (!byName.length) return { match: null, candidates: residents, sameNameAndBirth: false };
  // 생년월일은 'YYYY-MM-DDT…' 글자로 저장돼 있다 (기기 시각 그대로)
  const six = (s) => { const m = /^(\d{4})-(\d\d)-(\d\d)/.exec(String(s)); return m ? m[1].slice(2) + m[2] + m[3] : null; };
  const b = String(birth6 ?? '');
  const byBirth = b.length === 6 ? byName.filter((r) => r.birthDate != null && six(r.birthDate) === b) : [];
  if (byBirth.length === 1) return { match: byBirth[0], candidates: byBirth, sameNameAndBirth: false };
  return { match: null, candidates: byBirth.length ? byBirth : byName, sameNameAndBirth: byBirth.length > 1 };
}

// ── 서버와 맞추기

const emptyData = () => ({ items: [], docs: [], plans: {} });
const CONNECT = '서버에 연결하지 못했어요. 다시 해 주세요.';

/// 정기약 자료. 화면은 이것을 읽고, 고칠 때는 [edit] 이나 아래 함수를 부른다.
/// request(path, method, body): 서버 요청 (store.js 의 request). 안 되면 status · message 가 있는 오류를 던진다.
// 칸 순서와 상관없이 같은 글이 되게 (서버는 칸 순서를 바꿔서 돌려준다)
function stable(v) {
  if (Array.isArray(v)) return `[${v.map(stable).join(',')}]`;
  if (v && typeof v === 'object') return `{${Object.keys(v).sort().map((k) => `${JSON.stringify(k)}:${stable(v[k])}`).join(',')}}`;
  return JSON.stringify(v ?? null);
}
const byId = (a, b) => (a.id < b.id ? -1 : (a.id > b.id ? 1 : 0));
/// 한 별님의 정기약 (약 · 처방전 · 예약) 을 견줄 수 있는 글로.
export function sliceOf(data, residentId) {
  return stable([
    data.items.filter((x) => x.residentId === residentId).sort(byId),
    data.docs.filter((d) => d.residentId === residentId).sort(byId),
    data.plans[residentId] ?? null,
  ]);
}
/// 두 자료 사이에 정기약이 달라진 별님들.
export function changedResidents(a, b) {
  const all = new Set();
  for (const s of [a, b]) {
    for (const x of s.items) all.add(x.residentId);
    for (const d of s.docs) all.add(d.residentId);
    for (const k of Object.keys(s.plans)) all.add(k);
  }
  return [...all].filter((r) => sliceOf(a, r) !== sliceOf(b, r));
}

export class RegStore {
  constructor({ request, onChange, now } = {}) {
    this._request = request;
    this._onChange = onChange ?? (() => {});
    this._now = now ?? (() => Date.now());
    this._queue = Promise.resolve();
    this.version = 0;
    this.data = emptyData();
    /// 한 번이라도 불러왔다
    this.loaded = false;
    this.loading = false;
    /// 볼 수 없는 사람이거나 서버에 못 닿았을 때의 안내
    this.loadError = null;
    /// 서버가 처방전을 읽을 수 있다 (열쇠가 있다)
    this.ai = false;
    // 고칠 수 있다 (간호 선생님 · 관리자). 아니면 보기만 한다: 서버가 알려 준다
    this.canEdit = true;
  }

  get items() { return this.data.items; }
  get docs() { return this.data.docs; }
  get plans() { return this.data.plans; }
  today() { return ymd(new Date(this._now())); }
  _id(prefix) { return `${prefix}_${Math.floor(this._now()).toString(36)}${Math.floor(Math.random() * 2 ** 32).toString(36)}`; }
  // 저장 · 불러오기는 한 줄로 세운다 (같은 version 으로 두 번 보내지 않게)
  _run(job) {
    const next = this._queue.then(job, job);
    this._queue = next.catch(() => {});
    return next;
  }

  /// 서버에서 불러온다. 안 되면 loadError 에 까닭이 남는다.
  load() {
    this.loading = true;
    return this._run(() => this._load());
  }
  async _load() {
    this.loading = true;
    try {
      this._apply(await this._request('regmeds'));
      this.loadError = null;
      this.loaded = true;
    } catch (e) {
      this.loadError = e?.status ? (e.message || CONNECT) : CONNECT;
    } finally {
      this.loading = false;
      this._onChange();
    }
  }
  _apply(got) {
    this.version = Number(got?.version) || 0;
    this.ai = got?.ai === true;
    this.canEdit = got?.canEdit !== false;
    const d = got?.data;
    // 모르는 칸은 건드리지 않고 그대로 둔다 (Flutter 앱 · 관리자 페이지와 같은 자료)
    this.data = d && typeof d === 'object'
      ? { ...d, items: Array.isArray(d.items) ? d.items : [], docs: Array.isArray(d.docs) ? d.docs : [], plans: d.plans && typeof d.plans === 'object' ? d.plans : {} }
      : emptyData();
  }

  /// 자료를 바꾸고 저장한다. 안 되면 안내 글을 돌려주고 바꾸기 전으로 되돌린다 (되면 null).
  /// note: 서버 접속 기록에 남는 한 줄. change(draft): draft.items · docs · plans 를 고친다.
  /// retry: 다른 화면이 먼저 저장했으면(409) 새로 받아 한 번 더 얹어 본다 (다시 돌려도 되는 일만).
  edit(note, change, { retry = false } = {}) {
    return this._run(() => this._edit(note, change, retry));
  }
  // 다른 기기가 먼저 저장했으면(409) 새 자료를 받아 그 위에 change 를 다시 얹어 저장한다.
  // 다만 내가 고치려던 별님의 정기약을 그 사이 다른 사람이 바꿨으면 얹지 않고 알린다
  // (retry: 처방전 올리기처럼 더하기만 하는 일은 그래도 얹는다).
  async _edit(note, change, retry) {
    const seen = this.data;
    let base = seen;
    const apply = () => {
      const draft = { ...base, items: [...base.items], docs: [...base.docs], plans: { ...base.plans } };
      change(draft);
      this.data = draft;
      this._onChange();
    };
    apply();
    const touched = changedResidents(seen, this.data);
    for (let tries = 0; ; tries++) {
      try {
        const saved = await this._request('regmeds', 'PUT', { version: this.version, data: this.data, note });
        this.version = Number(saved?.version) || this.version + 1;
        return null;
      } catch (e) {
        this.data = base;
        if (e?.status !== 409) {
          this._onChange();
          return e?.status ? (e.message || CONNECT) : CONNECT;
        }
        const message = e.message || '다른 화면에서 먼저 저장했어요. 다시 해 주세요.';
        await this._load();
        if (this.loadError || tries >= 3) return message;
        base = this.data;
        if (!retry && touched.some((r) => sliceOf(seen, r) !== sliceOf(base, r))) {
          return '다른 선생님이 방금 같은 별님의 정기약을 고쳤어요. 바뀐 내용을 확인한 뒤 다시 해 주세요.';
        }
        apply();
      }
    }
  }

  // ── 보기
  item(id) { return this.data.items.find((x) => x.id === id) ?? null; }
  activeOf(residentId) { return activeOf(this.data, residentId); }
  doneOf(residentId) { return doneOf(this.data, residentId); }
  docsOf(residentId) { return docsOf(this.data, residentId); }
  latestDocOf(residentId) { return latestDocOf(this.data, residentId); }
  hasDoc(residentId, issuedOn) { return hasDoc(this.data, residentId, issuedOn); }
  rowOf(residentId, today = this.today()) { return rowOf(this.data, residentId, today); }
  rows(residentIds, today = this.today()) { return rowsOf(this.data, residentIds, today); }
  /// 오늘 약을 모두 완료한 별님 (남은 약이 없고, 마지막 완료가 오늘이다). 목록 맨 아래에 따로 보인다. 밤 12시가 지나면 비워진다.
  allDoneIds(residentIds, today = this.today()) {
    return [...residentIds].filter((id) => !activeOf(this.data, id).length
      && doneOf(this.data, id).some((x) => timeOf(x.doneAt) && ymd(new Date(timeOf(x.doneAt))) === today));
  }
  /// 2주 안에 떨어지는 별님 수 (인수인계 블록의 숫자)
  urgentCount(residentIds, today = this.today()) { return this.rows(residentIds, today).filter((r) => r.urgent).length; }

  // ── 고치기

  /// 처방전을 올린 결과를 넣는다: 처방전 한 장 + 약 줄들. 예약은 풀리고(병원 이름은 처방전으로 옮긴다),
  /// "완료한 약 보기"는 비워진다. {doc, error} 를 돌려준다 (저장이 안 됐으면 doc 은 null).
  async applyPrescription({ residentId, issuedOn, photoUrl, drugs, by, residentName }) {
    const at = isoLocal(this._now());
    const docId = this._id('rd');
    const ids = drugs.map(() => this._id('ri'));
    let doc = null;
    const error = await this.edit(`처방전: ${residentName} ${issuedOn} 약 ${drugs.length}개`, (d) => {
      // 병원 이름은 저장하는 그때의 예약에서 가져온다 (409 뒤 다시 얹을 때도 맞게)
      doc = { id: docId, residentId, issuedOn, photoUrl: photoUrl ?? null, hospital: d.plans[residentId]?.hospital ?? '', uploadedBy: by, uploadedAt: at };
      d.docs.push(doc);
      delete d.plans[residentId];
      d.items = d.items.map((x) => (x.residentId === residentId && isDone(x) && !x.cleared ? { ...x, cleared: true } : x));
      drugs.forEach((drug, i) => d.items.push({
        id: ids[i], residentId, name: String(drug.name ?? ''), days: cleanDays(drug.days), receivedOn: issuedOn, docId,
        important: false, doneAt: null, doneBy: null, cleared: false, createdBy: by, createdAt: at,
      }));
    }, { retry: true });
    return { doc: error ? null : doc, error };
  }

  /// 직접 추가하는 새 약 줄 (아직 저장하지 않은 것). 상세 화면이 고친 뒤 [saveDetail] 로 저장한다.
  newManualItem(residentId, { by }) {
    return {
      id: this._id('ri'), residentId, name: '', days: 0, receivedOn: this.today(), docId: null,
      important: false, doneAt: null, doneBy: null, cleared: false, createdBy: by, createdAt: isoLocal(this._now()),
    };
  }

  /// 상세 화면의 [저장]: 고친 약 줄(새 줄 포함) · 처방전(날짜 · 병원) · 다음 예약을 한 번에 저장한다.
  /// items: [{id, name, days, important, receivedOn, …}], docs: [{id, issuedOn, hospital}],
  /// plan: {date, hospital} (date 가 비면 예약을 지운다). plan 을 안 넘기면 예약은 그대로 둔다.
  saveDetail({ residentId, residentName, by, items, docs, plan }) {
    return this.edit(`고침: ${residentName}`, (d) => {
      const at = isoLocal(this._now());
      for (const x of items) {
        const fields = { name: String(x.name ?? '').trim(), days: cleanDays(x.days), important: x.important === true, receivedOn: x.receivedOn };
        const i = d.items.findIndex((y) => y.id === x.id);
        // 고친 칸만 얹는다 (그 사이 다른 화면에서 완료한 것을 되돌리지 않게)
        if (i >= 0) d.items[i] = { ...d.items[i], ...fields };
        else d.items.push({ id: x.id, residentId, ...fields, docId: null, doneAt: null, doneBy: null, cleared: false, createdBy: x.createdBy ?? by, createdAt: x.createdAt ?? at });
      }
      for (const doc of docs) {
        const i = d.docs.findIndex((y) => y.id === doc.id);
        if (i >= 0) d.docs[i] = { ...d.docs[i], issuedOn: doc.issuedOn, hospital: String(doc.hospital ?? '').trim() };
      }
      if (plan) {
        const cur = d.plans[residentId];
        const hospital = String(plan.hospital ?? '').trim();
        if (!plan.date) delete d.plans[residentId];
        else if (!cur || cur.date !== plan.date || (cur.hospital ?? '') !== hospital) d.plans[residentId] = { date: plan.date, hospital, by, at };
      }
    });
  }

  /// 완료: 목록과 남은 날 표시에서 빠진다 (물어보지 않는다. "완료한 약 보기"에서 돌려보낼 수 있다).
  markDone(itemId, { by, residentName }) {
    const name = this.item(itemId)?.name || '약';
    return this.edit(`완료: ${name} (${residentName})`, (d) => {
      const i = d.items.findIndex((x) => x.id === itemId);
      if (i >= 0) d.items[i] = { ...d.items[i], doneAt: isoLocal(this._now()), doneBy: by };
    });
  }

  /// 돌려보내기: 완료한 약을 다시 목록으로.
  restore(itemId, { residentName }) {
    const name = this.item(itemId)?.name || '약';
    return this.edit(`돌려보냄: ${name} (${residentName})`, (d) => {
      const i = d.items.findIndex((x) => x.id === itemId);
      if (i >= 0) d.items[i] = { ...d.items[i], doneAt: null, doneBy: null, cleared: false };
    });
  }

  /// 예약 날짜 (병원 이름은 안 적어도 된다).
  setPlan(residentId, { date, hospital, by, residentName }) {
    return this.edit(`예약: ${residentName} ${date}`, (d) => {
      d.plans[residentId] = { date, hospital: String(hospital ?? '').trim(), by, at: isoLocal(this._now()) };
    });
  }
  clearPlan(residentId, { residentName }) {
    return this.edit(`예약 지움: ${residentName}`, (d) => { delete d.plans[residentId]; });
  }
}

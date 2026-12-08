// 서버와 주고받기: 로그인 · 상태 받기 · 저장 · 4초마다 맞추기.
// 저장은 버전 잠금(낙관적 잠금). 다른 화면이 먼저 저장했으면(409) 최신 상태를 받아 방금 한 일을 다시 얹어 저장한다.
import { Repo } from './repo.js';

const API = new URL('../api/', document.baseURI).href;

export class ApiError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

export async function request(path, method = 'GET', body) {
  let res;
  try {
    res = await fetch(API + path, {
      method,
      credentials: 'same-origin',
      headers: body === undefined ? {} : { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
      cache: 'no-store',
    });
  } catch {
    throw new ApiError(0, '서버에 연결하지 못했어요.');
  }
  let json = {};
  try { json = await res.json(); } catch { /* 빈 응답 */ }
  if (!res.ok) throw new ApiError(res.status, json.error ?? '요청을 처리하지 못했어요.');
  return json;
}

/// 사진 · PDF 올리기 (data: 주소나 File). 서버 주소(/api/photo/..)를 돌려준다.
export async function uploadFile(fileOrDataUrl) {
  let blob = fileOrDataUrl;
  if (typeof fileOrDataUrl === 'string') blob = await (await fetch(fileOrDataUrl)).blob();
  const res = await fetch(API + 'photo', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': blob.type }, body: blob });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) throw new ApiError(res.status, json.error ?? '파일을 올리지 못했어요.');
  return json.url;
}

export class Store {
  constructor({ onChange, onError, onLost }) {
    this.onChange = onChange;
    this.onError = onError;
    this.onLost = onLost;
    this.repo = null;
    this.version = 0;
    this.login = null;
    this.member = null;
    this._ops = [];
    this._saving = false;
    this._timer = null;
    this._saveTimer = null;
  }

  /// 로그인돼 있으면 상태를 받아 연다. 아니면 401 오류.
  async open() {
    const s = await request('state');
    this._apply(s);
    // 회원: 나 = 로그인한 사람. 명단에 없으면 넣는다.
    const m = this.member;
    if (m) {
      const op = (r) => r.ensureMember(m.id, m.name, m.id === 'admin' ? 'office' : 'care');
      if (op(this.repo)) {
        this._ops.push(op);
        this._queueSave();
      }
    }
    this.startSync();
    return this.repo;
  }

  _apply(s) {
    // 빈 DB (서버를 처음 켠 직후): Flutter와 같은 빈 자료에서 시작한다. 첫 저장 때 서버에 생긴다.
    if (s.state == null) s = { ...s, state: emptyState() };
    if (s.state.schema !== 2) throw new ApiError(500, '저장된 자료 형식을 읽지 못했어요. 관리자에게 알려 주세요.');
    this.version = s.version;
    this.login = s.login ?? null;
    this.member = s.member ?? null;
    const me = this.member?.id ?? s.login;
    this.repo = new Repo(s.state, { me, memberAdmin: this.member?.admin === true });
  }

  /// 자료 바꾸기. [op]은 (repo) => 결과. 지금 바로 고치고, 저장을 예약한다.
  /// 다른 화면과 겹치면 최신 상태에 이 op를 다시 얹는다 (그래서 op는 다시 돌려도 되게 쓴다).
  mutate(op) {
    const result = op(this.repo);
    this._ops.push(op);
    this.onChange();
    this._queueSave();
    return result;
  }

  _queueSave() {
    clearTimeout(this._saveTimer);
    this._saveTimer = setTimeout(() => this._flush(), 250);
  }

  get busy() { return this._saving || this._ops.length > 0; }

  async _flush() {
    if (this._saving || !this._ops.length) return;
    this._saving = true;
    const sent = this._ops.length;
    try {
      const saved = await request('state', 'PUT', { version: this.version, state: this.repo.state });
      this.version = saved.version;
      this._ops.splice(0, sent);
    } catch (e) {
      if (e.status === 409) {
        // 다른 화면이 먼저 저장했다: 최신 상태 + 아직 저장 안 된 내 일.
        try {
          const s = await request('state');
          const pending = this._ops.slice();
          this._apply(s);
          for (const op of pending) { try { op(this.repo); } catch { /* 이미 없는 글 등 */ } }
          this.onChange();
          this._saving = false;
          return this._flush();
        } catch (e2) {
          this.onError('저장하지 못했어요. 새로고침해 주세요.');
        }
      } else if (e.status === 403) {
        // 서버가 막은 변경 (내 권한 밖): 내 화면의 변경을 버리고 서버 자료로 되돌린다.
        this._ops.length = 0;
        try { this._apply(await request('state')); this.onChange(); } catch { /* 다음 동기화 때 맞춰진다 */ }
        this.onError(`저장하지 못했어요. ${e.message}`);
      } else if (e.status === 401) {
        this.onLost('로그인이 끝났어요 (서버를 다시 켰거나 12시간이 지났어요). 다시 로그인해 주세요.');
      } else {
        this.onError(e.status === 0 ? '서버 연결을 확인해 주세요. 기록을 저장하지 못했어요.' : `저장하지 못했어요. ${e.message}`);
        // 잠시 뒤 다시
        setTimeout(() => this._flush(), 3000);
      }
    } finally {
      this._saving = false;
    }
    if (this._ops.length) this._queueSave();
  }

  /// 기다리는 저장을 끝낸다 (로그아웃 전).
  async flush() {
    clearTimeout(this._saveTimer);
    for (let i = 0; i < 20 && (this._ops.length || this._saving); i++) {
      if (!this._saving) await this._flush(); else await new Promise((r) => setTimeout(r, 100));
    }
  }

  startSync() {
    this.stopSync();
    this._timer = setInterval(() => this._pull(), 4000);
    this._vis = () => { if (!document.hidden) this._pull(); };
    document.addEventListener('visibilitychange', this._vis);
  }
  stopSync() {
    clearInterval(this._timer);
    if (this._vis) document.removeEventListener('visibilitychange', this._vis);
    this._vis = null;
  }

  async _pull() {
    if (document.hidden || this._saving || this._ops.length) return;
    try {
      const s = await request('state');
      if (this.login && s.login !== this.login) {
        this.onLost('이 브라우저에서 다른 계정으로 로그인했어요. 다시 로그인해 주세요.');
        return;
      }
      if (s.version === this.version || this._saving || this._ops.length) return;
      this._apply(s);
      this.onChange();
    } catch (e) {
      if (e.status === 401) this.onLost('로그인이 끝났어요 (서버를 다시 켰거나 12시간이 지났어요). 다시 로그인해 주세요.');
    }
  }
}

/// 빈 자료 (Flutter InMemoryRepository(dataset: dev).toSnapshot() 과 같은 모양).
function emptyState() {
  return {
    v: 1, schema: 2, dataset: 'dev', seq: 0, savedAt: null,
    roster: { staff: [], classes: [], residents: [], placement: {}, permissions: {}, shiftTemplate: {}, users: {}, previousHomeroom: {} },
    guidelines: [], measurements: [], cases: [], events: [], entries: [], notices: [], replies: [], receipts: [], noticesSeenAt: {},
    calendar: [], calls: [], messages: [], prescriptions: [], approvals: [], signs: [], photos: [], logs: [], medGuide: null, reads: {},
  };
}

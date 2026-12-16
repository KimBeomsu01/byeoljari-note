// 별자리노트 모바일 웹(/m) 자료층: 서버 상태(JSON 한 덩어리)를 그대로 읽고 고친다.
// Flutter 앱(lib/core/repository.dart · models.dart · baseline.dart)과 같은 모양 · 같은 계산이어야 한다.
// 모르는 칸은 건드리지 않고 그대로 저장한다 (Flutter 앱 · 관리자 페이지와 같은 자료를 같이 쓴다).

// ── 시각: Flutter는 기기 시각 그대로 'YYYY-MM-DDTHH:MM:SS.ssssss' (끝에 Z 없음)로 저장한다.
const _dates = new Map();
export function ms(s) {
  if (s == null) return null;
  let v = _dates.get(s);
  if (v !== undefined) return v;
  const m = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(?:\.(\d+))?(Z|[+-]\d\d:?\d\d)?$/.exec(s);
  if (!m) {
    v = Date.parse(s);
  } else {
    const frac = m[7] ? Math.floor(Number(('0.' + m[7])) * 1000) : 0;
    const parts = [+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6], frac];
    if (m[8]) {
      v = Date.UTC(...parts);
      if (m[8] !== 'Z') {
        const sign = m[8][0] === '-' ? -1 : 1;
        const hh = +m[8].slice(1, 3), mm = +m[8].slice(-2);
        v -= sign * (hh * 60 + mm) * 60000;
      }
    } else {
      v = new Date(...parts).getTime();
    }
  }
  if (_dates.size > 20000) _dates.clear();
  _dates.set(s, v);
  return v;
}
const p2 = (n) => String(n).padStart(2, '0');
export function iso(t) {
  const d = new Date(t);
  return `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}T${p2(d.getHours())}:${p2(d.getMinutes())}:${p2(d.getSeconds())}.${String(d.getMilliseconds()).padStart(3, '0')}`;
}
export const dayStart = (t) => { const d = new Date(t); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime(); };
const DAY = 86400000;

// ── 체온 판정 기록 (측정에 저장하는 값. 화면은 쓰지 않는다 — Flutter judgment.dart 그대로)
export const minTemp = 340, maxTemp = 420;
function judge(value, baseline) {
  const diff = value - baseline;
  let stage;
  if (diff >= 15 || value >= 390) stage = 'danger';
  else if (diff >= 10 || value >= 380) stage = 'abnormal';
  else if (diff <= -10 || value <= 355) stage = 'low';
  else if (diff >= 5 || value >= 375) stage = 'caution';
  else stage = 'normal';
  return { stage, baseline, diff };
}

// ── 평소 체온(기준선): Flutter baseline.dart 와 같은 경험적 베이즈 계산 (논문 수치).
export const defaultBaseline = 366;
const POP_MEAN = 366.4, POP_SD = 3.5, BETWEEN_SD = 1.49;
const KAPPA = (POP_SD * POP_SD) / (BETWEEN_SD * BETWEEN_SD);
const CALL_EXCLUSION = DAY;
export const deviationZ = 2;

function computeBaseline(resident, history, now, callTimes) {
  const nearCall = (t) => callTimes.some((c) => Math.abs(t - c) <= CALL_EXCLUSION);
  const values = [];
  for (const m of history) {
    if (m.residentId !== resident.id || m.voidedAt) continue;
    const t = ms(m.measuredAt);
    if (t > now || nearCall(t)) continue;
    values.push(m.value);
  }
  const fit = (xs) => {
    const n = xs.length;
    const mean = n === 0 ? POP_MEAN : xs.reduce((a, b) => a + b, 0) / n;
    const mu = (n * mean + KAPPA * POP_MEAN) / (n + KAPPA);
    let ss = 0;
    for (const x of xs) ss += (x - mu) * (x - mu);
    const variance = (ss + KAPPA * POP_SD * POP_SD) / (Math.max(0, n - 1) + KAPPA);
    return [mu, Math.max(1, Math.sqrt(variance))];
  };
  let [mu, sd] = fit(values);
  let usual = values;
  for (let round = 0; round < 5; round++) {
    const kept = values.filter((x) => Math.abs(x - mu) / sd <= 3);
    if (kept.length === usual.length) break;
    usual = kept;
    [mu, sd] = fit(usual);
  }
  const manual = resident.baselineManual;
  const mk = (value, source, mean) => ({
    value, source, count: usual.length, sd, mean,
    zOf: (v) => (v - mean) / sd,
    sideOf(v) { const z = (v - mean) / sd; return z >= deviationZ ? 1 : (z <= -deviationZ ? -1 : 0); },
    get note() {
      return source === 'manual' ? '간호사 지정' : source === 'personal' ? `기록 ${usual.length}개 · 흩어짐 ±${(sd / 10).toFixed(2)}℃` : '기록이 없어 연구 평균';
    },
  });
  if (manual != null) return mk(manual, 'manual', manual);
  // Dart round: .5 는 0에서 먼 쪽으로
  const r = Math.sign(mu) * Math.round(Math.abs(mu));
  return mk(r, usual.length === 0 ? 'research' : 'personal', mu);
}

// ── 글자
export const fmtTemp = (v) => (v / 10).toFixed(1);
export const fmtC = (v) => `${fmtTemp(v)}°C`;
export const fmtDiff = (d) => `${d >= 0 ? '+' : '−'}${(Math.abs(d) / 10).toFixed(1)}`;
export const hhmm = (t) => { const d = new Date(t); return `${p2(d.getHours())}:${p2(d.getMinutes())}`; };
export function relTime(t, now) {
  const days = Math.round((dayStart(now) - dayStart(t)) / DAY);
  if (days === 0) return hhmm(t);
  if (days === 1) return `어제 ${hhmm(t)}`;
  const d = new Date(t);
  return `${d.getMonth() + 1}/${d.getDate()} ${hhmm(t)}`;
}
export const diffWords = (diff) => diff === 0 ? '평소와 같아요' : `평소보다 ${diff > 0 ? '+' : '−'}${(Math.abs(diff) / 10).toFixed(1)}° ${diff > 0 ? '높아요' : '낮아요'}`;
export const shortName = (name) => name.length >= 3 ? name.slice(name.length - 2) : name;

const ROLE_LABEL = { care: '생활 선생님', nurse: '간호 선생님', office: '관리자', director: '원장', admin: '사무', doctor: '의료진' };
export function displayName(s) {
  if (s.title === s.name) return s.name;
  const def = s.role === 'nurse' ? '간호사' : s.role === 'director' ? '원장님' : s.role === 'doctor' ? '원장' : '선생님';
  return `${s.name} ${s.title ?? def}`;
}
export { ROLE_LABEL };

// ── 저장소
export class Repo {
  constructor(state, { me, memberAdmin = false }) {
    this.state = state;
    this.me = me;
    this.memberAdmin = memberAdmin;
    this._cache = new Map();
    this._rev = 0;
    this.normalize();
  }

  /// 빠진 칸 채우기 (Flutter가 읽을 때 null이면 기본값으로 읽는다 — 그대로 둬도 되지만 화면 계산이 편하게).
  normalize() {
    const s = this.state;
    s.roster ??= {};
    for (const k of ['staff', 'classes', 'residents']) s.roster[k] ??= [];
    for (const k of ['measurements', 'entries', 'receipts', 'calls', 'messages', 'photos', 'cases']) s[k] ??= [];
    s.seq ??= 0;
    this.touch();
  }

  /// 자료가 바뀌었다: 계산 기억을 지운다.
  touch() { this._cache.clear(); this._rev++; }

  memo(key, f) {
    if (this._cache.has(key)) return this._cache.get(key);
    const v = f();
    this._cache.set(key, v);
    return v;
  }

  id(p) { this.state.seq = (this.state.seq ?? 0) + 1; return `${p}-${this.state.seq}`; }
  now() { return Date.now(); }

  // ── 명단
  get staffList() { return this.state.roster.staff.filter((s) => !s.example); }
  staff(id) {
    return this.staffList.find((s) => s.id === id) ?? { id, name: id === 'system' ? '자동' : '알 수 없음', role: 'care' };
  }
  get classes() {
    return this.memo('classes', () => this.state.roster.classes.filter((c) => !c.example).sort((a, b) => a.order - b.order));
  }
  classOf(id) { return this.state.roster.classes.find((c) => c.id === id) ?? { id, name: '', homeroomId: '', teacherIds: [] }; }
  get residents() {
    return this.memo('residents', () => this.state.roster.residents.filter((r) => !r.example && !r.archivedAt));
  }
  resident(id) { return this.state.roster.residents.find((r) => r.id === id); }
  residentsOf(classId) {
    return this.memo('residentsOf|' + classId, () => this.residents.filter((r) => r.classId === classId).sort((a, b) => a.order - b.order));
  }
  get placement() { return this.state.roster.placement ?? {}; }

  teachersOf(classId) {
    return this.memo('teachersOf|' + classId, () => {
      const c = this.state.roster.classes.find((x) => x.id === classId);
      if (!c) return new Set();
      const out = new Set();
      if (c.homeroomId) out.add(c.homeroomId);
      for (const t of c.teacherIds ?? []) out.add(t);
      for (const [staffId, cls] of Object.entries(this.placement)) if (cls === classId) out.add(staffId);
      return out;
    });
  }
  classesOf(staffId) {
    return this.memo('classesOf|' + staffId, () => new Set(this.classes.filter((c) => this.teachersOf(c.id).has(staffId)).map((c) => c.id)));
  }
  homeClassOf(staffId) {
    for (const c of this.classes) if (c.homeroomId === staffId) return c.id;
    const p = this.placement[staffId];
    if (p && this.classes.some((c) => c.id === p)) return p;
    return [...this.classesOf(staffId)][0] ?? null;
  }
  /// 담당 반이 없는 생활관 선생님 (야간 당직 · 권한 반을 따로 정한 사람은 아니다). 모든 반을 보기만 하고 기록하지는 못한다.
  hasNoClass(staffId) {
    const s = this.state.roster.staff.find((x) => x.id === staffId);
    if (!s || s.role !== 'care') return false;
    if ((this.state.roster.shiftTemplate?.night ?? []).includes(staffId)) return false;
    if (this.state.roster.permissions?.[staffId]) return false;
    return this.classesOf(staffId).size === 0;
  }
  /// 담임이 될 수 있는 직종인지: 간호 선생님 · 관리자 역할은 반 담당이어도 담임 목록에 넣지 않는다.
  isHomeroomRole(staffId) { const role = this.staff(staffId).role; return role !== 'nurse' && role !== 'office'; }
  /// 반 담임 선생님 이름들 (이름순 — 정한 순서는 따지지 않는다). 간호 선생님 · 관리자 역할은 넣지 않는다. 없으면 '없음'.
  teacherNamesOf(classId) {
    const names = [...this.teachersOf(classId)].filter((t) => this.isHomeroomRole(t)).map((t) => this.staff(t).name).filter(Boolean)
      .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
    return names.length ? names.join(', ') : '없음';
  }
  /// 체온을 재고 기록할 수 있는 반 (담당 반이 없는 생활관 선생님은 없다)
  measurableClasses(staffId) {
    return this.memo('measurable|' + staffId, () => {
      const all = new Set(this.classes.map((c) => c.id));
      const s = this.state.roster.staff.find((x) => x.id === staffId);
      // 간호 선생님: 담당 반을 정했으면 그 반만, 안 정했으면 모든 반
      if (s && s.role === 'nurse') {
        const mine = this.classesOf(staffId);
        return mine.size ? mine : all;
      }
      if (!s || s.role !== 'care') return all;
      const night = this.state.roster.shiftTemplate?.night ?? [];
      if (night.includes(staffId)) return all;
      const p = this.state.roster.permissions?.[staffId];
      if (p) return new Set(p.filter((x) => all.has(x)));
      return this.classesOf(staffId);
    });
  }
  /// 보이는 반: 기록할 수 있는 반과 같다. 담당 반이 없는 생활관 선생님에게는 모든 반이 보인다 (보기만).
  myClasses(staffId) { return this.hasNoClass(staffId) ? new Set(this.classes.map((c) => c.id)) : this.measurableClasses(staffId); }
  entryClass(e) {
    return e.classId ?? (e.residentId == null ? null : (this.resident(e.residentId)?.classId ?? null));
  }
  isMyEntry(e, mine) { const c = this.entryClass(e); return c == null || mine.has(c); }

  /// 반 담임 이력 (타임라인 구분선).
  homeroomHistoryOf(classId) {
    const c = this.classOf(classId);
    const prev = this.state.roster.previousHomeroom?.[classId];
    const out = [];
    if (prev) out.push({ staffId: prev, from: new Date(2024, 2, 1).getTime() });
    out.push({ staffId: c.homeroomId, from: new Date(2026, 2, 1).getTime() });
    return out;
  }

  /// 회원으로 들어왔는데 명단에 없으면 넣는다 (Flutter ensureMember).
  ensureMember(id, name, role) {
    const list = this.state.roster.staff;
    const i = list.findIndex((s) => s.id === id);
    if (i < 0) { list.push({ id, name, role, title: role === 'office' ? '관리자' : null, team: null }); return true; }
    if (list[i].name !== name) { list[i] = { ...list[i], name }; return true; }
    return false;
  }

  // ── 근무조 (인수인계 "직전 근무 이후")
  shiftsAround(at) {
    const out = [];
    const tpl = this.state.roster.shiftTemplate ?? {};
    const d0 = new Date(at);
    for (let d = -1; d <= 1; d++) {
      const day = new Date(d0.getFullYear(), d0.getMonth(), d0.getDate() + d);
      const key = (t) => `sh-${day.getFullYear()}${p2(day.getMonth() + 1)}${p2(day.getDate())}-${t}`;
      const add = (t, from, to) => {
        const ids = tpl[t] ?? [];
        if (!ids.length) return;
        out.push({ id: key(t), startAt: day.getTime() + from * 3600000, endAt: day.getTime() + to * 3600000, staffIds: ids });
      };
      add('am', 7, 15); add('pm', 14, 22); add('night', 22, 31);
    }
    return out;
  }
  shiftAt(at, staffId) {
    for (const s of this.shiftsAround(at).reverse()) {
      if (at >= s.startAt && at < s.endAt && (staffId == null || s.staffIds.includes(staffId))) return s;
    }
    return null;
  }
  handoverSince(staffId, at) {
    const mine = this.shiftsAround(at).filter((s) => s.staffIds.includes(staffId) && s.startAt < at).sort((a, b) => b.startAt - a.startAt);
    const current = this.shiftAt(at, staffId);
    const previous = mine.filter((s) => s.id !== current?.id);
    if (previous.length) return previous[0].startAt;
    return at - DAY;
  }

  // ── 체온
  measurementsOf(residentId) {
    return this.memo('ms|' + residentId, () =>
      this.state.measurements.filter((m) => m.residentId === residentId).sort((a, b) => ms(b.measuredAt) - ms(a.measuredAt)));
  }
  measurement(id) { return this.state.measurements.find((m) => m.id === id) ?? null; }
  latestOf(residentId) { return this.measurementsOf(residentId).find((m) => !m.voidedAt) ?? null; }
  baselineOf(residentId, at) {
    return this.memo(`base|${residentId}|${Math.floor(at / 1000)}`, () => {
      const r = this.resident(residentId) ?? { id: residentId };
      const calls = this.state.calls.filter((c) => c.residentId === residentId && c.status !== 'canceled').map((c) => ms(c.createdAt));
      return computeBaseline(r, this.state.measurements, at, calls);
    });
  }
  baselineBefore(m) { return this.baselineOf(m.residentId, ms(m.measuredAt) - 1000); }
  diffOf(m) { return m.value - this.baselineBefore(m).value; }
  sideOf(m) { return this.baselineBefore(m).sideOf(m.value); }

  // ── 글
  get liveEntries() { return this.state.entries.filter((e) => !e.deletedAt); }
  /// 최신 먼저. 같은 시각이면 나중에 쓴 글이 먼저.
  get entries() {
    return this.memo('entries', () => {
      const list = this.liveEntries.slice().reverse();
      const pos = new Map(list.map((e, i) => [e.id, i]));
      return list.sort((a, b) => (ms(b.createdAt) - ms(a.createdAt)) || (pos.get(a.id) - pos.get(b.id)));
    });
  }
  entry(id) { return this.state.entries.find((e) => e.id === id) ?? null; }
  isPost(e) { return e.measurementId == null && e.kindLabel !== '간호사 호출' && e.kindLabel !== '간호사 호출 취소'; }
  canEditEntry(e, staffId) { return e.authorId === staffId && this.isPost(e) && !e.deletedAt; }

  archiveEntriesOf(residentId) {
    return this.memo('archive|' + residentId, () => {
      const r = this.resident(residentId);
      return this.liveEntries
        .filter((e) => (e.scope === 'resident' && e.residentId === residentId) || (e.scope === 'classScope' && e.classId === r?.classId))
        .sort((a, b) => ms(b.createdAt) - ms(a.createdAt));
    });
  }

  // ── 읽음 · 확인
  isRead(entryId, staffId) {
    return this._readSet().has(entryId + '|' + staffId);
  }
  _readSet() {
    return this.memo('readSet', () => new Set(this.state.receipts.filter((r) => r.source !== 'like').map((r) => r.entryId + '|' + r.staffId)));
  }
  readersOf(entryId) {
    const seen = new Set(), out = [];
    for (const r of this.state.receipts) if (r.entryId === entryId && r.source !== 'like' && !seen.has(r.staffId)) { seen.add(r.staffId); out.push(r); }
    return out;
  }
  viewCount(e) {
    const cls = this.entryClass(e);
    if (cls == null) return 0;
    const seen = new Set([...this.readersOf(e.id).map((r) => r.staffId), e.authorId]);
    return [...this.teachersOf(cls)].filter((t) => seen.has(t)).length;
  }
  confirmTargets(e) {
    const cls = this.entryClass(e);
    if (cls == null) return new Set();
    // 간호 선생님은 반 담당이어도 확인할 사람이 아니다
    return new Set([...this.teachersOf(cls)].filter((t) => t !== e.authorId && this.isHomeroomRole(t)));
  }
  isConfirmed(entryId, staffId) {
    return this.state.receipts.some((r) => r.entryId === entryId && r.staffId === staffId && r.source === 'confirm');
  }
  pendingConfirmsFor(staffId) {
    return this.memo('pending|' + staffId, () =>
      this.entries.filter((e) => e.needsConfirm && this.confirmTargets(e).has(staffId) && !this.isConfirmed(e.id, staffId)));
  }
  badgeCount(staffId) { return this.pendingConfirmsFor(staffId).length; }

  // ── 인수인계 목록 (Flutter HandoverData)
  handover(me, now) {
    return this.memo(`handover|${me}|${Math.floor(now / 60000)}`, () => {
      const since = this.handoverSince(me, now);
      const mine = this.myClasses(me);
      const all = this.entries.filter((e) => this.isMyEntry(e, mine)).sort((a, b) => ms(b.createdAt) - ms(a.createdAt));
      const openTask = (e) => e.task != null && !e.task.done;
      const todos = all.filter((e) => openTask(e) && e.measurementId == null).sort((a, b) => {
        const da = a.task.dueAt ? ms(a.task.dueAt) : null, db = b.task.dueAt ? ms(b.task.dueAt) : null;
        if (da != null && db != null && da !== db) return da - db;
        if ((da == null) !== (db == null)) return da == null ? 1 : -1;
        return ms(a.createdAt) - ms(b.createdAt);
      });
      const feed = all.filter((e) =>
        !(openTask(e) && e.measurementId == null) &&
        (ms(e.createdAt) >= since || openTask(e) || (e.scope === 'facility' && e.pinned) ||
          (e.needsConfirm && this.confirmTargets(e).has(me) && !this.isConfirmed(e.id, me))));
      // 지난 기록까지 모두 (할 일 줄에 올라간 것은 빼고). 화면이 날짜별로 열어 보여 준다.
      const history = all.filter((e) => !(openTask(e) && e.measurementId == null));
      return { todos, feed, history };
    });
  }
  isUnread(e, me) { return e.authorId !== me && !this.isRead(e.id, me); }

  // ── 사진
  photosOf(residentId) {
    return this.memo('photos|' + residentId, () =>
      (this.state.photos ?? []).filter((p) => p.residentId === residentId).sort((a, b) => ms(b.uploadedAt) - ms(a.uploadedAt)));
  }
  profilePhotoOf(residentId) { return this.photosOf(residentId)[0] ?? null; }
  canUploadPhoto(staffId, residentId) {
    const r = this.resident(residentId);
    if (!r) return false;
    const role = this.state.roster.staff.find((s) => s.id === staffId)?.role;
    return role === 'office' || this.classesOf(staffId).has(r.classId);
  }

  // ── 호출
  openCallOf(residentId) {
    let best = null;
    for (const c of this.state.calls) {
      if (c.residentId !== residentId || c.status !== 'open') continue;
      if (!best || ms(c.createdAt) > ms(best.createdAt)) best = c;
    }
    return best;
  }

  // ── 복약 가이드
  get medGuide() {
    const g = this.state.medGuide;
    if (!g) return null;
    const blocks = Array.isArray(g.blocks) ? g.blocks : [{ id: 'b1', type: 'text', text: g.body ?? '', url: null, name: null }];
    return { blocks, updatedBy: g.updatedBy, updatedAt: g.updatedAt };
  }
  medGuideBody() {
    const g = this.medGuide;
    if (!g) return '';
    return g.blocks.filter((b) => b.type === 'text' && (b.text ?? '').trim()).map((b) => b.text.trim()).join('\n');
  }
  canEditMedGuide(staffId) {
    const role = this.state.roster.staff.find((s) => s.id === staffId)?.role;
    return role === 'nurse' || role === 'office';
  }

  // ── 이 별님 기록 건수 (프로필 "총 n건")
  recordTotalOf(residentId) {
    const own = this.archiveEntriesOf(residentId).filter((e) => e.scope === 'resident' && e.measurementId == null).map((e) => ms(e.createdAt));
    const m = this.measurementsOf(residentId).map((x) => ms(x.measuredAt));
    const all = [...own, ...m];
    return { count: all.length, since: all.length ? Math.min(...all) : null };
  }

  // ═══ 바꾸기 (모두 Flutter와 같은 JSON을 만든다) ═══
  _markRead(entryId, staffId, at, source) {
    if (this.isRead(entryId, staffId)) return false;
    this.state.receipts.push({ entryId, staffId, readAt: iso(at), source });
    this._cache.delete('readSet');
    return true;
  }
  markRead(entryId, staffId, at = this.now(), source = 'feed') {
    const changed = this._markRead(entryId, staffId, at, source);
    if (changed) this.touch();
    return changed;
  }
  confirm(entryId, staffId) {
    if (this.isConfirmed(entryId, staffId)) return;
    const at = this.now();
    this.state.receipts.push({ entryId, staffId, readAt: iso(at), source: 'confirm' });
    this._markRead(entryId, staffId, at, 'feed');
    this.touch();
  }

  /// 새 글 (Flutter addEntry: id 붙이고, 쓴 사람은 읽음).
  addEntry(e) {
    const at = e.createdAt ?? iso(this.now());
    const entry = {
      id: this.id('e'),
      scope: e.scope ?? 'resident',
      authorId: e.authorId,
      kindLabel: e.kindLabel,
      createdAt: at,
      classId: e.classId ?? null,
      residentId: e.residentId ?? null,
      title: e.title ?? null,
      body: e.body ?? null,
      photoCount: 0,
      measurementId: e.measurementId ?? null,
      caseId: null,
      task: null,
      pinned: false,
      updatedAt: null,
      revisions: [],
      deletedAt: null,
      deletedBy: null,
      ...(e.needsConfirm ? { needsConfirm: true } : {}),
    };
    this.state.entries.push(entry);
    this.state.receipts.push({ entryId: entry.id, staffId: entry.authorId, readAt: at, source: 'feed' });
    this.touch();
    return entry;
  }
  editEntry(entryId, { body, title, by }) {
    const i = this.state.entries.findIndex((e) => e.id === entryId);
    if (i < 0) return;
    const e = this.state.entries[i];
    if (e.body === body && (title == null || e.title === title)) return;
    const at = iso(this.now());
    this.state.entries[i] = {
      ...e,
      body,
      title: title ?? e.title,
      updatedAt: at,
      revisions: [...(e.revisions ?? []), { body: e.body ?? '', editedBy: by, editedAt: at }],
    };
    this.touch();
  }
  deleteEntry(entryId, by) {
    const i = this.state.entries.findIndex((e) => e.id === entryId);
    if (i < 0 || this.state.entries[i].deletedAt) return;
    this.state.entries[i] = { ...this.state.entries[i], deletedAt: iso(this.now()), deletedBy: by };
    this.touch();
  }

  /// 체온 저장 (Flutter saveMeasurement와 같은 글 · 측정. 이상 건(Case)은 만들지 않는다 — 앱은 판정하지 않는다).
  saveMeasurement({ residentId, value, by, at = this.now(), replaceEntryId = null, correctsId = null }) {
    if (value < minTemp || value > maxTemp) throw new Error('체온은 34.0~42.0℃ 사이여야 해요');
    const r = this.resident(residentId);
    const base = this.baselineOf(residentId, at).value;
    const m = {
      id: this.id('m'),
      residentId,
      classId: r.classId,
      value,
      measuredAt: iso(at),
      recordedBy: by,
      judgment: judge(value, base),
      source: 'quick',
      caseId: null,
      voidedAt: null,
      voidedBy: null,
      voidReason: null,
      correctsId,
    };
    // 열린 체온 할 일 자동 완료
    for (let i = 0; i < this.state.entries.length; i++) {
      const e = this.state.entries[i];
      if (e.residentId !== residentId || e.deletedAt || !e.task || e.task.done || e.task.kind !== 'temp') continue;
      this.state.entries[i] = { ...e, task: { ...e.task, done: true, doneBy: by, doneAt: iso(at), resultMeasurementId: m.id } };
      this._markRead(e.id, by, at, 'remeasure');
    }
    const oldIdx = replaceEntryId == null ? -1
      : this.state.entries.findIndex((e) => e.id === replaceEntryId && !e.deletedAt && e.residentId === residentId);
    if (oldIdx >= 0) {
      const old = this.state.entries[oldIdx];
      this.state.entries[oldIdx] = { ...old, measurementId: m.id, caseId: null, createdAt: iso(at), updatedAt: iso(at) };
      this._markRead(old.id, by, at, 'remeasure');
    } else {
      const e = {
        id: this.id('e'), scope: 'resident', authorId: by, kindLabel: '체온 기록', createdAt: iso(at),
        classId: r.classId, residentId, title: null, body: null, photoCount: 0, measurementId: m.id, caseId: null,
        task: null, pinned: false, updatedAt: null, revisions: [], deletedAt: null, deletedBy: null,
      };
      this.state.entries.push(e);
      this._markRead(e.id, by, at, 'feed');
    }
    this.state.measurements.push(m);
    this.touch();
    return m;
  }
  voidMeasurement(id, by, reason = '잘못 잰 값') {
    const i = this.state.measurements.findIndex((m) => m.id === id);
    if (i < 0) return;
    this.state.measurements[i] = { ...this.state.measurements[i], voidedAt: iso(this.now()), voidedBy: by, voidReason: reason };
    this.touch();
  }

  /// 간호쌤 호출 (Flutter callNurse): 의료 호출함 + 별님카드 기록.
  callNurse(residentId, by, reason) {
    const at = this.now();
    const r = this.resident(residentId);
    const open = this.state.cases.find((c) => c.residentId === residentId && c.status !== 'closed');
    const latest = this.latestOf(residentId);
    const call = {
      id: this.id('call'), residentId,
      level: open == null ? 'general' : (open.severity === 'danger' ? 'urgent' : 'observe'),
      status: 'open', createdAt: iso(at), createdBy: by, summary: reason,
      temp: latest?.value ?? null, diff: latest?.judgment?.diff ?? null, caseId: open?.id ?? null,
      videoAt: null, doneAt: null, doctorId: null, forwardedAt: null, forwardedBy: null,
    };
    this.state.calls.push(call);
    if (latest) {
      this.state.messages.push({
        id: this.id('msg'), callId: call.id, authorId: 'system', body: `${fmtTemp(latest.value)}°C`, at: iso(at), kind: 'vital',
        data: { value: latest.value, baseline: latest.judgment.baseline, diff: latest.judgment.diff, stage: latest.judgment.stage, by },
      });
    }
    this.addEntry({ scope: 'resident', authorId: by, kindLabel: '간호사 호출', createdAt: iso(at), classId: r.classId, residentId, body: `간호 선생님을 호출했어요. ${reason}` });
    return call;
  }
  cancelCall(callId, by) {
    const i = this.state.calls.findIndex((c) => c.id === callId);
    if (i < 0 || this.state.calls[i].status !== 'open') return;
    const at = this.now();
    const c = this.state.calls[i];
    this.state.calls[i] = { ...c, status: 'canceled', doneAt: iso(at) };
    const who = this.staff(by);
    this.state.messages.push({ id: this.id('msg'), callId, authorId: 'system', body: `${withSubject(displayName(who))} 호출을 취소했어요`, at: iso(at), kind: 'system', data: {} });
    const r = this.resident(c.residentId);
    this.addEntry({ scope: 'resident', authorId: by, kindLabel: '간호사 호출 취소', createdAt: iso(at), classId: r.classId, residentId: r.id, body: '간호 선생님 호출을 취소했어요.' });
  }

  saveMedGuideBlocks(blocks, by) {
    if (!this.canEditMedGuide(by)) throw new Error('간호 선생님이나 관리자만 복약 가이드를 고칠 수 있어요');
    this.state.medGuide = { blocks, updatedBy: by, updatedAt: iso(this.now()) };
    this.touch();
  }
  addPhoto(residentId, url, by) {
    if (!this.canUploadPhoto(by, residentId)) throw new Error('담당 선생님만 프로필 사진을 올릴 수 있어요.');
    const p = { id: this.id('ph'), residentId, url, uploadedBy: by, uploadedAt: iso(this.now()) };
    (this.state.photos ??= []).push(p);
    this.touch();
    return p;
  }
}

/// '김하늘 선생님' → '김하늘 선생님이' (받침 따라 이/가). Flutter withSubject.
export function withSubject(word) {
  const base = word.replace(/[)\s]+$/, '');
  if (!base) return `${word}이(가)`;
  const c = base.charCodeAt(base.length - 1);
  if (c < 0xac00 || c > 0xd7a3) return `${word}이(가)`;
  return (c - 0xac00) % 28 === 0 ? `${word}가` : `${word}이`;
}

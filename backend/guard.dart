// 저장 검사: 회원이 보낸 새 자료(state)를 지금 자료와 견주어, 그 사람이 해도 되는 변경인지 본다.
// 화면(Flutter · /m)의 제한은 누구나 건너뛸 수 있으므로 서버에서 한 번 더 막는다.
//
// 누구에게나:
//  - 자료를 통째로 비우거나(null) 틀이 깨진 자료는 받지 않는다.
//  - 기록은 지워지지 않는다 (글 · 체온 · 호출 · 사진 · 관리 기록 등은 "삭제 표시"만 한다).
// 관리자 페이지 권한이 없는 회원은 추가로:
//  - 명단(반 · 별님 · 선생님 · 권한)을 바꿀 수 없다. 명단의 내 이름만 맞출 수 있다.
//  - 복약 가이드는 간호 선생님 · 관리자 직종만 고친다.
//  - 새 기록은 내 이름으로만, 내가 볼 수 있는 반의 별님에게만 남긴다.
//  - 남이 쓴 글의 내용과 남이 잰 체온 값은 바꿀 수 없다.
//
// 돌려주는 값: 문제없으면 null, 아니면 막은 까닭 (사용자에게 보여 줄 한 줄).

/// 지워지면 안 되는 목록 (항목마다 id가 있다).
const _keptLists = [
  'entries', 'measurements', 'calls', 'messages', 'photos', 'logs', 'cases', 'events',
  'notices', 'replies', 'prescriptions', 'approvals', 'signs',
];

String? checkStateChange(Object? oldState, Object? newState, {required String me, required bool admin}) {
  if (newState is! Map || newState['v'] != 1) return '저장 형식을 확인해 주세요.';
  final roster = newState['roster'];
  if (roster is! Map || roster['staff'] is! List || roster['classes'] is! List || roster['residents'] is! List) {
    return '저장 형식을 확인해 주세요.';
  }
  // 빈 DB (서버를 처음 켠 직후): 관리자는 그대로, 다른 회원은 빈 자료에서 시작한 것으로 보고 같은 규칙을 적용한다.
  if (oldState is! Map) {
    if (admin) return null;
    return checkStateChange(const {'roster': {'staff': [], 'classes': [], 'residents': []}}, newState, me: me, admin: false);
  }

  // ── 지워진 기록이 없는지
  for (final key in _keptLists) {
    final before = _byId(oldState[key]);
    if (before.isEmpty) continue;
    final after = _byId(newState[key]);
    for (final e in before.entries) {
      if (!after.containsKey(e.key) && !_isExample(e.value)) return '기록은 지울 수 없어요. 새로고침한 뒤 다시 해 주세요.';
    }
  }
  final oldSeq = oldState['seq'], newSeq = newState['seq'];
  if (oldSeq is num && (newSeq is! num || newSeq < oldSeq)) return '오래된 화면에서 저장했어요. 새로고침한 뒤 다시 해 주세요.';
  // ── 역할(직종)은 관리자 역할인 사람만 바꾼다 (관리자 페이지 권한만으로는 안 된다).
  //    관리자 역할(직종 관리자)은 첫 관리자(admin)만 주거나 거둔다. admin 의 명단 정보도 admin 만 바꾼다.
  {
    final before = _byId((oldState['roster'] as Map?)?['staff']), after = _byId(roster['staff']);
    final manager = me == 'admin';
    final office = before[me]?['role'] == 'office';
    for (final id in {...before.keys, ...after.keys}) {
      final a = before[id], b = after[id];
      if (!manager && (a?['role'] == 'office') != (b?['role'] == 'office')) return '관리자 역할은 첫 관리자(admin)만 정할 수 있어요.';
      // 새로 들어오는 선생님(가입 승인)은 생활 선생님으로만
      if (!manager && !office && a?['role'] != b?['role'] && !(a == null && b?['role'] == 'care')) {
        return '역할은 관리자만 바꿀 수 있어요.';
      }
      if (id == 'admin' && me != 'admin' && a != null && !_same(a, b)) return '첫 관리자 정보는 바꿀 수 없어요.';
    }
  }
  // ── 다른 선생님의 담당 반은 관리자 역할인 사람만 바꾼다. 관리자 페이지 권한만 있으면 내 담당 반만 바꾼다.
  //    (가입 승인으로 새로 들어오는 선생님의 희망 반은 넣을 수 있다.)
  {
    final oldRoster = (oldState['roster'] as Map?) ?? const {};
    final before = _byId(oldRoster['staff']);
    if (me != 'admin' && before[me]?['role'] != 'office') {
      Set<Object?> others(Map r, Object? classId) {
        final c = _byId(r['classes'])[classId];
        final placement = (r['placement'] as Map?) ?? const {};
        return {
          if (c != null && c['homeroomId'] != null && c['homeroomId'] != '') c['homeroomId'],
          if (c != null) ...(c['teacherIds'] as List? ?? const []),
          for (final e in placement.entries)
            if (e.value == classId) e.key,
        }.where((t) => t != me && before.containsKey(t)).toSet();
      }

      for (final id in {..._byId(oldRoster['classes']).keys, ..._byId(roster['classes']).keys}) {
        final a = others(oldRoster, id), b = others(roster, id);
        if (a.length != b.length || !a.containsAll(b)) return '다른 선생님의 담당 반은 관리자만 바꿀 수 있어요.';
      }
    }
  }
  if (admin) return null;

  // ── 명단: 내 이름 말고는 그대로
  final oldRoster = (oldState['roster'] as Map?) ?? const {};
  for (final key in {...oldRoster.keys, ...roster.keys}) {
    if (key == 'staff') continue;
    if (!_same(oldRoster[key], roster[key])) return '명단은 관리자 페이지에서만 바꿀 수 있어요.';
  }
  final oldStaff = _byId(oldRoster['staff']), newStaff = _byId(roster['staff']);
  for (final id in {...oldStaff.keys, ...newStaff.keys}) {
    final a = oldStaff[id], b = newStaff[id];
    if (_same(a, b)) continue;
    if (id != me || b == null) return '명단은 관리자 페이지에서만 바꿀 수 있어요.';
    if (a == null) {
      // 가입 승인 뒤 첫 로그인: 생활 선생님으로만 들어간다 (직종은 관리자가 바꾼다)
      if (b['role'] != 'care') return '직종은 관리자 페이지에서만 바꿀 수 있어요.';
    } else if (!_same({...a, 'name': null}, {...b, 'name': null})) {
      return '명단은 관리자 페이지에서만 바꿀 수 있어요.';
    }
  }

  // ── 복약 가이드
  final myRole = oldStaff[me]?['role'];
  if (!_same(oldState['medGuide'], newState['medGuide']) && myRole != 'nurse' && myRole != 'office') {
    return '복약 가이드는 간호 선생님이나 관리자만 고칠 수 있어요.';
  }

  // ── 새 기록은 내 이름으로, 내가 볼 수 있는 반에만
  final residents = _byId(oldRoster['residents']);
  final mine = _myClasses(oldRoster, me);
  bool myResident(Object? residentId) {
    if (residentId == null) return true;
    final r = residents[residentId];
    return r == null || mine == null || mine.contains(r['classId']);
  }

  String? added(String key, String byField, String what) {
    final before = _byId(oldState[key]);
    for (final e in _byId(newState[key]).entries) {
      if (before.containsKey(e.key)) continue;
      if (e.value[byField] != me) return '$what 내 이름으로만 남길 수 있어요.';
      if (!myResident(e.value['residentId'])) return '담당하는 반의 별님에게만 남길 수 있어요.';
    }
    return null;
  }

  final denied = added('entries', 'authorId', '글은') ??
      added('measurements', 'recordedBy', '체온은') ??
      added('calls', 'createdBy', '호출은') ??
      added('photos', 'uploadedBy', '사진은');
  if (denied != null) return denied;

  // ── 남의 기록은 내용을 바꿀 수 없다 (읽음 · 확인 · 재측정 연결 · 할 일 완료는 다른 칸이라 괜찮다)
  String? frozen(String key, String byField, List<String> fields, String message) {
    final after = _byId(newState[key]);
    for (final e in _byId(oldState[key]).entries) {
      if (e.value[byField] == me) continue;
      final b = after[e.key];
      if (b == null) continue;
      for (final f in fields) {
        if (!_same(e.value[f], b[f])) return message;
      }
    }
    return null;
  }

  final changed = frozen('entries', 'authorId', const ['authorId', 'scope', 'kindLabel', 'classId', 'residentId', 'title', 'body', 'deletedAt', 'deletedBy'],
          '다른 선생님이 쓴 글은 고치거나 지울 수 없어요.') ??
      frozen('measurements', 'recordedBy', const ['recordedBy', 'residentId', 'value', 'measuredAt'], '다른 선생님이 잰 체온 값은 바꿀 수 없어요.') ??
      frozen('photos', 'uploadedBy', const ['uploadedBy', 'residentId', 'url'], '다른 선생님이 올린 사진은 바꿀 수 없어요.') ??
      frozen('logs', 'by', const ['by', 'text', 'at'], '관리 기록은 바꿀 수 없어요.');
  if (changed != null) return changed;

  // ── 읽음 · 확인 표시는 내 것만 더한다
  final oldReceipts = {for (final r in (oldState['receipts'] as List? ?? const [])) if (r is Map) _receiptKey(r)};
  for (final r in (newState['receipts'] as List? ?? const [])) {
    if (r is Map && !oldReceipts.contains(_receiptKey(r)) && r['staffId'] != me) return '확인 표시는 내 이름으로만 남길 수 있어요.';
  }
  return null;
}

String _receiptKey(Map r) => '${r['entryId']}|${r['staffId']}|${r['source']}|${r['readAt']}';

bool _isExample(Map item) => item['example'] == true || '${item['id']}'.startsWith('ex_');

Map<Object, Map> _byId(Object? list) => {
      if (list is List)
        for (final x in list)
          if (x is Map && x['id'] != null) x['id'] as Object: x,
    };

/// 이 사람이 기록을 남길 수 있는 반 (앱의 measurableClasses 와 같다). null = 모든 반.
Set<Object?>? _myClasses(Map roster, String me) {
  final classes = [for (final c in (roster['classes'] as List? ?? const [])) if (c is Map) c];
  final all = {for (final c in classes) c['id']};
  final staff = _byId(roster['staff'])[me];
  if (staff != null && staff['role'] == 'nurse') {
    // 간호 선생님: 담당 반을 정했으면 그 반만
    final mine = {
      for (final c in classes)
        if (c['homeroomId'] == me || (c['teacherIds'] as List? ?? const []).contains(me)) c['id'],
    };
    return mine.isEmpty ? null : mine;
  }
  if (staff == null || staff['role'] != 'care') return null;
  final night = (roster['shiftTemplate'] as Map?)?['night'];
  if (night is List && night.contains(me)) return null;
  final allowed = (roster['permissions'] as Map?)?[me];
  if (allowed is List) return {for (final c in allowed) if (all.contains(c)) c};
  final placement = (roster['placement'] as Map?) ?? const {};
  final mine = {
    for (final c in classes)
      if (c['homeroomId'] == me || (c['teacherIds'] as List? ?? const []).contains(me) || placement[me] == c['id']) c['id'],
  };
  return mine.isEmpty ? null : mine;
}

/// JSON 값 비교. 없는 칸과 null, 1 과 1.0 은 같다고 본다 (앱마다 적는 모양이 조금 달라서).
bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    for (final k in {...a.keys, ...b.keys}) {
      if (!_same(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  if (a is Map && b == null) return a.values.every((v) => v == null);
  if (b is Map && a == null) return b.values.every((v) => v == null);
  if (a is List && b == null) return a.isEmpty;
  if (b is List && a == null) return b.isEmpty;
  return a == b;
}

// ── 정기약 (backend/regmeds.dart 가 쓴다. 앱 상태와 따로 저장하는 자료)

final _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 저장하려는 정기약 자료가 틀에 맞는지, 약 · 처방전이 지워지지 않았는지 본다. 문제없으면 null.
/// (완료한 약도 지우지 않는다. 완료 표시만 하고 기록으로 남긴다.)
String? checkRegMeds(Object? oldData, Object? newData) {
  if (newData is! Map) return '저장 형식을 확인해 주세요.';
  final items = newData['items'], docs = newData['docs'], plans = newData['plans'];
  if (items is! List || docs is! List || plans is! Map) return '저장 형식을 확인해 주세요.';
  if (items.length > 20000 || docs.length > 20000) return '자료가 너무 많아요.';
  for (final x in items) {
    if (x is! Map || x['id'] is! String || x['residentId'] is! String) return '저장 형식을 확인해 주세요.';
    final days = x['days'];
    if (days is! int || days < 0 || days > 3660) return '투약일수는 0부터 3660 사이로 적어 주세요.';
    if (x['receivedOn'] is! String || !_ymd.hasMatch(x['receivedOn'] as String)) return '받은 날을 확인해 주세요.';
    final name = x['name'];
    if (name != null && (name is! String || name.length > 100)) return '약품명이 너무 길어요.';
  }
  for (final x in docs) {
    if (x is! Map || x['id'] is! String || x['residentId'] is! String) return '저장 형식을 확인해 주세요.';
    if (x['issuedOn'] is! String || !_ymd.hasMatch(x['issuedOn'] as String)) return '처방전 날짜를 확인해 주세요.';
  }
  for (final p in plans.values) {
    if (p is! Map || p['date'] is! String || !_ymd.hasMatch(p['date'] as String)) return '예약 날짜를 확인해 주세요.';
    final hospital = p['hospital'];
    if (hospital != null && (hospital is! String || hospital.length > 60)) return '병원 이름이 너무 길어요.';
  }
  if (oldData is Map) {
    Set<Object?> ids(Object? list) => {if (list is List) for (final x in list) if (x is Map) x['id']};
    final newItems = ids(items), newDocs = ids(docs);
    if (!ids(oldData['items']).every(newItems.contains) || !ids(oldData['docs']).every(newDocs.contains)) {
      return '오래된 화면에서 저장했어요. 새로고침한 뒤 다시 해 주세요.';
    }
  }
  return null;
}

/// AI가 처방전에서 읽은 값을 화면이 쓰는 모양으로 다듬는다 (이상한 값은 비운다).
Map<String, Object?> cleanPrescription(Map parsed) {
  final name = parsed['patient_name'];
  final birth = '${parsed['birth6'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
  final issued = '${parsed['issued_date'] ?? ''}';
  final drugs = <Map<String, Object?>>[];
  final list = parsed['drugs'];
  if (list is List) {
    for (final d in list.take(30)) {
      if (d is! Map) continue;
      final drug = '${d['name'] ?? ''}'.trim();
      final days = d['days'];
      final n = days is num ? days.round() : 0;
      if (drug.isEmpty && n <= 0) continue;
      drugs.add({'name': drug.length > 100 ? drug.substring(0, 100) : drug, 'days': n < 0 || n > 3660 ? 0 : n});
    }
  }
  return {
    'name': name is String ? name.replaceAll(RegExp(r'\s'), '') : '',
    'birth6': birth.length == 6 ? birth : '',
    'issued': _ymd.hasMatch(issued) ? issued : '',
    'drugs': drugs,
  };
}

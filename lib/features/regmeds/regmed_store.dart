// 정기약: 별님마다 받아 온 약 · 처방전 · 다음 예약.
//
// 앱 상태(저장소)와 따로 서버의 /api/regmeds 에 둔다 (backend/regmeds.dart).
// 화면은 통째로 읽고 통째로 저장한다. 약과 처방전은 지우지 않고, "완료"는 목록에서만 안 보이게 한다.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/models.dart';

// ── 날짜 (YYYY-MM-DD 글자로 저장한다. 시각 · 시간대와 상관없이 "그날")

String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseYmd(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// 두 날의 차이 (일). 서머타임이 있어도 맞게 센다.
int daysBetween(DateTime from, DateTime to) =>
    (DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inHours / 24).round();

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// "12월 19일 (토)"
String monthDayWeek(DateTime d) => '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';

/// "12월 19일"
String monthDay(DateTime d) => '${d.month}월 ${d.day}일';

/// "2026.12.19"
String dotDate(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

// ── 자료

/// 약 한 줄.
class RegItem {
  const RegItem({
    required this.id,
    required this.residentId,
    required this.name,
    required this.days,
    required this.receivedOn,
    this.docId,
    this.important = false,
    this.doneAt,
    this.doneBy,
    this.cleared = false,
    required this.createdBy,
    required this.createdAt,
  });
  final String id;
  final String residentId;

  /// 약품명 (없어도 된다).
  final String name;

  /// 투약일수.
  final int days;

  /// 받은 날 (YYYY-MM-DD). 처방전에서 온 약은 교부일.
  final String receivedOn;

  /// 어느 처방전에서 왔는지. 직접 추가한 약은 null.
  final String? docId;

  /// 중요한 약: 목록 순서와 남은 날 표시의 기준.
  final bool important;

  /// 완료한 시각. 완료한 약은 목록과 남은 날 표시에서 빠진다 (기록에는 남는다).
  final DateTime? doneAt;
  final String? doneBy;

  /// 완료한 뒤 새 처방전이 올라와 "완료한 약 보기"에서도 빠졌다.
  final bool cleared;
  final String createdBy;
  final DateTime createdAt;

  bool get done => doneAt != null;

  /// 약이 떨어지는 날 = 받은 날 + 투약일수.
  DateTime get dueOn => parseYmd(receivedOn).add(Duration(days: days));

  /// 남은 날. 0보다 작으면 지났다.
  int leftOn(DateTime today) => daysBetween(dayOf(today), dueOn);

  RegItem copyWith({
    String? name,
    int? days,
    String? receivedOn,
    bool? important,
    DateTime? doneAt,
    String? doneBy,
    bool clearDone = false,
    bool? cleared,
  }) =>
      RegItem(
        id: id,
        residentId: residentId,
        name: name ?? this.name,
        days: days ?? this.days,
        receivedOn: receivedOn ?? this.receivedOn,
        docId: docId,
        important: important ?? this.important,
        doneAt: clearDone ? null : (doneAt ?? this.doneAt),
        doneBy: clearDone ? null : (doneBy ?? this.doneBy),
        cleared: clearDone ? false : (cleared ?? this.cleared),
        createdBy: createdBy,
        createdAt: createdAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'residentId': residentId,
        'name': name,
        'days': days,
        'receivedOn': receivedOn,
        'docId': docId,
        'important': important,
        'doneAt': doneAt?.toIso8601String(),
        'doneBy': doneBy,
        'cleared': cleared,
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
      };

  factory RegItem.fromJson(Map<String, Object?> j) => RegItem(
        id: j['id'] as String,
        residentId: j['residentId'] as String,
        name: j['name'] as String? ?? '',
        days: (j['days'] as num?)?.toInt() ?? 0,
        receivedOn: j['receivedOn'] as String,
        docId: j['docId'] as String?,
        important: j['important'] == true,
        doneAt: j['doneAt'] is String ? DateTime.parse(j['doneAt'] as String) : null,
        doneBy: j['doneBy'] as String?,
        cleared: j['cleared'] == true,
        createdBy: j['createdBy'] as String? ?? '',
        createdAt: j['createdAt'] is String ? DateTime.parse(j['createdAt'] as String) : DateTime.fromMillisecondsSinceEpoch(0),
      );
}

/// 올린 처방전 한 장.
class RegDoc {
  const RegDoc({
    required this.id,
    required this.residentId,
    required this.issuedOn,
    this.photoUrl,
    this.hospital = '',
    required this.uploadedBy,
    required this.uploadedAt,
  });
  final String id;
  final String residentId;

  /// 교부일 (YYYY-MM-DD).
  final String issuedOn;

  /// 처방전 사진 (/api/photo/..). 직접 적은 것은 없다.
  final String? photoUrl;

  /// 병원 이름: 예약할 때 적은 이름이 그대로 온다. 예약 없이 올렸으면 비어 있다.
  final String hospital;
  final String uploadedBy;
  final DateTime uploadedAt;

  RegDoc copyWith({String? issuedOn, String? hospital}) => RegDoc(
        id: id,
        residentId: residentId,
        issuedOn: issuedOn ?? this.issuedOn,
        photoUrl: photoUrl,
        hospital: hospital ?? this.hospital,
        uploadedBy: uploadedBy,
        uploadedAt: uploadedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'residentId': residentId,
        'issuedOn': issuedOn,
        'photoUrl': photoUrl,
        'hospital': hospital,
        'uploadedBy': uploadedBy,
        'uploadedAt': uploadedAt.toIso8601String(),
      };

  factory RegDoc.fromJson(Map<String, Object?> j) => RegDoc(
        id: j['id'] as String,
        residentId: j['residentId'] as String,
        issuedOn: j['issuedOn'] as String,
        photoUrl: j['photoUrl'] as String?,
        hospital: j['hospital'] as String? ?? '',
        uploadedBy: j['uploadedBy'] as String? ?? '',
        uploadedAt: j['uploadedAt'] is String ? DateTime.parse(j['uploadedAt'] as String) : DateTime.fromMillisecondsSinceEpoch(0),
      );
}

/// 다음 병원 예약 (별님마다 하나).
class RegPlan {
  const RegPlan({required this.date, this.hospital = '', required this.by, required this.at});

  /// 예약 날짜 (YYYY-MM-DD).
  final String date;

  /// 병원 이름 (안 적어도 된다).
  final String hospital;
  final String by;
  final DateTime at;

  Map<String, Object?> toJson() => {'date': date, 'hospital': hospital, 'by': by, 'at': at.toIso8601String()};

  factory RegPlan.fromJson(Map<String, Object?> j) => RegPlan(
        date: j['date'] as String,
        hospital: j['hospital'] as String? ?? '',
        by: j['by'] as String? ?? '',
        at: j['at'] is String ? DateTime.parse(j['at'] as String) : DateTime.fromMillisecondsSinceEpoch(0),
      );
}

// ── 목록에 보이는 값

/// 남은 날 색: 7일 이내(지난 것 포함) 빨강 · 14일 이내 주황 · 나머지 회색.
enum RegTone { red, orange, gray }

RegTone toneOf(int left) => left <= 7 ? RegTone.red : (left <= 14 ? RegTone.orange : RegTone.gray);

/// "3일 남음" · "오늘" · "2일 지남"
String leftWords(int left) => left > 0 ? '$left일 남음' : (left == 0 ? '오늘까지' : '${-left}일 지남');

/// 짧게: "3일" · "오늘" · "2일 지남"
String leftShort(int left) => left > 0 ? '$left일' : (left == 0 ? '오늘' : '${-left}일 지남');

/// 남은 날 표시 하나 (떨어지는 날이 같은 약은 하나로 합친다).
class RegTag {
  const RegTag({required this.dueOn, required this.left, required this.important});
  final DateTime dueOn;
  final int left;

  /// 이 날에 떨어지는 약 가운데 중요한 약이 있다.
  final bool important;
  RegTone get tone => toneOf(left);
}

/// 목록의 한 줄 (별님 한 명).
class RegRow {
  const RegRow({
    required this.residentId,
    required this.items,
    required this.tags,
    required this.refDue,
    required this.refLeft,
    required this.lastDue,
    required this.lastReceived,
    this.plan,
  });
  final String residentId;

  /// 완료하지 않은 약 (떨어지는 날이 가까운 순서).
  final List<RegItem> items;

  /// 남은 날 표시 (가까운 순서, 같은 날은 하나).
  final List<RegTag> tags;

  /// 기준 날짜: 중요한 약이 떨어지는 가장 가까운 날. 중요한 약이 없으면 가장 늦게 떨어지는 날.
  /// 목록 순서 · "2주 안에" 묶음 · 메뉴의 숫자 · 앱 목록의 표시가 이 날을 쓴다.
  final DateTime refDue;
  final int refLeft;

  /// 가장 늦게 떨어지는 날 (PC 목록 오른쪽에 보이는 날짜).
  final DateTime lastDue;

  /// 마지막으로 받아 온 날 ("○월 ○일 받아 왔어요").
  final DateTime lastReceived;
  final RegPlan? plan;

  /// 2주 안에 떨어진다 (지난 것 포함).
  bool get urgent => refLeft <= 14;
  RegTone get tone => toneOf(refLeft);
}

/// 처방전에서 읽은 값 (서버 /api/regmeds/read).
class RxRead {
  const RxRead({required this.photoUrl, required this.ai, this.error, this.name = '', this.birth6 = '', this.issued = '', this.drugs = const []});
  final String? photoUrl;

  /// AI가 읽었는지. false 면 [error] 를 보여 주고 직접 적게 한다.
  final bool ai;
  final String? error;
  final String name;
  final String birth6;

  /// 교부일 (YYYY-MM-DD). 못 읽었으면 비어 있다.
  final String issued;
  final List<({String name, int days})> drugs;

  factory RxRead.fromJson(Map<String, dynamic> j) => RxRead(
        photoUrl: j['photoUrl'] as String?,
        ai: j['ai'] == true,
        error: j['error'] as String?,
        name: j['name'] as String? ?? '',
        birth6: j['birth6'] as String? ?? '',
        issued: j['issued'] as String? ?? '',
        drugs: [
          for (final d in (j['drugs'] as List? ?? const []))
            if (d is Map) (name: d['name'] as String? ?? '', days: (d['days'] as num?)?.toInt() ?? 0),
        ],
      );
}

/// 처방전의 이름 · 생년월일로 별님을 찾는다.
///  - 이름이 같은 별님이 한 명이면 그 별님.
///  - 여럿이면 생년월일(YYMMDD)까지 같은 별님. 한 명이면 그 별님.
///  - 그래도 여럿이면 [candidates] 에서 고르게 한다. 이름이 맞는 별님이 없으면 [candidates] 는 모든 별님.
({Resident? match, List<Resident> candidates, bool sameNameAndBirth}) matchResident(List<Resident> residents, String name, String birth6) {
  String clean(String s) => s.replaceAll(RegExp(r'\s'), '');
  final wanted = clean(name);
  final byName = wanted.isEmpty ? <Resident>[] : [for (final r in residents) if (clean(r.name) == wanted) r];
  if (byName.length == 1) return (match: byName.single, candidates: byName, sameNameAndBirth: false);
  if (byName.isEmpty) return (match: null, candidates: residents, sameNameAndBirth: false);
  String six(DateTime d) => '${(d.year % 100).toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
  final byBirth = birth6.length == 6 ? [for (final r in byName) if (r.birthDate != null && six(r.birthDate!) == birth6) r] : <Resident>[];
  if (byBirth.length == 1) return (match: byBirth.single, candidates: byBirth, sameNameAndBirth: false);
  return (match: null, candidates: byBirth.isEmpty ? byName : byBirth, sameNameAndBirth: byBirth.length > 1);
}

/// 처방전에서 읽은 생년월일(YYMMDD)이 별님 정보와 다르면 알릴 글. 같거나, 어느 한쪽이 없으면 null.
String? birthMismatch(Resident r, String birth6) {
  final b = r.birthDate;
  if (b == null || !RegExp(r'^\d{6}$').hasMatch(birth6)) return null;
  String two(int n) => (n % 100).toString().padLeft(2, '0');
  final mine = '${two(b.year)}${two(b.month)}${two(b.day)}';
  if (mine == birth6) return null;
  String dots(String s) => '${s.substring(0, 2)}.${s.substring(2, 4)}.${s.substring(4)}';
  return '처방전은 ${dots(birth6)}생, ${r.name} 별님 정보는 ${dots(mine)}생이에요. 맞는 별님인지 확인해 주세요.';
}

// ── 서버

class RegMedError implements Exception {
  const RegMedError(this.message, {this.conflict = false});
  final String message;

  /// 다른 화면에서 먼저 저장했다 (다시 불러와야 한다).
  final bool conflict;
  @override
  String toString() => message;
}

/// 서버 연결. 서버 연결 앱(server_app.dart)에서 채운다. 서버 없이 실행하면 기기 메모리에만 둔다.
class RegMedApi {
  const RegMedApi({required this.load, required this.save, required this.read});

  /// {version, data, ai}
  final Future<Map<String, dynamic>> Function() load;

  /// 저장하고 새 version 을 돌려준다. 안 되면 [RegMedError].
  final Future<int> Function(int version, Map<String, Object?> data, String note) save;

  /// 처방전 사진을 올리고 읽은 값을 받는다. 안 되면 [RegMedError].
  final Future<RxRead> Function(String mime, Uint8List bytes) read;

  /// 서버 없이 (개발 · 테스트): 메모리에만 둔다. 처방전은 읽지 못한다.
  factory RegMedApi.memory() {
    var version = 0;
    Map<String, Object?>? data;
    return RegMedApi(
      load: () async => {'version': version, 'data': data, 'ai': false, 'canEdit': true},
      save: (v, d, _) async {
        if (v != version) throw const RegMedError('다른 창에서 먼저 저장했어요. 새로고침한 뒤 다시 해 주세요.', conflict: true);
        data = d;
        return ++version;
      },
      read: (_, _) async => const RxRead(photoUrl: null, ai: false, error: '처방전 읽기가 설정되지 않았어요. 직접 적어 주세요.'),
    );
  }
}

final regMedApiProvider = Provider<RegMedApi>((ref) => RegMedApi.memory());

/// 고칠 때 쓰는 묶음 (약 · 처방전 · 예약을 바꾼 뒤 한 번에 저장한다).
class RegDraft {
  RegDraft(this.items, this.docs, this.plans);
  final List<RegItem> items;
  final List<RegDoc> docs;
  final Map<String, RegPlan> plans;

  void replaceItem(RegItem next) {
    final i = items.indexWhere((x) => x.id == next.id);
    if (i >= 0) items[i] = next;
  }

  void replaceDoc(RegDoc next) {
    final i = docs.indexWhere((x) => x.id == next.id);
    if (i >= 0) docs[i] = next;
  }
}

/// 정기약 자료. 화면은 이것을 보고(watch), 고칠 때는 [edit] 이나 아래 함수를 부른다.
class RegMedStore extends ChangeNotifier {
  RegMedStore(this._api, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final RegMedApi _api;
  final DateTime Function() _now;
  final _random = Random();

  int _version = 0;
  List<RegItem> _items = const [];
  List<RegDoc> _docs = const [];
  Map<String, RegPlan> _plans = const {};

  /// 한 번이라도 불러왔다.
  bool loaded = false;
  bool loading = false;

  /// 볼 수 없는 사람이거나 서버에 못 닿았을 때의 안내.
  String? loadError;

  /// 서버가 처방전을 읽을 수 있다 (열쇠가 있다).
  bool ai = false;

  /// 고칠 수 있다 (간호 선생님 · 관리자). 아니면 보기만 한다: 서버가 알려 준다.
  bool canEdit = true;

  List<RegItem> get items => _items;
  List<RegDoc> get docs => _docs;
  Map<String, RegPlan> get plans => _plans;
  DateTime get today => dayOf(_now());

  String _id(String prefix) => '${prefix}_${_now().millisecondsSinceEpoch.toRadixString(36)}${_random.nextInt(0x7fffffff).toRadixString(36)}';

  /// 서버에서 불러온다. 안 되면 [loadError] 에 까닭이 남는다.
  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final got = await _api.load();
      _apply(got);
      loadError = null;
      loaded = true;
    } on RegMedError catch (e) {
      loadError = e.message;
    } catch (_) {
      loadError = '서버에 연결하지 못했어요. 다시 해 주세요.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _apply(Map<String, dynamic> got) {
    _version = got['version'] as int? ?? 0;
    ai = got['ai'] == true;
    canEdit = got['canEdit'] != false;
    final data = got['data'];
    if (data is Map) {
      _items = [for (final x in (data['items'] as List? ?? const [])) RegItem.fromJson((x as Map).cast())];
      _docs = [for (final x in (data['docs'] as List? ?? const [])) RegDoc.fromJson((x as Map).cast())];
      _plans = {
        for (final e in ((data['plans'] as Map?) ?? const {}).entries) e.key as String: RegPlan.fromJson((e.value as Map).cast()),
      };
    } else {
      _items = const [];
      _docs = const [];
      _plans = const {};
    }
  }

  /// 자료를 바꾸고 저장한다. 안 되면 안내 글을 돌려주고 바꾸기 전으로 되돌린다 (되면 null).
  /// [note]: 서버 접속 기록에 남는 한 줄 (예: "완료: 암로디핀정 5mg").
  ///
  /// 다른 기기가 먼저 저장했으면 새 자료를 받아 그 위에 [change] 를 다시 얹어 저장한다.
  /// 다만 내가 고치려던 별님의 정기약을 그 사이 다른 사람이 바꿨으면 얹지 않고 알린다
  /// ([always]: 처방전 올리기처럼 더하기만 하는 일은 그래도 얹는다).
  Future<String?> edit(String note, void Function(RegDraft draft) change, {bool always = false}) async {
    // 내가 고치기 시작한 때의 자료 (그 사이 남이 같은 별님을 바꿨는지 볼 때 쓴다)
    final seen = (items: _items, docs: _docs, plans: _plans);
    var base = seen;
    void put(({List<RegItem> items, List<RegDoc> docs, Map<String, RegPlan> plans}) s) {
      _items = s.items;
      _docs = s.docs;
      _plans = s.plans;
      notifyListeners();
    }

    void apply() {
      final draft = RegDraft([..._items], [..._docs], {..._plans});
      change(draft);
      put((items: List.unmodifiable(draft.items), docs: List.unmodifiable(draft.docs), plans: Map.unmodifiable(draft.plans)));
    }

    apply();
    final touched = _changedResidents(seen, (items: _items, docs: _docs, plans: _plans));
    for (var tries = 0;; tries++) {
      try {
        _version = await _api.save(_version, toData(), note);
        return null;
      } on RegMedError catch (e) {
        put(base);
        if (!e.conflict) return e.message;
        // 다른 기기에서 먼저 저장했다: 새로 받는다
        try {
          _apply(await _api.load());
        } catch (_) {
          await load();
          return e.message;
        }
        base = (items: _items, docs: _docs, plans: _plans);
        notifyListeners();
        if (tries >= 3) return e.message;
        if (!always && touched.any((r) => _slice(seen, r) != _slice(base, r))) {
          return '다른 선생님이 방금 같은 별님의 정기약을 고쳤어요. 바뀐 내용을 확인한 뒤 다시 해 주세요.';
        }
        apply();
      } catch (_) {
        put(base);
        return '서버에 연결하지 못했어요. 다시 해 주세요.';
      }
    }
  }

  /// 한 별님의 정기약 (약 · 처방전 · 예약) 을 견줄 수 있는 글로.
  static String _slice(({List<RegItem> items, List<RegDoc> docs, Map<String, RegPlan> plans}) s, String residentId) => jsonEncode([
        [for (final x in s.items) if (x.residentId == residentId) x.toJson()]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String)),
        [for (final d in s.docs) if (d.residentId == residentId) d.toJson()]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String)),
        s.plans[residentId]?.toJson(),
      ]);

  /// 두 자료 사이에 정기약이 달라진 별님들.
  static Set<String> _changedResidents(
    ({List<RegItem> items, List<RegDoc> docs, Map<String, RegPlan> plans}) a,
    ({List<RegItem> items, List<RegDoc> docs, Map<String, RegPlan> plans}) b,
  ) {
    final all = {
      for (final s in [a, b]) ...[for (final x in s.items) x.residentId, for (final d in s.docs) d.residentId, ...s.plans.keys],
    };
    return {for (final r in all) if (_slice(a, r) != _slice(b, r)) r};
  }

  Map<String, Object?> toData() => {
        'items': [for (final x in _items) x.toJson()],
        'docs': [for (final x in _docs) x.toJson()],
        'plans': {for (final e in _plans.entries) e.key: e.value.toJson()},
      };

  // ── 보기

  /// 별님의 완료하지 않은 약 (떨어지는 날이 가까운 순서).
  List<RegItem> activeOf(String residentId) =>
      [for (final x in _items) if (x.residentId == residentId && !x.done) x]..sort((a, b) => a.dueOn.compareTo(b.dueOn));

  /// 별님의 "완료한 약 보기" 목록 (새 처방전이 올라오면 비워진다).
  List<RegItem> doneOf(String residentId) =>
      [for (final x in _items) if (x.residentId == residentId && x.done && !x.cleared) x]..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));

  /// 별님의 처방전 (새것부터).
  List<RegDoc> docsOf(String residentId) =>
      [for (final d in _docs) if (d.residentId == residentId) d]..sort((a, b) => b.issuedOn.compareTo(a.issuedOn));

  RegDoc? latestDocOf(String residentId) => docsOf(residentId).firstOrNull;

  /// 같은 날짜의 처방전을 이미 올렸는지.
  bool hasDoc(String residentId, String issuedOn) => _docs.any((d) => d.residentId == residentId && d.issuedOn == issuedOn);

  /// 목록의 한 줄. 완료하지 않은 약이 없으면 null.
  RegRow? rowOf(String residentId) {
    final active = activeOf(residentId);
    if (active.isEmpty) return null;
    final now = today;
    final byDue = <DateTime, bool>{};
    for (final x in active) {
      byDue[x.dueOn] = (byDue[x.dueOn] ?? false) || x.important;
    }
    final tags = [for (final e in byDue.entries) RegTag(dueOn: e.key, left: daysBetween(now, e.key), important: e.value)];
    final important = [for (final x in active) if (x.important) x];
    final lastDue = active.last.dueOn;
    final refDue = important.isEmpty ? lastDue : important.first.dueOn;
    final received = [
      for (final d in _docs) if (d.residentId == residentId) parseYmd(d.issuedOn),
      for (final x in active) parseYmd(x.receivedOn),
    ]..sort();
    return RegRow(
      residentId: residentId,
      items: active,
      tags: tags,
      refDue: refDue,
      refLeft: daysBetween(now, refDue),
      lastDue: lastDue,
      lastReceived: received.last,
      plan: _plans[residentId],
    );
  }

  /// 목록 (기준 날짜가 가까운 순서). [residentIds]: 지금 있는 별님 (퇴소한 별님은 빼고 넘긴다).
  List<RegRow> rows(Iterable<String> residentIds) {
    final out = <RegRow>[];
    for (final id in residentIds) {
      final row = rowOf(id);
      if (row != null) out.add(row);
    }
    return out..sort((a, b) => a.refDue.compareTo(b.refDue));
  }

  /// 오늘 약을 모두 완료한 별님 (남은 약이 없고, 마지막 완료가 오늘이다). 목록 맨 아래에 따로 보여서 다시 열고 돌려보낼 수 있다.
  /// 하루만 보인다: 밤 12시가 지나면 비워진다.
  List<String> allDoneIds(Iterable<String> residentIds) => [
        for (final id in residentIds)
          if (activeOf(id).isEmpty && doneOf(id).any((x) => dayOf(x.doneAt!.toLocal()) == today)) id,
      ];

  /// 2주 안에 떨어지는 별님 수 (메뉴 · 인수인계 블록의 숫자).
  int urgentCount(Iterable<String> residentIds) => rows(residentIds).where((r) => r.urgent).length;

  // ── 고치기

  /// 처방전을 올린 결과를 넣는다: 처방전 한 장 + 약 줄들. 예약은 풀리고(병원 이름은 처방전으로 옮긴다),
  /// "완료한 약 보기"는 비워진다. 새로 만든 처방전을 돌려준다 (저장이 안 됐으면 error).
  Future<({RegDoc? doc, String? error})> applyPrescription({
    required String residentId,
    required String issuedOn,
    required String? photoUrl,
    required List<({String name, int days})> drugs,
    required String by,
    required String residentName,
  }) async {
    final docId = _id('rd');
    final at = _now();
    late RegDoc doc;
    final error = await edit('처방전: $residentName $issuedOn 약 ${drugs.length}개', always: true, (d) {
      // 병원 이름은 저장하는 그때의 예약에서 가져온다 (다른 기기가 먼저 저장해 다시 얹을 때도 맞게)
      doc = RegDoc(
        id: docId,
        residentId: residentId,
        issuedOn: issuedOn,
        photoUrl: photoUrl,
        hospital: d.plans[residentId]?.hospital ?? '',
        uploadedBy: by,
        uploadedAt: at,
      );
      d.docs.add(doc);
      d.plans.remove(residentId);
      for (var i = 0; i < d.items.length; i++) {
        final x = d.items[i];
        if (x.residentId == residentId && x.done && !x.cleared) d.items[i] = x.copyWith(cleared: true);
      }
      for (final drug in drugs) {
        d.items.add(RegItem(
          id: _id('ri'),
          residentId: residentId,
          name: drug.name,
          days: drug.days,
          receivedOn: issuedOn,
          docId: doc.id,
          createdBy: by,
          createdAt: _now(),
        ));
      }
    });
    return (doc: error == null ? doc : null, error: error);
  }

  /// 직접 추가하는 새 약 줄 (아직 저장하지 않은 것). 상세 화면이 고친 뒤 [saveDetail] 로 저장한다.
  RegItem newManualItem(String residentId, {required String by}) => RegItem(
        id: _id('ri'),
        residentId: residentId,
        name: '',
        days: 0,
        receivedOn: ymd(today),
        createdBy: by,
        createdAt: _now(),
      );

  /// 상세 화면의 [저장]: 고친 약 줄(새 줄 포함) · 처방전(날짜 · 병원)을 한 번에 저장한다.
  Future<String?> saveDetail({required String residentName, required List<RegItem> items, required List<RegDoc> docs}) =>
      edit('고침: $residentName', (d) {
        for (final x in items) {
          final i = d.items.indexWhere((y) => y.id == x.id);
          if (i >= 0) {
            d.items[i] = x;
          } else {
            d.items.add(x);
          }
        }
        for (final doc in docs) {
          d.replaceDoc(doc);
        }
      });

  /// 완료: 목록과 남은 날 표시에서 빠진다 (물어보지 않는다. "완료한 약 보기"에서 돌려보낼 수 있다).
  Future<String?> markDone(RegItem item, {required String by, required String residentName}) =>
      edit('완료: ${item.name.isEmpty ? '약' : item.name} ($residentName)', (d) => d.replaceItem(item.copyWith(doneAt: _now(), doneBy: by)));

  /// 돌려보내기: 완료한 약을 다시 목록으로.
  Future<String?> restore(RegItem item, {required String residentName}) =>
      edit('돌려보냄: ${item.name.isEmpty ? '약' : item.name} ($residentName)', (d) => d.replaceItem(item.copyWith(clearDone: true)));

  /// 예약 날짜 (병원 이름은 안 적어도 된다).
  Future<String?> setPlan(String residentId, {required String date, required String hospital, required String by, required String residentName}) =>
      edit('예약: $residentName $date', (d) => d.plans[residentId] = RegPlan(date: date, hospital: hospital.trim(), by: by, at: _now()));

  Future<String?> clearPlan(String residentId, {required String residentName}) => edit('예약 지움: $residentName', (d) => d.plans.remove(residentId));
}

final regMedStoreProvider = ChangeNotifierProvider<RegMedStore>((ref) => RegMedStore(ref.watch(regMedApiProvider)));

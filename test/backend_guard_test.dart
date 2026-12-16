// 서버 저장 검사(backend/guard.dart)가 앱이 실제로 저장하는 자료는 받고, 조작한 자료는 막는지.
import 'dart:convert';

import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../backend/guard.dart';

void main() {
  const me = 'kim_haneul'; // 시연 자료의 생활 선생님 (은하수자리 담임)
  late Map<String, Object?> old;
  late String rid;
  InMemoryRepository open() => InMemoryRepository(snapshot: jsonEncode(old));
  Object? saved(InMemoryRepository r) => jsonDecode(r.toSnapshot());
  String? check(Object? next, {String by = me, bool admin = false}) => checkStateChange(old, next, me: by, admin: admin);

  setUp(() {
    final seed = InMemoryRepository();
    old = jsonDecode(seed.toSnapshot()) as Map<String, Object?>;
    rid = seed.residentsOf(seed.homeClassOf(me)!).first.id;
  });

  test('앱이 그대로 다시 저장한 자료는 받는다', () => expect(check(saved(open())), isNull));

  test('내 이름으로 남긴 체온 · 확인 · 호출은 받는다', () {
    final r = open();
    r.saveMeasurement(residentId: rid, value: 392, by: me, at: r.now());
    final other = r.entries.firstWhere((e) => e.authorId != me && e.deletedAt == null);
    r.confirm(other.id, me);
    r.callNurse(residentId: rid, by: me, reason: '열이 나요');
    expect(check(saved(r)), isNull);
  });

  test('남의 이름으로 남긴 체온은 막는다', () {
    final r = open();
    r.saveMeasurement(residentId: rid, value: 366, by: 'park_jieun', at: r.now());
    expect(check(saved(r)), isNotNull);
  });

  test('기록을 지우거나 자료를 비우면 막는다 (관리자도)', () {
    final next = saved(open()) as Map<String, Object?>;
    (next['measurements'] as List).removeLast();
    expect(check(next), isNotNull);
    expect(check(next, by: 'admin', admin: true), isNotNull);
    expect(check(null, by: 'admin', admin: true), isNotNull);
  });

  test('명단은 관리자만 바꾼다', () {
    final next = saved(open()) as Map<String, Object?>;
    (((next['roster'] as Map)['residents'] as List).first as Map)['name'] = '바꾼 이름';
    expect(check(next), isNotNull);
    expect(check(next, by: 'admin', admin: true), isNull);
  });

  test('관리자 역할은 admin 만 준다 (관리자 페이지 권한이 있어도 · 관리자 역할이어도 안 된다)', () {
    final r = open();
    r.setStaffRole(me, Role.office, by: 'admin');
    final next = saved(r);
    expect(check(next, by: 'park_jieun', admin: true), isNotNull);
    expect(check(next, by: 'admin', admin: true), isNull);
    // 관리자 역할을 받은 사람도 다른 사람을 관리자로 만들지 못한다
    old = next as Map<String, Object?>;
    final r2 = open();
    r2.setStaffRole('park_jieun', Role.office, by: me);
    expect(check(saved(r2), admin: true), isNotNull);
    // 관리자 페이지 권한만 있는 사람: 내 담당 반은 바꾸지만 다른 선생님의 담당 반은 못 바꾼다
    final c1 = open();
    c1.setStaffClasses('park_jieun', {'milkyway'}, by: 'park_jieun');
    expect(check(saved(c1), by: 'park_jieun', admin: true), isNull);
    final c2 = open();
    c2.setStaffClasses('lee_sujin', {'whale'}, by: 'park_jieun');
    expect(check(saved(c2), by: 'park_jieun', admin: true), isNotNull);
    expect(check(saved(c2), admin: true), isNull); // 관리자 역할(kim_haneul)은 된다
    // 관리자 페이지 권한만 있는 사람은 역할을 아예 못 바꾼다 (남의 것도 · 내 것도)
    final r4 = open();
    r4.setStaffRole('lee_sujin', Role.nurse, by: 'park_jieun');
    expect(check(saved(r4), by: 'park_jieun', admin: true), isNotNull);
    final r5 = open();
    r5.setStaffRole('park_jieun', Role.care, by: 'park_jieun');
    r5.setStaffRole('park_jieun', Role.nurse, by: 'park_jieun');
    final own = saved(r5);
    if (!identical(own, null) && jsonEncode(own) != jsonEncode(saved(open()))) {
      expect(check(own, by: 'park_jieun', admin: true), isNotNull);
    }
    // 다른 직종으로 바꾸는 것은 된다
    final r3 = open();
    r3.setStaffRole('park_jieun', Role.nurse, by: me);
    expect(check(saved(r3), admin: true), isNull);
  });
}

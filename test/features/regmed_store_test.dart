// 정기약: 남은 날 · 목록 순서 · 처방전 올리기 · 완료/돌려보내기 · 별님 찾기 규칙과, 서버의 저장 검사.
import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/features/regmeds/regmed_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../backend/guard.dart';

void main() {
  final today = DateTime(2026, 12, 16, 10, 30);
  late RegMedStore store;

  setUp(() => store = RegMedStore(RegMedApi.memory(), now: () => today));

  Future<void> rx(String rid, String issued, List<({String name, int days})> drugs) async {
    final r = await store.applyPrescription(residentId: rid, issuedOn: issued, photoUrl: null, drugs: drugs, by: 'nurse', residentName: rid);
    expect(r.error, isNull);
  }

  test('남은 날: 받은 날 + 투약일수, 색은 7일 · 14일이 경계', () {
    final x = RegItem(id: 'a', residentId: 'r', name: '', days: 90, receivedOn: '2026-09-27', createdBy: 'n', createdAt: today);
    expect(ymd(x.dueOn), '2026-12-26');
    expect(x.leftOn(today), 10);
    expect([toneOf(-3), toneOf(0), toneOf(7), toneOf(8), toneOf(14), toneOf(15)],
        [RegTone.red, RegTone.red, RegTone.red, RegTone.orange, RegTone.orange, RegTone.gray]);
    expect([leftWords(3), leftWords(0), leftWords(-2)], ['3일 남음', '오늘까지', '2일 지남']);
    expect(monthDayWeek(DateTime(2026, 12, 19)), '12월 19일 (토)');
  });

  test('목록: 같은 날 떨어지는 약은 표시 하나, 기준은 중요한 약 (없으면 가장 늦은 날)', () async {
    await rx('han', '2026-09-27', [(name: '암로디핀정 5mg', days: 90)]);
    await rx('han', '2026-11-21', [(name: '레보티록신정 50mcg', days: 28), (name: '비타민디정 1000IU', days: 30)]);
    await rx('yun', '2026-12-14', [(name: 'A', days: 60), (name: 'B', days: 60), (name: 'C', days: 30)]);

    var han = store.rowOf('han')!;
    expect([for (final t in han.tags) t.left], [3, 5, 10]);
    expect([han.refLeft, han.urgent], [10, true]); // 중요한 약이 없으면 가장 늦은 날
    expect(monthDay(han.lastDue), '12월 26일');
    expect(monthDay(han.lastReceived), '11월 21일');

    // 중요한 약을 정하면 그 약이 기준
    final star = han.items.firstWhere((x) => x.name.startsWith('레보'));
    expect(await store.saveDetail(residentName: '한가람', items: [star.copyWith(important: true)], docs: const []), isNull);
    han = store.rowOf('han')!;
    expect([han.refLeft, han.tags.first.important, han.tags.last.important], [3, true, false]);
    expect(monthDay(han.lastDue), '12월 26일');

    final yun = store.rowOf('yun')!;
    expect([for (final t in yun.tags) t.left], [28, 58]); // 60일짜리 둘은 하나로
    expect(yun.urgent, false);
    expect([for (final r in store.rows(['yun', 'han', 'nobody'])) r.residentId], ['han', 'yun']);
    expect(store.urgentCount(['yun', 'han']), 1);
  });

  test('처방전을 올리면 예약은 풀리고 병원 이름은 처방전으로 옮겨진다', () async {
    await rx('seo', '2026-09-28', [(name: '암로디핀정 5mg', days: 90)]);
    expect(await store.setPlan('seo', date: '2026-12-22', hospital: ' 새봄의원 ', by: 'nurse', residentName: '서다온'), isNull);
    expect(store.rowOf('seo')!.plan!.hospital, '새봄의원');
    expect(store.hasDoc('seo', '2026-09-28'), true);
    expect(store.hasDoc('seo', '2026-12-22'), false);

    await rx('seo', '2026-12-22', [(name: '암로디핀정 5mg', days: 90)]);
    expect(store.plans.containsKey('seo'), false);
    expect(store.latestDocOf('seo')!.hospital, '새봄의원');
    expect(store.docsOf('seo').last.hospital, ''); // 예약 없이 올린 처방전은 비어 있다
    expect(store.activeOf('seo').length, 2); // 남은 약은 그대로 남는다
  });

  test('완료하면 목록에서 빠지고, 돌려보내면 돌아온다. 새 처방전을 올리면 완료한 약 보기는 비워진다', () async {
    await rx('han', '2026-11-21', [(name: '마그밀정 500mg', days: 30), (name: '레보티록신정 50mcg', days: 28)]);
    final mag = store.activeOf('han').firstWhere((x) => x.name.startsWith('마그밀'));
    expect(await store.markDone(mag, by: 'nurse', residentName: '한가람'), isNull);
    expect([store.activeOf('han').length, store.doneOf('han').length], [1, 1]);
    expect(store.items.length, 2); // 지우지 않는다

    expect(await store.restore(store.doneOf('han').single, residentName: '한가람'), isNull);
    expect([store.activeOf('han').length, store.doneOf('han').length], [2, 0]);

    await store.markDone(store.activeOf('han').first, by: 'nurse', residentName: '한가람');
    await rx('han', '2026-12-16', [(name: '레보티록신정 50mcg', days: 28)]);
    expect(store.doneOf('han'), isEmpty);
    expect(store.items.where((x) => x.done && x.cleared).length, 1); // 기록에는 남는다
  });

  test('약을 모두 완료하면 목록에 없다', () async {
    await rx('lee', '2026-12-03', [(name: '오메프라졸캡슐 20mg', days: 90)]);
    await store.markDone(store.activeOf('lee').single, by: 'nurse', residentName: '이도담');
    expect(store.rowOf('lee'), isNull);
    // 대신 "모두 완료" 묶음에 남아서 다시 열 수 있다
    expect(store.allDoneIds(['lee', 'han']), ['lee']);
  });

  test('직접 추가한 약은 오늘 받은 것으로, 처방전 없이 들어간다', () async {
    final added = store.newManualItem('kim', by: 'nurse');
    expect([added.docId, added.receivedOn, added.days], [null, '2026-12-16', 0]);
    await store.saveDetail(residentName: '김하람', items: [added.copyWith(name: '유산균', days: 30)], docs: const []);
    expect(store.rowOf('kim')!.refLeft, 30);
  });

  group('두 기기가 함께 고칠 때', () {
    late RegMedStore a, b;
    Future<String?> rxOf(RegMedStore s, String rid, String name) async =>
        (await s.applyPrescription(residentId: rid, issuedOn: '2026-12-16', photoUrl: null, drugs: [(name: name, days: 30)], by: 'n', residentName: rid)).error;
    setUp(() async {
      final api = RegMedApi.memory();
      a = RegMedStore(api, now: () => today);
      b = RegMedStore(api, now: () => today);
      await a.load();
      await b.load();
    });

    test('서로 다른 별님의 처방전은 둘 다 들어간다', () async {
      expect(await rxOf(a, 'r1', 'A'), isNull);
      expect(await rxOf(b, 'r2', 'B'), isNull); // 옛 자료를 들고 있었지만 새로 받아 얹는다
      expect([b.activeOf('r1').single.name, b.activeOf('r2').single.name], ['A', 'B']);
      await a.load();
      expect([a.activeOf('r1').length, a.activeOf('r2').length, a.docs.length], [1, 1, 2]);
    });

    test('같은 별님의 처방전을 둘이 올려도 둘 다 들어간다', () async {
      expect(await rxOf(a, 'r1', 'A'), isNull);
      expect(await rxOf(b, 'r1', 'B'), isNull);
      expect(b.activeOf('r1').map((x) => x.name).toSet(), {'A', 'B'});
      expect(b.docsOf('r1').length, 2);
    });

    test('다른 별님을 고친 것은 그대로 얹는다 (예약 · 완료)', () async {
      expect(await rxOf(a, 'r1', 'A'), isNull);
      await b.load();
      expect(await rxOf(a, 'r2', 'B'), isNull); // b 는 이것을 아직 모른다
      expect(await b.setPlan('r1', date: '2026-12-20', hospital: '', by: 'n', residentName: 'r1'), isNull);
      expect(b.plans['r1']!.date, '2026-12-20');
      expect(b.activeOf('r2').single.name, 'B');
      expect(await rxOf(a, 'r3', 'C'), isNull); // a 는 새로 받아 얹는다
      expect(await b.markDone(b.activeOf('r1').single, by: 'n', residentName: 'r1'), isNull);
      await a.load();
      expect([a.activeOf('r1').length, a.activeOf('r2').length, a.activeOf('r3').length, a.plans['r1']!.date], [0, 1, 1, '2026-12-20']);
    });

    test('같은 별님을 그 사이 다른 사람이 고쳤으면 얹지 않고 알린다', () async {
      expect(await rxOf(a, 'r1', 'A'), isNull);
      final denied = await b.setPlan('r1', date: '2026-12-20', hospital: '', by: 'n', residentName: 'r1');
      expect(denied, contains('같은 별님'));
      expect(b.activeOf('r1').length, 1); // 다시 불러와서 남의 저장이 보인다
      expect(b.plans, isEmpty);
      // 확인한 뒤 다시 하면 된다
      expect(await b.setPlan('r1', date: '2026-12-20', hospital: '', by: 'n', residentName: 'r1'), isNull);
    });
  });

  group('별님 찾기', () {
    Resident r(String id, String name, [DateTime? birth]) => Resident(id: id, classId: 'c', name: name, order: 0, birthDate: birth);
    final all = [
      r('a', '한가람', DateTime(1995, 4, 12)),
      r('b', '한가람', DateTime(2003, 7, 21)),
      r('c', '서다온', DateTime(1998, 9, 3)),
      r('d', '쌍둥이', DateTime(2000, 1, 1)),
      r('e', '쌍둥이', DateTime(2000, 1, 1)),
    ];
    test('이름이 한 명이면 바로', () => expect(matchResident(all, '서 다온', '').match!.id, 'c'));
    test('이름이 같으면 생년월일로', () {
      expect(matchResident(all, '한가람', '950412').match!.id, 'a');
      expect(matchResident(all, '한가람', '030721').match!.id, 'b');
    });
    test('생년월일을 못 읽었으면 같은 이름끼리 고르게', () {
      final m = matchResident(all, '한가람', '');
      expect([m.match, m.candidates.length, m.sameNameAndBirth], [null, 2, false]);
    });
    test('이름과 생년월일이 모두 같으면 고르게', () {
      final m = matchResident(all, '쌍둥이', '000101');
      expect([m.match, m.candidates.length, m.sameNameAndBirth], [null, 2, true]);
    });
    test('생년월일이 다르면 알릴 글이 나온다 (같거나 못 읽었으면 없다)', () {
      expect(birthMismatch(all[2], '980903'), isNull);
      expect(birthMismatch(all[2], ''), isNull);
      expect(birthMismatch(r('x', '생일없음'), '980903'), isNull);
      expect(birthMismatch(all[2], '990903'), '처방전은 99.09.03생, 서다온 별님 정보는 98.09.03생이에요. 맞는 별님인지 확인해 주세요.');
    });
    test('이름이 없으면 모든 별님에서 고르게', () {
      final m = matchResident(all, '없는이름', '950412');
      expect([m.match, m.candidates.length], [null, 5]);
    });
  });

  group('서버 저장 검사', () {
    Map<String, Object?> data() => {
          'items': [
            {'id': 'i1', 'residentId': 'r', 'name': '약', 'days': 30, 'receivedOn': '2026-12-16'}
          ],
          'docs': [
            {'id': 'd1', 'residentId': 'r', 'issuedOn': '2026-12-16'}
          ],
          'plans': {
            'r': {'date': '2026-12-22', 'hospital': ''}
          },
        };
    test('앱이 저장하는 모양은 받는다', () async {
      expect(checkRegMeds(null, data()), isNull);
      await rx('r', '2026-12-16', [(name: 'A', days: 30)]);
      await store.setPlan('r', date: '2026-12-22', hospital: '새봄의원', by: 'n', residentName: 'r');
      expect(checkRegMeds(null, store.toData()), isNull);
    });
    test('약 · 처방전은 지울 수 없다 (완료 표시만 한다)', () {
      final next = data()..['items'] = [];
      expect(checkRegMeds(data(), next), isNotNull);
      expect(checkRegMeds(data(), data()..['docs'] = []), isNotNull);
      expect(checkRegMeds(data(), data()..['plans'] = {}), isNull); // 예약은 지울 수 있다
    });
    test('틀이 깨진 값은 받지 않는다', () {
      expect(checkRegMeds(null, null), isNotNull);
      expect(checkRegMeds(null, {'items': [], 'docs': []}), isNotNull);
      Map<String, Object?> withItem(Map<String, Object?> change) => data()..['items'] = [{...(data()['items'] as List).first as Map, ...change}];
      expect(checkRegMeds(null, withItem({'days': -1})), isNotNull);
      expect(checkRegMeds(null, withItem({'days': 99999})), isNotNull);
      expect(checkRegMeds(null, withItem({'days': '30'})), isNotNull);
      expect(checkRegMeds(null, withItem({'receivedOn': '12/16'})), isNotNull);
      expect(checkRegMeds(null, withItem({'name': 'x' * 101})), isNotNull);
      expect(checkRegMeds(null, data()..['plans'] = {'r': {'date': '내일'}}), isNotNull);
    });
    test('AI가 읽은 값 다듬기', () {
      final c = cleanPrescription({
        'patient_name': '한 가람',
        'birth6': '950412-1',
        'issued_date': '2026-12-16',
        'drugs': [
          {'name': ' 암로디핀정 5mg ', 'days': 90},
          {'name': '', 'days': 0},
          {'name': '연고', 'days': -3},
          '이상한 값',
        ],
      });
      expect(c['name'], '한가람');
      expect(c['birth6'], ''); // 6자리가 아니면 비운다
      expect(c['issued'], '2026-12-16');
      expect(c['drugs'], [
        {'name': '암로디핀정 5mg', 'days': 90},
        {'name': '연고', 'days': 0},
      ]);
      expect(cleanPrescription({'birth6': '950412', 'issued_date': '12월 16일'}), {'name': '', 'birth6': '950412', 'issued': '', 'drugs': []});
    });
  });
}

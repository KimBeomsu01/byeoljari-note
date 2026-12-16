// 정기약 (PC 관리자 페이지): 목록 묶음 · 순서 · 남은 날 표시, 고치기, 완료 · 돌려보내기, 예약, 처방전 올리기.
// 오늘 = 2026-12-16 (수) 고정. 서버 없이 메모리 저장(RegMedApi.memory)으로 본다.
import 'dart:typed_data';

import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/photo.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/core/theme.dart';
import 'package:byeoljari_note/features/pc/pc_shell.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_camera.dart';
import 'package:byeoljari_note/features/regmeds/pc_regmed_dialogs.dart';
import 'package:byeoljari_note/features/regmeds/pc_regmed_page.dart';
import 'package:byeoljari_note/features/regmeds/regmed_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final at = DateTime(2026, 12, 16, 10, 0);

// 1×1 PNG (사진 고르기 흉내)
const tinyPhoto =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  late InMemoryRepository repo;
  late RegMedStore store;
  late RegMedApi usedApi;
  late ProviderContainer container;
  final who = <String, Resident>{};

  String rid(String name) => who[name]!.id;
  RegItem item(String name) => store.items.firstWhere((x) => x.name == name);

  Future<void> rx(String name, String issued, List<({String name, int days})> drugs) async {
    final got = await store.applyPrescription(
        residentId: rid(name), issuedOn: issued, photoUrl: null, drugs: drugs, by: 'admin', residentName: name);
    expect(got.error, isNull);
  }

  /// 디자인 시안과 같은 자료: 2주 안 2명(한가람 · 서다온), 여유 3명(윤새벽 · 김하람 · 이도담).
  Future<void> seedData({RegMedApi? api}) async {
    repo = InMemoryRepository(dataset: Dataset.dev, clock: () => at);
    final galaxy = repo.addClass(name: '은하수 자리');
    final why = repo.addClass(name: '왜요쌤 자리');
    who.clear();
    for (final (cls, name) in [(why, '이도담'), (why, '김하람'), (galaxy, '윤새벽'), (galaxy, '서다온'), (galaxy, '한가람')]) {
      who[name] = repo.addResident(classId: cls.id, name: name, admittedAt: DateTime(2024, 3, 2));
    }
    usedApi = api ?? RegMedApi.memory();
    store = RegMedStore(usedApi, now: () => at);
    await rx('한가람', '2026-09-27', [(name: '암로디핀정 5mg', days: 90)]);
    await rx('한가람', '2026-11-21', [(name: '레보티록신정 50mcg', days: 28), (name: '비타민디정 1000IU', days: 30)]);
    await rx('서다온', '2026-09-28', [(name: '메트포르민정', days: 90)]);
    await rx('윤새벽', '2026-10-23', [(name: '오메가3', days: 90)]);
    await rx('김하람', '2026-11-10', [(name: '철분제', days: 60), (name: '유산균', days: 90)]);
    await rx('이도담', '2026-12-03', [(name: '칼슘제', days: 90)]);
    expect(await store.edit('별', (d) => d.replaceItem(item('레보티록신정 50mcg').copyWith(important: true))), isNull);
    expect(await store.setPlan(rid('서다온'), date: '2026-12-22', hospital: '새봄의원', by: 'admin', residentName: '서다온'), isNull);
  }

  Future<void> pumpWith(WidgetTester tester, Widget home, {double width = 1440, RegMedApi? api}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => seedData(api: api));
    container = ProviderContainer(overrides: [
      repoProvider.overrideWith((_) => repo),
      screenKindProvider.overrideWithValue('pc'),
      regMedApiProvider.overrideWithValue(usedApi),
      regMedStoreProvider.overrideWith((_) => store),
      regMedImagePickerProvider.overrideWithValue((_) async => (mime: 'image/png', bytes: Uint8List.fromList(decodeDataUrl(tinyPhoto).$2))),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: buildTheme(), home: home)));
    await tester.pumpAndSettle();
  }

  /// PC 셸과 같은 자리 (레일 80 + 머리 64) 안에 정기약 화면만 그린다.
  Future<void> pumpPage(WidgetTester tester, {double width = 1440, RegMedApi? api}) => pumpWith(
        tester,
        const Scaffold(
          body: Row(children: [
            SizedBox(width: 80),
            Expanded(child: Column(children: [SizedBox(height: 64), Expanded(child: PcRegMedPage())])),
          ]),
        ),
        width: width,
        api: api,
      );

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// 토스트가 사라질 때까지 (타이머가 남지 않게).
  Future<void> waitToast(WidgetTester tester) => tester.pump(const Duration(seconds: 3));

  Finder key(String k) => find.byKey(ValueKey(k));
  PcRegTag tag(WidgetTester tester, String k) => tester.widget<PcRegTag>(key(k));

  testWidgets('목록: 두 묶음 · 기준 날짜가 가까운 순서 · 남은 날 글자와 색 · 접기', (tester) async {
    await pumpPage(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('정기약'), findsOneWidget);
    expect(find.text('줄로 이어진 날짜가 가까운 순서예요.'), findsOneWidget);
    expect(find.text('2주 안에 떨어져요 2명'), findsOneWidget);
    expect(find.text('여유 있어요 3명'), findsOneWidget);

    // 순서: 한가람(중요한 약 3일) · 서다온(11일) | 윤새벽(36일) · 김하람(54일) · 이도담(77일)
    final ys = [for (final n in ['한가람', '서다온', '윤새벽', '김하람', '이도담']) tester.getTopLeft(key('regmed-row-${rid(n)}')).dy];
    expect(ys, [...ys]..sort());
    expect(tester.getTopLeft(find.text('여유 있어요 3명')).dy, inInclusiveRange(ys[1], ys[2]));

    // 한가람: 떨어지는 날마다 하나씩, 가까운 순서. 7일 이내 빨강 · 14일 이내 주황. 중요한 약은 별.
    final a = rid('한가람');
    expect(tag(tester, 'regmed-tag-$a-0').text, '3일 남음');
    expect(tag(tester, 'regmed-tag-$a-0').tone, RegTone.red);
    expect(tag(tester, 'regmed-tag-$a-0').star, isTrue);
    expect(tag(tester, 'regmed-tag-$a-1').text, '5일 남음');
    expect(tag(tester, 'regmed-tag-$a-1').tone, RegTone.red);
    expect(tag(tester, 'regmed-tag-$a-1').star, isFalse);
    expect(tag(tester, 'regmed-tag-$a-2').text, '10일 남음');
    expect(tag(tester, 'regmed-tag-$a-2').tone, RegTone.orange);
    expect(tester.widget<Text>(key('regmed-last-$a')).data, '12월 26일 (토)');
    expect(find.text('11월 21일 받아 왔어요'), findsOneWidget);
    expect(find.descendant(of: key('regmed-plan-$a'), matching: find.text('예약 날짜')), findsOneWidget);

    // 서다온: 주황 + 예약 표시
    expect(tag(tester, 'regmed-tag-${rid('서다온')}-0').text, '11일 남음');
    expect(tag(tester, 'regmed-tag-${rid('서다온')}-0').tone, RegTone.orange);
    expect(find.text('12월 22일 예약 · 새봄의원'), findsOneWidget);

    // 여유: 회색. 김하람은 중요한 약이 없어 가장 늦은 날(2월 8일)이 기준.
    expect(tag(tester, 'regmed-tag-${rid('윤새벽')}-0').text, '36일 남음');
    expect(tag(tester, 'regmed-tag-${rid('윤새벽')}-0').tone, RegTone.gray);
    expect(tag(tester, 'regmed-tag-${rid('김하람')}-0').text, '24일 남음');
    expect(tag(tester, 'regmed-tag-${rid('김하람')}-1').text, '54일 남음');
    expect(tester.widget<Text>(key('regmed-last-${rid('김하람')}')).data, '2월 8일 (월)');

    // 꼬리표 색은 앱의 빨강 꼬리표 색
    final box = tester.widget<Container>(find.descendant(of: key('regmed-tag-$a-0'), matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).color, Ds.red50);

    // 접기 · 펼치기
    await tap(tester, key('regmed-fold'));
    expect(key('regmed-row-${rid('윤새벽')}'), findsNothing);
    expect(key('regmed-row-$a'), findsOneWidget);
    await tap(tester, key('regmed-fold'));
    expect(key('regmed-row-${rid('윤새벽')}'), findsOneWidget);

    // 별님 찾기
    await tester.enterText(key('regmed-search'), '하람');
    await tester.pumpAndSettle();
    expect(find.text('2주 안에 떨어져요 0명'), findsOneWidget);
    expect(find.text('여유 있어요 1명'), findsOneWidget);
    expect(key('regmed-row-${rid('김하람')}'), findsOneWidget);
  });

  for (final width in [1280.0, 1440.0]) {
    testWidgets('폭 ${width.toInt()}: 표시가 많고 병원 이름이 길어도 넘치지 않는다 (목록 · 고치기 · 예약 창)', (tester) async {
      await pumpPage(tester, width: width);
      // 한가람에게 떨어지는 날이 다른 약 4개를 더하고, 긴 병원 이름으로 예약
      await tester.runAsync(() async {
        await rx('한가람', '2026-12-10', [for (var i = 1; i <= 4; i++) (name: '아주 긴 이름의 약품명 서방정 ${i}00밀리그램 (예시)', days: 10 * i)]);
        await store.setPlan(rid('한가람'), date: '2026-12-24', hospital: '이름이 아주 아주 긴 별자리 대학교 부속 병원 내과', by: 'admin', residentName: '한가람');
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('+3'), findsOneWidget); // 표시 7개 가운데 4개 + 나머지

      await tap(tester, key('regmed-received-${rid('한가람')}'));
      expect(find.text('한가람 정기약'), findsOneWidget);
      expect(find.text('처방전'), findsOneWidget);
      expect(find.text('처방전 · 남은 약'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(5, 5)); // 고친 것이 없으면 묻지 않고 닫힌다
      await tester.pumpAndSettle();
      expect(find.text('한가람 정기약'), findsNothing);

      await tap(tester, key('regmed-plan-${rid('한가람')}'));
      expect(find.text('한가람 예약 날짜'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('고치기: 투약일수를 바꾸면 남은 날이 바로 바뀌고, 저장하면 목록이 바뀐다', (tester) async {
    await pumpPage(tester);
    final a = rid('한가람');
    await tap(tester, key('regmed-received-$a'));
    expect(find.text('한가람 정기약'), findsOneWidget);
    expect(find.text('은하수 자리'), findsWidgets);
    expect(find.text('처방전 보기'), findsNothing); // 사진이 없다
    expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);
    expect(find.descendant(of: key('regmed-refdue'), matching: find.text('12월 19일 (토)')), findsOneWidget);

    final levo = item('레보티록신정 50mcg');
    expect(tag(tester, 'regmed-left-${levo.id}').text, '3일 남음');
    expect(tag(tester, 'regmed-left-${levo.id}').tone, RegTone.red);
    expect(tester.widget<TextField>(key('regmed-days-${levo.id}')).controller!.text, '28');

    // 28일 → 40일: 11월 21일 + 40일 = 12월 31일 (15일 남음, 회색)
    await tester.enterText(key('regmed-days-${levo.id}'), '40');
    await tester.pumpAndSettle();
    expect(tag(tester, 'regmed-left-${levo.id}').text, '15일 남음');
    expect(tag(tester, 'regmed-left-${levo.id}').tone, RegTone.gray);
    expect(find.descendant(of: key('regmed-refdue'), matching: find.text('12월 31일 (목)')), findsOneWidget);
    expect(item('레보티록신정 50mcg').days, 28, reason: '저장 전에는 바뀌지 않는다');

    // 숫자만 적힌다. 지우면 "일수 입력".
    await tester.enterText(key('regmed-days-${levo.id}'), '');
    await tester.pumpAndSettle();
    expect(tag(tester, 'regmed-left-${levo.id}').text, '일수 입력');
    await tester.enterText(key('regmed-days-${levo.id}'), '40');
    await tester.enterText(key('regmed-name-${levo.id}'), '레보티록신정 100mcg');
    await tester.pumpAndSettle();

    // 고친 것이 있으면 닫기 전에 묻는다
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('저장하지 않고 닫을까요?'), findsOneWidget);
    await tap(tester, find.text('취소'));
    expect(find.text('한가람 정기약'), findsOneWidget);

    await tap(tester, key('regmed-save'));
    await waitToast(tester);
    expect(find.text('한가람 정기약'), findsNothing);
    expect(item('레보티록신정 100mcg').days, 40);
    expect(item('레보티록신정 100mcg').important, isTrue);
    // 중요한 약이 15일 남아서 "여유 있어요"로 간다
    expect(find.text('2주 안에 떨어져요 1명'), findsOneWidget);
    expect(find.text('여유 있어요 4명'), findsOneWidget);
    expect(tag(tester, 'regmed-tag-$a-2').text, '15일 남음');
    expect(tag(tester, 'regmed-tag-$a-2').star, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('고치기: 약 추가하기 · 별 · 저장하면 직접 추가한 약이 생긴다', (tester) async {
    await pumpPage(tester);
    final w = rid('윤새벽');
    await tap(tester, key('regmed-received-$w'));
    expect(find.text('가장 늦게 떨어지는 날'), findsOneWidget);
    await tap(tester, key('regmed-add'));
    expect(find.text('직접 추가'), findsOneWidget);
    expect(find.text('2026.12.16'), findsOneWidget);
    expect(find.text('일수 입력'), findsOneWidget);
    final fields = find.byWidgetPredicate((x) => x is TextField && x.decoration?.hintText == '약품명 (안 써도 돼요)');
    expect(fields, findsNWidgets(2));
    expect(tester.widget<TextField>(fields.last).focusNode!.hasFocus, isTrue, reason: '새 줄의 약품명 칸에 커서');

    await tester.enterText(fields.last, '타이레놀');
    await tester.enterText(find.byWidgetPredicate((x) => x is TextField && x.decoration?.hintText == '일수').last, '5');
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('5일 남음')), findsOneWidget);
    await tap(tester, find.byIcon(Icons.star_outline_rounded).last);
    expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);
    expect(find.descendant(of: key('regmed-refdue'), matching: find.text('12월 21일 (월)')), findsOneWidget);

    await tap(tester, key('regmed-save'));
    await waitToast(tester);
    final added = item('타이레놀');
    expect((added.days, added.docId, added.important, added.receivedOn, added.residentId), (5, null, true, '2026-12-16', w));
    // 중요한 약이 5일 남아 "2주 안에"로 올라온다
    expect(find.text('2주 안에 떨어져요 3명'), findsOneWidget);
  });

  testWidgets('완료하면 묻지 않고 줄이 사라지고, 완료한 약 보기에서 돌려보낸다', (tester) async {
    await pumpPage(tester);
    final a = rid('한가람');
    await tap(tester, key('regmed-received-$a'));
    final vit = item('비타민디정 1000IU');
    expect(find.textContaining('완료한 약'), findsNothing);

    await tap(tester, key('regmed-done-${vit.id}'));
    expect(find.byType(AlertDialog), findsNothing, reason: '확인 창 없이 바로');
    expect(key('regmed-line-${vit.id}'), findsNothing);
    expect(item('비타민디정 1000IU').done, isTrue);
    expect(item('비타민디정 1000IU').doneBy, container.read(currentUserProvider));
    expect(find.text('완료한 약 1개 보기'), findsOneWidget);
    // 목록에서도 그 약의 표시(5일 남음)가 빠진다
    expect(store.rowOf(a)!.tags.map((t) => t.left), [3, 10]);

    await tap(tester, key('regmed-show-done'));
    expect(find.text('한가람 · 완료한 약 1개'), findsOneWidget);
    expect(find.text('새 처방전을 올리면 여기는 비워져요.'), findsOneWidget);
    expect(find.text('비타민디정 1000IU'), findsOneWidget);
    expect(find.text('11월 21일 처방전 · 30일치'), findsOneWidget);

    await tap(tester, key('regmed-restore-${vit.id}'));
    expect(item('비타민디정 1000IU').done, isFalse);
    expect(find.text('한가람 · 완료한 약 0개'), findsOneWidget);
    await tap(tester, key('regmed-done-close'));
    expect(key('regmed-line-${vit.id}'), findsOneWidget);
    expect(find.textContaining('완료한 약'), findsNothing);
    expect(store.rowOf(a)!.tags.map((t) => t.left), [3, 5, 10]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('예약 날짜: 달력에서 고르고 병원을 적어 저장 → 줄에 초록 표시 → 예약 지우기', (tester) async {
    await pumpPage(tester);
    final w = rid('윤새벽');
    await tap(tester, key('regmed-plan-$w'));
    expect(find.text('윤새벽 예약 날짜'), findsOneWidget);
    expect(find.text('목록 날짜는 1월 21일 (목)예요.'), findsOneWidget);
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(find.text('예약 지우기'), findsNothing);
    expect(tester.widget<TextField>(key('regmed-hospital')).controller!.text, isEmpty);
    expect(find.text('병원 이름'), findsOneWidget);

    // 다음 달로 넘기면 목록 날짜(1월 21일)가 보인다
    await tap(tester, find.byTooltip('다음 달'));
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(key('regmed-day-2027-01-21'), findsOneWidget);
    await tap(tester, find.byTooltip('이전 달'));

    await tap(tester, key('regmed-day-2026-12-23'));
    await tester.enterText(key('regmed-hospital'), '한빛병원');
    await tap(tester, key('regmed-plan-save'));
    await waitToast(tester);
    expect(find.text('윤새벽 예약 날짜'), findsNothing);
    expect((store.plans[w]!.date, store.plans[w]!.hospital), ('2026-12-23', '한빛병원'));
    expect(find.text('12월 23일 예약 · 한빛병원'), findsOneWidget);

    // 초록 표시를 누르면 다시 열리고, 지울 수 있다
    await tap(tester, key('regmed-plan-$w'));
    expect(tester.widget<TextField>(key('regmed-hospital')).controller!.text, '한빛병원');
    await tap(tester, key('regmed-plan-clear'));
    await waitToast(tester);
    expect(store.plans.containsKey(w), isFalse);
    expect(find.descendant(of: key('regmed-plan-$w'), matching: find.text('예약 날짜')), findsOneWidget);

    // 병원 없이 · 지난 예약
    await tester.runAsync(() => store.setPlan(w, date: '2026-12-10', hospital: '', by: 'admin', residentName: '윤새벽'));
    await tester.pumpAndSettle();
    expect(find.text('예약 지남 · 12월 10일'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('처방전 올리기: 읽은 이름으로 별님을 찾아 넣고 확인 창을 보여 준다', (tester) async {
    final mem = RegMedApi.memory();
    final sent = <(String, int)>[];
    final api = RegMedApi(
      load: mem.load,
      save: mem.save,
      read: (mime, Uint8List bytes) async {
        sent.add((mime, bytes.length));
        return const RxRead(
          photoUrl: '/api/photo/p1',
          ai: true,
          name: '김 하람',
          birth6: '',
          issued: '2026-12-15',
          drugs: [(name: '새 약 가', days: 28), (name: '새 약 나', days: 30)],
        );
      },
    );
    await pumpPage(tester, api: api);
    final h = rid('김하람');
    // 완료한 약과 예약이 있던 별님
    await tester.runAsync(() async {
      await store.markDone(item('철분제'), by: 'admin', residentName: '김하람');
      await store.setPlan(h, date: '2026-12-15', hospital: '새봄의원', by: 'admin', residentName: '김하람');
    });
    await tester.pumpAndSettle();

    await tap(tester, key('regmed-upload'));
    expect(sent.single.$1, 'image/png');
    expect(find.text('김하람 별님'), findsOneWidget);
    expect(tester.widget<Text>(key('regmed-uploaded-line')).textSpan!.toPlainText(), '12월 15일에 28 · 30일치 받아 왔어요');
    expect(find.text('가장 늦게 떨어지는 날'), findsOneWidget);
    expect(find.text('2027년 2월 8일 (월)'), findsOneWidget);

    // 처방전 한 장 + 약 두 줄, 예약은 풀리고 병원 이름은 처방전으로, 완료한 약 보기는 비워진다
    final doc = store.latestDocOf(h)!;
    expect((doc.issuedOn, doc.photoUrl, doc.hospital), ('2026-12-15', '/api/photo/p1', '새봄의원'));
    expect(store.items.where((x) => x.docId == doc.id).map((x) => x.name), ['새 약 가', '새 약 나']);
    expect(store.plans.containsKey(h), isFalse);
    expect(store.doneOf(h), isEmpty);

    // [고치기] → 상세 창: 병원 · 처방전 보기
    await tap(tester, key('regmed-uploaded-edit'));
    expect(find.text('김하람 정기약'), findsOneWidget);
    expect(find.text('처방전 보기'), findsOneWidget);
    expect(tester.widget<TextField>(key('regmed-doc-hospital')).controller!.text, '새봄의원');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // 같은 날짜를 또 올리면 한 번 묻는다
    await tap(tester, key('regmed-upload'));
    expect(find.text('이미 올린 처방전이에요. 그래도 올릴까요?'), findsOneWidget);
    await tap(tester, find.text('취소'));
    expect(store.docsOf(h).length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('읽은 이름의 별님이 없으면 등록되어 있지 않다고 알리고, [등록하러 가기]는 별님 관리로 간다', (tester) async {
    final mem = RegMedApi.memory();
    final api = RegMedApi(
      load: mem.load,
      save: mem.save,
      read: (mime, Uint8List bytes) async =>
          const RxRead(photoUrl: '/api/photo/p9', ai: true, name: '없는이름', birth6: '', issued: '2026-12-15', drugs: [(name: '약', days: 30)]),
    );
    await pumpPage(tester, api: api);
    final before = store.docs.length;
    container.read(pcPageProvider.notifier).go(PcPage.regMeds);
    await tap(tester, key('regmed-upload'));
    expect(find.text('없는이름 님은 별님으로 등록되어 있지 않아요'), findsOneWidget);
    expect(find.text('별님을 골라 주세요'), findsNothing);
    await tester.tap(find.text('등록하러 가기'));
    await tester.pumpAndSettle();
    expect(container.read(pcPageProvider), PcPage.residents);
    expect(store.docs.length, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('처방전을 읽지 못하면 까닭을 보여 주고, 별님을 골라 직접 적는다', (tester) async {
    await pumpPage(tester); // 메모리 저장은 처방전을 읽지 못한다
    final d = rid('이도담');
    await tap(tester, key('regmed-upload'));
    expect(find.text('별님을 골라 주세요'), findsOneWidget);
    expect(find.text('처방전 읽기가 설정되지 않았어요. 직접 적어 주세요.'), findsOneWidget);
    expect(find.text('왜요쌤 자리 · 2024.03.02 입소'), findsNWidgets(2));
    await tap(tester, key('regmed-pick-$d'));
    await tap(tester, key('regmed-pick-ok'));

    // 오늘 날짜의 처방전이 생기고, 빈 줄 하나가 있는 상세 창이 열린다
    expect(find.text('이도담 정기약'), findsOneWidget);
    expect(store.latestDocOf(d)!.issuedOn, '2026-12-16');
    expect(find.text('직접 추가'), findsOneWidget);
    expect(find.text('일수 입력'), findsOneWidget);
    // 아무것도 적지 않았으면 묻지 않고 닫히고, 빈 줄은 남지 않는다
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('이도담 정기약'), findsNothing);
    expect(store.activeOf(d).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PC 셸: 복약 가이드 다음에 정기약 메뉴 · 빨간 숫자(2주 안에 떨어지는 별님 수)', (tester) async {
    await pumpWith(tester, const PcShell());
    expect(tester.takeException(), isNull);
    expect(find.descendant(of: find.byKey(const Key('regmed-rail-badge')), matching: find.text('2')), findsOneWidget);
    final guide = tester.getCenter(find.byTooltip('복약 가이드')).dy;
    final reg = tester.getCenter(find.byTooltip('정기약')).dy;
    final logs = tester.getCenter(find.byTooltip('관리 기록')).dy;
    expect(guide < reg && reg < logs, isTrue);

    await tester.tap(find.byTooltip('정기약'));
    await tester.pumpAndSettle();
    expect(container.read(pcPageProvider), PcPage.regMeds);
    expect(find.byType(PcRegMedPage), findsOneWidget);
    expect(find.text('2주 안에 떨어져요 2명'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ── 보기만 하는 다른 선생님 (서버가 canEdit: false 를 준다)

  /// 서버가 "보기만" 이라고 답하는 메모리 저장.
  RegMedApi viewOnlyApi() {
    final mem = RegMedApi.memory();
    return RegMedApi(load: () async => {...await mem.load(), 'canEdit': false}, save: mem.save, read: mem.read);
  }

  /// [className] 반만 맡은 생활관 선생님으로 들어온다.
  Future<void> asTeacher(WidgetTester tester, String className) async {
    final teacher = repo.addStaff(name: '다른쌤', role: Role.care);
    repo.setClassTeachers(repo.classes.firstWhere((c) => c.name == className).id, [teacher.id], by: 'admin');
    container.read(currentUserProvider.notifier).state = teacher.id;
    await tester.pumpAndSettle();
  }

  testWidgets('보기만: 올리기 · 예약 날짜 버튼이 없고, 내 담당 별님만 보인다 (있는 예약은 글자로만)', (tester) async {
    await pumpPage(tester, api: viewOnlyApi());
    expect(store.canEdit, isFalse);
    await asTeacher(tester, '은하수 자리');
    expect(tester.takeException(), isNull);

    expect(key('regmed-upload'), findsNothing);
    expect(find.text('처방전 올리기'), findsNothing);
    // 은하수 자리: 한가람 · 서다온 (2주 안) · 윤새벽 (여유). 왜요쌤 자리 별님은 안 보인다.
    expect(find.text('2주 안에 떨어져요 2명'), findsOneWidget);
    expect(find.text('여유 있어요 1명'), findsOneWidget);
    for (final n in ['한가람', '서다온', '윤새벽']) {
      expect(key('regmed-row-${rid(n)}'), findsOneWidget);
    }
    for (final n in ['김하람', '이도담']) {
      expect(key('regmed-row-${rid(n)}'), findsNothing);
    }

    // 예약 날짜 버튼은 없다. 있는 예약은 보이지만 눌러도 창이 열리지 않는다.
    expect(find.text('예약 날짜'), findsNothing);
    expect(key('regmed-plan-${rid('한가람')}'), findsNothing);
    expect(find.text('12월 22일 예약 · 새봄의원'), findsOneWidget);
    await tap(tester, key('regmed-plan-${rid('서다온')}'));
    expect(find.text('서다온 예약 날짜'), findsNothing);
    expect(store.plans[rid('서다온')]!.date, '2026-12-22');

    // 찾기는 그대로
    await tester.enterText(key('regmed-search'), '하람');
    await tester.pumpAndSettle();
    expect(find.text('2주 안에 떨어져요 0명'), findsOneWidget);
    expect(find.text('여유 있어요 0명'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('보기만: 메뉴의 빨간 숫자는 내 담당 별님만 센다', (tester) async {
    await pumpWith(tester, const Scaffold(body: Center(child: PcRegMedRailBadge(child: SizedBox(width: 40, height: 40)))));
    expect(find.descendant(of: find.byKey(const Key('regmed-rail-badge')), matching: find.text('2')), findsOneWidget);

    // 왜요쌤 자리에는 2주 안에 떨어지는 별님이 없다
    store.canEdit = false;
    await asTeacher(tester, '왜요쌤 자리');
    expect(find.byKey(const Key('regmed-rail-badge')), findsNothing);
    // 은하수 자리로 옮기면 두 명
    repo.setClassTeachers(repo.classes.firstWhere((c) => c.name == '왜요쌤 자리').id, [], by: 'admin');
    await asTeacher(tester, '은하수 자리');
    expect(find.descendant(of: find.byKey(const Key('regmed-rail-badge')), matching: find.text('2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [1280.0, 1440.0]) {
    testWidgets('보기만 · 폭 ${width.toInt()}: 상세 창은 보여 주기만 한다 (저장 · 완료 · 약 추가 없음, 칸은 고칠 수 없음)', (tester) async {
      await pumpPage(tester, width: width, api: viewOnlyApi());
      await asTeacher(tester, '은하수 자리');
      final a = rid('한가람');
      // 사진이 있는 처방전 하나, 완료한 약 하나
      await tester.runAsync(() async {
        final got = await store.applyPrescription(
            residentId: a, issuedOn: '2026-12-01', photoUrl: '/api/photo/p1', drugs: [(name: '새 약', days: 60)], by: 'admin', residentName: '한가람');
        expect(got.error, isNull);
        expect(await store.markDone(item('비타민디정 1000IU'), by: 'admin', residentName: '한가람'), isNull);
      });
      await tester.pumpAndSettle();
      final before = store.toData().toString();

      await tap(tester, key('regmed-received-$a'));
      expect(find.text('한가람 정기약'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(key('regmed-save'), findsNothing);
      expect(find.text('저장'), findsNothing);
      expect(key('regmed-close'), findsOneWidget);
      expect(key('regmed-add'), findsNothing);
      expect(find.text('+ 약 추가하기'), findsNothing);
      expect(find.text('완료'), findsNothing);
      expect(find.byTooltip('날짜 바꾸기'), findsNothing);
      expect(find.text('처방전 보기'), findsOneWidget); // 사진은 볼 수 있다

      // 약품명 · 일수 · 병원: 보이지만 고칠 수 없다
      final levo = item('레보티록신정 50mcg');
      expect(key('regmed-done-${levo.id}'), findsNothing);
      final name = tester.widget<TextField>(key('regmed-name-${levo.id}'));
      final days = tester.widget<TextField>(key('regmed-days-${levo.id}'));
      expect((name.controller!.text, name.readOnly), ('레보티록신정 50mcg', true));
      expect((days.controller!.text, days.readOnly), ('28', true));
      expect(tester.widget<TextField>(key('regmed-doc-hospital')).readOnly, isTrue);
      expect(tag(tester, 'regmed-left-${levo.id}').text, '3일 남음');
      expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);

      // 별 · 날짜는 눌리지 않는다
      expect(find.descendant(of: key('regmed-line-${levo.id}'), matching: find.byIcon(Icons.star_rounded)), findsOneWidget);
      expect(tester.widget<InkWell>(key('regmed-star-${levo.id}')).onTap, isNull);
      await tap(tester, key('regmed-star-${levo.id}'));
      expect(find.descendant(of: key('regmed-line-${levo.id}'), matching: find.byIcon(Icons.star_rounded)), findsOneWidget);
      expect(tester.widget<InkWell>(key('regmed-date-${levo.docId}')).onTap, isNull);
      await tap(tester, key('regmed-date-${levo.docId}'));
      expect(find.byType(DatePickerDialog), findsNothing);

      // 완료한 약 보기는 열리지만 돌려보내기는 없다
      final vit = item('비타민디정 1000IU');
      await tap(tester, key('regmed-show-done'));
      expect(find.text('한가람 · 완료한 약 1개'), findsOneWidget);
      expect(find.text('비타민디정 1000IU'), findsOneWidget);
      expect(key('regmed-restore-${vit.id}'), findsNothing);
      expect(find.text('돌려보내기'), findsNothing);
      await tap(tester, key('regmed-done-close'));

      // 묻지 않고 닫힌다 (바깥을 눌러도, [닫기]를 눌러도)
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('저장하지 않고 닫을까요?'), findsNothing);
      expect(find.text('한가람 정기약'), findsNothing);
      await tap(tester, key('regmed-received-$a'));
      await tap(tester, key('regmed-close'));
      expect(find.text('한가람 정기약'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(store.toData().toString(), before, reason: '아무것도 바뀌지 않는다');
      expect(tester.takeException(), isNull);
    });
  }
}

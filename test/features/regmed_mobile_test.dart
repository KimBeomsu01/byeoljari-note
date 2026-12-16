// 정기약 (휴대폰): 인수인계의 [정기약] 블록 → 목록 → 별님 정기약 화면 · 처방전 올리기.
import 'dart:convert';

import 'package:byeoljari_note/core/font_scale.dart';
import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/core/theme.dart';
import 'package:byeoljari_note/features/handover/handover_cards.dart';
import 'package:byeoljari_note/features/handover/handover_screen.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_camera.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_common.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_detail.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_screen.dart';
import 'package:byeoljari_note/features/regmeds/m_regmed_tile.dart';
import 'package:byeoljari_note/features/regmeds/regmed_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final today = DateTime(2026, 12, 16, 10, 30);
const nurse = 'park_soyeon'; // 수석간호사
const care = 'kim_haneul'; // 생활관 선생님

/// 1×1 PNG (찍은 사진 대신).
final onePixel = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

class Harness {
  Harness(this.repo, this.container, this.picked);
  final InMemoryRepository repo;
  final ProviderContainer container;

  /// 사진을 가져온 횟수 · 어디서.
  final List<RxSource> picked;
  RegMedStore get store => container.read(regMedStoreProvider);
  Resident res(int i) => repo.residents[i];
}

/// 인수인계 화면을 띄운다. [seed]: 서버에 미리 들어 있는 정기약. [read]: 처방전을 읽은 결과 (서버 대신).
Future<Harness> pumpApp(
  WidgetTester tester, {
  String user = nurse,
  Size size = const Size(390, 844),
  int fontStep = 0,
  Future<void> Function(RegMedStore store, InMemoryRepository repo)? seed,
  RxRead Function()? read,
  bool canEdit = true,
}) async {
  SharedPreferences.setMockInitialValues({'font_step': fontStep});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => today);
  final memory = RegMedApi.memory();
  final api = RegMedApi(
    // 서버가 알려 주는 값: 간호 선생님 · 관리자가 아니면 canEdit 가 false.
    load: () async => {...await memory.load(), 'canEdit': canEdit},
    save: memory.save,
    read: (mime, bytes) async => read == null ? await memory.read(mime, bytes) : read(),
  );
  if (seed != null) {
    await tester.runAsync(() => seed(RegMedStore(api, now: () => today), repo));
  }
  final picked = <RxSource>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repoProvider.overrideWith((_) => repo),
      screenKindProvider.overrideWithValue('mobile'),
      currentUserProvider.overrideWith((_) => user),
      regMedApiProvider.overrideWithValue(api),
      regMedStoreProvider.overrideWith((ref) => RegMedStore(ref.watch(regMedApiProvider), now: () => today)),
      regMedImagePickerProvider.overrideWithValue((source) async {
        picked.add(source);
        return (mime: 'image/png', bytes: Uint8List.fromList(onePixel));
      }),
    ],
    child: MaterialApp(
      theme: buildTheme(),
      builder: (context, child) => FontScaleScope(child: child!),
      home: const Scaffold(body: HandoverScreen()),
    ),
  ));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(HandoverScreen)));
  expect(container.read(fontStepProvider), fontStep);
  return Harness(repo, container, picked);
}

Future<void> rx(RegMedStore store, Resident r, String issued, List<({String name, int days})> drugs) async {
  final out = await store.applyPrescription(
      residentId: r.id, issuedOn: issued, photoUrl: null, drugs: drugs, by: nurse, residentName: r.name);
  expect(out.error, isNull);
}

/// 목업과 같은 자료 (오늘 = 2026-12-16): 0번 3 · 5 · 10일, 1번 11일 + 예약, 2번 36일, 3번 54일.
Future<void> mockData(RegMedStore store, InMemoryRepository repo) async {
  final r = repo.residents;
  await rx(store, r[0], '2026-09-27', [(name: '암로디핀정 5mg', days: 90)]);
  await rx(store, r[0], '2026-11-21', [(name: '레보티록신정 50mcg', days: 28), (name: '비타민디정 1000IU', days: 30)]);
  await rx(store, r[1], '2026-09-28', [(name: '메트포르민정 500mg', days: 90)]);
  await rx(store, r[2], '2026-10-23', [(name: '오메가3', days: 90)]);
  await rx(store, r[3], '2026-11-10', [(name: 'A', days: 60), (name: 'B', days: 90)]);
  expect(await store.setPlan(r[1].id, date: '2026-12-22', hospital: '새봄의원', by: nurse, residentName: r[1].name), isNull);
  // 0번: 레보티록신이 중요한 약 → 기준이 3일.
  final star = store.activeOf(r[0].id).firstWhere((x) => x.name.startsWith('레보'));
  expect(await store.saveDetail(residentName: r[0].name, items: [star.copyWith(important: true)], docs: const []), isNull);
}

/// 정기약 화면에서 넘친 곳을 모은다. 다 본 뒤 `FlutterError.onError = old` 로 되돌리고 비어 있는지 본다.
(Set<String>, FlutterExceptionHandler?) catchOverflows() {
  final overflows = <String>{};
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final text = d.toString();
    if (!text.contains('overflowed')) return old?.call(d);
    final where = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(text)?.group(0) ?? '?';
    final how = RegExp(r'overflowed by [\d.]+ pixels on the \w+').firstMatch(text)?.group(0) ?? '';
    // 정기약 화면만 본다. (인수인계의 기록 카드는 테스트 글꼴로 폭 360 · 더 크게에서 0.8px 넘친다: 정기약 블록과 상관없이 원래 그렇다.)
    if (where.contains('features/regmeds/')) overflows.add('$where  $how');
  };
  addTearDown(() => FlutterError.onError = old);
  return (overflows, old);
}

/// 생활관 선생님([care])의 담당 별님 · 다른 반 별님.
(List<Resident>, List<Resident>) splitOf(InMemoryRepository repo) {
  final classes = repo.myClasses(care);
  final mine = [for (final r in repo.residents) if (classes.contains(r.classId)) r];
  final others = [for (final r in repo.residents) if (!classes.contains(r.classId)) r];
  expect(mine.length, greaterThanOrEqualTo(2));
  expect(others, isNotEmpty);
  return (mine, others);
}

(List<Resident>, List<Resident>) split(Harness h) => splitOf(h.repo);

/// 보기만 하는 선생님 테스트 자료 (오늘 = 2026-12-16).
///  - 담당 0번: 레보티록신(중요, 3일) · 비타민(5일) · 완료한 암로디핀, 병원 "한빛내과", 12/22 새봄의원 예약.
///  - 담당 1번: 오메가3 (36일), 처방전 사진 있음, 병원 · 예약 없음.
///  - 다른 반 0번: 5일.
Future<void> careData(RegMedStore store, InMemoryRepository repo) async {
  final (mine, others) = splitOf(repo);
  final a = mine[0];
  await rx(store, a, '2026-09-27', [(name: '암로디핀정 5mg', days: 90)]);
  await rx(store, a, '2026-11-21', [(name: '레보티록신정 50mcg', days: 28), (name: '비타민디정 1000IU', days: 30)]);
  final star = store.activeOf(a.id).firstWhere((x) => x.name.startsWith('레보'));
  expect(
      await store.saveDetail(
          residentName: a.name, items: [star.copyWith(important: true)], docs: [store.latestDocOf(a.id)!.copyWith(hospital: '한빛내과')]),
      isNull);
  final old = store.activeOf(a.id).firstWhere((x) => x.name.startsWith('암로'));
  expect(await store.markDone(old, by: nurse, residentName: a.name), isNull);
  expect(await store.setPlan(a.id, date: '2026-12-22', hospital: '새봄의원', by: nurse, residentName: a.name), isNull);
  final b = mine[1];
  final out = await store.applyPrescription(
      residentId: b.id, issuedOn: '2026-10-23', photoUrl: '/api/photo/p1', drugs: [(name: '오메가3', days: 90)], by: nurse, residentName: b.name);
  expect(out.error, isNull);
  await rx(store, others[0], '2026-11-21', [(name: '타이레놀', days: 30)]);
}

/// 토스트가 사라질 때까지 (타이머가 남지 않게).
Future<void> waitToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// 뒤로 가기 (고친 것이 있으면 저장하고 나간다).
Future<void> backSave(WidgetTester tester) async {
  await tester.pump(); // 방금 적은 것이 화면에 반영된 뒤에
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> openList(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('regmed-tile')));
  await tester.pumpAndSettle();
  expect(find.byType(RegMedListScreen), findsOneWidget);
}

Future<void> openDetail(WidgetTester tester, Resident r) async {
  await openList(tester);
  await tapKey(tester, 'regmed-row-${r.id}');
  expect(find.byType(RegMedDetailScreen), findsOneWidget);
}

String pillText(WidgetTester tester, String key) => tester.widget<RegLeftPill>(find.byKey(Key(key))).text;

void main() {
  testWidgets('블록: 복약 가이드 바로 아래에 보인다 (간호 선생님: 모든 별님)', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    expect(find.byType(RegMedTile), findsOneWidget);
    expect(tester.getTopLeft(find.byType(RegMedTile)).dy, greaterThan(tester.getBottomLeft(find.byType(MedGuideTile)).dy));
    expect(tester.getTopLeft(find.byType(RegMedTile)).dx, tester.getTopLeft(find.byType(MedGuideTile)).dx);
    expect(tester.getSize(find.byType(RegMedTile)).width, tester.getSize(find.byType(MedGuideTile)).width);
    // 2주 안에 떨어지는 별님 두 명.
    expect(find.descendant(of: find.byKey(const Key('regmed-tile-count')), matching: find.text('2명')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('regmed-tile-preview'))).data, '${h.res(0).name} 3일 · ${h.res(1).name} 11일 남음');
    expect(find.text('2주 안에 약이 떨어져요'), findsOneWidget);
  });

  testWidgets('블록: 생활관 선생님에게도 보인다. 보기만 할 때는 내 담당 별님만 센다', (tester) async {
    final h = await pumpApp(tester, user: care, canEdit: false, seed: careData);
    final (mine, others) = split(h);
    expect(find.byType(MedGuideTile), findsOneWidget);
    expect(find.byType(RegMedTile), findsOneWidget);
    expect(h.store.loaded, isTrue);
    expect(h.store.canEdit, isFalse);
    // 내 담당 별님 한 명(3일)만. 다른 반 별님(5일)은 세지 않는다.
    expect(h.store.urgentCount(h.repo.residents.map((r) => r.id)), 2);
    expect(find.descendant(of: find.byKey(const Key('regmed-tile-count')), matching: find.text('1명')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('regmed-tile-preview'))).data, '${mine.first.name} 3일 남음');
    expect(others, isNotEmpty);
  });

  testWidgets('보기만: 목록에 [처방전 올리기]가 없고 내 담당 별님만 나온다', (tester) async {
    final h = await pumpApp(tester, user: care, canEdit: false, seed: careData);
    final (mine, others) = split(h);
    await openList(tester);
    expect(find.byKey(const Key('regmed-upload')), findsNothing);
    expect(find.text('처방전 올리기'), findsNothing);
    expect(find.byKey(Key('regmed-row-${mine[0].id}')), findsOneWidget);
    expect(find.byKey(Key('regmed-row-${mine[1].id}')), findsOneWidget);
    expect(find.byKey(Key('regmed-row-${others[0].id}')), findsNothing);
    expect(find.text('2주 안에 떨어져요 1명'), findsOneWidget);
    expect(find.text('여유 있어요 1명'), findsOneWidget);
    expect(find.descendant(of: find.byKey(Key('regmed-row-${mine[0].id}')), matching: find.text('12/22 새봄의원 예약')), findsOneWidget);
  });

  testWidgets('보기만: 담당 별님의 정기약이 없으면 올리라는 말 없이 알린다', (tester) async {
    await pumpApp(tester, user: care, canEdit: false);
    await openList(tester);
    expect(find.text('담당 별님의 정기약이 아직 없어요.'), findsOneWidget);
    expect(find.byKey(const Key('regmed-upload')), findsNothing);
  });

  testWidgets('보기만: 정기약 화면은 보이기만 하고 고칠 수 없다', (tester) async {
    final h = await pumpApp(tester, user: care, canEdit: false, seed: careData);
    final (mine, _) = split(h);
    final r = mine[0];
    final before = h.store.toData().toString();
    await openDetail(tester, r);
    final levo = h.store.activeOf(r.id).firstWhere((x) => x.name.startsWith('레보'));
    final vita = h.store.activeOf(r.id).firstWhere((x) => x.name.startsWith('비타민'));

    // 약품명 · 일수 · 남은 날 · 처방전 날짜 · 병원은 그대로 보인다.
    expect(tester.widget<TextField>(find.byKey(Key('regmed-name-${levo.id}'))).controller!.text, '레보티록신정 50mcg');
    expect(tester.widget<TextField>(find.byKey(Key('regmed-days-${levo.id}'))).controller!.text, '28');
    expect(pillText(tester, 'regmed-tag-${levo.id}'), '3일 남음');
    expect(find.text('2026.11.21'), findsOneWidget);
    expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('regmed-hospital'))).controller!.text, '한빛내과');

    // 단추가 없다.
    expect(find.byKey(const Key('regmed-save')), findsNothing);
    expect(find.byKey(const Key('regmed-add')), findsNothing);
    expect(find.byKey(Key('regmed-done-${levo.id}')), findsNothing);
    expect(find.byKey(Key('regmed-done-${vita.id}')), findsNothing);
    expect(find.text('완료'), findsNothing);
    expect(find.byKey(const Key('regmed-plan-date')), findsNothing);
    expect(find.byKey(const Key('regmed-plan-hospital')), findsNothing);
    expect(find.byKey(const Key('regmed-plan-clear')), findsNothing);

    // 칸에 적을 수 없다.
    for (final key in ['regmed-name-${levo.id}', 'regmed-days-${levo.id}', 'regmed-hospital']) {
      final field = tester.widget<TextField>(find.byKey(Key(key)));
      expect(field.readOnly, isTrue, reason: key);
      await tapKey(tester, key);
      expect(tester.testTextInput.isVisible, isFalse, reason: key);
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>(), isNull, reason: key);
    }
    // 별 · 처방전 날짜는 눌러도 그대로.
    await tapKey(tester, 'regmed-star-${levo.id}');
    expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);
    await tapKey(tester, 'regmed-star-${vita.id}');
    await tapKey(tester, 'regmed-group-date-doc-${h.store.latestDocOf(r.id)!.id}');
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(h.store.items.firstWhere((x) => x.id == vita.id).important, isFalse);

    // 다음 예약은 글로.
    await tester.ensureVisible(find.byKey(const Key('regmed-plan-text')));
    expect(tester.widget<Text>(find.byKey(const Key('regmed-plan-text'))).data, '12월 22일 (화)');
    expect(tester.widget<Text>(find.byKey(const Key('regmed-plan-text-hospital'))).data, '새봄의원');

    // 완료한 약은 볼 수 있지만 돌려보낼 수 없다.
    await tapKey(tester, 'regmed-done-list');
    expect(find.text('완료한 약 1개'), findsOneWidget);
    expect(find.text('암로디핀정 5mg'), findsOneWidget);
    expect(find.text('돌려보내기'), findsNothing);
    await tapKey(tester, 'regmed-done-close');

    // 나갈 때 묻지 않는다. 아무것도 바뀌지 않았다.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(RegMedDetailScreen), findsNothing);
    expect(h.store.toData().toString(), before);
  });

  testWidgets('보기만: 예약이 없으면 "예약이 없어요", 처방전 사진은 볼 수 있다', (tester) async {
    final h = await pumpApp(tester, user: care, canEdit: false, seed: careData);
    final (mine, _) = split(h);
    await openDetail(tester, mine[1]);
    expect(find.byKey(const Key('regmed-plan-none')), findsOneWidget);
    expect(find.text('예약이 없어요'), findsOneWidget);
    expect(find.byKey(const Key('regmed-plan-text')), findsNothing);
    // 병원 이름이 없으면 빈 칸을 보여 주지 않는다.
    expect(find.byKey(const Key('regmed-hospital')), findsNothing);
    expect(find.byKey(const Key('regmed-view-photo')), findsOneWidget);
    expect(find.byKey(const Key('regmed-save')), findsNothing);
  });

  testWidgets('블록: 2주 안에 떨어지는 약이 없으면 숫자가 없다', (tester) async {
    await pumpApp(tester);
    expect(find.byType(RegMedTile), findsOneWidget);
    expect(find.byKey(const Key('regmed-tile-count')), findsNothing);
    expect(find.text('2주 안에 떨어지는 약이 없어요'), findsOneWidget);
  });

  testWidgets('목록: 두 묶음 · 기준 날짜가 가까운 순서 · 별님마다 남은 날 표시 하나', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    await openList(tester);
    expect(find.text('처방전 올리기'), findsOneWidget);
    expect(find.text('2주 안에 떨어져요 2명'), findsOneWidget);
    expect(find.text('여유 있어요 2명'), findsOneWidget);

    double y(Finder f) => tester.getTopLeft(f).dy;
    Finder row(int i) => find.byKey(Key('regmed-row-${h.res(i).id}'));
    final order = [
      y(find.byKey(const Key('regmed-group-urgent'))),
      y(row(0)),
      y(row(1)),
      y(find.byKey(const Key('regmed-group-rest'))),
      y(row(2)),
      y(row(3)),
    ];
    expect(order, [...order]..sort());

    // 약이 여러 개여도 표시는 하나 (기준 날짜의 남은 날).
    for (final (i, left) in ['3일', '11일', '36일', '54일'].indexed) {
      expect(find.descendant(of: row(i), matching: find.byType(RegLeftPill)), findsOneWidget);
      expect(pillText(tester, 'regmed-left-${h.res(i).id}'), left);
    }
    expect(find.descendant(of: row(0), matching: find.text('12월 19일')), findsOneWidget);
    expect(find.descendant(of: row(3), matching: find.text('2월 8일')), findsOneWidget);
    expect(tester.widget<RegLeftPill>(find.byKey(Key('regmed-left-${h.res(0).id}'))).tone, RegTone.red);
    expect(tester.widget<RegLeftPill>(find.byKey(Key('regmed-left-${h.res(1).id}'))).tone, RegTone.orange);
    expect(tester.widget<RegLeftPill>(find.byKey(Key('regmed-left-${h.res(2).id}'))).tone, RegTone.gray);
    // 예약은 이름 옆에.
    expect(find.descendant(of: row(1), matching: find.text('12/22 새봄의원 예약')), findsOneWidget);

    // "여유 있어요"는 접을 수 있다.
    await tester.tap(find.byKey(const Key('regmed-group-rest')));
    await tester.pumpAndSettle();
    expect(row(2), findsNothing);
    expect(row(0), findsOneWidget);
    await tester.tap(find.byKey(const Key('regmed-group-rest')));
    await tester.pumpAndSettle();
    expect(row(2), findsOneWidget);
  });

  testWidgets('정기약 화면: 약품명 · 일수 · 별을 그 자리에서 고치고 저장', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    final r = h.res(0);
    await openDetail(tester, r);
    expect(find.text('처방전'), findsOneWidget);
    expect(find.text('처방전 · 남은 약'), findsOneWidget);
    expect(find.text('2026.11.21'), findsOneWidget);
    expect(find.text('2026.09.27'), findsOneWidget);
    // 중요한 약(레보티록신)이 떨어지는 날.
    expect(find.text('중요한 약이 떨어지는 날'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('regmed-due-box')), matching: find.text('12월 19일 (토)')), findsOneWidget);

    final vita = h.store.activeOf(r.id).firstWhere((x) => x.name.startsWith('비타민'));
    final levo = h.store.activeOf(r.id).firstWhere((x) => x.name.startsWith('레보'));
    expect(pillText(tester, 'regmed-tag-${vita.id}'), '5일 남음');

    // 일수를 고치면 남은 날이 바로 바뀐다. 지우면 "일수 입력".
    await tester.enterText(find.byKey(Key('regmed-days-${vita.id}')), '');
    await tester.pump();
    expect(pillText(tester, 'regmed-tag-${vita.id}'), '일수 입력');
    await tester.enterText(find.byKey(Key('regmed-days-${vita.id}')), '60');
    await tester.pump();
    expect(pillText(tester, 'regmed-tag-${vita.id}'), '35일 남음');
    await tester.enterText(find.byKey(Key('regmed-name-${vita.id}')), '비타민디정 2000IU');
    // 별을 떼면 상자가 "가장 늦게 떨어지는 날"로 바뀐다.
    await tapKey(tester, 'regmed-star-${levo.id}');
    expect(find.text('가장 늦게 떨어지는 날'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('regmed-due-box')), matching: find.text('1월 20일 (수)')), findsOneWidget);
    // 아직 저장 전.
    expect(h.store.items.firstWhere((x) => x.id == vita.id).days, 30);

    await backSave(tester);
    final saved = h.store.items.firstWhere((x) => x.id == vita.id);
    expect([saved.name, saved.days], ['비타민디정 2000IU', 60]);
    expect(h.store.items.firstWhere((x) => x.id == levo.id).important, false);
    // 저장하면 목록으로 돌아온다. 기준이 가장 늦은 날(35일)로 바뀌어 "여유 있어요"로 내려간다.
    expect(find.byType(RegMedDetailScreen), findsNothing);
    expect(find.text('2주 안에 떨어져요 1명'), findsOneWidget);
    expect(pillText(tester, 'regmed-left-${r.id}'), '35일');
    await waitToast(tester);
  });

  testWidgets('정기약 화면: [+ 약 추가하기]로 직접 적고, 뒤로 가면 저장된다', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    final r = h.res(2);
    await openDetail(tester, r);
    final before = h.store.items.length;
    await tapKey(tester, 'regmed-add');
    expect(find.text('직접 추가'), findsOneWidget);
    expect(find.text('2026.12.16'), findsOneWidget);
    final nameField = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == '약품명 (안 써도 돼요)' && w.controller!.text.isEmpty);
    expect(nameField, findsOneWidget);
    expect(tester.widget<TextField>(nameField).focusNode!.hasFocus, isTrue);
    await tester.enterText(nameField, '마그밀정 500mg');
    await tester.pump();

    // [저장] 단추는 없다.
    expect(find.byKey(const Key('regmed-save')), findsNothing);
    expect(find.text('저장'), findsNothing);

    final line = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '마그밀정 500mg');
    final id = (tester.widget<TextField>(line).key! as ValueKey<String>).value.replaceFirst('regmed-name-', '');
    await tester.enterText(find.byKey(Key('regmed-days-$id')), '7');
    await tester.pump();
    expect(pillText(tester, 'regmed-tag-$id'), '7일 남음');
    // 3660일보다 큰 수는 안 들어간다.
    await tester.enterText(find.byKey(Key('regmed-days-$id')), '9999');
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(Key('regmed-days-$id'))).controller!.text, '7');

    await backSave(tester);
    expect(h.store.items.length, before + 1);
    final added = h.store.items.last;
    expect([added.name, added.days, added.docId, added.receivedOn, added.residentId], ['마그밀정 500mg', 7, null, '2026-12-16', r.id]);
    // 목록으로 돌아와 있고, "저장했어요"는 화면 아래쪽에 뜬다 (위쪽 뒤로 가기 단추를 가리지 않는다).
    expect(find.byType(RegMedDetailScreen), findsNothing);
    final height = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getCenter(find.text('저장했어요')).dy, greaterThan(height * 0.7));
    await waitToast(tester);
    expect(find.text('저장했어요'), findsNothing);
  });

  testWidgets('정기약 화면: 고친 것이 없으면 뒤로 가도 저장하지 않고, 저장이 안 되면 까닭을 알리고 묻는다', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    final r = h.res(2);
    await openDetail(tester, r);
    await backSave(tester);
    expect(find.byType(RegMedDetailScreen), findsNothing);
    expect(find.text('저장했어요'), findsNothing);

    // 예약 날짜 없이 병원 이름만 적으면 저장할 수 없다.
    await tapKey(tester, 'regmed-row-${r.id}');
    await tester.ensureVisible(find.byKey(const Key('regmed-plan-hospital')));
    await tester.enterText(find.byKey(const Key('regmed-plan-hospital')), '새봄의원');
    await backSave(tester);
    expect(find.text('저장하지 못했어요'), findsOneWidget);
    expect(find.text('예약 날짜를 골라 주세요.'), findsOneWidget);
    await tapKey(tester, 'regmed-leave-stay');
    expect(find.byType(RegMedDetailScreen), findsOneWidget);
    await backSave(tester);
    await tapKey(tester, 'regmed-leave-ok');
    expect(find.byType(RegMedDetailScreen), findsNothing);
    expect(h.store.plans.containsKey(r.id), isFalse);
  });

  testWidgets('완료는 묻지 않고 바로, 완료한 약 보기에서 돌려보내기', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    final r = h.res(0);
    await openDetail(tester, r);
    final vita = h.store.activeOf(r.id).firstWhere((x) => x.name.startsWith('비타민'));
    expect(find.byKey(const Key('regmed-done-list')), findsNothing);

    await tapKey(tester, 'regmed-done-${vita.id}');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(Key('regmed-name-${vita.id}')), findsNothing);
    expect(h.store.doneOf(r.id).single.id, vita.id);
    expect(h.store.doneOf(r.id).single.doneBy, nurse);
    expect(find.text('완료한 약 1개 보기'), findsOneWidget);

    await tapKey(tester, 'regmed-done-list');
    expect(find.text('완료한 약 1개'), findsOneWidget);
    expect(find.text('새 처방전을 올리면 여기는 비워져요.'), findsOneWidget);
    expect(find.text('비타민디정 1000IU'), findsOneWidget);
    expect(find.text('11월 21일 처방전 · 30일치'), findsOneWidget);
    await tapKey(tester, 'regmed-restore-${vita.id}');
    expect(h.store.doneOf(r.id), isEmpty);
    expect(find.text('완료한 약 0개'), findsOneWidget);
    await tapKey(tester, 'regmed-done-close');
    // 다시 목록에.
    expect(find.byKey(Key('regmed-name-${vita.id}')), findsOneWidget);
    expect(find.byKey(const Key('regmed-done-list')), findsNothing);
    expect(h.store.activeOf(r.id).length, 3);
  });

  testWidgets('다음 예약: 날짜 + 병원을 저장하고, 지울 수 있다', (tester) async {
    final h = await pumpApp(tester, seed: mockData);
    final r = h.res(2);
    await openDetail(tester, r);
    expect(find.text('날짜 고르기'), findsOneWidget);
    expect(find.byKey(const Key('regmed-plan-clear')), findsNothing);

    await tapKey(tester, 'regmed-plan-date');
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('12월 20일 (일)'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('regmed-plan-hospital')));
    await tester.enterText(find.byKey(const Key('regmed-plan-hospital')), ' 새봄의원 ');
    await backSave(tester);
    expect([h.store.plans[r.id]!.date, h.store.plans[r.id]!.hospital, h.store.plans[r.id]!.by], ['2026-12-20', '새봄의원', nurse]);
    await waitToast(tester);
    expect(find.descendant(of: find.byKey(Key('regmed-row-${r.id}')), matching: find.text('12/20 새봄의원 예약')), findsOneWidget);

    // 다시 열어 지운다.
    await tapKey(tester, 'regmed-row-${r.id}');
    expect(find.text('12월 20일 (일)'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('regmed-plan-hospital'))).controller!.text, '새봄의원');
    await tapKey(tester, 'regmed-plan-clear');
    expect(find.text('날짜 고르기'), findsOneWidget);
    await backSave(tester);
    expect(h.store.plans.containsKey(r.id), isFalse);
    await waitToast(tester);
    expect(find.byKey(Key('regmed-plan-${r.id}')), findsNothing);
  });

  testWidgets('처방전 올리기: 고르기 → 잘 찍혔나요? → 별님 찾기 → 확인 창, 같은 날짜는 한 번 물어본다', (tester) async {
    late Harness h;
    h = await pumpApp(tester,
        seed: mockData,
        read: () => RxRead(
              photoUrl: '/api/photo/p1',
              ai: true,
              name: h.res(4).name.split('').join(' '), // 띄어 써도 같은 이름
              issued: '2026-11-10',
              drugs: const [(name: '약 가', days: 60), (name: '약 나', days: 90), (name: '약 다', days: 60)],
            ));
    final r = h.res(4);
    await openList(tester);
    await tapKey(tester, 'regmed-upload');
    expect(find.text('카메라로 찍기'), findsOneWidget);
    expect(find.text('사진에서 고르기'), findsOneWidget);
    await tapKey(tester, 'regmed-src-gallery');
    expect(h.picked, [RxSource.gallery]);
    expect(find.text('잘 찍혔나요?'), findsOneWidget);
    expect(find.byKey(const Key('regmed-preview-image')), findsOneWidget);

    // [다시 하기]: 같은 곳에서 다시 가져온다.
    await tapKey(tester, 'regmed-preview-retry');
    expect(h.picked, [RxSource.gallery, RxSource.gallery]);
    expect(find.text('잘 찍혔나요?'), findsOneWidget);
    await tapKey(tester, 'regmed-preview-ok');

    // 이름이 같은 별님이 한 명: 고르는 창 없이 바로 확인 창.
    expect(find.byKey(const Key('regmed-pick-ok')), findsNothing);
    expect(find.text('${r.name} 별님'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('regmed-confirm-line'))).textSpan!.toPlainText(), '11월 10일에 60 · 90일치 받아 왔어요');
    expect(find.text('가장 늦게 떨어지는 날'), findsOneWidget);
    expect(find.text('2월 8일 (월)'), findsOneWidget);
    final doc = h.store.latestDocOf(r.id)!;
    expect([doc.issuedOn, doc.photoUrl, doc.uploadedBy], ['2026-11-10', '/api/photo/p1', nurse]);
    expect([for (final x in h.store.activeOf(r.id)) (x.name, x.days, x.docId == doc.id)], [('약 가', 60, true), ('약 다', 60, true), ('약 나', 90, true)]);
    await tapKey(tester, 'regmed-confirm-ok');
    expect(find.byType(RegMedListScreen), findsOneWidget);
    expect(find.byKey(Key('regmed-row-${r.id}')), findsOneWidget);

    // 같은 날짜를 또 올리면 한 번 물어본다. [취소]면 그대로.
    await tapKey(tester, 'regmed-upload');
    await tapKey(tester, 'regmed-src-camera');
    expect(h.picked.last, RxSource.camera);
    await tapKey(tester, 'regmed-preview-ok');
    expect(find.text('이미 올린 처방전이에요. 그래도 올릴까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(h.store.docsOf(r.id).length, 1);

    await tapKey(tester, 'regmed-upload');
    await tapKey(tester, 'regmed-src-camera');
    await tapKey(tester, 'regmed-preview-ok');
    await tapKey(tester, 'regmed-dup-ok');
    expect(h.store.docsOf(r.id).length, 2);
    // [고치기]: 정기약 화면이 열린다.
    await tapKey(tester, 'regmed-confirm-fix');
    expect(find.byType(RegMedDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('regmed-view-photo')), findsOneWidget);
  });

  testWidgets('처방전 올리기: 읽은 이름의 별님이 없으면 등록되어 있지 않다고 알리고 그만둔다', (tester) async {
    final h = await pumpApp(tester,
        seed: mockData,
        read: () => const RxRead(photoUrl: '/api/photo/p2', ai: true, name: '없는이름', issued: '2026-12-15', drugs: [(name: '약', days: 30)]));
    final before = h.store.docs.length;
    await openList(tester);
    await tapKey(tester, 'regmed-upload');
    await tapKey(tester, 'regmed-src-camera');
    await tapKey(tester, 'regmed-preview-ok');
    expect(find.text('없는이름 님은 별님으로 등록되어 있지 않아요'), findsOneWidget);
    expect(find.text('별님을 골라 주세요'), findsNothing);
    await tapKey(tester, 'regmed-unknown-ok');
    expect(find.byType(RegMedListScreen), findsOneWidget);
    expect(h.store.docs.length, before);
  });

  testWidgets('처방전 올리기: 이름을 읽지 못하면 고르게 한다. 올리면 예약은 풀리고 병원 이름이 옮겨진다', (tester) async {
    final h = await pumpApp(tester,
        seed: mockData,
        read: () => const RxRead(photoUrl: '/api/photo/p2', ai: true, name: '', issued: '2026-12-15', drugs: [(name: '약', days: 30)]));
    final r = h.res(1); // 예약이 있는 별님
    await openList(tester);
    await tapKey(tester, 'regmed-upload');
    await tapKey(tester, 'regmed-src-camera');
    await tapKey(tester, 'regmed-preview-ok');
    expect(find.text('별님을 골라 주세요'), findsOneWidget);
    expect(find.text('처방전에서 이름을 읽지 못했어요.'), findsOneWidget);
    // 고르기 전에는 [확인]이 눌리지 않는다.
    await tapKey(tester, 'regmed-pick-ok');
    expect(find.text('별님을 골라 주세요'), findsOneWidget);
    expect(h.store.docsOf(r.id).length, 1);
    await tapKey(tester, 'regmed-pick-${r.id}');
    await tapKey(tester, 'regmed-pick-ok');

    expect(find.text('${r.name} 별님'), findsOneWidget);
    expect(h.store.plans.containsKey(r.id), isFalse);
    expect(h.store.latestDocOf(r.id)!.hospital, '새봄의원');
    await tapKey(tester, 'regmed-confirm-fix');
    // 병원 칸에 예약할 때 쓴 이름이 들어 있다. 고쳐서 저장할 수 있다.
    expect(tester.widget<TextField>(find.byKey(const Key('regmed-hospital'))).controller!.text, '새봄의원');
    await tester.enterText(find.byKey(const Key('regmed-hospital')), '새봄내과');
    await backSave(tester);
    expect(h.store.latestDocOf(r.id)!.hospital, '새봄내과');
    await waitToast(tester);
  });

  testWidgets('처방전 올리기: 서버가 못 읽으면 까닭을 보여 주고, 별님을 골라 직접 적는다', (tester) async {
    final h = await pumpApp(tester, seed: mockData); // 메모리 서버는 처방전을 읽지 못한다
    final r = h.res(5);
    await openList(tester);
    await tapKey(tester, 'regmed-upload');
    await tapKey(tester, 'regmed-src-camera');
    await tapKey(tester, 'regmed-preview-ok');
    expect(find.text('별님을 골라 주세요'), findsOneWidget);
    expect(find.text('처방전 읽기가 설정되지 않았어요. 직접 적어 주세요.'), findsOneWidget);
    await tapKey(tester, 'regmed-pick-${r.id}');
    await tapKey(tester, 'regmed-pick-ok');

    // 처방전은 오늘 날짜로 남고, 빈 줄 하나가 열려 있다.
    expect(find.byType(RegMedDetailScreen), findsOneWidget);
    expect(h.store.latestDocOf(r.id)!.issuedOn, '2026-12-16');
    expect(h.store.activeOf(r.id), isEmpty);
    expect(find.text('직접 추가'), findsOneWidget);
    final nameField = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == '약품명 (안 써도 돼요)');
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, '타이레놀');
    await backSave(tester);
    expect(h.store.activeOf(r.id).single.name, '타이레놀');
    await waitToast(tester);
  });

  for (final width in [360.0, 390.0]) {
    for (final step in [0, 1, 2]) {
      testWidgets('넘침 없음: 폭 ${width.toInt()} · ${fontStepNames[step]}', (tester) async {
        final (overflows, old) = catchOverflows();

        final h = await pumpApp(tester,
            size: Size(width, 780),
            fontStep: step,
            seed: (store, repo) async {
              await mockData(store, repo);
              final r = repo.residents;
              // 긴 약 이름 · 큰 숫자 · 지난 날 · 지난 예약.
              await rx(store, r[4], '2024-01-01', [(name: '아주아주긴이름의약품정 1000mg 서방형 필름코팅정', days: 3660), (name: '', days: 7)]);
              await store.setPlan(r[4].id, date: '2026-12-01', hospital: '아주아주긴이름의병원의원내과', by: nurse, residentName: r[4].name);
              await store.setPlan(r[0].id, date: '2027-11-22', hospital: '아주아주긴이름의병원의원내과', by: nurse, residentName: r[0].name);
              final done = store.activeOf(r[0].id).firstWhere((x) => x.name.startsWith('암로'));
              await store.markDone(done.copyWith(name: '아주아주긴이름의약품정 1000mg 서방형 필름코팅정'), by: nurse, residentName: r[0].name);
            },
            read: () => const RxRead(photoUrl: '/api/photo/p9', ai: true, name: '', issued: '2026-11-22', drugs: [(name: '약', days: 28), (name: '약', days: 365)]));

        await openList(tester);
        // 정기약 화면: 약 줄 · 새 줄 · 완료한 약 · 다음 예약
        await tapKey(tester, 'regmed-row-${h.res(0).id}');
        await tapKey(tester, 'regmed-add');
        await tapKey(tester, 'regmed-done-list');
        await tapKey(tester, 'regmed-done-close');
        await tester.drag(find.byType(ListView).last, const Offset(0, -900), warnIfMissed: false);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tapKey(tester, 'regmed-row-${h.res(4).id}');
        await tester.drag(find.byType(ListView).last, const Offset(0, -900), warnIfMissed: false);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(RegMedDetailScreen), findsNothing);

        // 올리기: 고르는 창 → 잘 찍혔나요? → 별님 고르기 → 확인 창
        await tapKey(tester, 'regmed-upload');
        await tapKey(tester, 'regmed-src-camera');
        await tapKey(tester, 'regmed-preview-ok');
        await tapKey(tester, 'regmed-pick-${h.res(0).id}');
        await tapKey(tester, 'regmed-pick-ok');
        expect(find.byKey(const Key('regmed-confirm-line')), findsOneWidget);
        await tapKey(tester, 'regmed-confirm-ok');
        // 인수인계의 블록
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(RegMedTile), findsOneWidget);

        FlutterError.onError = old;
        expect(overflows, isEmpty, reason: overflows.join('\n'));
      });

      testWidgets('넘침 없음 (보기만): 폭 ${width.toInt()} · ${fontStepNames[step]}', (tester) async {
        final (overflows, old) = catchOverflows();
        const long = '아주아주긴이름의약품정 1000mg 서방형 필름코팅정';
        final h = await pumpApp(tester,
            user: care,
            canEdit: false,
            size: Size(width, 780),
            fontStep: step,
            seed: (store, repo) async {
              await careData(store, repo);
              final (mine, _) = splitOf(repo);
              // 긴 약 이름 · 큰 숫자 · 지난 날 · 이름과 일수가 없는 약 · 긴 병원 이름 · 완료한 긴 이름.
              final a = mine[0], b = mine[1];
              await rx(store, b, '2024-01-01', [(name: long, days: 3660), (name: '', days: 0)]);
              await store.saveDetail(
                  residentName: b.name, items: const [], docs: [store.latestDocOf(b.id)!.copyWith(hospital: '아주아주긴이름의병원의원내과 본원 별관')]);
              await store.setPlan(b.id, date: '2027-11-22', hospital: '아주아주긴이름의병원의원내과 본원 별관 3층', by: nurse, residentName: b.name);
              final done = store.activeOf(a.id).firstWhere((x) => x.name.startsWith('비타민'));
              await store.markDone(done.copyWith(name: long), by: nurse, residentName: a.name);
            });
        final (mine, _) = split(h);
        await openList(tester);
        for (final r in mine.take(2)) {
          await tapKey(tester, 'regmed-row-${r.id}');
          expect(find.byKey(const Key('regmed-save')), findsNothing);
          if (find.byKey(const Key('regmed-done-list')).evaluate().isNotEmpty) {
            await tapKey(tester, 'regmed-done-list');
            await tapKey(tester, 'regmed-done-close');
          }
          await tester.drag(find.byType(ListView).last, const Offset(0, -900), warnIfMissed: false);
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(RegMedDetailScreen), findsNothing);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(RegMedTile), findsOneWidget);

        FlutterError.onError = old;
        expect(overflows, isEmpty, reason: overflows.join('\n'));
      });
    }
  }
}

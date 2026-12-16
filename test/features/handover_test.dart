// 01 인수인계 (Claude Design Main.dc.html) 화면 흐름.
// 시연 DB: 긴급 카드 · 요약/칩 숫자 · [확인했어요] · 필터 · 기록하기 · 서명.
// 개발 DB: 자리마다 예시 카드 → 실제 기록이 생기면 그 자리 예시가 사라진다.
import 'package:byeoljari_note/app.dart';
import 'package:byeoljari_note/core/ds.dart';
import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/core/seed.dart' as seed;
import 'package:byeoljari_note/core/theme.dart';
import 'package:byeoljari_note/features/handover/entry_detail_screen.dart';
import 'package:byeoljari_note/features/handover/handover_cards.dart';
import 'package:byeoljari_note/features/handover/handover_screen.dart';
import 'package:byeoljari_note/features/handover/handover_data.dart';
import 'package:byeoljari_note/features/handover/med_guide_screen.dart';
import 'package:byeoljari_note/features/handover/write_sheet.dart';
import 'package:byeoljari_note/features/quick_temp/quick_temp_controller.dart';
import 'package:byeoljari_note/core/photo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final clock = DateTime(2026, 10, 28, 14, 0);
const me = 'kim_haneul'; // 은하수자리 배치 → 인수인계에 은하수자리만
const nurse = 'park_soyeon'; // 수석간호사 → 전체 반
String rid(String name) => seed.residentByName(name).id;

final vList = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

class Harness {
  Harness(this.repo, this.container);
  final InMemoryRepository repo;
  final ProviderContainer container;
}

Future<Harness> pumpHandover(
  WidgetTester tester, {
  Dataset dataset = Dataset.demo,
  Size size = const Size(390, 844),
  String? user,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryRepository(dataset: dataset, clock: () => clock);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repoProvider.overrideWith((_) => repo),
      screenKindProvider.overrideWithValue('mobile'),
      if (user != null) currentUserProvider.overrideWith((_) => user),
    ],
    child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: HandoverScreen())),
  ));
  await tester.pumpAndSettle();
  return Harness(repo, ProviderScope.containerOf(tester.element(find.byType(HandoverScreen))));
}

final hList = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right);

double viewHeight(WidgetTester tester) => tester.view.physicalSize.height / tester.view.devicePixelRatio;
double viewWidth(WidgetTester tester) => tester.view.physicalSize.width / tester.view.devicePixelRatio;

/// [f]가 보이도록 내린다. 머리(56)는 목록 위에 겹쳐 있으므로 머리 아래로 오게 맞춘다.
Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: vList);
  await tester.pumpAndSettle();
  final top = tester.getRect(f.first).top;
  if (top < 120) {
    await tester.drag(vList, Offset(0, 160 - top));
    await tester.pumpAndSettle();
  }
}

Future<void> toTop(WidgetTester tester) async {
  await tester.drag(vList, const Offset(0, 8000));
  await tester.pumpAndSettle();
}

/// 토스트가 사라질 때까지 (타이머가 남지 않게).
Future<void> waitToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Finder caseCard(String name) => find.ancestor(of: find.text(name), matching: find.byType(UrgentVitalCard));

int? chipCount(WidgetTester tester, String label) => tester.widget<DsChip>(find.widgetWithText(DsChip, label)).count;

/// 필터 칩 누르기. 칩 줄은 가로로 밀리므로 화면 밖이면 먼저 민다.
Future<void> pickFilter(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(DsChip, label);
  final x = tester.getCenter(chip).dx;
  final w = viewWidth(tester);
  if (x > w - 24 || x < 24) {
    await tester.drag(hList, Offset(w / 2 - x, 0));
    await tester.pumpAndSettle();
  }
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  group('시연 DB', () {
    testWidgets('머리 · 복약 가이드 · 긴급 카드 없음 · 체온 글은 "평소보다 ±x°" + [재측정하기]만', (tester) async {
      final h = await pumpHandover(tester, user: nurse);
      expect(find.byType(MobileAppBar), findsOneWidget);
      expect(find.byType(ShiftSummaryCard), findsNothing, reason: '근무조 요약 타일은 없다');
      expect(find.byType(HoFilterBar), findsNothing, reason: '필터 칩은 없다');
      expect(find.byType(MedGuideTile), findsOneWidget);
      expect(find.byType(UrgentVitalCard), findsNothing, reason: '앱은 이상 · 긴급을 판정하지 않는다');
      expect(find.textContaining('급상승'), findsNothing);

      final post = h.repo.entries.firstWhere((e) => e.residentId == rid('박승민') && e.measurementId != null);
      final card = find.byKey(ValueKey('feed-${post.id}'));
      await reveal(tester, card);
      final m = h.repo.measurement(post.measurementId!);
      expect(find.descendant(of: card, matching: find.text(diffWords(h.repo.diffOf(m)))), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('재측정하기')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('확인했어요')), findsNothing);
    });

    testWidgets('복약 가이드 편집 창: 사진을 붙이면 커서 자리에 들어가고, 저장하면 블록 하나로 보인다', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clock);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          repoProvider.overrideWith((_) => repo),
          screenKindProvider.overrideWithValue('mobile'),
          currentUserProvider.overrideWith((_) => nurse),
          photoPickerProvider.overrideWithValue(({bool camera = false}) async => 'data:image/png;base64,AAAA'),
          photoUploadProvider.overrideWithValue((dataUrl) async => 'face:1'),
        ],
        child: MaterialApp(theme: buildTheme(), home: const MedGuideScreen()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('med-add-block')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('med-add-text')), findsNothing, reason: '글 · 사진 · PDF 고르는 메뉴는 없다');
      final field = find.byKey(const Key('med-block-text'));
      await tester.enterText(field, '아침 약\n저녁 약');
      // 커서를 첫 줄 끝에 두고 사진을 붙인다
      tester.widget<TextField>(field).controller!.selection = const TextSelection.collapsed(offset: 4);
      await tester.tap(find.byKey(const Key('med-attach-image')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2), reason: '글 칸이 둘로 나뉜다');
      await tester.tap(find.byKey(const Key('med-block-save')));
      await tester.pumpAndSettle();
      final blocks = repo.medGuideBlocks;
      expect([for (final b in blocks) b.type], [MedBlockType.text, MedBlockType.image, MedBlockType.text]);
      expect(blocks.first.text, '아침 약');
      expect(blocks.last.text, '저녁 약');
      expect(blocks[1].url, 'face:1');
      expect({for (final b in blocks) b.group}.length, 1, reason: '한 블록의 조각들');
      expect(blocks.first.group, isNotNull);
      expect(find.text('글 · 파일'), findsOneWidget, reason: '화면에는 블록 하나');

      // 저장한 모양 그대로 다시 읽는다
      final again = InMemoryRepository(snapshot: repo.toSnapshot());
      expect([for (final b in again.medGuideBlocks) b.group], [for (final b in blocks) b.group]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('복약 가이드: 생활 선생님은 보기만, 간호 선생님은 [블록 추가하기] → 바로 글 쓰는 창', (tester) async {
      final h = await pumpHandover(tester);
      await tester.tap(find.byType(MedGuideTile));
      await tester.pumpAndSettle();
      expect(find.byType(MedGuideScreen), findsOneWidget);
      expect(find.byKey(const Key('med-add-block')), findsNothing, reason: '생활 선생님');
      expect(find.text('복약 가이드는 간호 선생님과 관리자만 고칠 수 있어요.'), findsOneWidget);
      expect(() => h.repo.saveMedGuide('x', by: me), throwsStateError);

      h.container.read(currentUserProvider.notifier).state = nurse;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('med-add-block')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('med-block-text')), '아침 약은 식후 30분에 드려요.\n해열제는 간호 선생님께 먼저 물어봐 주세요.');
      await tester.tap(find.byKey(const Key('med-block-save')));
      await tester.pumpAndSettle();
      expect(h.repo.medGuide!.body, startsWith('아침 약은'));
      expect(h.repo.medGuide!.updatedBy, nurse);
      expect(find.textContaining('해열제는 간호 선생님께'), findsOneWidget);
      Navigator.of(tester.element(find.byType(MedGuideScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('아침 약은 식후 30분에 드려요.'), findsOneWidget, reason: '타일에 첫 줄');
      await tester.pump(const Duration(seconds: 3));
    });


    testWidgets('[재측정하기] → 퀵 체온 → 다시 재면 그 글이 새 값 · 새 시각으로 바뀐다', (tester) async {
      final h = await pumpHandover(tester, user: 'choi_minho'); // 고래자리 배치
      final post = h.repo.entries.firstWhere((e) => e.residentId == rid('박승민') && e.measurementId != null);
      final before = h.repo.entries.length;
      final card = find.byKey(ValueKey('feed-${post.id}'));
      await reveal(tester, card);
      await tester.tap(find.descendant(of: card, matching: find.text('재측정하기')));
      await tester.pumpAndSettle();
      final qt = h.container.read(quickTempProvider);
      expect(qt.open, isTrue);
      expect(qt.residentId, rid('박승민'));
      expect(qt.replaceEntryId, post.id);
      h.container.read(quickTempProvider.notifier).setValue(372);
      h.container.read(quickTempProvider.notifier).record();
      final after = h.repo.entry(post.id);
      expect(h.repo.entries.length, before, reason: '새 글이 아니라 그 글을 덮어쓴다');
      expect(h.repo.measurement(after.measurementId!).value, 372);
      expect(after.createdAt, clock);
      expect(h.repo.entries.first.id, post.id, reason: '새 시각이라 맨 위');
    });

    testWidgets('확인해 주세요: 같은 반 담당 선생님에게만 알림 숫자 · [확인했어요] + 노란 느낌표, 누르면 사라짐', (tester) async {
      final h = await pumpHandover(tester, size: const Size(390, 2400)); // 김하늘 (은하수자리 배치)
      // 은하수자리 담당: 담임 이수진 + 배치 김하늘
      expect(h.repo.teachersOf('milkyway'), containsAll(['lee_sujin', me]));
      final post = h.repo.addEntry(Entry(
          id: '', scope: EntryScope.resident, authorId: 'lee_sujin', kindLabel: '확인해 주세요', createdAt: clock,
          classId: 'milkyway', residentId: rid('이서준'), body: '오늘 밤 약 꼭 확인해 주세요', needsConfirm: true));
      await tester.pumpAndSettle();
      expect(h.repo.pendingConfirmsFor(me).map((e) => e.id), [post.id]);
      expect(h.repo.pendingConfirmsFor('lee_sujin'), isEmpty, reason: '쓴 사람은 아님');
      expect(h.repo.pendingConfirmsFor('park_jieun'), isEmpty, reason: '다른 반 선생님은 아님');
      expect(h.repo.badgeCount(me), greaterThanOrEqualTo(1));
      final card = find.ancestor(of: find.text('"오늘 밤 약 꼭 확인해 주세요"'), matching: find.byType(ObservationFeedCard));
      await toTop(tester);
      expect(find.descendant(of: card, matching: find.byKey(const Key('confirm-mark'))), findsOneWidget);
      await tester.tap(find.descendant(of: card, matching: find.byKey(const Key('confirm-button'))));
      await tester.pumpAndSettle();
      expect(h.repo.isConfirmed(post.id, me), isTrue);
      expect(find.descendant(of: card, matching: find.byKey(const Key('confirm-mark'))), findsNothing, reason: '한 번 누르면 느낌표가 사라진다');
      expect(find.descendant(of: card, matching: find.text('확인함')), findsOneWidget);
      expect(h.repo.pendingConfirmsFor(me), isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });


    testWidgets('할 일 [완료] (체온 할 일) → 그 별님으로 퀵 체온', (tester) async {
      final h = await pumpHandover(tester, user: nurse);
      final done = find.descendant(of: find.byType(TodoRow), matching: find.text('완료'));
      await reveal(tester, done);
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(h.container.read(quickTempProvider).open, isTrue);
      expect(h.container.read(quickTempProvider).residentId, rid('정현우'));
    });

    testWidgets('메모 할 일 [완료] → completeTask', (tester) async {
      final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clock);
      final e = repo.addEntry(Entry(
        id: '',
        scope: EntryScope.classScope,
        authorId: 'park_jieun',
        kindLabel: '반 공지',
        createdAt: clock.subtract(const Duration(minutes: 5)),
        classId: 'milkyway',
        body: '저녁 전에 이불 바꿔 주세요',
        task: const Task(id: '', label: '이불 바꾸기', kind: TaskKind.memo, dueAt: null),
      ));
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [repoProvider.overrideWith((_) => repo), screenKindProvider.overrideWithValue('mobile')],
        child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: HandoverScreen())),
      ));
      await tester.pumpAndSettle();
      final row = find.ancestor(of: find.text('저녁 전에 이불 바꿔 주세요'), matching: find.byType(TodoRow));
      expect(row, findsOneWidget);
      await tester.tap(find.descendant(of: row, matching: find.text('완료')));
      await tester.pump();
      expect(repo.entry(e.id).task!.done, isTrue);
      await waitToast(tester);
      expect(find.text('저녁 전에 이불 바꿔 주세요'), findsOneWidget, reason: '완료한 기록은 최신 기록으로 내려간다');
      expect(row, findsNothing);
    });

    testWidgets('관찰 기록: 좋아요 없음 · 이름 → 별님카드', (tester) async {
      final h = await pumpHandover(tester, user: nurse);
      final nari = h.repo.entries.firstWhere((e) => e.residentId == rid('한나리') && e.createdAt.day == clock.day);
      final card = find.ancestor(of: find.text('한나리'), matching: find.byType(ObservationFeedCard));
      await reveal(tester, card);
      expect(find.descendant(of: card, matching: find.byIcon(Icons.thumb_up_rounded)), findsNothing);

      await tester.tap(find.descendant(of: card, matching: find.text('한나리')));
      await tester.pumpAndSettle();
      expect(h.container.read(mobileTabProvider), 1);
      expect(h.container.read(residentCardTargetProvider), rid('한나리'));
      expect(h.repo.isRead(nari.id, nurse), isTrue);
    });

    testWidgets('내 글: 누르면 한 화면 · [수정] · [삭제] (다른 사람 글엔 ⋯ 없음)', (tester) async {
      final h = await pumpHandover(tester, user: nurse);
      final other = h.repo.entries.firstWhere((e) => e.residentId == rid('한나리') && e.createdAt.day == clock.day);
      expect(other.authorId, isNot(nurse));
      final otherCard = find.ancestor(of: find.textContaining(other.body!.substring(0, 10)), matching: find.byType(ObservationFeedCard));
      await reveal(tester, otherCard);
      expect(find.descendant(of: otherCard, matching: find.byKey(const Key('post-more'))), findsNothing, reason: '다른 사람 글');

      // 내가 쓴 글에는 ⋯ 가 있다
      final nari = h.repo.addEntry(Entry(
          id: '', scope: EntryScope.resident, authorId: nurse, kindLabel: '관찰 기록', createdAt: clock,
          classId: 'aquarius', residentId: rid('한나리'), body: '내가 쓴 관찰 기록'));
      await tester.pumpAndSettle();
      await toTop(tester);
      final card = find.ancestor(of: find.textContaining('내가 쓴 관찰 기록'), matching: find.byType(ObservationFeedCard));
      await reveal(tester, card);
      expect(find.descendant(of: card, matching: find.byKey(const Key('post-more'))), findsOneWidget);

      // 카드를 누르면 글 한 화면 → [수정]
      await tester.tap(find.descendant(of: card, matching: find.textContaining('내가 쓴 관찰 기록')));
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetailScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('detail-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('post-edit-body')), '고친 관찰 내용');
      await tester.tap(find.byKey(const Key('post-edit-save')));
      await tester.pumpAndSettle();
      expect(h.repo.entry(nari.id).body, '고친 관찰 내용');
      expect(find.text('고친 관찰 내용'), findsOneWidget);
      expect(find.textContaining('수정됨'), findsOneWidget);

      // [삭제] → 확인 → 목록으로 돌아오고 글이 사라진다 (저장소에는 숨김 표시로 남음)
      await tester.ensureVisible(find.byKey(const Key('detail-delete')));
      await tester.tap(find.byKey(const Key('detail-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('post-delete-confirm')));
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetailScreen), findsNothing);
      expect(h.repo.entry(nari.id).isDeleted, isTrue);
      expect(find.text('고친 관찰 내용'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('기록하기 → 별님 기록 저장 → 최신 기록 맨 위', (tester) async {
      final h = await pumpHandover(tester);
      final before = h.repo.entries.length;
      await tester.tap(find.text('기록하기'));
      await tester.pumpAndSettle();
      expect(find.byType(WriteSheet), findsOneWidget);

      // 대상을 안 고르면 저장되지 않는다
      await tester.enterText(find.byType(TextField), '오늘 산책을 즐겁게 했어요.');
      await tester.tap(find.text('저장하기'));
      await tester.pumpAndSettle();
      expect(find.text('어떤 별님의 기록인지 골라 주세요'), findsOneWidget);
      expect(h.repo.entries.length, before);

      await tester.tap(find.descendant(of: find.byType(WriteSheet), matching: find.text('김민준')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('저장하기'));
      await tester.pump();
      expect(h.repo.entries.length, before + 1);
      final saved = h.repo.entries.firstWhere((e) => e.body == '오늘 산책을 즐겁게 했어요.');
      expect(saved.scope, EntryScope.resident);
      expect(saved.residentId, rid('김민준'));
      expect(saved.authorId, me);
      await waitToast(tester);
      expect(find.byType(WriteSheet), findsNothing);

      final card = find.ancestor(of: find.text('"오늘 산책을 즐겁게 했어요."'), matching: find.byType(ObservationFeedCard));
      await reveal(tester, card);
      expect(card, findsOneWidget);
      // 최신 기록의 첫 카드
      final firstFeed = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('feed-')).first;
      expect(tester.widget(firstFeed).key, ValueKey('feed-${saved.id}'));
    });

    testWidgets('기록하기: [관찰 기록] · [확인해 주세요] · 어느 반 · 어떤 별님 · 내용만 (공지 · 빠른 문구 · 할 일 없음)', (tester) async {
      await pumpHandover(tester);
      await tester.tap(find.text('기록하기'));
      await tester.pumpAndSettle();
      final sheet = find.byType(WriteSheet);
      for (final t in ['관찰 기록', '확인해 주세요', '어느 반인가요?', '어떤 별님인가요?', '내용']) {
        expect(find.descendant(of: sheet, matching: find.text(t)), findsOneWidget, reason: t);
      }
      for (final t in ['무엇을 남길까요?', '반 공지', '전체 공지', '다 드심', '할 일로 넘기기']) {
        expect(find.descendant(of: sheet, matching: find.text(t)), findsNothing, reason: t);
      }
    });

    testWidgets('[확인해 주세요]로 쓰면: 글에 [확인했어요] · 같은 반 선생님 알림 숫자 → 알림 목록에서 [확인했어요]', (tester) async {
      final h = await pumpHandover(tester, size: const Size(390, 2400)); // 김하늘 (은하수자리)
      await tester.tap(find.text('기록하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('write-kind-확인해 주세요')));
      await tester.tap(find.descendant(of: find.byType(WriteSheet), matching: find.text('이서준')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('write-body')), '저녁 약 드셨는지 확인해 주세요');
      await tester.tap(find.byKey(const Key('write-save')));
      await tester.pump();
      final post = h.repo.entries.firstWhere((e) => e.body == '저녁 약 드셨는지 확인해 주세요');
      expect(post.needsConfirm, isTrue);
      expect(post.kindLabel, '확인해 주세요');
      await waitToast(tester);
      await toTop(tester);
      // 쓴 사람: [확인했어요] 대신 아직 확인 안 한 사람 이름, 느낌표 없음
      expect(find.descendant(of: find.ancestor(of: find.text('"저녁 약 드셨는지 확인해 주세요"'), matching: find.byType(ObservationFeedCard)), matching: find.text('이수진 확인 전')), findsOneWidget);
      final card = find.ancestor(of: find.text('"저녁 약 드셨는지 확인해 주세요"'), matching: find.byType(ObservationFeedCard));
      expect(find.descendant(of: card, matching: find.byKey(const Key('confirm-button'))), findsNothing, reason: '내가 올린 글에는 버튼이 없다');
      expect(find.descendant(of: card, matching: find.byKey(const Key('confirm-mark'))), findsNothing);
      expect(h.repo.badgeCount(me), 0);

      // 같은 반 담임 이수진: 알림 숫자 1 · 글에 노란 느낌표 · 알림 목록에서 [확인했어요]
      h.container.read(currentUserProvider.notifier).state = 'lee_sujin';
      await tester.pumpAndSettle();
      expect(h.repo.badgeCount('lee_sujin'), 1);
      expect(find.descendant(of: card, matching: find.byKey(const Key('confirm-mark'))), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('notice-badge')), matching: find.text('1')), findsOneWidget);
      await tester.tap(find.byTooltip('알림'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('notice-confirm-${post.id}')));
      await tester.pumpAndSettle();
      expect(h.repo.isConfirmed(post.id, 'lee_sujin'), isTrue);
      expect(h.repo.badgeCount('lee_sujin'), 0);
    });

  });


  group('작은 폰 360×640', () {
    testWidgets('목록 · 시트가 넘치지 않는다', (tester) async {
      await pumpHandover(tester, size: const Size(360, 640));
      // 끝까지 내리며 모든 카드를 그린다
      for (var i = 0; i < 12; i++) {
        await tester.drag(vList, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      expect(find.byType(ObservationFeedCard), findsWidgets);
      await tester.drag(vList, const Offset(0, 6000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('기록하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('write-kind-확인해 주세요')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

  });

  testWidgets('최신 기록은 오늘 하루치만, 맨 아래 [○월 ○일 기록 보기]로 하루씩 더 · 날짜 제목으로 접고 펴기', (tester) async {
    final h = await pumpHandover(tester, user: nurse, size: const Size(390, 20000));
    final today = DateTime(clock.year, clock.month, clock.day);
    DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
    final all = HandoverData(h.repo, nurse, clock).history;
    final older = all.where((e) => e.createdAt.isBefore(today)).toList();
    expect(older, isNotEmpty, reason: '시연 DB에 어제 기록이 있다');
    bool shownCard(Entry e) => find.byKey(ValueKey('feed-${e.id}')).evaluate().isNotEmpty;
    expect(older.any(shownCard), isFalse, reason: '처음엔 오늘 기록만');
    expect(all.where((e) => !e.createdAt.isBefore(today)).every(shownCard), isTrue);

    // 단추 글자는 다음에 열 날짜 (기록이 있는 가장 가까운 지난 날).
    final days = older.map((e) => dayOf(e.createdAt)).toSet().toList()..sort((a, b) => b.compareTo(a));
    for (final (i, day) in days.take(2).indexed) {
      final label = '${day.month}월 ${day.day}일';
      expect(find.text('$label 기록 보기'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('feed-more')));
      await tester.tap(find.byKey(const Key('feed-more')));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget, reason: '지난 날 기록 앞에 날짜 제목');
      expect(older.where((e) => !e.createdAt.isBefore(day)).every(shownCard), isTrue, reason: '${i + 1}번 누르면 그 날까지');
      expect(older.where((e) => e.createdAt.isBefore(day)).any(shownCard), isFalse);
    }
    // ── 접고 펴기 (지금 오늘 + days[0] + days[1] 이 열려 있다)
    Finder head(DateTime day) => find.byKey(Key('day-${day.year}-${day.month}-${day.day}'));
    Future<void> tapHead(DateTime day) async {
      await tester.ensureVisible(head(day));
      await tester.tap(head(day));
      await tester.pumpAndSettle();
    }

    List<Entry> on(DateTime day) => all.where((e) => dayOf(e.createdAt) == day).toList();
    String more(DateTime day) => '${day.month}월 ${day.day}일 기록 보기';

    // 중간 날을 접으면 제목 줄은 남고 기록만 숨는다. 다시 누르면 펴진다.
    await tapHead(days[0]);
    expect(head(days[0]), findsOneWidget);
    expect(on(days[0]).any(shownCard), isFalse);
    expect(on(days[1]).every(shownCard), isTrue);
    await tapHead(days[0]);
    expect(on(days[0]).every(shownCard), isTrue);

    // 맨 아래 날을 접으면 목록에서 빠지고 맨 아래 단추가 그 날짜로 바뀐다.
    await tapHead(days[1]);
    expect(head(days[1]), findsNothing);
    expect(find.text(more(days[1])), findsOneWidget);
    expect(on(days[0]).every(shownCard), isTrue);

    // 접어 둔 날이 맨 아래가 되면 같이 빠진다: days[1] 을 다시 열고 days[0] 접기 → days[1] 접기.
    await tester.tap(find.byKey(const Key('feed-more')));
    await tester.pumpAndSettle();
    await tapHead(days[0]);
    await tapHead(days[1]);
    expect(head(days[0]), findsNothing);
    expect(find.text(more(days[0])), findsOneWidget);

    // 오늘은 접혀도 목록에 남는다.
    await tapHead(today);
    expect(head(today), findsOneWidget);
    expect(all.any(shownCard), isFalse);
    expect(find.text(more(days[0])), findsOneWidget);
    await tapHead(today);
    expect(all.where((e) => !e.createdAt.isBefore(today)).every(shownCard), isTrue);

    // 끝까지 열면 단추가 없어진다.
    for (var i = 0; i < days.length; i++) {
      await tester.ensureVisible(find.byKey(const Key('feed-more')));
      await tester.tap(find.byKey(const Key('feed-more')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('feed-more')), findsNothing);
    expect(all.every(shownCard), isTrue);
  });

  testWidgets('이름 옆 동그란 프로필 사진: 사진이 있으면 사진, 없으면 이름 두 글자', (tester) async {
    final h = await pumpHandover(tester, user: nurse, size: const Size(390, 6000));
    final seojun = rid('이서준');
    final withPhoto = find.byWidgetPredicate((w) => w is ResidentCircle && w.url == h.repo.profilePhotoOf(seojun)!.url);
    expect(withPhoto, findsWidgets, reason: '이서준 체온 글');
    expect(find.byWidgetPredicate((w) => w is ResidentCircle && w.url == null && w.label == '승민'), findsWidgets,
        reason: '박승민은 사진이 없어 이름 두 글자');
  });

  testWidgets('내 담당 반만: 김하늘(은하수자리)은 은하수자리 기록 + 전체 공지만', (tester) async {
    final h = await pumpHandover(tester, size: const Size(390, 6000));
    expect(find.text('이서준'), findsWidgets);
    expect(find.text('박승민'), findsNothing, reason: '고래자리');
    expect(find.text('한나리'), findsNothing, reason: '물병자리');
    expect(find.text('정현우'), findsNothing, reason: '양자리');
    expect(find.text('오늘 10:00 목욕실 온수 보일러 점검 안내'), findsOneWidget, reason: '전체 공지는 모두에게');
    expect(h.repo.myClasses(me), {'milkyway'});
  });
}

// 공통 틀: 모바일 탭 · 퀵 체온 · 프로필 메뉴, PC 레일 이동 · 의사 모드.
import 'package:byeoljari_note/app.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/features/handover/handover_screen.dart';
import 'package:byeoljari_note/features/pc/pc_admin_pages.dart';
import 'package:byeoljari_note/features/pc/pc_doctor_page.dart';
import 'package:byeoljari_note/features/pc/pc_shell.dart';
import 'package:byeoljari_note/features/quick_temp/quick_temp_controller.dart';
import 'package:byeoljari_note/features/resident_card/resident_card_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final clockAt = DateTime(2026, 10, 28, 14, 0);

Future<ProviderContainer> pump(WidgetTester tester,
    {required bool pc, Dataset dataset = Dataset.demo, bool withLogout = false, void Function(InMemoryRepository)? setup}) async {
  tester.view.physicalSize = pc ? const Size(1440, 1000) : const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryRepository(dataset: dataset, clock: () => clockAt);
  setup?.call(repo);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repoProvider.overrideWith((_) => repo),
      screenKindProvider.overrideWithValue(pc ? 'pc' : 'mobile'),
      if (withLogout) logoutProvider.overrideWithValue(() async {}),
    ],
    child: ByeoljariApp(pc: pc),
  ));
  await tester.pump(const Duration(milliseconds: 500));
  return ProviderScope.containerOf(tester.element(find.byType(pc ? PcShell : AppShell)));
}

void main() {
  testWidgets('모바일: 인수인계 → 별님카드 탭, 가운데 버튼은 퀵 체온 열고 닫기', (tester) async {
    final c = await pump(tester, pc: false);
    expect(c.read(currentUserProvider), 'kim_haneul');
    expect(find.byType(HandoverScreen), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('별님카드'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(mobileTabProvider), 1);
    expect(find.byType(ResidentCardScreen), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('퀵 체온'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(quickTempProvider).open, isTrue);
    await tester.tap(find.bySemanticsLabel('퀵 체온 닫기'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(quickTempProvider).open, isFalse);
  });

  testWidgets('모바일 뒤로가기: 체온 측정 닫기 → 지나온 탭 · 별님 차례로 → 맨 처음 탭에서 멈춤 (앱 밖으로 안 나감)', (tester) async {
    final c = await pump(tester, pc: false);
    final repo = c.read(repoProvider);
    final a = repo.residents.first.id;
    final b = repo.residents[1].id;
    Future<void> back() async {
      final handled = await tester.binding.handlePopRoute();
      expect(handled, isTrue, reason: '앱이 처리한다 → 홈 화면 · 이전 사이트로 나가지 않음');
      await tester.pump(const Duration(milliseconds: 500));
    }

    // 인수인계 → 별님카드(a) → 별님카드(b) → 인수인계 탭 → 체온 측정 열기
    await tester.tap(find.bySemanticsLabel('별님카드'));
    await tester.pump(const Duration(milliseconds: 500));
    c.read(residentCardTargetProvider.notifier).show(a);
    final ref = tester.state<ConsumerState>(find.byType(AppShell)).ref;
    goResidentCard(ref, b);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.bySemanticsLabel('인수인계'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.bySemanticsLabel('퀵 체온'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(quickTempProvider).open, isTrue);

    await back();
    expect(c.read(quickTempProvider).open, isFalse, reason: '먼저 체온 측정을 닫는다');
    expect(c.read(mobileTabProvider), 0);
    await back();
    expect(c.read(mobileTabProvider), 1);
    expect(c.read(residentCardTargetProvider), b);
    await back();
    expect(c.read(mobileTabProvider), 1);
    expect(c.read(residentCardTargetProvider), a);
    await back();
    expect(c.read(mobileTabProvider), 0, reason: '처음 자리 인수인계');
    await back();
    await back();
    expect(c.read(mobileTabProvider), 0, reason: '아무리 눌러도 처음 탭에서 멈춘다');
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('모바일: 프로필 메뉴에서 사용자 바꾸기 · 로그아웃 버튼', (tester) async {
    final c = await pump(tester, pc: false, withLogout: true);
    await tester.tap(find.byTooltip('프로필'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('시연 DB · 가상 자료'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(find.text('시연 자료 처음 상태로'), findsOneWidget);
    await tester.ensureVisible(find.text('박지은 선생님'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('박지은 선생님'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.read(currentUserProvider), 'park_jieun');
  });

  testWidgets('사용해 보기 계정: 내 이름이 "1조 선생님", 처음 상태로 버튼은 꺼짐', (tester) async {
    final c = await pump(tester, pc: false, setup: (repo) {
      repo.resetLocked = true;
      repo.overrideStaffName(repo.defaultUser('mobile'), '1조');
    });
    final repo = c.read(repoProvider);
    final before = repo.toSnapshot();
    await tester.tap(find.byTooltip('프로필'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('1조 선생님'), findsWidgets);
    expect(find.text('사용해 보기 계정에서는 처음 상태로 돌릴 수 없어요.'), findsOneWidget);
    await tester.tap(find.text('시연 자료 처음 상태로'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('시연 자료를 처음 상태로 돌릴까요?'), findsNothing);
    await repo.resetDataset();
    expect(repo.toSnapshot(), before);
  });


  testWidgets('PC(/pc)는 관리자 페이지만: 별님 관리 · 선생님 관리 · 관리 기록, 의사로 바꾸면 협진 포털', (tester) async {
    final c = await pump(tester, pc: true);
    expect(c.read(currentUserProvider), 'park_soyeon');
    expect(find.byType(PcResidentsPage), findsOneWidget);
    expect(find.byTooltip('전체 현황판'), findsNothing, reason: '예전 화면은 없다');
    expect(find.byTooltip('의료 호출함'), findsNothing);

    await tester.tap(find.byTooltip('선생님 관리 · 가입 승인'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PcTeachersPage), findsOneWidget);

    await tester.tap(find.byTooltip('관리 기록'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PcLogsPage), findsOneWidget);

    c.read(currentUserProvider.notifier).state = 'kang_dahye';
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PcDoctorPage), findsOneWidget);
    expect(find.byTooltip('의료진 협진 포털'), findsOneWidget);
    expect(find.byTooltip('별님 관리'), findsNothing);
  });

  test('주소 → 화면 종류: /pc 관리자 페이지, 그 밖 모바일 (의료진 /doctor 는 없앴다)', () {
    expect(screenKindOf('/doctor'), 'mobile');
    expect(screenKindOf('/pc'), 'pc');
    expect(screenKindOf('/pc/'), 'pc');
    expect(screenKindOf('/'), 'mobile');
    expect(screenKindOf('/login'), 'mobile');
    expect(screenKindOf('/pcx'), 'mobile');
  });

}

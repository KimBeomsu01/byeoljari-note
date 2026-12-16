// 비밀번호 바꾸기: 프로필(내 비밀번호) · 관리자 페이지(선생님 비밀번호 다시 정하기).
import 'package:byeoljari_note/app.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/features/pc/pc_admin_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final clockAt = DateTime(2026, 10, 28, 14, 0);

class Calls {
  final changed = <(String, String)>[];
  final reset = <(String, String)>[];
  String? answer;
}

MemberApi fakeApi(Calls calls, List<Map<String, dynamic>> users) => MemberApi(
      list: () async => users,
      update: (id, {status, admin}) async => users.firstWhere((u) => u['id'] == id),
      setPassword: (id, password) async {
        calls.reset.add((id, password));
        return calls.answer;
      },
      changeMyPassword: (current, next) async {
        calls.changed.add((current, next));
        return calls.answer;
      },
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('프로필: 지금 비밀번호 · 새 비밀번호 두 번 → 바꾸기. 짧거나 서로 다르면 보내지 않는다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clockAt)..memberMode = true;
    final calls = Calls();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repoProvider.overrideWith((_) => repo),
        screenKindProvider.overrideWithValue('mobile'),
        currentUserProvider.overrideWith((_) => 'kim_haneul'),
        memberApiProvider.overrideWithValue(fakeApi(calls, const [])),
      ],
      child: const ByeoljariApp(),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('프로필'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();

    Future<void> fill(String current, String next, String next2) async {
      await tester.enterText(find.byKey(const Key('pw-current')), current);
      await tester.enterText(find.byKey(const Key('pw-next')), next);
      await tester.enterText(find.byKey(const Key('pw-next2')), next2);
      await tester.tap(find.byKey(const Key('pw-submit')));
      await tester.pumpAndSettle();
    }

    await fill('old-password', 'short', 'short');
    expect(find.text('새 비밀번호는 8자 이상으로 적어 주세요.'), findsOneWidget);
    await fill('old-password', 'new-password-1', 'new-password-2');
    expect(find.text('새 비밀번호 두 칸이 서로 달라요.'), findsOneWidget);
    expect(calls.changed, isEmpty);

    // 서버가 거절하면 그 안내를 보여 주고 창은 그대로
    calls.answer = '지금 비밀번호가 맞지 않아요.';
    await fill('wrong', 'new-password-1', 'new-password-1');
    expect(find.text('지금 비밀번호가 맞지 않아요.'), findsOneWidget);

    calls.answer = null;
    await fill('old-password', 'new-password-1', 'new-password-1');
    expect(calls.changed.last, ('old-password', 'new-password-1'));
    expect(find.byKey(const Key('pw-submit')), findsNothing);
    expect(find.text('비밀번호를 바꿨어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('프로필: 첫 관리자(admin)도 비밀번호 바꾸기가 있다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clockAt)..memberMode = true;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repoProvider.overrideWith((_) => repo),
        screenKindProvider.overrideWithValue('mobile'),
        currentUserProvider.overrideWith((_) => 'admin'),
        memberApiProvider.overrideWithValue(fakeApi(Calls(), const [])),
      ],
      child: const ByeoljariApp(),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('프로필'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('change-password')), findsOneWidget);
  });

  testWidgets('관리자 페이지 › 선생님 관리: [비밀번호]로 선생님 비밀번호를 다시 정한다 (admin 줄에는 admin 본인의 비밀번호 · 담당 반 버튼이 있다)', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clockAt)..memberMode = true;
    final calls = Calls();
    Map<String, dynamic> user(String id, String name, bool admin) =>
        {'id': id, 'name': name, 'status': 'approved', 'admin': admin, 'classIds': const <String>[], 'createdAt': clockAt.toIso8601String()};
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repoProvider.overrideWith((_) => repo),
        screenKindProvider.overrideWithValue('pc'),
        currentUserProvider.overrideWith((_) => 'admin'),
        memberApiProvider.overrideWithValue(fakeApi(calls, [user('admin', '관리자', true), user('teacher1', '김선생', false)])),
      ],
      child: const MaterialApp(home: Scaffold(body: PcTeachersPage())),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('password-admin')), findsOneWidget);
    expect(find.byKey(const ValueKey('classes-admin')), findsOneWidget);
    expect(find.byKey(const ValueKey('archive-admin')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('password-teacher1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pw-current')), findsNothing, reason: '관리자는 지금 비밀번호를 몰라도 된다');
    await tester.enterText(find.byKey(const Key('pw-next')), 'brand-new-1');
    await tester.enterText(find.byKey(const Key('pw-next2')), 'brand-new-1');
    await tester.tap(find.byKey(const Key('pw-submit')));
    await tester.pumpAndSettle();
    expect(calls.reset, [('teacher1', 'brand-new-1')]);
    await tester.pump(const Duration(seconds: 4));
  });
}

// 글자 크기 단계 ([가가가] 단추): 기본 → 크게 → 더 크게 → 기본. 어느 단계에서도 화면이 넘치지 않는다.
import 'package:byeoljari_note/app.dart';
import 'package:byeoljari_note/core/font_scale.dart';
import 'package:byeoljari_note/core/providers.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final clockAt = DateTime(2026, 10, 28, 14, 0);

Future<ProviderContainer> pump(WidgetTester tester, {Size size = const Size(360, 780), String user = 'park_soyeon'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryRepository(dataset: Dataset.demo, clock: () => clockAt);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repoProvider.overrideWith((_) => repo),
      screenKindProvider.overrideWithValue('mobile'),
      currentUserProvider.overrideWith((_) => user),
    ],
    child: const ByeoljariApp(),
  ));
  await tester.pump(const Duration(milliseconds: 500));
  return ProviderScope.containerOf(tester.element(find.byType(AppShell)));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('표: 본문 · 본문 중간은 단계마다 +4, 작은 글자는 +2, 퀵 체온 큰 숫자는 그대로', () {
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.body, s)], [14, 18, 22]);
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.bodyMd, s)], [15, 19, 23]);
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.micro, s)], [11, 13, 15]);
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.caption, s)], [12, 14, 16]);
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.headline, s)], [24, 27, 30]);
    expect([for (final s in [0, 1, 2]) fontSizeAt(T.display, s)], [64, 64, 64]);
    // 모든 크기는 단계마다 1 이상 커진다 (큰 숫자만 빼고), 순서는 뒤집히지 않는다.
    const sizes = [T.micro, T.caption, T.label, T.body, T.bodyMd, T.bodyLg, T.heading, T.title, T.headline, T.number];
    for (final s in [1, 2]) {
      for (final v in sizes) {
        expect(fontSizeAt(v, s) - fontSizeAt(v, s - 1), greaterThanOrEqualTo(1));
      }
      for (var i = 1; i < sizes.length; i++) {
        expect(fontSizeAt(sizes[i], s), greaterThan(fontSizeAt(sizes[i - 1], s)));
      }
    }
  });

  testWidgets('[가가가] 단추: 기본 → 크게 → 더 크게 → 기본, 기기에 기억', (tester) async {
    final c = await pump(tester);
    double sizeOf(String text) => tester.getSize(find.text(text).first).height;
    final base = sizeOf('최신 기록');
    expect(c.read(fontStepProvider), 0);
    await tester.tap(find.byKey(const Key('font-step')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.read(fontStepProvider), 1);
    expect(sizeOf('최신 기록'), greaterThan(base));
    final big = sizeOf('최신 기록');
    await tester.tap(find.byKey(const Key('font-step')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.read(fontStepProvider), 2);
    expect(sizeOf('최신 기록'), greaterThan(big));
    expect((await SharedPreferences.getInstance()).getInt('font_step'), 2);
    // 머리 글자는 그대로 (단추와 한 줄이라 자리가 없다).
    expect(tester.getSize(find.text('별자리노트')).height, T.title * 1.5);
    await tester.tap(find.byKey(const Key('font-step')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.read(fontStepProvider), 0);
    expect(sizeOf('최신 기록'), base);
  });

  for (final width in [360.0, 390.0]) {
    for (final step in [0, 1, 2]) {
      testWidgets('넘침 없음: 폭 ${width.toInt()} · ${fontStepNames[step]}', (tester) async {
        final overflows = <String>{};
        final old = FlutterError.onError;
        FlutterError.onError = (d) {
          final text = d.toString();
          if (!text.contains('overflowed')) return old?.call(d);
          final where = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(text)?.group(0) ?? '?';
          final how = RegExp(r'overflowed by [\d.]+ pixels on the \w+').firstMatch(text)?.group(0) ?? '';
          overflows.add('$where  $how');
        };
        addTearDown(() => FlutterError.onError = old);

        final c = await pump(tester, size: Size(width, 780));
        for (var i = 0; i < step; i++) {
          c.read(fontStepProvider.notifier).next();
        }
        Future<void> settle() => tester.pump(const Duration(milliseconds: 600));
        await settle();
        Future<void> scrollAll() async {
          for (var i = 0; i < 12; i++) {
            await tester.drag(find.byType(Scrollable).last, const Offset(0, -500), warnIfMissed: false);
            await settle();
          }
        }

        // 인수인계: 지난 날 두 번 열고 끝까지
        for (var i = 0; i < 2; i++) {
          final more = find.byKey(const Key('feed-more'));
          if (more.evaluate().isEmpty) break;
          await tester.ensureVisible(more);
          await tester.tap(more, warnIfMissed: false);
          await settle();
        }
        await scrollAll();
        // 글 상세
        final card = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('feed-'));
        if (card.evaluate().isNotEmpty) {
          await tester.tap(card.first, warnIfMissed: false);
          await settle();
          await tester.binding.handlePopRoute();
          await settle();
        }
        // 기록하기 창
        if (find.text('기록하기').evaluate().isNotEmpty) {
          await tester.tap(find.text('기록하기').first, warnIfMissed: false);
          await settle();
          await tester.binding.handlePopRoute();
          await settle();
        }
        // 알림 · 프로필
        for (final tip in ['알림', '프로필']) {
          await tester.tap(find.byTooltip(tip), warnIfMissed: false);
          await settle();
          await tester.binding.handlePopRoute();
          await settle();
        }
        // 퀵 체온
        await tester.tap(find.bySemanticsLabel('퀵 체온'), warnIfMissed: false);
        await settle();
        await tester.tap(find.bySemanticsLabel('퀵 체온 닫기'), warnIfMissed: false);
        await settle();
        // 별님카드
        await tester.tap(find.bySemanticsLabel('별님카드'), warnIfMissed: false);
        await settle();
        await scrollAll();

        FlutterError.onError = old;
        expect(overflows, isEmpty, reason: overflows.join('\n'));
      });
    }
  }
}

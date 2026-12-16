// 공통 틀. 모바일 = 인수인계 · 가운데 퀵 체온 · 별님카드 (Claude Design TabBar 3-tab-center-fab).
// PC(/pc 주소) = 왼쪽 레일 + 머리 (features/pc/pc_shell.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/class_guard.dart';
import 'core/ds.dart';
import 'core/font_scale.dart';
import 'core/password_dialog.dart';
import 'core/viewport.dart';
import 'core/models.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'features/alert_case/notice_center.dart';
import 'features/handover/handover_screen.dart';
import 'features/pc/pc_shell.dart';
import 'features/quick_temp/quick_temp_controller.dart';
import 'features/quick_temp/quick_temp_screen.dart';
import 'features/resident_card/resident_card_screen.dart';

/// 로그아웃 (서버 연결 화면에서 덮어쓴다). 없으면 메뉴에 안 보인다.
final logoutProvider = Provider<Future<void> Function()?>((ref) => null);

/// 화면에 보여 주는 버전 (프로필). pubspec.yaml 의 version, web/m/js/core.js 의 APP_VERSION 과 같이 올린다.
const appVersion = '2.00';

class ByeoljariApp extends ConsumerWidget {
  const ByeoljariApp({super.key, this.pc = false, this.fontFamilyForScreenshots});

  /// PC 화면(/pc 오피스 웹)으로 들어왔는가.
  final bool pc;

  /// 스크린샷 테스트에서 한글 글꼴을 지정할 때만 쓴다.
  final String? fontFamilyForScreenshots;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: switch (ref.watch(screenKindProvider)) {
      'pc' => '별자리노트 · 오피스 웹',
      _ => '별자리노트',
    },
    debugShowCheckedModeBanner: false,
    theme: buildTheme(fontFamily: fontFamilyForScreenshots),
    locale: const Locale('ko'),
    supportedLocales: const [Locale('ko')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    scrollBehavior: const AppScrollBehavior(),
    builder: (context, child) {
      if (pc) return child!;
      // 모바일 화면 폭(최대 440)으로 가운데에 보여준다. 글자 크기 단계([가가가] 단추)도 여기서 건다.
      return FontScaleScope(
        child: ColoredBox(
          color: Ds.bg,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Ds.screenMax),
              child: child,
            ),
          ),
        ),
      );
    },
    home: pc ? const PcShell() : const NoticeBannerHost(child: AppShell()),
  );
}

/// 지금 고른 모바일 탭 (0 인수인계 · 1 별님카드). 다른 화면에서 별님카드로 보낼 때 쓴다.
final mobileTabProvider = NotifierProvider<MobileTab, int>(MobileTab.new);

class MobileTab extends Notifier<int> {
  @override
  int build() => 0;
  void go(int i) => state = i;
}

/// 별님카드 탭에서 보여줄 별님 (다른 화면에서 이름을 누르면 바뀐다).
final residentCardTargetProvider = NotifierProvider<ResidentCardTarget, String?>(ResidentCardTarget.new);

class ResidentCardTarget extends Notifier<String?> {
  @override
  String? build() => null;
  void show(String residentId) => state = residentId;
}

/// 모바일에서 지나온 자리 (탭 + 별님카드 별님). 뒤로가기를 누르면 같은 순서로 되돌아간다.
typedef ShellSpot = ({int tab, String? resident});

final shellHistoryProvider = NotifierProvider<ShellHistory, List<ShellSpot>>(ShellHistory.new);

class ShellHistory extends Notifier<List<ShellSpot>> {
  static const _max = 30;

  @override
  List<ShellSpot> build() => const [];

  void push(ShellSpot s) {
    if (state.isNotEmpty && state.last == s) return;
    final next = [...state, s];
    state = next.length > _max ? next.sublist(next.length - _max) : next;
  }

  ShellSpot? pop() {
    if (state.isEmpty) return null;
    final last = state.last;
    state = state.sublist(0, state.length - 1);
    return last;
  }
}

/// 지금 자리를 기억한다 (다른 탭 · 다른 별님으로 옮기기 전에).
void _remember(WidgetRef ref) => ref
    .read(shellHistoryProvider.notifier)
    .push((tab: ref.read(mobileTabProvider), resident: ref.read(residentCardTargetProvider)));

/// 다른 화면에서 별님카드 탭으로 이동.
void goResidentCard(WidgetRef ref, String residentId) {
  ref.read(quickTempProvider.notifier).close();
  if (ref.read(mobileTabProvider) != 1 || ref.read(residentCardTargetProvider) != residentId) _remember(ref);
  ref.read(residentCardTargetProvider.notifier).show(residentId);
  ref.read(mobileTabProvider.notifier).go(1);
}

/// 탭 바꾸기 (지나온 자리를 기억한다).
void goTab(WidgetRef ref, int tab) {
  ref.read(quickTempProvider.notifier).close();
  if (ref.read(mobileTabProvider) == tab) return;
  _remember(ref);
  ref.read(mobileTabProvider.notifier).go(tab);
}

/// 뒤로가기 (안드로이드 뒤로 버튼 · 브라우저 뒤로 · 아이폰 밀어서 뒤로).
/// 체온 측정 닫기 → 지나온 탭 · 별님으로 차례로 → 맨 처음 자리(인수인계 또는 별님카드)에서는 멈춘다.
/// 앱 밖(홈 화면 · 이전 사이트)으로는 나가지 않는다.
void goBack(WidgetRef ref) {
  if (ref.read(quickTempProvider).open) {
    ref.read(quickTempProvider.notifier).close();
    return;
  }
  final prev = ref.read(shellHistoryProvider.notifier).pop();
  if (prev == null) return;
  if (prev.resident != null) ref.read(residentCardTargetProvider.notifier).show(prev.resident!);
  ref.read(mobileTabProvider.notifier).go(prev.tab);
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with SingleTickerProviderStateMixin {
  /// 탭이 바뀔 때 새 탭이 살짝 밀려 들어오며 나타난다.
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  int _dir = 1;

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final qtOpen = ref.watch(quickTempProvider.select((s) => s.open));
    final tab = ref.watch(mobileTabProvider);
    ref.listen<int>(mobileTabProvider, (prev, next) {
      if (prev == null || prev == next) return;
      _dir = next > prev ? 1 : -1;
      if (!MediaQuery.disableAnimationsOf(context)) _enter.forward(from: 0);
    });

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goBack(ref);
      },
      child: Scaffold(
      backgroundColor: Ds.bg,
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _enter,
            builder: (context, child) {
              final t = Curves.easeOutCubic.transform(_enter.value);
              return Opacity(
                opacity: 0.5 + 0.5 * t,
                child: Transform.translate(offset: Offset((1 - t) * 24 * _dir, 0), child: child),
              );
            },
            child: IndexedStack(index: tab, children: const [HandoverScreen(), ResidentCardScreen()]),
          ),
          // 퀵 체온: 가운데 버튼에서 펼쳐지는 전체 화면 레이어 (팝업)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !qtOpen,
              child: AnimatedScale(
                scale: qtOpen ? 1 : 0.2,
                alignment: Alignment.bottomCenter,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: qtOpen ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const QuickTempScreen(),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _TabBar(
        tab: tab,
        qtOpen: qtOpen,
        onTab: (i) {
          HapticFeedback.selectionClick();
          goTab(ref, i);
        },
        onQuick: () {
          HapticFeedback.lightImpact();
          // 담당 반이 없으면 체온을 잴 수 없다 (열려 있는 것을 닫는 것은 된다).
          if (!ref.read(quickTempProvider).open && blockedWithoutClass(context, ref)) return;
          ref.read(quickTempProvider.notifier).toggle();
        },
      ),
      ),
    );
  }
}

/// 화면 아래를 가리는 것(안드로이드 뒤로가기 막대 · 아이폰 홈 막대 · 모바일 브라우저 도구 막대)의 높이.
/// 탭은 항상 그 위에 놓인다. 브라우저 막대가 나왔다 들어가면 [webBottomInset]이 바뀌고 탭이 부드럽게 따라 움직인다.
double systemBottomInset(BuildContext context) {
  final view = View.of(context);
  final raw = view.viewPadding.bottom / view.devicePixelRatio;
  return math.max(MediaQuery.viewPaddingOf(context).bottom, raw);
}

/// TabBar (3-tab-center-fab / 3-tab-center-close). 높이 64, 가운데 violet 동그라미가 20 떠 있다.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.qtOpen, required this.onTab, required this.onQuick});
  final int tab;
  final bool qtOpen;
  final ValueChanged<int> onTab;
  final VoidCallback onQuick;

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData on, IconData off, String label) {
      final selected = !qtOpen && tab == i;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => onTab(i),
            radius: 36,
            child: SizedBox(
              height: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(selected ? on : off, size: 24, color: selected ? Ds.gray900 : Ds.gray500),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: T.micro,
                      height: 1.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Ds.gray900 : Ds.gray500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF),
        boxShadow: [BoxShadow(color: Color(0x0D000000), offset: Offset(0, -1))],
      ),
      child: ValueListenableBuilder<double>(
        valueListenable: webBottomInset,
        builder: (context, web, child) => AnimatedPadding(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(bottom: math.max(systemBottomInset(context), web)),
          child: child,
        ),
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                item(0, Icons.assignment, Icons.assignment_outlined, '인수인계'),
                Expanded(
                  child: Center(
                    child: Transform.translate(
                      offset: const Offset(0, -20),
                      child: Semantics(
                        button: true,
                        label: qtOpen ? '퀵 체온 닫기' : '퀵 체온',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: onQuick,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: qtOpen ? Ds.gray900 : Ds.violet500,
                              shape: BoxShape.circle,
                              boxShadow: [
                                const BoxShadow(color: Colors.white, spreadRadius: 4),
                                BoxShadow(
                                  color: (qtOpen ? Ds.gray900 : Ds.violet500).withValues(alpha: 0.36),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              qtOpen ? Icons.close_rounded : Icons.thermostat_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                item(1, Icons.badge, Icons.badge_outlined, '별님카드'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 머리 오른쪽 "프로필" 버튼이 여는 메뉴: 지금 사용자 · 사용자 바꾸기 · 자료 처음으로 · 로그아웃.
Future<void> showProfileSheet(BuildContext context, WidgetRef ref) {
  // 시트를 닫은 뒤에 띄우는 창(비밀번호 바꾸기)은 시트 밖의 이 화면에 띄운다.
  final host = context;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) {
        final repo = ref.watch(repoProvider);
        final me = ref.watch(currentUserProvider);
        final logout = ref.watch(logoutProvider);
        final memberApi = ref.watch(memberApiProvider);
        // 의사를 뺀 직원으로 바꿀 수 있다.
        final staff = repo.allStaff.where((s) => s.role != Role.doctor).toList();
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Row(
                  children: [
                    InitialAvatar(
                      repo.staff(me).name.characters.first,
                      size: 44,
                      background: Ds.gray900,
                      foreground: Colors.white,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            repo.staff(me).displayName,
                            style: const TextStyle(fontSize: T.heading, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${repo.memberMode ? (repo.memberAdmin ? '관리자 · 운영 DB' : '운영 DB') : (repo.isDev ? '개발 DB' : '시연 DB · 가상 자료')} · 버전 $appVersion',
                            style: const TextStyle(fontSize: T.caption, color: Ds.gray500),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!repo.memberMode) ...[
                const SizedBox(height: 20),
                const Text(
                  '사용자 바꾸기',
                  style: TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray500),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in staff)
                      DsChip(
                        label: s.displayName,
                        selected: s.id == me,
                        onTap: () {
                          ref.read(currentUserProvider.notifier).state = s.id;
                          Navigator.pop(sheet);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                DsButton(
                  repo.isDev ? '개발 DB 비우기' : '시연 자료 처음 상태로',
                  kind: DsButtonKind.gray,
                  expand: true,
                  icon: Icons.restart_alt_rounded,
                  // 사용해 보기 계정은 여럿이 같은 자료를 쓰므로 막는다 (서버 계정 설정 noreset).
                  onPressed: repo.resetLocked ? null : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: Text(repo.isDev ? '개발 DB를 비울까요?' : '시연 자료를 처음 상태로 돌릴까요?'),
                        content: Text(
                          repo.isDev ? '입력한 기록과 명단이 모두 사라져요.' : '입력한 기록이 모두 사라지고 오늘 날짜 기준 가상 자료로 다시 채워져요.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
                          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('처음 상태로')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await repo.resetDataset();
                    ref.invalidate(quickTempProvider);
                    ref.read(currentUserProvider.notifier).state = repo.defaultUser(ref.read(screenKindProvider));
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                ),
                if (repo.resetLocked) ...[
                  const SizedBox(height: 6),
                  const Text(
                    '사용해 보기 계정에서는 처음 상태로 돌릴 수 없어요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: T.caption, color: Ds.gray500),
                  ),
                ],
                ],
                if (repo.memberMode && memberApi != null) ...[
                  const SizedBox(height: 24),
                  DsButton(
                    '비밀번호 바꾸기',
                    key: const Key('change-password'),
                    kind: DsButtonKind.outline,
                    expand: true,
                    icon: Icons.lock_outline_rounded,
                    onPressed: () async {
                      Navigator.pop(sheet);
                      if (!host.mounted) return;
                      final ok = await showPasswordDialog(
                        host,
                        title: '비밀번호 바꾸기',
                        note: '바꾸면 다른 기기에서는 다시 로그인해야 해요.',
                        askCurrent: true,
                        submit: memberApi.changeMyPassword,
                      );
                      if (ok && host.mounted) showDsToast(host, '비밀번호를 바꿨어요');
                    },
                  ),
                ],
                if (logout != null) ...[
                  SizedBox(height: repo.memberMode ? (memberApi != null ? 10 : 24) : 8),
                  DsButton(
                    '로그아웃',
                    kind: DsButtonKind.outline,
                    expand: true,
                    icon: Icons.logout_rounded,
                    onPressed: () async {
                      Navigator.pop(sheet);
                      await repo.flushSave();
                      await logout();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// 모바일 머리 (AppBar · tab): "별자리노트 | 화면이름" + 알림 + 프로필. 화면마다 이걸 쓴다.
class MobileAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const MobileAppBar({super.key, required this.section});
  final String section;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    // 알림 숫자: 안 본 알림 + 내가 확인할 "확인해 주세요" 글 (1개면 1, 5개면 5).
    final unseen = repo.badgeCount(me);
    // 머리는 단추와 한 줄이라 글자를 키울 자리가 없다 (글자 크기 단계와 상관없이 그대로).
    return FontCap(
      maxStep: 0,
      child: Container(
      height: 56,
      color: const Color(0xE6F2F4F6),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          const Text(
            '별자리노트',
            style: TextStyle(fontSize: T.title, height: 1.5, fontWeight: FontWeight.w700, letterSpacing: -0.5),
          ),
          const SizedBox(width: 6),
          const Text(
            '|',
            style: TextStyle(fontSize: T.caption, color: Ds.gray300),
          ),
          const SizedBox(width: 6),
          Text(
            section,
            style: const TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray600),
          ),
          if (repo.isDev) ...[const SizedBox(width: 8), const ExampleTag()],
          const Spacer(),
          const Tooltip(message: '글자 크기', child: FontStepButton(color: Ds.gray900, dim: Ds.gray400)),
          Tooltip(
            message: '알림',
            child: InkResponse(
              radius: 22,
              onTap: () => showNoticeCenter(context, ref),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.notifications_rounded, size: 23, color: Ds.gray700),
                    if (unseen > 0)
                      Positioned(
                        top: 2,
                        right: 0,
                        child: Container(
                          key: const Key('notice-badge'),
                          constraints: const BoxConstraints(minWidth: 18),
                          height: 18,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Ds.red500,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(unseen > 99 ? '99+' : '$unseen',
                              style: const TextStyle(fontSize: 10.5, height: 1, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: '프로필',
            child: InkResponse(
              radius: 20,
              onTap: () => showProfileSheet(context, ref),
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(color: Ds.gray200, shape: BoxShape.circle),
                child: const Icon(Icons.person_rounded, size: 20, color: Ds.gray700),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

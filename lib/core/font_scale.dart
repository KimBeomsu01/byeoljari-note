// 글자 크기 단계 (휴대폰 화면): 0 기본 · 1 크게 · 2 더 크게.
// 인수인계 맨 위의 [가가가] 단추로 바꾸고, 기기에 기억한다. /m 은 web/m/app.css 의 --f* 변수가 같은 표다.
//
// 글자만 키운다 (아이콘 · 여백 · 단추 크기는 그대로). 크기마다 얼마나 키울지는 아래 표로 정한다:
// 본문(14) · 본문 중간(15)은 단계마다 +4, 작은 글자는 +2, 큰 제목 · 숫자는 +3, 퀵 체온 큰 숫자(64)는 그대로.
// 자리가 좁은 곳은 [FontCap]으로 더 못 커지게 막는다 (그 때문에 크기 순서가 뒤집히는 곳이 있다).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const fontStepCount = 3;
const fontStepNames = ['기본', '크게', '더 크게'];

/// (지금 크기, 크게, 더 크게). 사이 크기는 이웃 줄 사이를 곧게 이어 정한다.
const _fontTable = <(double, double, double)>[
  (9, 11, 13),
  (11, 13, 15),
  (12, 14, 16),
  (13, 15, 17),
  (14, 18, 22),
  (15, 19, 23),
  (16, 20, 24),
  (18, 22, 26),
  (20, 24, 28),
  (24, 27, 30),
  (26, 29, 32),
  (36, 39, 42),
  (64, 64, 64),
];

/// [size] 크기 글자가 [step] 단계에서 되는 크기.
double fontSizeAt(double size, int step) {
  if (step <= 0) return size;
  double pick((double, double, double) row) => step == 1 ? row.$2 : row.$3;
  final first = _fontTable.first, last = _fontTable.last;
  if (size <= first.$1) return size + (pick(first) - first.$1);
  if (size >= last.$1) return size;
  for (var i = 1; i < _fontTable.length; i++) {
    final a = _fontTable[i - 1], b = _fontTable[i];
    if (size <= b.$1) {
      final t = (size - a.$1) / (b.$1 - a.$1);
      return pick(a) + (pick(b) - pick(a)) * t;
    }
  }
  return size;
}

/// 표대로 글자를 키우는 TextScaler. 기기의 글자 크기 설정([system])은 그 위에 그대로 얹는다.
class AppTextScaler extends TextScaler {
  const AppTextScaler(this.step, {this.system = TextScaler.noScaling, this.max});

  final int step;
  final TextScaler system;

  /// 이 크기보다 커지지 않는다 (원래 이보다 큰 글자는 원래 크기 그대로).
  final double? max;

  @override
  double scale(double fontSize) {
    var v = fontSizeAt(fontSize, step);
    final cap = max;
    if (cap != null && v > cap) v = math.max(fontSize, cap);
    return system.scale(v);
  }

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is AppTextScaler && other.step == step && other.system == system && other.max == max;

  @override
  int get hashCode => Object.hash(step, system, max);
}

/// 자리가 좁은 곳: 이 아래 글자는 [maxStep] 단계까지만, 그리고 [max] 크기까지만 커진다.
/// `FontCap(maxStep: 0)` = 이 자리는 글자를 키우지 않는다.
class FontCap extends StatelessWidget {
  const FontCap({super.key, this.maxStep = 2, this.max, required this.child});
  final int maxStep;
  final double? max;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final s = mq.textScaler;
    if (s is! AppTextScaler) return child;
    final cap = switch ((s.max, max)) {
      (final a?, final b?) => math.min(a, b),
      (final a, final b) => a ?? b,
    };
    return MediaQuery(
      data: mq.copyWith(textScaler: AppTextScaler(math.min(s.step, maxStep), system: s.system, max: cap)),
      child: child,
    );
  }
}

/// 이 자리의 글자 크기 단계 (0 기본 · 1 크게 · 2 더 크게). [FontCap] 아래에서는 막힌 값이 나온다.
int fontStepOf(BuildContext context) {
  final s = MediaQuery.textScalerOf(context);
  return s is AppTextScaler ? s.step : 0;
}

/// 휴대폰 화면 전체에 지금 단계를 건다 (MaterialApp.builder 에서 쓴다).
class FontScaleScope extends ConsumerWidget {
  const FontScaleScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(fontStepProvider);
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: AppTextScaler(step, system: mq.textScaler)),
      child: child,
    );
  }
}

/// 지금 글자 크기 단계. 기기에 기억한다 (계정이 아니라 기기별).
final fontStepProvider = NotifierProvider<FontStep, int>(FontStep.new);

class FontStep extends Notifier<int> {
  static const _key = 'font_step';

  @override
  int build() {
    _load();
    return 0;
  }

  Future<void> _load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getInt(_key) ?? 0;
      if (saved > 0 && saved < fontStepCount && state == 0) state = saved;
    } catch (_) {
      // 기억해 둔 값을 못 읽으면 기본 크기로 둔다.
    }
  }

  /// 기본 → 크게 → 더 크게 → 기본.
  void next() {
    state = (state + 1) % fontStepCount;
    SharedPreferences.getInstance().then((p) => p.setInt(_key, state)).catchError((_) => false);
  }
}

/// [가가가] 단추: 작은 · 중간 · 큰 "가". 지금 단계의 "가"만 진하게.
class FontStepButton extends ConsumerWidget {
  const FontStepButton({super.key, required this.color, required this.dim});
  final Color color;
  final Color dim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(fontStepProvider);
    Widget ga(int i, double size) => Text('가',
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size, height: 1, fontWeight: FontWeight.w800, color: i == step ? color : dim, letterSpacing: -0.5));
    return Semantics(
      button: true,
      label: '글자 크기: 지금 ${fontStepNames[step]}. 누르면 ${fontStepNames[(step + 1) % fontStepCount]}',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('font-step'),
        behavior: HitTestBehavior.opaque,
        onTap: () => ref.read(fontStepProvider.notifier).next(),
        child: SizedBox(
          width: 44,
          height: 40,
          child: Center(
              child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [ga(0, 10), const SizedBox(width: 1), ga(1, 13), const SizedBox(width: 1), ga(2, 17)],
          )),
        ),
      ),
    );
  }
}

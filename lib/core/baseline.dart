// 평소 체온(기준선)과 평소와 다른 정도 — 고정 기준(37.5℃ 등) 없이 논문 수치로만 계산한다.
//
// 근거
// - Ley C. et al., JAMA Intern Med 2023 (외래 61만 건): 평균 36.64℃, SD 0.35℃.
// - Obermeyer Z. et al., BMJ 2017 (3.5만 명): 개인 기준 체온의 사람 간 SD 0.149℃ → 기준선은 사람마다 따로.
// - Cureus 2024 (호중구감소 발열 예비 연구): 개인 기준선 + 2SD/3SD를 개인 발열 기준으로 사용.
//
// 방법 (경험적 베이즈)
// - 쌓인 기록 전부 (1개월이든 1년이든), 무효가 아닌 값. 기간을 자르지 않는다.
// - 간호쌤을 부른 날 앞뒤 1일(호출 시각 ±24시간) 값은 빼고 잡는다 (아팠던 때라 평소가 아니다). 취소한 호출은 빼지 않는다.
// - 기준선 μ = (n·평균 + κ·36.64) / (n + κ),  κ = 0.35² / 0.149² ≈ 5.5  (기록이 적으면 연구 평균 쪽으로 당긴다)
// - 흩어짐 s² = (Σ(x−μ)² + κ·0.35²) / (n − 1 + κ)                    (기록이 적으면 연구 SD 쪽으로)
// - 기준선을 잡을 때 |z| > 3 인 값(열 난 날 등)을 빼고 다시 계산한다. 더 빠질 값이 없을 때까지 (최대 5번).
// - z = (체온 − μ) / s.  |z| ≥ 2 (평소 95% 범위 밖)이면 화면에 색을 칠한다. 앱은 고온 · 저온 · 이상을 판정하지 않는다.
import 'dart:math' as math;

import 'models.dart';

/// 연구 평균 (×10). 기록이 없을 때의 기준선.
const int defaultBaseline = 366; // 36.64℃

const double _popMean = 366.4; // ×10
const double _popSd = 3.5; // ×10 (0.35℃)
const double _betweenSd = 1.49; // ×10 (0.149℃)
final double _kappa = (_popSd * _popSd) / (_betweenSd * _betweenSd); // ≈ 5.5

/// 간호쌤 호출 앞뒤로 기준선에서 빼는 시간.
const Duration callExclusion = Duration(days: 1);

/// 예전 코드 호환 (기록 개수 안내).
const int baselineMinRecords = 6;

/// 평소와 다르다고 보는 크기 (표준편차 몇 배) — 정규분포 양쪽 95%.
const double deviationZ = 2;

enum BaselineSource { manual, personal, research }

class BaselineResult {
  const BaselineResult(this.value, this.source, this.count, {this.sd = _popSd, this.mean = _popMean});

  /// 기준선 (×10, 반올림).
  final int value;
  final BaselineSource source;

  /// 계산에 쓴 측정 개수.
  final int count;

  /// 개인 흩어짐 (×10).
  final double sd;

  /// 기준선 (×10, 소수).
  final double mean;

  /// 평소와 다른 정도 (표준편차 몇 배). + 높음, − 낮음.
  double zOf(int value) => (value - mean) / sd;

  /// 평소 95% 범위 밖인가: 1 높음, -1 낮음, 0 평소 범위.
  int sideOf(int value) {
    final z = zOf(value);
    return z >= deviationZ ? 1 : (z <= -deviationZ ? -1 : 0);
  }

  /// 예전 그래프 코드 호환 (기준선은 평평하다).
  double get slopePerDay => 0;
  double valueAt(DateTime at, DateTime now) => mean;

  /// 화면 문구.
  String get note => switch (source) {
        BaselineSource.manual => '간호사 지정',
        BaselineSource.personal => '기록 $count개 · 흩어짐 ±${(sd / 10).toStringAsFixed(2)}℃',
        BaselineSource.research => '기록이 없어 연구 평균',
      };
}

/// [history]는 측정 전체. [now] 전까지 이 별님의 기록 전부로 계산한다.
/// [callTimes]: 이 별님 간호쌤 호출 시각. 그 앞뒤 1일 값은 뺀다.
BaselineResult computeBaseline({
  required Resident resident,
  required Iterable<Measurement> history,
  required DateTime now,
  Iterable<DateTime> callTimes = const [],
}) {
  bool nearCall(DateTime t) => callTimes.any((c) => t.difference(c).abs() <= callExclusion);
  final values = [
    for (final m in history)
      if (m.residentId == resident.id && !m.isVoided && !m.measuredAt.isAfter(now) && !nearCall(m.measuredAt)) m.value.toDouble(),
  ];

  (double, double) fit(List<double> xs) {
    final n = xs.length;
    final mean = n == 0 ? _popMean : xs.reduce((a, b) => a + b) / n;
    final mu = (n * mean + _kappa * _popMean) / (n + _kappa);
    var ss = 0.0;
    for (final x in xs) {
      ss += (x - mu) * (x - mu);
    }
    final variance = (ss + _kappa * _popSd * _popSd) / (math.max(0, n - 1) + _kappa);
    // 체온계 눈금(0.1℃)보다 작게 흩어진다고 보지 않는다.
    return (mu, math.max(1.0, math.sqrt(variance)));
  }

  var (mu, sd) = fit(values);
  // 열 난 날처럼 평소와 크게 다른 값(|z| > 3)은 빼고 다시. 더 빠질 값이 없을 때까지.
  var usual = values;
  for (var round = 0; round < 5; round++) {
    final kept = [for (final x in values) if ((x - mu).abs() / sd <= 3) x];
    if (kept.length == usual.length) break;
    usual = kept;
    (mu, sd) = fit(usual);
  }

  final manual = resident.baselineManual;
  if (manual != null) {
    return BaselineResult(manual, BaselineSource.manual, usual.length, sd: sd, mean: manual.toDouble());
  }
  return BaselineResult(
    mu.round(),
    usual.isEmpty ? BaselineSource.research : BaselineSource.personal,
    usual.length,
    sd: sd,
    mean: mu,
  );
}

// 기준선 · 평소와 다른 정도 (논문 수치 기반 경험적 베이즈). 고정 체온 기준(37.5℃ 등)은 쓰지 않는다.
import 'package:byeoljari_note/core/baseline.dart';
import 'package:byeoljari_note/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 10, 28, 9, 41);
const r = Resident(id: 'R1', classId: 'C1', name: '테스트', order: 0);

Measurement m(int value, {int daysAgo = 1, int i = 0, bool voided = false, String rid = 'R1'}) => Measurement(
      id: 'M$value-$daysAgo-$i',
      residentId: rid,
      classId: 'C1',
      value: value,
      measuredAt: now.subtract(Duration(days: daysAgo, minutes: i)),
      recordedBy: 'S1',
      judgment: Judgment(stage: Stage.normal, baseline: 366, diff: 0),
      voidedAt: voided ? now : null,
    );

void main() {
  test('기록이 없으면 연구 평균 36.6 · 연구 SD 0.35', () {
    final b = computeBaseline(resident: r, history: const [], now: now);
    expect(b.value, 366);
    expect(b.sd, closeTo(3.5, 0.01));
    expect(b.source, BaselineSource.research);
  });

  test('기록이 적으면 연구 평균 쪽으로 당기고, 많으면 내 평균에 가까워진다', () {
    final one = computeBaseline(resident: r, history: [m(372)], now: now);
    expect(one.mean, greaterThan(366.4));
    expect(one.mean, lessThan(368)); // 37.2 하나로는 크게 안 움직인다
    final many = computeBaseline(resident: r, history: [for (var i = 0; i < 60; i++) m(372, daysAgo: 1 + i % 13, i: i)], now: now);
    expect(many.mean, greaterThan(370.5)); // 기록 60개면 거의 37.2
    expect(many.sd, lessThan(one.sd), reason: '늘 같은 값이면 흩어짐이 작아진다');
  });

  test('평소 95% 범위(±2SD) 밖만 색: 흩어짐이 큰 별님은 같은 차이라도 범위 안', () {
    final steady = computeBaseline(resident: r, history: [for (var i = 0; i < 50; i++) m(365 + i % 2, daysAgo: 1 + i % 13, i: i)], now: now);
    final noisy = computeBaseline(resident: r, history: [for (var i = 0; i < 50; i++) m(359 + (i % 7) * 2, daysAgo: 1 + i % 13, i: i)], now: now);
    expect(steady.sideOf(372), 1, reason: '늘 36.5인 별님의 37.2는 평소보다 높다');
    expect(noisy.sideOf(372), 0, reason: '원래 들쭉날쭉한 별님의 37.2는 평소 범위');
    expect(steady.sideOf(358), -1);
  });

  test('기간을 자르지 않는다: 한 달 전 기록도 기준선에 들어간다', () {
    final old = [for (var i = 0; i < 40; i++) m(370, daysAgo: 20 + i % 20, i: i)];
    final b = computeBaseline(resident: r, history: old, now: now);
    expect(b.count, 40);
    expect(b.mean, greaterThan(369));
  });

  test('간호쌤 부른 날 앞뒤 1일 값은 기준선에서 뺀다', () {
    final base = [for (var i = 0; i < 30; i++) m(365 + i % 2, daysAgo: 5 + i % 10, i: i)];
    final sick = [m(367, daysAgo: 2, i: 1), m(368, daysAgo: 2, i: 2), m(367, daysAgo: 1, i: 3)];
    final call = now.subtract(const Duration(days: 2));
    final b = computeBaseline(resident: r, history: [...base, ...sick], now: now, callTimes: [call]);
    expect(b.count, 30);
    final without = computeBaseline(resident: r, history: [...base, ...sick], now: now);
    expect(without.count, greaterThan(30), reason: "호출이 없으면 남는다");
  });

  test('기준선을 잡을 때 열 난 날처럼 크게 다른 값(|z| > 3)은 뺀다 · 무효 · 다른 별님도 뺀다', () {
    final base = [for (var i = 0; i < 30; i++) m(365 + i % 2, daysAgo: 1 + i % 13, i: i)];
    final b0 = computeBaseline(resident: r, history: base, now: now);
    final b1 = computeBaseline(
      resident: r,
      history: [...base, m(392, daysAgo: 2, i: 99), m(380, daysAgo: 20), m(390, daysAgo: 3, voided: true), m(390, rid: 'R2')],
      now: now,
    );
    expect(b1.value, b0.value);
    expect(b1.count, 30);
  });

  test('간호사 지정값이 있으면 기준선은 그 값', () {
    const manual = Resident(id: 'R1', classId: 'C1', name: '테스트', order: 0, baselineManual: 371);
    final b = computeBaseline(resident: manual, history: [for (var i = 0; i < 12; i++) m(365, daysAgo: i + 1)], now: now);
    expect(b.value, 371);
    expect(b.source, BaselineSource.manual);
  });
}

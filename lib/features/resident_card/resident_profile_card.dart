// 별님카드 위 프로필 (Claude Design ResidentProfileCard + VitalSparkline + 투약 지침 줄).
// 평소 체온은 baselineOf, 최근 체온·차이는 측정에 저장된 판정(judgment)을 그대로 쓴다.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ds.dart';
import '../../core/font_scale.dart';
import '../../core/judgment.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import 'resident_timeline.dart';

/// 그래프에 그리는 기간 (평소 체온 계산 기간과 같다).
const int sparkDays = 14;

class ResidentProfileCard extends StatelessWidget {
  const ResidentProfileCard({
    super.key,
    required this.repo,
    required this.resident,
    required this.now,
    required this.onOpenPhotos,
  });
  final InMemoryRepository repo;
  final Resident resident;
  final DateTime now;

  /// 프로필 사진을 누르면 사진 기록 (카카오톡 프로필처럼).
  final VoidCallback onOpenPhotos;

  @override
  Widget build(BuildContext context) {
    final r = resident;
    final cls = repo.classOf(r.classId);
    final homeroom = repo.staff(cls.homeroomId);
    final total = recordTotalOf(repo, r.id);
    final since = total.since;
    final age = r.ageAt(now);
    final ageSex = [if (age != null) '만 ${age}세', if (r.sex != null) r.sex!].join(' · ');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Ds.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Ds.borderCard),
        boxShadow: Ds.shadowCard,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.only(bottom: 16),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Ds.gray100))),
          // 사진 · 이름 · 나이 · 기록 수가 한 줄이라 자리가 없다: 글자를 키우지 않는다.
          child: FontCap(maxStep: 0, child: Row(children: [
            _ProfilePhoto(resident: r, photo: repo.profilePhotoOf(r.id), onTap: onOpenPhotos),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // 이름 + "만 19세" (한 줄, 같은 글자 바닥선, 좁으면 끝을 …)
                Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: r.name),
                      if (ageSex.isNotEmpty) ...[
                        const WidgetSpan(child: SizedBox(width: 8)),
                        TextSpan(
                          text: ageSex,
                          style: const TextStyle(fontSize: T.label, fontWeight: FontWeight.w500, letterSpacing: 0, color: Ds.gray500),
                        ),
                      ],
                    ]),
                    key: const Key('rc-profile-name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 22, height: 1.5, fontWeight: FontWeight.w700, letterSpacing: -0.55, color: Ds.gray900),
                  ),
                ),
                const SizedBox(height: 2),
                Text('${cls.name} · 담임 ${homeroom.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray600)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: Ds.gray100, borderRadius: BorderRadius.circular(6)),
                child: Text('총 ${total.count}건',
                    style: const TextStyle(
                        fontSize: T.micro, height: 1.5, fontWeight: FontWeight.w600, color: Ds.gray500, fontFeatures: tabular)),
              ),
              if (since != null) ...[
                const SizedBox(height: 4),
                Text('${(since.year % 100).toString().padLeft(2, '0')}.${since.month.toString().padLeft(2, '0')} ~',
                    style: const TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500, fontFeatures: tabular)),
              ],
            ]),
          ])),
        ),
        const SizedBox(height: 20),
        VitalSparkline(repo: repo, residentId: r.id, now: now),
      ]),
    );
  }
}

/// 프로필 사진 (없으면 이름 글자) + 카메라 표시. 누르면 사진 기록.
class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({required this.resident, required this.photo, required this.onTap});
  final Resident resident;
  final ResidentPhoto? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = photo;
    return Semantics(
      button: true,
      label: '${resident.name} 프로필 사진 보기',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('rc-profile-photo'),
        onTap: onTap,
        child: SizedBox(
          width: 60,
          height: 60,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 0,
              top: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  color: Ds.gray100,
                  child: p != null
                      ? SizedBox.expand(child: ResidentPhotoImage(p.url))
                      : Text(resident.shortName,
                          maxLines: 1,
                          style: const TextStyle(fontSize: T.bodyLg, height: 1.5, fontWeight: FontWeight.w600, color: Ds.gray700)),
                ),
              ),
            ),
            // 카메라 표시: 누구에게나 보인다 (올리기는 사진 기록 화면에서 담당 선생님만).
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Ds.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: Ds.gray200),
                  ),
                  child: const Icon(Icons.photo_camera_rounded, size: 13, color: Ds.gray700),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// 평소 체온 · 최근 체온 · 14일 추이 (VitalSparkline).
class VitalSparkline extends StatelessWidget {
  const VitalSparkline({super.key, required this.repo, required this.residentId, required this.now});
  final InMemoryRepository repo;
  final String residentId;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final base = repo.baselineOf(residentId, now);
    final latest = repo.latestOf(residentId);
    final from = now.subtract(const Duration(days: sparkDays));
    final points = repo
        .measurementsOf(residentId)
        .where((m) => !m.isVoided && m.measuredAt.isAfter(from) && !m.measuredAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
    // 그래프 점: 잰 값 모두 (잰 시각 그대로 · 산점도).
    final plotted = [for (final m in points) (m.measuredAt, m.value)];

    final diff = latest == null ? 0 : latest.value - base.value;
    // 색: 그 별님의 평소 95% 범위(기준선 ± 2SD) 밖일 때만.
    final tone = _tone(latest == null ? 0 : base.sideOf(latest.value));
    final sourceLabel = base.note;

    String whenLabel(DateTime t) {
      final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
      return days == 0 ? '오늘' : (days == 1 ? '어제' : '${t.month}/${t.day}');
    }

    final Widget chart;
    if (points.isNotEmpty) {
      chart = Semantics(
        label: '최근 $sparkDays일 체온 추이: 기저치 ${formatTemp(base.value)}도에서 현재 ${formatTemp(points.last.value)}도',
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: SparkPainter(
              points: plotted,
              baseline: base.value,
              from: from,
              color: tone.line,
              now: now,
              sd: base.sd,
            ),
          ),
        ),
      );
    } else {
      chart = Center(
        child: Text('최근 $sparkDays일 동안 잰 체온이 없어요',
            style: const TextStyle(fontSize: T.caption, height: 1.5, color: Ds.gray500)),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 한 줄에 여러 글자가 들어가는 줄이라 글자를 키우지 않는다 (지금도 좁은 폰에서는 FittedBox 가 줄여 맞춘다).
      FontCap(maxStep: 0, child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomLeft,
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              const Text('평소 체온', style: TextStyle(fontSize: T.label, height: 1.5, fontWeight: FontWeight.w500, color: Ds.gray600)),
              const SizedBox(width: 6),
              Text('${formatTemp(base.value)}°',
                  style: const TextStyle(
                      fontSize: T.number,
                      height: 1.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.65,
                      color: Ds.gray900,
                      fontFeatures: tabular)),
              if (latest != null) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: tone.pillBg, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${whenLabel(latest.measuredAt)} ${formatTemp(latest.value)}°'),
                      TextSpan(
                          text: ' (${fmtDiffDeg(diff)})',
                          style: const TextStyle(fontSize: T.micro, fontWeight: FontWeight.w600)),
                    ]),
                    style: TextStyle(
                        fontSize: T.label, height: 1.5, fontWeight: FontWeight.w700, color: tone.pillFg, fontFeatures: tabular),
                  ),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(width: 8),
        Text(sourceLabel, style: const TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500)),
      ])),
      const SizedBox(height: 14),
      SizedBox(height: 64, child: chart),
      const SizedBox(height: 8),
      if (points.isNotEmpty)
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('$sparkDays일 전', style: const TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500)),
          Flexible(
            child: Text('기저치 ${formatTemp(base.value)}°',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: T.micro, height: 1.5, fontWeight: FontWeight.w500, color: Ds.gray600, fontFeatures: tabular)),
          ),
          if (latest != null)
            Text('현재 ${formatTemp(latest.value)}°',
                style: TextStyle(
                    fontSize: T.micro, height: 1.5, fontWeight: FontWeight.w700, color: diffColor(diff), fontFeatures: tabular)),
        ]),
    ]);
  }
}

/// 색: 평소 95% 범위보다 높으면 빨강, 낮으면 파랑, 그 안이면 기본색.
({Color line, Color pillBg, Color pillFg}) _tone(int side) {
  if (side > 0) return (line: Ds.red500, pillBg: Ds.red50, pillFg: Ds.red500);
  if (side < 0) return (line: Ds.blue500, pillBg: Ds.blue50, pillFg: Ds.blue500);
  return (line: Ds.gray700, pillBg: Ds.gray100, pillFg: Ds.gray900);
}

/// 작은 체온 그래프 (산점도): 잰 시각 그대로 점을 찍고, 기준선(점선)과 평소 범위(기준선 ± 2SD, 옅은 띠)를 그린다.
/// 평소 범위보다 높으면 빨강, 낮으면 파랑, 그 안은 회색 점. 가장 최근 점은 크게.
class SparkPainter extends CustomPainter {
  SparkPainter({
    required this.points,
    required this.baseline,
    required this.from,
    required this.color,
    required this.now,
    this.sd = 3.5,
  });

  /// (시각, 체온 ×10).
  final List<(DateTime, int)> points;
  final int baseline;
  final DateTime from;
  final DateTime now;
  /// 그 별님의 흩어짐 (×10).
  final double sd;
  final Color color;

  double _base(DateTime t) => baseline.toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final values = [for (final p in points) p.$2.toDouble(), baseline - 2 * sd, baseline + 2 * sd];
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (hi - lo < 8) {
      final mid = (hi + lo) / 2;
      lo = mid - 4;
      hi = mid + 4;
    }
    const pad = 6.0;
    double y(num v) => size.height - pad - (v - lo) / (hi - lo) * (size.height - pad * 2);
    final t0 = from.millisecondsSinceEpoch.toDouble();
    final span = math.max(1.0, now.millisecondsSinceEpoch - t0);
    double x(DateTime t) => pad + ((t.millisecondsSinceEpoch - t0) / span).clamp(0.0, 1.0) * (size.width - pad * 2);

    // 평소 범위 (기준선 ± 2SD)
    canvas.drawRect(Rect.fromLTRB(x(from), y(baseline + 2 * sd), x(now), y(baseline - 2 * sd)), Paint()..color = Ds.violet50);
    // 기준선 (회귀선, 점선)
    final a = Offset(x(from), y(_base(from)));
    final b = Offset(x(now), y(_base(now)));
    final dash = Paint()
      ..color = Ds.violet500.withValues(alpha: 0.45)
      ..strokeWidth = 1.5;
    final len = (b - a).distance;
    for (double d = 0; d < len; d += 7) {
      final p1 = Offset.lerp(a, b, d / len)!;
      final p2 = Offset.lerp(a, b, math.min(d + 4, len) / len)!;
      canvas.drawLine(p1, p2, dash);
    }

    // 점
    final sorted = [...points]..sort((p, q) => p.$1.compareTo(q.$1));
    for (var i = 0; i < sorted.length; i++) {
      final (t, v) = sorted[i];
      final diff = v - _base(t);
      final c = diff >= 2 * sd ? Ds.red500 : (diff <= -2 * sd ? Ds.blue500 : Ds.gray500);
      final last = i == sorted.length - 1;
      final o = Offset(x(t), y(v));
      canvas.drawCircle(o, last ? 4.5 : 3, Paint()..color = c.withValues(alpha: last ? 1 : 0.75));
      if (last) {
        canvas.drawCircle(
            o,
            4.5,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5);
      }
    }
  }

  @override
  bool shouldRepaint(SparkPainter old) =>
      old.baseline != baseline || old.sd != sd || old.from != from || old.points.length != points.length ||
      (points.isNotEmpty && old.points.last != points.last);
}


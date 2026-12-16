// 01 인수인계 카드 모양 (Main.dc.html의 ShiftSummaryCard · UrgentVitalCard · TodoRow · FeedCard 4종 · Fab).
// 모두 글자·숫자만 받아 그린다. 실제 자료와 개발 DB 예시 카드가 같은 모양을 쓴다.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ds.dart';
import '../../core/font_scale.dart';
import '../../core/theme.dart';

// ── 작은 부품

/// 누르면 살짝 줄어드는 버튼 (ds-press). [onTap]이 없으면 누를 수 없다.
class HoButton extends StatefulWidget {
  const HoButton(
    this.label, {
    super.key,
    required this.onTap,
    required this.bg,
    required this.fg,
    this.height = 44,
    this.hPad = 16,
    this.radius = 12,
    this.fontSize = T.body,
    this.weight = FontWeight.w600,
    this.icon,
    this.iconSize = 18,
    this.gap = 4,
    this.shadow,
    this.pressScale = 0.98,
  });
  final String label;
  final VoidCallback? onTap;
  final Color bg;
  final Color fg;
  final double height;
  final double hPad;
  final double radius;
  final double fontSize;
  final FontWeight weight;
  final IconData? icon;
  final double iconSize;
  final double gap;
  final List<BoxShadow>? shadow;
  final double pressScale;

  @override
  State<HoButton> createState() => _HoButtonState();
}

class _HoButtonState extends State<HoButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final r = BorderRadius.circular(w.radius);
    return Semantics(
      button: true,
      enabled: w.onTap != null,
      child: AnimatedScale(
        scale: _down ? w.pressScale - 0.02 : 1,
        duration: Duration(milliseconds: _down ? 90 : 320),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: r, boxShadow: w.shadow),
          child: Material(
            color: w.bg,
            borderRadius: r,
            clipBehavior: Clip.hardEdge,
            child: InkWell(
              onTap: w.onTap == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      w.onTap!();
                    },
              onHighlightChanged: (v) => setState(() => _down = v),
              // 넓이가 정해진 자리(Expanded)에선 꽉 채우고, 아니면 글자 크기만큼.
              child: Container(
                height: w.height,
                padding: EdgeInsets.symmetric(horizontal: w.hPad),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (w.icon != null) ...[Icon(w.icon, size: w.iconSize, color: w.fg), SizedBox(width: w.gap)],
                    Flexible(
                      child: Text(
                        w.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: w.fontSize, height: 1.43, fontWeight: w.weight, color: w.fg),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 카드 머리 줄 (반 꼬리표 · 이름 · 글쓴이 · 시간이 한 줄). 자리가 좁아서 글자는 "크게"까지만 커진다.
Widget _headRow(List<Widget> children) => FontCap(maxStep: 1, child: Row(children: children));

/// 할 일 줄의 머리: 옆에 [완료] 단추가 있어 더 좁다. 글자를 키우지 않는다.
Widget _todoHeadRow(List<Widget> children) => FontCap(maxStep: 0, child: Row(children: children));

/// 별님 기록 카드의 머리줄: 반 꼬리표 · 사진 · 별님 이름 · "담임 누구, 누구". 관찰 기록 · 체온 카드가 같이 쓴다.
/// 이름이 먼저 자리를 잡고, 남는 자리에 담임 (좁으면 담임부터 … 로 줄어든다).
Widget _residentHead({
  required String classTag,
  required String name,
  required String sub,
  Widget? avatar,
  VoidCallback? onName,
}) =>
    Expanded(
      child: Row(children: [
        _tagBox(DsTag(classTag)),
        const SizedBox(width: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: math.max(0, box.maxWidth - 6)),
                child: _NameLink(
                  name,
                  leading: avatar,
                  onTap: onName,
                  style: const TextStyle(fontSize: T.body, height: 1.43, fontWeight: FontWeight.w700, color: Ds.gray900),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                // 이름(14)과 글줄 높이를 같게 두어 두 글자가 한 줄에 나란히 놓이게 한다.
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: T.caption, height: 20 / 12, color: Ds.gray500),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );

/// 이름 글자를 누를 수 있게 (별님카드로).
class _NameLink extends StatelessWidget {
  const _NameLink(this.text, {required this.style, this.onTap, this.leading});
  final String text;
  final TextStyle style;
  final VoidCallback? onTap;

  /// 이름 앞 프로필 사진 (함께 누를 수 있다).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final label = Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final t = leading == null
        ? label
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading!,
              const SizedBox(width: 6),
              Flexible(child: label),
            ],
          );
    if (onTap == null) return t;
    return Semantics(
      button: true,
      label: '$text 별님카드 열기',
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: t),
    );
  }
}

/// 내 글의 "⋯" 버튼 (누르면 수정 · 삭제).
class PostMoreButton extends StatelessWidget {
  const PostMoreButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '글 수정 · 삭제',
    excludeSemantics: true,
    child: InkResponse(
      key: const Key('post-more'),
      onTap: onTap,
      radius: 20,
      child: const Padding(
        padding: EdgeInsets.fromLTRB(8, 2, 0, 2),
        child: Icon(Icons.more_horiz_rounded, size: 22, color: Ds.gray500),
      ),
    ),
  );
}

/// 시각 + (안 읽었으면) 파란 점.
class _TimeText extends StatelessWidget {
  const _TimeText(this.text, {this.unread = false});
  final String text;
  final bool unread;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (unread) ...[
        Semantics(
          label: '미확인',
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: Ds.blue500, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 6),
      ],
      Text(
        text,
        style: const TextStyle(fontSize: T.caption, height: 1.33, color: Ds.gray500, fontFeatures: tabular),
      ),
    ],
  );
}

/// 반 이름 꼬리표는 글자 크기만큼 (아주 긴 이름만 줄인다).
Widget _tagBox(Widget tag) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: tag);

/// 반 이름 꼬리표 (TodoRow: 11px, gray-600 / gray-100, radius 4).
class _SmallTag extends StatelessWidget {
  const _SmallTag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: Ds.gray100, borderRadius: BorderRadius.circular(4)),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: T.micro, height: 1.5, fontWeight: FontWeight.w600, color: Ds.gray600),
    ),
  );
}

/// 빨간 점이 천천히 깜빡인다 (ds-pulse). 처음 몇 번만 깜빡이고 멈춘다 (움직임 줄이기 설정이면 안 깜빡임).
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.size = 10, this.color = Ds.red500});
  final double size;
  final Color color;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2));
  static const _cycles = 5;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && ++_done < _cycles && mounted) _c.forward(from: 0);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done == 0 && !_c.isAnimating && !MediaQuery.disableAnimationsOf(context)) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      // 0% · 100% 불투명, 50%에서 0.5.
      final t = const Cubic(0.4, 0, 0.6, 1).transform(_c.value);
      final o = 1 - 0.5 * (1 - (2 * t - 1).abs());
      return Opacity(opacity: o, child: child);
    },
    child: Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    ),
  );
}

// ── ShiftSummaryCard

class ShiftSummaryCard extends StatelessWidget {
  const ShiftSummaryCard({
    super.key,
    required this.timeText,
    required this.scopeText,
    required this.title,
    required this.urgent,
    required this.todo,
    required this.unread,
    required this.missed,
    required this.onTap,
  });

  /// '09:41 기준'
  final String timeText;

  /// '6개 반 36명'
  final String scopeText;

  /// '오전 근무조 인계'
  final String title;
  final int urgent;
  final int todo;
  final int unread;
  final int missed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const caption = TextStyle(fontSize: T.caption, height: 1.33, color: Ds.gray500, fontWeight: FontWeight.w500);
    return Semantics(
      button: true,
      label: '$title 요약 열기',
      child: DsCard(
        shadow: Ds.shadowCard,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 14),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Ds.gray100)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: timeText),
                                const TextSpan(text: '  ·  '),
                                TextSpan(text: scopeText),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: caption.copyWith(fontFeatures: tabular),
                          ),
                        ),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: T.title,
                            height: 1.4,
                            fontWeight: FontWeight.w700,
                            color: Ds.gray900,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 24, color: Ds.gray300),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                children: [
                  Expanded(
                    child: _Stat(label: '긴급', value: urgent, color: Ds.red500, labelColor: Ds.red500, dot: true),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(label: '할 일', value: todo, color: Ds.gray900),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(label: '미확인', value: unread, color: Ds.blue500),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(label: '체온 미기록', value: missed, color: Ds.gray800),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color, this.labelColor = Ds.gray600, this.dot = false});
  final String label;
  final int value;
  final Color color;
  final Color labelColor;
  final bool dot;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    excludeSemantics: true,
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: labelColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 2),
              ],
              Text(
                label,
                style: TextStyle(fontSize: T.caption, height: 1.33, fontWeight: dot ? FontWeight.w600 : FontWeight.w500, color: labelColor),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$value',
          style: TextStyle(fontSize: T.headline, height: 1.33, fontWeight: FontWeight.w700, color: color, fontFeatures: tabular),
        ),
      ],
    ),
  );
}

// ── FilterChips

class HoFilterBar extends StatelessWidget {
  const HoFilterBar({super.key, required this.chips});

  /// (이름, 고름, 숫자, 숫자 색, 누름)
  final List<(String, bool, int?, Color?, VoidCallback)> chips;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    child: Row(
      children: [
        for (final (i, (label, selected, count, color, onTap)) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          DsChip(label: label, selected: selected, onTap: onTap, count: count, countColor: color),
        ],
      ],
    ),
  );
}

// ── UrgentVitalCard

class UrgentVitalCard extends StatelessWidget {
  const UrgentVitalCard({
    super.key,
    required this.classTag,
    required this.name,
    required this.tempText,
    required this.diffText,
    required this.tempColor,
    required this.scheduleText,
    required this.scheduleRight,
    this.acknowledged = false,
    this.onAcknowledge,
    required this.onRemeasure,
    this.onTap,
    this.avatar,
    this.needsMark = false,
  });
  final String classTag;
  final String name;

  /// 내가 확인해야 하는데 아직 안 눌렀으면 [확인했어요]에 연한 노란 느낌표.
  final bool needsMark;

  /// 이름 앞 동그란 프로필 사진 (ResidentCircle).
  final Widget? avatar;

  /// '38.2°C'
  final String tempText;

  /// '+1.4°C 급상승'
  final String diffText;
  final Color tempColor;

  /// '09:51 재측정 예정'
  final String scheduleText;

  /// '10분 후'
  final String scheduleRight;

  /// 내가 이미 확인했으면 [확인함] (누를 수 없음).
  final bool acknowledged;
  final VoidCallback? onAcknowledge;
  final VoidCallback onRemeasure;

  /// 카드 본문 (이상 건 상세).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      borderColor: Ds.borderDanger,
      shadow: Ds.shadowDanger,
      topStripe: Ds.red500,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const PulseDot(),
                    const SizedBox(width: 8),
                    _tagBox(DsTag(classTag, tone: TagTone.red)),
                    const SizedBox(width: 8),
                    if (avatar != null) ...[avatar!, const SizedBox(width: 8)],
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: T.heading, height: 1.56, fontWeight: FontWeight.w700, color: Ds.gray900),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    tempText,
                    style: TextStyle(fontSize: T.title, height: 1.4, fontWeight: FontWeight.w700, color: tempColor, fontFeatures: tabular),
                  ),
                  Text(
                    diffText,
                    style: TextStyle(fontSize: T.micro, height: 1.5, fontWeight: FontWeight.w500, color: tempColor, fontFeatures: tabular),
                  ),
                ],
              ),
            ],
          ),
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Ds.gray50, borderRadius: BorderRadius.circular(Radii.inner)),
            child: Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 17, color: Ds.blue500),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    scheduleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: T.caption,
                      height: 1.33,
                      fontWeight: FontWeight.w600,
                      color: Ds.gray900,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  scheduleRight,
                  style: const TextStyle(fontSize: T.micro, height: 1.45, color: Ds.gray500, fontFeatures: tabular),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (onAcknowledge != null) ...[
                Expanded(
                  child: acknowledged
                      ? const HoButton('확인함', onTap: null, bg: Ds.gray100, fg: Ds.gray500, icon: Icons.check_rounded, iconSize: 16)
                      : Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: HoButton('확인했어요', onTap: onAcknowledge, bg: Ds.gray100, fg: Ds.gray800),
                            ),
                            const SizedBox(height: 44, width: double.infinity),
                            if (needsMark) const Positioned(top: -6, right: -6, child: ConfirmMark()),
                          ],
                        ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: HoButton(
                  '재측정하기',
                  onTap: onRemeasure,
                  bg: Ds.violet500,
                  fg: Colors.white,
                  icon: Icons.thermostat_rounded,
                  shadow: Ds.shadowSm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── TodoRow

class TodoRow extends StatelessWidget {
  const TodoRow({
    super.key,
    required this.classTag,
    required this.name,
    required this.timeText,
    required this.line,
    required this.onDone,
    this.onName,
    this.onTap,
    this.unread = false,
    this.avatar,
  });
  final String classTag;
  final String name;
  final Widget? avatar;

  /// '어제 15:20'
  final String timeText;

  /// '재측정 필요 (37.5°C 주의)'
  final String line;
  final VoidCallback onDone;
  final VoidCallback? onName;
  final VoidCallback? onTap;
  final bool unread;

  @override
  Widget build(BuildContext context) => DsCard(
    padding: const EdgeInsets.all(16),
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _todoHeadRow(
                [
                  _tagBox(_SmallTag(classTag)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: _NameLink(
                      name,
                      leading: avatar,
                      onTap: onName,
                      style: const TextStyle(fontSize: T.body, height: 1.43, fontWeight: FontWeight.w700, color: Ds.gray900),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (unread) ...[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: Ds.blue500, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    timeText,
                    style: const TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500, fontFeatures: tabular),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w500, color: Ds.gray600),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        HoButton('완료', onTap: onDone, bg: Ds.blue50, fg: Ds.blue500, height: 36, hPad: 14, fontSize: T.caption, weight: FontWeight.w700),
      ],
    ),
  );
}

// ── FeedCard

/// FeedCard · vital: 체온 기록.
class VitalFeedCard extends StatelessWidget {
  const VitalFeedCard({
    super.key,
    required this.classTag,
    required this.name,
    required this.timeText,
    required this.tempText,
    required this.judgeText,
    required this.judgeColor,
    required this.sideText,
    required this.checked,
    this.voided = false,
    this.doneText,
    this.onRemeasure,
    this.onName,
    this.onTap,
    this.unread = false,
    this.avatar,
    this.teachers = '',
  });
  final String classTag;
  final String name;
  final Widget? avatar;
  final String timeText;

  /// 이름 옆 글. 예: '담임 이수진, 김하늘'
  final String teachers;

  /// '37.6°C'
  final String tempText;

  /// '(+0.5°) 주의'
  final String judgeText;
  final Color judgeColor;

  /// '기한 30분' · '평소 37.1°C'
  final String sideText;

  /// 담당 확인완료
  final bool checked;

  /// 잘못 잰 값 (무효)
  final bool voided;

  /// 할 일을 끝냈으면 '10:11 재측정 38.4°C'.
  final String? doneText;

  /// 열린 재측정 할 일이 있으면 [재측정 완료].
  final VoidCallback? onRemeasure;
  final VoidCallback? onName;
  final VoidCallback? onTap;
  final bool unread;

  @override
  Widget build(BuildContext context) => DsCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headRow(
          [
            _residentHead(classTag: classTag, name: name, sub: teachers, avatar: avatar, onName: onName),
            _TimeText(timeText, unread: unread),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Ds.gray50, borderRadius: BorderRadius.circular(Radii.inner)),
          child: Builder(builder: (context) {
            final temp = Text(
              tempText,
              style: TextStyle(
                fontSize: T.headline,
                height: 1.33,
                fontWeight: FontWeight.w700,
                color: voided ? Ds.gray400 : Ds.gray900,
                letterSpacing: -0.6,
                fontFeatures: tabular,
                decoration: voided ? TextDecoration.lineThrough : null,
              ),
            );
            final judge = Text(
              judgeText,
              style: TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w600, color: judgeColor, fontFeatures: tabular),
            );
            final side = Text(
              sideText,
              style: const TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w500, color: Ds.gray600, fontFeatures: tabular),
            );
            // 글자를 키우면 한 줄에 안 들어간다: 체온 · 평소 값을 윗줄에, "평소보다 …"를 아랫줄에.
            if (fontStepOf(context) > 0) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: temp)),
                  const SizedBox(width: 8),
                  side,
                ]),
                const SizedBox(height: 2),
                judge,
              ]);
            }
            return Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [temp, const SizedBox(width: 6), judge],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                side,
              ],
            );
          }),
        ),
        // 체온 기록 글은 [확인했어요]가 없고 [재측정하기]만. 다시 재면 이 글이 새 값 · 새 시각으로 바뀐다.
        if (onRemeasure != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: HoButton(
              '재측정하기',
              key: const Key('vital-remeasure'),
              onTap: onRemeasure,
              bg: Ds.violet500,
              fg: Colors.white,
              height: 36,
              hPad: 16,
              fontSize: T.caption,
              icon: Icons.thermostat_rounded,
              iconSize: 16,
            ),
          ),
        ],
      ],
    ),
  );
}

/// "확인해 주세요" 글의 아래 줄. 체온 글의 [재측정하기]처럼 오른쪽에 [확인했어요] 버튼 (쓴 사람에게는 버튼이 없다).
/// - 같은 반 담당 선생님(쓴 사람 빼고)이 아직 안 눌렀으면 버튼에 연한 노란 느낌표.
/// - 누르면 "확인함". 왼쪽에는 아직 확인 안 한 사람 이름.
class ConfirmBar extends StatelessWidget {
  const ConfirmBar({
    super.key,
    required this.waiting,
    required this.isTarget,
    required this.confirmed,
    this.onConfirm,
    this.showButton = true,
  });

  /// 쓴 사람이면 false (내가 올린 글에는 버튼이 없다).
  final bool showButton;

  /// 아직 확인 안 한 사람 이름.
  final List<String> waiting;

  /// 느낌표: 확인할 사람이고 아직 안 눌렀을 때만.
  final bool isTarget;
  final bool confirmed;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final status = waiting.isEmpty ? '모두 확인했어요' : '${waiting.join(' · ')} 확인 전';
    return Row(
      children: [
        const Icon(Icons.fact_check_outlined, size: 16, color: Ds.amber600),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            status,
            key: const Key('confirm-status'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w600, color: Ds.gray600),
          ),
        ),
        if (showButton) ...[
          const SizedBox(width: 8),
          confirmed
              ? const HoButton(
                  '확인함',
                  onTap: null,
                  bg: Ds.gray100,
                  fg: Ds.gray500,
                  height: 36,
                  hPad: 14,
                  fontSize: T.caption,
                  icon: Icons.check_rounded,
                  iconSize: 15,
                )
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    HoButton(
                      '확인했어요',
                      key: const Key('confirm-button'),
                      onTap: onConfirm,
                      bg: Ds.violet500,
                      fg: Colors.white,
                      height: 36,
                      hPad: 16,
                      fontSize: T.caption,
                      icon: Icons.check_rounded,
                      iconSize: 16,
                    ),
                    if (isTarget) const Positioned(top: -6, right: -6, child: ConfirmMark()),
                  ],
                ),
        ],
      ],
    );
  }
}

/// 아직 확인 안 한 글의 연한 노란 느낌표.
class ConfirmMark extends StatelessWidget {
  const ConfirmMark({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '확인 필요',
    child: Container(
      key: const Key('confirm-mark'),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9A8),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Text(
        '!',
        style: TextStyle(fontSize: size * 0.62, height: 1, fontWeight: FontWeight.w800, color: const Color(0xFFB7791F)),
      ),
    ),
  );
}

/// 인수인계 맨 위: 복약 가이드 (누르면 한 장짜리 화면).
class MedGuideTile extends StatelessWidget {
  const MedGuideTile({super.key, required this.preview, required this.meta, required this.onTap});
  final String preview;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '복약 가이드 열기',
    child: DsCard(
      key: const Key('med-guide-tile'),
      shadow: Ds.shadowCard,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: Ds.violet50, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.medication_rounded, color: Ds.violet500, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '복약 가이드',
                  style: TextStyle(fontSize: T.title, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900, letterSpacing: -0.5),
                ),
                const SizedBox(height: 2),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray600),
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    style: const TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 24, color: Ds.gray300),
        ],
      ),
    ),
  );
}

/// FeedCard · notice-all: 전체 공지.
class NoticeAllFeedCard extends StatelessWidget {
  const NoticeAllFeedCard({
    super.key,
    required this.timeText,
    this.title,
    required this.body,
    this.pinned = false,
    this.onTap,
    this.unread = false,
    this.onMore,
  });
  final String timeText;
  final String? title;
  final String body;
  final bool pinned;
  final VoidCallback? onTap;
  final bool unread;

  /// 내 글이면 "⋯" (수정 · 삭제).
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => DsCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.campaign_outlined, size: 15, color: Ds.blue500),
            const SizedBox(width: 4),
            const Text(
              '전체 공지',
              style: TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w600, color: Ds.blue500),
            ),
            if (pinned) ...[const SizedBox(width: 6), const Icon(Icons.push_pin_rounded, size: 13, color: Ds.gray400, semanticLabel: '고정')],
            const Spacer(),
            _TimeText(timeText, unread: unread),
            if (onMore != null) PostMoreButton(onTap: onMore!),
          ],
        ),
        if (title != null && title!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            title!,
            style: const TextStyle(fontSize: T.body, height: 1.375, fontWeight: FontWeight.w700, color: Ds.gray900),
          ),
        ],
        if (body.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(fontSize: T.caption, height: 1.625, color: Ds.gray600),
          ),
        ],
      ],
    ),
  );
}

/// FeedCard · notice-class: 반 공지. [highlight] 글자는 파랑 굵게.
class NoticeClassFeedCard extends StatelessWidget {
  const NoticeClassFeedCard({
    super.key,
    required this.classTag,
    required this.author,
    required this.timeText,
    required this.body,
    this.highlight,
    this.onTap,
    this.unread = false,
    this.onMore,
    this.footer,
  });
  final VoidCallback? onMore;

  /// 아래 줄 ("확인해 주세요" 등).
  final Widget? footer;
  final String classTag;

  /// '박지은 담임'
  final String author;
  final String timeText;
  final String body;
  final Pattern? highlight;
  final VoidCallback? onTap;
  final bool unread;

  List<TextSpan> _spans() {
    final h = highlight;
    if (h == null) return [TextSpan(text: body)];
    final out = <TextSpan>[];
    var i = 0;
    for (final m in h.allMatches(body)) {
      if (m.start > i) out.add(TextSpan(text: body.substring(i, m.start)));
      out.add(
        TextSpan(
          text: m.group(0),
          style: const TextStyle(fontWeight: FontWeight.w700, color: Ds.blue500),
        ),
      );
      i = m.end;
    }
    if (i < body.length) out.add(TextSpan(text: body.substring(i)));
    return out;
  }

  @override
  Widget build(BuildContext context) => DsCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headRow(
          [
            _tagBox(DsTag(classTag, tone: TagTone.blue)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w500, color: Ds.gray600),
              ),
            ),
            _TimeText(timeText, unread: unread),
            if (onMore != null) PostMoreButton(onTap: onMore!),
          ],
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(children: _spans()),
          style: const TextStyle(fontSize: T.caption, height: 1.625, fontWeight: FontWeight.w500, color: Ds.gray800),
        ),
        if (footer != null) ...[const SizedBox(height: 12), footer!],
      ],
    ),
  );
}

/// FeedCard · observation: 관찰 기록 · 감각 메모.
class ObservationFeedCard extends StatelessWidget {
  const ObservationFeedCard({
    super.key,
    required this.classTag,
    required this.name,
    required this.author,
    required this.timeText,
    required this.body,
    this.onName,
    this.onTap,
    this.unread = false,
    this.avatar,
    this.onMore,
    this.footer,
  });
  final String classTag;
  final String name;
  final Widget? avatar;
  final VoidCallback? onMore;

  /// 아래 줄 ("확인해 주세요" 등).
  final Widget? footer;

  /// 이름 옆 글. 예: '담임 이수진, 김하늘' (별님카드와 같다)
  final String author;
  final String timeText;
  final String body;
  final VoidCallback? onName;
  final VoidCallback? onTap;
  final bool unread;

  @override
  Widget build(BuildContext context) => DsCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headRow(
          [
            _residentHead(classTag: classTag, name: name, sub: author, avatar: avatar, onName: onName),
            _TimeText(timeText, unread: unread),
            if (onMore != null) PostMoreButton(onTap: onMore!),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Ds.gray50, borderRadius: BorderRadius.circular(Radii.inner)),
          child: Text(
            '"$body"',
            style: const TextStyle(fontSize: T.caption, height: 1.625, color: Ds.gray700),
          ),
        ),
        if (footer != null) ...[const SizedBox(height: 12), footer!],
      ],
    ),
  );
}

// ── Fab

class WriteFab extends StatelessWidget {
  const WriteFab({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HoButton(
    '기록하기',
    onTap: onTap,
    bg: Ds.violet500,
    fg: Colors.white,
    height: 48,
    hPad: 20,
    radius: Radii.pill,
    fontSize: T.body,
    weight: FontWeight.w700,
    icon: Icons.edit_outlined,
    iconSize: 19,
    gap: 6,
    shadow: Ds.shadowPrimary,
    pressScale: 0.95,
  );
}

/// 거른 결과가 비었을 때.
class HoEmpty extends StatelessWidget {
  const HoEmpty(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Center(
      child: Text(
        text,
        style: const TextStyle(fontSize: T.body, color: Ds.gray500),
      ),
    ),
  );
}

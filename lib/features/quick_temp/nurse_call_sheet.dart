// [간호쌤 호출]: 체온 측정 화면 · 기록 직후 알림 시트에 있는 버튼.
// 누르면 "호출할까요?" 동의 팝업(가운데 창) → [호출하기]를 눌러야 호출이 간다 (자동으로 가지 않는다).
// 호출하면 버튼이 빨갛게 빛나며 "호출 중". 다시 누르면 "취소할까요?" 확인 창 → 취소.
// 호출은 의료 호출함(간호사)에 가고, 별님카드에 "간호사 호출" · "간호사 호출 취소" 기록이 남는다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/judgment.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';

/// 빠른 이유 (여러 개 고를 수 있다. 고르지 않아도 호출할 수 있다).
const nurseCallReasons = ['열이 나요', '기침·콧물', '구토·설사', '아파해요', '다쳤어요', '식사를 못 해요', '기타'];

/// 이유를 고르지 않았을 때 호출함에 보이는 글.
const nurseCallDefaultReason = '간호 선생님 확인 요청';

/// 호출 동의 팝업 ([호출 취소] 팝업과 같은 가운데 창). 보냈으면 true.
Future<bool> showNurseCallSheet(BuildContext context, String residentId) async {
  final sent = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      child: NurseCallSheet(residentId: residentId),
    ),
  );
  return sent ?? false;
}

/// 호출 취소 확인 창. 취소했으면 true.
Future<bool> confirmCancelNurseCall(BuildContext context, WidgetRef ref, MedicalCall call) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('간호 선생님 호출을 취소할까요?'),
      content: Text(
        '${hhmm(call.createdAt)}에 보낸 호출이 "취소됨"으로 바뀌어요.'
        '${call.forwarded ? '\n의료진에게 이미 전달된 호출이라 의료진 채팅에도 취소가 남아요.' : ''}',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('아니요')),
        FilledButton(
          key: const Key('nurse-call-cancel-confirm'),
          style: FilledButton.styleFrom(backgroundColor: Ds.red500),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('호출 취소'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  ref.read(repoProvider).cancelCall(call.id, by: ref.read(currentUserProvider));
  HapticFeedback.mediumImpact();
  return true;
}

class NurseCallSheet extends ConsumerStatefulWidget {
  const NurseCallSheet({super.key, required this.residentId});
  final String residentId;

  @override
  ConsumerState<NurseCallSheet> createState() => _NurseCallSheetState();
}

class _NurseCallSheetState extends ConsumerState<NurseCallSheet> {
  final _picked = <String>{};
  final _memo = TextEditingController();

  @override
  void initState() {
    super.initState();
    _memo.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  String get _reason {
    final chips = [for (final r in nurseCallReasons) if (_picked.contains(r)) r];
    final memo = _memo.text.trim();
    final text = [if (chips.isNotEmpty) chips.join(', '), if (memo.isNotEmpty) memo].join('. ');
    return text.isEmpty ? nurseCallDefaultReason : text;
  }

  void _send() {
    ref.read(repoProvider).callNurse(residentId: widget.residentId, by: ref.read(currentUserProvider), reason: _reason);
    HapticFeedback.heavyImpact();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final r = repo.resident(widget.residentId);
    final latest = repo.latestOf(r.id);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Text('간호 선생님을 호출할까요?',
              style: TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
          const SizedBox(height: 4),
          Text(
            '${repo.classOf(r.classId).name} ${r.name} 별님'
            '${latest == null ? '' : ' · 최근 체온 ${formatTemp(latest.value)}° (${hhmm(latest.measuredAt)})'}',
            style: const TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray600),
          ),
          const SizedBox(height: 20),
          const Text('무슨 일인가요? (선택)', style: TextStyle(fontSize: T.body, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final reason in nurseCallReasons)
              DsChip(
                label: reason,
                selected: _picked.contains(reason),
                onTap: () => setState(() => _picked.contains(reason) ? _picked.remove(reason) : _picked.add(reason)),
              ),
          ]),
          const SizedBox(height: 16),
          TextField(
            key: const Key('nurse-call-memo'),
            controller: _memo,
            maxLines: 3,
            minLines: 2,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(hintText: '자세한 내용 (선택)'),
          ),
          const SizedBox(height: 12),
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline_rounded, size: 16, color: Ds.gray500),
            SizedBox(width: 6),
            Expanded(
              child: Text('[호출하기]를 누르면 의료 호출함(간호사)에 바로 알림이 가고, 별님카드에 호출 기록이 남아요. 잘못 눌렀으면 버튼을 다시 눌러 취소할 수 있어요.',
                  style: TextStyle(fontSize: T.caption, height: 1.5, color: Ds.gray500)),
            ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: DsButton('취소', kind: DsButtonKind.gray, height: 52, expand: true, onPressed: () => Navigator.of(context).pop(false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: DsButton(
                '호출하기',
                key: const Key('nurse-call-send'),
                kind: DsButtonKind.danger,
                icon: Icons.notifications_active_rounded,
                height: 52,
                expand: true,
                onPressed: _send,
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// [간호쌤 호출] 버튼. 호출 중이면 빨갛게 빛나고, 누르면 취소를 묻는다.
class NurseCallButton extends ConsumerStatefulWidget {
  const NurseCallButton({super.key, required this.residentId, this.onToast, this.expand = false});

  /// 별님을 아직 안 골랐으면 null (누를 수 없음).
  final String? residentId;
  final ValueChanged<String>? onToast;

  /// 폭을 꽉 채운다 (기록 직후 알림 시트).
  final bool expand;

  @override
  ConsumerState<NurseCallButton> createState() => _NurseCallButtonState();
}

class _NurseCallButtonState extends ConsumerState<NurseCallButton> with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool _down = false;

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  Future<void> _tap(MedicalCall? active) async {
    final rid = widget.residentId;
    if (rid == null) return;
    HapticFeedback.selectionClick();
    if (active == null) {
      final sent = await showNurseCallSheet(context, rid);
      if (sent) widget.onToast?.call('간호 선생님께 호출했어요 · 별님카드에 남겼어요');
    } else {
      final canceled = await confirmCancelNurseCall(context, ref, active);
      if (canceled) widget.onToast?.call('호출을 취소했어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final rid = widget.residentId;
    final active = rid == null ? null : repo.openCallOf(rid);
    final on = active != null;
    final still = MediaQuery.disableAnimationsOf(context);
    if (on && !still && !_glow.isAnimating) {
      _glow.repeat(reverse: true);
    } else if ((!on || still) && _glow.isAnimating) {
      _glow.stop();
      _glow.value = 0;
    }

    final label = rid == null
        ? '별님을 고르면 간호쌤을 부를 수 있어요'
        : on
            ? '간호쌤 호출 중 · ${hhmm(active.createdAt)}'
            : '간호쌤 호출';
    final fg = rid == null ? Ds.gray400 : (on ? Colors.white : Ds.red500);
    final bg = rid == null ? Colors.transparent : (on ? Ds.red500 : Ds.red50);
    final border = rid == null ? Ds.gray200 : (on ? Ds.red500 : Ds.borderDanger);

    final button = AnimatedBuilder(
      animation: _glow,
      builder: (context, child) {
        final g = on ? (still ? 0.6 : Curves.easeInOut.transform(_glow.value)) : 0.0;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: border, width: on ? 2 : 1),
            boxShadow: on
                ? [
                    BoxShadow(color: Ds.red500.withValues(alpha: 0.25 + 0.3 * g), blurRadius: 10 + 14 * g, spreadRadius: 1 + 4 * g),
                  ]
                : null,
          ),
          child: child,
        );
      },
      child: Row(mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(on ? Icons.notifications_active_rounded : Icons.medical_services_rounded, size: 18, color: fg),
        const SizedBox(width: 8),
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: T.body, fontWeight: FontWeight.w700, color: fg)),
        ),
        if (on) ...[
          const SizedBox(width: 8),
          Text('누르면 취소', style: TextStyle(fontSize: T.micro, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.85))),
        ],
      ]),
    );

    return Semantics(
      button: true,
      enabled: rid != null,
      toggled: on,
      label: rid == null
          ? '간호쌤 호출 (별님을 먼저 고르세요)'
          : on
              ? '${repo.resident(rid).name} 별님 간호쌤 호출 중. 누르면 취소'
              : '${repo.resident(rid).name} 별님 간호쌤 호출',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('qt-nurse-call'),
        behavior: HitTestBehavior.opaque,
        onTapDown: rid == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: rid == null ? null : () => _tap(active),
        child: AnimatedScale(
          scale: _down ? 0.95 : 1,
          duration: Duration(milliseconds: _down ? 90 : 320),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: button,
        ),
      ),
    );
  }
}

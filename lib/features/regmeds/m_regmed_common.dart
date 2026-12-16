// 정기약 (휴대폰 화면): 여러 화면이 같이 쓰는 작은 부품.
import 'package:flutter/material.dart';

import '../../core/ds.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import 'regmed_store.dart';

/// 휴대폰의 정기약은 모든 선생님에게 보인다.
/// 고칠 수 있는 사람(간호 선생님 · 관리자)은 서버가 정한다 ([RegMedStore.canEdit]). 다른 선생님은 내 담당 별님 것을 보기만 한다.
bool regMedVisibleTo(InMemoryRepository repo, String userId) => true;

/// 정기약에 보이는 별님: 고칠 수 있으면 모든 별님, 보기만 하면 내 담당 반의 별님.
Iterable<String> regMedResidentIds(InMemoryRepository repo, RegMedStore store, String userId) {
  if (store.canEdit) return repo.residents.map((r) => r.id);
  final mine = repo.myClasses(userId);
  return [for (final r in repo.residents) if (mine.contains(r.classId)) r.id];
}

/// 남은 날 색 (앱의 빨강 · 주황 · 회색 꼬리표 색 그대로).
(Color, Color) regToneColors(RegTone tone) => DsTag.colors(switch (tone) {
      RegTone.red => TagTone.red,
      RegTone.orange => TagTone.orange,
      RegTone.gray => TagTone.gray,
    });

/// 남은 날 알약: "3일" · "3일 남음" · "일수 입력".
class RegLeftPill extends StatelessWidget {
  const RegLeftPill(this.text, {super.key, required this.tone, this.minWidth = 0, this.fontSize = T.label});
  final String text;
  final RegTone tone;
  final double minWidth;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = regToneColors(tone);
    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Text(text,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: fontSize, height: 1.35, fontWeight: FontWeight.w700, color: fg, fontFeatures: tabular)),
    );
  }
}

/// 가운데 창의 아래 단추 줄: 회색(1) + 보라(2). (간호쌤 호출 창과 같은 모양)
class RegDialogButtons extends StatelessWidget {
  const RegDialogButtons({
    super.key,
    required this.cancelLabel,
    required this.okLabel,
    required this.onCancel,
    required this.onOk,
    this.okKey,
    this.cancelKey,
  });
  final String cancelLabel;
  final String okLabel;
  final VoidCallback? onCancel;
  final VoidCallback? onOk;
  final Key? okKey;
  final Key? cancelKey;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: DsButton(cancelLabel, key: cancelKey, kind: DsButtonKind.gray, height: 52, expand: true, onPressed: onCancel)),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: DsButton(okLabel, key: okKey, height: 52, expand: true, onPressed: onOk)),
      ]);
}

/// 저장이 안 됐을 때의 안내 (빨간 느낌표).
void showRegError(BuildContext context, String message) =>
    showDsToast(context, message, icon: Icons.error_outline_rounded, iconColor: Ds.red500);

/// 파란 상자: "가장 늦게 떨어지는 날  12월 19일 (토)". 글자가 커서 한 줄에 안 들어가면 날짜가 아래로 내려간다.
class RegDueBox extends StatelessWidget {
  const RegDueBox({super.key, required this.label, required this.date});
  final String label;
  final DateTime date;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Ds.blue50, borderRadius: BorderRadius.circular(14)),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 2,
          children: [
            Text(label, style: const TextStyle(fontSize: T.label, height: 1.5, fontWeight: FontWeight.w500, color: Ds.gray800)),
            Text(monthDayWeek(date),
                style: const TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w700, color: Ds.blue600, fontFeatures: tabular)),
          ],
        ),
      );
}

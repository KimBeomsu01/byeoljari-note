// "확인해 주세요" 글의 [확인했어요] 줄 — 인수인계 · 글 상세 · 별님카드 타임라인에서 똑같이 쓴다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import 'handover_cards.dart';

class EntryConfirmBar extends ConsumerWidget {
  const EntryConfirmBar(this.entry, {super.key});
  final Entry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final e = entry;
    final targets = repo.confirmTargets(e);
    final confirmed = repo.isConfirmed(e.id, me);
    return ConfirmBar(
      waiting: [for (final t in targets) if (!repo.isConfirmed(e.id, t)) repo.staff(t).name],
      isTarget: targets.contains(me) && !confirmed,
      confirmed: confirmed,
      // 쓴 사람과 간호 선생님 · 관리자 역할에게는 [확인했어요]가 없다.
      showButton: e.authorId != me && repo.isHomeroomRole(me),
      onConfirm: () {
        repo.confirm(e.id, me);
        showDsToast(context, '확인했다고 알렸어요');
      },
    );
  }
}

// 정기약 목록 (휴대폰): [처방전 올리기] + "2주 안에 떨어져요" · "여유 있어요" 두 묶음.
// 별님마다 한 줄: 이름 · (예약) · 기준 날짜 · 남은 날. 누르면 그 별님의 정기약 화면이 열린다.
// 보기만 하는 선생님(간호 선생님 · 관리자가 아닌)에게는 [처방전 올리기]가 없고 내 담당 별님만 나온다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/font_scale.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import 'm_regmed_common.dart';
import 'm_regmed_detail.dart';
import 'm_regmed_upload.dart';
import 'regmed_store.dart';

Future<void> openRegMeds(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegMedListScreen()));

class RegMedListScreen extends ConsumerStatefulWidget {
  const RegMedListScreen({super.key});

  @override
  ConsumerState<RegMedListScreen> createState() => _RegMedListScreenState();
}

class _RegMedListScreenState extends ConsumerState<RegMedListScreen> {
  /// "여유 있어요" 묶음을 접었다.
  bool _restFolded = false;

  @override
  void initState() {
    super.initState();
    // 열 때마다 새로 불러온다 (PC에서 고친 것이 보이게).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(regMedStoreProvider).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    // 보기만 하는 선생님: [처방전 올리기]가 없고, 내 담당 별님만 나온다.
    final canEdit = store.canEdit;
    final rows = store.rows(regMedResidentIds(repo, store, ref.watch(currentUserProvider)));
    final urgent = [for (final r in rows) if (r.urgent) r];
    final rest = [for (final r in rows) if (!r.urgent) r];
    final allDone = store.allDoneIds(regMedResidentIds(repo, store, ref.watch(currentUserProvider)));

    return Scaffold(
      backgroundColor: Ds.bg,
      appBar: AppBar(title: const Text('정기약')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (canEdit)
            DsButton('처방전 올리기',
                key: const Key('regmed-upload'),
                icon: Icons.photo_camera_outlined,
                kind: DsButtonKind.tonal,
                height: 52,
                expand: true,
                onPressed: store.loaded ? () => startRegMedUpload(context, ref) : null),
          if (!store.loaded) ...[
            const SizedBox(height: 24),
            if (store.loadError == null)
              const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: Ds.gray300)))
            else
              DsCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(store.loadError!, style: const TextStyle(fontSize: T.body, height: 1.6, color: Ds.gray600)),
                  const SizedBox(height: 14),
                  DsButton('다시 하기', kind: DsButtonKind.gray, height: 48, expand: true, onPressed: store.loading ? null : store.load),
                ]),
              ),
          ] else if (rows.isEmpty && allDone.isEmpty) ...[
            const SizedBox(height: 24),
            DsCard(
              child: Text(canEdit ? '아직 정기약이 없어요.\n위 [처방전 올리기]로 처방전을 올려 주세요.' : '담당 별님의 정기약이 아직 없어요.',
                  key: const Key('regmed-empty'),
                  style: const TextStyle(fontSize: T.body, height: 1.6, color: Ds.gray500)),
            ),
          ] else ...[
            _GroupTitle(key: const Key('regmed-group-urgent'), dot: Ds.red500, text: '2주 안에 떨어져요 ${urgent.length}명'),
            if (urgent.isNotEmpty) _RowsCard(rows: urgent),
            _GroupTitle(
              key: const Key('regmed-group-rest'),
              dot: Ds.gray400,
              text: '여유 있어요 ${rest.length}명',
              folded: rest.isEmpty ? null : _restFolded,
              onTap: rest.isEmpty ? null : () => setState(() => _restFolded = !_restFolded),
            ),
            if (rest.isNotEmpty && !_restFolded) _RowsCard(rows: rest),
            // 약을 모두 완료한 별님: 목록에서 사라지지 않고 여기 남는다 (눌러서 다시 보고 돌려보낸다).
            if (allDone.isNotEmpty) ...[
              _GroupTitle(key: const Key('regmed-group-done'), dot: Ds.gray300, text: '모두 완료했어요 ${allDone.length}명'),
              DsCard(
                shadow: Ds.shadowCard,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (final (i, id) in allDone.indexed) ...[
                    if (i > 0) const Divider(height: 1, thickness: 1, indent: 20, endIndent: 16, color: Ds.gray100),
                    InkWell(
                      key: Key('regmed-row-$id'),
                      onTap: () => openRegMedDetail(context, id),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 6, 16, 6),
                          child: Row(children: [
                            Expanded(
                              child: Text(repo.resident(id).name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w600, color: Ds.gray900)),
                            ),
                            const SizedBox(width: 8),
                            Text('완료 ${store.doneOf(id).length}개',
                                style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray500)),
                          ]),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 묶음 제목: 색 점 + 글 (+ 접는 화살표).
class _GroupTitle extends StatelessWidget {
  const _GroupTitle({super.key, required this.dot, required this.text, this.folded, this.onTap});
  final Color dot;
  final String text;

  /// null 이면 접을 수 없는 묶음.
  final bool? folded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: T.body, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
        ),
        if (folded != null) Icon(folded! ? Icons.expand_more_rounded : Icons.expand_less_rounded, size: 24, color: Ds.gray500),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: onTap == null
          ? row
          : Semantics(
              button: true,
              expanded: !folded!,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row),
            ),
    );
  }
}

class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.rows});
  final List<RegRow> rows;

  @override
  Widget build(BuildContext context) => DsCard(
        shadow: Ds.shadowCard,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 20, endIndent: 16, color: Ds.gray100),
            _ResidentRow(row: row),
          ],
        ]),
      );
}

/// 별님 한 줄: 이름 · (예약) · 기준 날짜 · 남은 날.
class _ResidentRow extends ConsumerWidget {
  const _ResidentRow({required this.row});
  final RegRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final today = ref.watch(regMedStoreProvider).today;
    final name = repo.resident(row.residentId).name;
    final plan = row.plan;
    final step = fontStepOf(context);

    Widget? planText;
    if (plan != null) {
      final d = parseYmd(plan.date);
      final past = d.isBefore(today);
      final words = past
          ? '${d.month}/${d.day} 예약 지남'
          : '${d.month}/${d.day} ${plan.hospital.isEmpty ? '' : '${plan.hospital} '}예약';
      planText = Text(words,
          key: Key('regmed-plan-${row.residentId}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: T.caption, height: 1.4, fontWeight: FontWeight.w700, color: past ? Ds.gray500 : const Color(0xFF067A4C)));
    }
    final nameText = Text(name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w600, color: Ds.gray900));

    return InkWell(
      key: Key('regmed-row-${row.residentId}'),
      onTap: () => openRegMedDetail(context, row.residentId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 16, 6),
          child: Row(children: [
            Expanded(
              // 글자를 키우면 한 줄에 다 안 들어가서 예약은 이름 아래로 내린다.
              child: planText == null
                  ? nameText
                  : step == 0
                      ? Row(children: [
                          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: nameText),
                          const SizedBox(width: 8),
                          Flexible(child: planText),
                        ])
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [nameText, planText]),
            ),
            const SizedBox(width: 8),
            // 날짜 · 남은 날은 자리가 좁아 한 단계까지만 커진다.
            FontCap(
              maxStep: 1,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(monthDay(row.refDue),
                    maxLines: 1,
                    style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray700, fontFeatures: tabular)),
                const SizedBox(width: 8),
                RegLeftPill(leftShort(row.refLeft), key: Key('regmed-left-${row.residentId}'), tone: row.tone, minWidth: 52),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// 기록(게시글) 한 건을 한 화면에 크게 본다. 인수인계 · 별님카드에서 글을 누르면 열린다.
// 내가 쓴 글이면 [수정] · [삭제]. 체온 기록은 [다시 재기] · [잘못 잰 값] (기록은 지우지 않고 무효 표시).
// 댓글 기능은 없다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/class_guard.dart';
import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import '../quick_temp/quick_temp_controller.dart';
import 'entry_confirm_bar.dart';

/// 글 한 건 화면 열기.
Future<void> openEntryDetail(BuildContext context, String entryId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EntryDetailScreen(entryId: entryId)));

/// 글 종류 이름 (머리 · 꼬리표).
String entryKindName(Entry e) {
  if (e.measurementId != null) return '체온 기록';
  if (e.scope == EntryScope.facility) return '전체 공지';
  return e.kindLabel;
}

/// 카드의 "⋯": 수정 · 삭제를 고르는 시트.
Future<void> showPostActions(BuildContext context, WidgetRef ref, String entryId) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            key: const Key('post-edit'),
            leading: const Icon(Icons.edit_outlined, color: Ds.gray800),
            title: const Text('수정'),
            onTap: () => Navigator.pop(sheet, 'edit'),
          ),
          ListTile(
            key: const Key('post-delete'),
            leading: const Icon(Icons.delete_outline_rounded, color: Ds.red500),
            title: const Text('삭제', style: TextStyle(color: Ds.red500)),
            onTap: () => Navigator.pop(sheet, 'delete'),
          ),
        ]),
      ),
    ),
  );
  if (!context.mounted || pick == null) return;
  final e = ref.read(repoProvider).entry(entryId);
  if (pick == 'edit') await editPost(context, ref, e);
  if (pick == 'delete') await deletePost(context, ref, e);
}

/// 글 고치기 (제목이 있던 글은 제목도). 저장하면 true.
Future<bool> editPost(BuildContext context, WidgetRef ref, Entry e) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EditSheet(entry: e),
  );
  if (saved == true && context.mounted) showDsToast(context, '글을 고쳤어요');
  return saved == true;
}

/// 글 지우기 (확인 후). 기록은 숨김 표시만 하고 남는다. 지웠으면 true.
Future<bool> deletePost(BuildContext context, WidgetRef ref, Entry e) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('이 글을 삭제할까요?'),
      content: const Text('인수인계와 별님카드에서 보이지 않게 돼요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
        FilledButton(
          key: const Key('post-delete-confirm'),
          style: FilledButton.styleFrom(backgroundColor: Ds.red500),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('삭제'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  final repo = ref.read(repoProvider);
  repo.deleteEntry(e.id, by: ref.read(currentUserProvider), at: repo.now());
  HapticFeedback.mediumImpact();
  if (context.mounted) showDsToast(context, '글을 삭제했어요');
  return true;
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({required this.entry});
  final Entry entry;

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final _title = TextEditingController(text: widget.entry.title ?? '');
  late final _body = TextEditingController(text: widget.entry.body ?? '');
  bool get _hasTitle => (widget.entry.title ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _body.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _save() {
    final repo = ref.read(repoProvider);
    repo.editEntry(
      widget.entry.id,
      body: _body.text.trim(),
      title: _hasTitle ? _title.text.trim() : null,
      by: ref.read(currentUserProvider),
      at: repo.now(),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('글 수정', style: TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
          const SizedBox(height: 16),
          if (_hasTitle) ...[
            TextField(controller: _title, decoration: const InputDecoration(hintText: '제목')),
            const SizedBox(height: 10),
          ],
          TextField(
            key: const Key('post-edit-body'),
            controller: _body,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(hintText: '내용'),
          ),
          const SizedBox(height: 8),
          const Text('고치기 전 내용은 수정 이력으로 남아요.', style: TextStyle(fontSize: T.caption, height: 1.5, color: Ds.gray500)),
          const SizedBox(height: 16),
          DsButton('저장',
              key: const Key('post-edit-save'), expand: true, height: 52, onPressed: _body.text.trim().isEmpty ? null : _save),
        ]),
      ),
    );
  }
}

class EntryDetailScreen extends ConsumerStatefulWidget {
  const EntryDetailScreen({super.key, required this.entryId});
  final String entryId;

  @override
  ConsumerState<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends ConsumerState<EntryDetailScreen> {
  @override
  void initState() {
    super.initState();
    // 열어 보면 읽음.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final repo = ref.read(repoProvider);
      repo.markRead(widget.entryId, ref.read(currentUserProvider), repo.now());
    });
  }

  String _when(DateTime t) => '${t.month}월 ${t.day}일 ${hhmm(t)}';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final e = repo.entryOrNull(widget.entryId);
    final name = e == null ? '기록' : entryKindName(e);

    return Scaffold(
      backgroundColor: Ds.bg,
      appBar: AppBar(title: Text(name)),
      body: e == null || e.isDeleted
          ? const Center(child: Text('삭제된 글이에요', style: TextStyle(fontSize: T.body, color: Ds.gray500)))
          : _body(repo, me, e),
    );
  }

  Widget _body(InMemoryRepository repo, String me, Entry e) {
    final rid = e.residentId;
    final r = rid == null ? null : repo.resident(rid);
    final classId = e.classId ?? r?.classId;
    final cls = classId == null ? null : repo.classOf(classId);
    final author = repo.staff(e.authorId);
    final m = e.measurementId == null ? null : repo.measurementsOf(rid ?? '').where((x) => x.id == e.measurementId).firstOrNull;
    final views = repo.viewCount(e);
    final canEdit = repo.canEditEntry(e, me);
    final canFixTemp = m != null && !m.isVoided && m.recordedBy == me;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 32 + bottom),
      children: [
        DsCard(
          shadow: Ds.shadowCard,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DsTag(e.scope == EntryScope.facility ? '전체' : (cls?.name ?? ''), tone: TagTone.blue),
              if (r != null)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  ResidentCircle(label: r.shortName, url: repo.profilePhotoOf(r.id)?.url, size: 28),
                  const SizedBox(width: 6),
                  Text(r.name, style: const TextStyle(fontSize: T.bodyLg, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
                ]),
            ]),
            const SizedBox(height: 10),
            Text(
              '${author.displayName} · ${_when(e.createdAt)}${e.updatedAt != null ? ' · 수정됨' : ''}',
              style: const TextStyle(fontSize: T.caption, height: 1.5, color: Ds.gray500, fontFeatures: tabular),
            ),
            if (m != null) ...[
              const SizedBox(height: 14),
              DsInset(
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(fmtC(m.value),
                      style: TextStyle(
                        fontSize: T.headline,
                        height: 1.33,
                        fontWeight: FontWeight.w700,
                        color: m.isVoided ? Ds.gray400 : Ds.gray900,
                        decoration: m.isVoided ? TextDecoration.lineThrough : null,
                        fontFeatures: tabular,
                      )),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m.isVoided ? '${m.voidReason ?? '잘못 잰 값'} · 무효' : '${diffWords(repo.diffOf(m))} · 평소 ${fmtC(repo.baselineBefore(m).value)}',
                      style: TextStyle(fontSize: T.caption, height: 1.5, fontWeight: FontWeight.w600, color: m.isVoided ? Ds.gray500 : deviationColor(repo.sideOf(m))),
                    ),
                  ),
                ]),
              ),
            ],
            if ((e.title ?? '').isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(e.title!, style: const TextStyle(fontSize: T.title, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
            ],
            if ((e.body ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(e.body!, style: const TextStyle(fontSize: T.bodyMd, height: 1.7, fontWeight: FontWeight.w500, color: Ds.gray800)),
            ],
            if (e.photoCount > 0) ...[
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.photo_outlined, size: 16, color: Ds.gray500),
                const SizedBox(width: 4),
                Text('사진 ${e.photoCount}장', style: const TextStyle(fontSize: T.caption, color: Ds.gray500)),
              ]),
            ],
            if (e.task != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                Icon(e.task!.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 18, color: e.task!.done ? Ds.blue500 : Ds.gray400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    e.task!.done ? '${e.task!.label} 완료${e.task!.doneAt != null ? ' · ${hhmm(e.task!.doneAt!)}' : ''}' : '할 일 · ${e.task!.label}',
                    style: const TextStyle(fontSize: T.caption, height: 1.5, fontWeight: FontWeight.w600, color: Ds.gray700),
                  ),
                ),
              ]),
            ],
            if (e.needsConfirm) ...[const SizedBox(height: 16), EntryConfirmBar(e)],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Ds.gray100))),
              child: Row(children: [
                Semantics(
                  label: '본 사람 $views명',
                  child: Row(key: const Key('detail-views'), mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.visibility_outlined, size: 16, color: Ds.gray500),
                    const SizedBox(width: 4),
                    Text('$views', style: const TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray600)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
        if (e.revisions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('수정 ${e.revisions.length}번 · 마지막 ${_when(e.updatedAt ?? e.revisions.last.editedAt)}',
                style: const TextStyle(fontSize: T.caption, color: Ds.gray500)),
          ),
        ],
        if (canEdit) ...[
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: DsButton('수정',
                  key: const Key('detail-edit'),
                  kind: DsButtonKind.gray,
                  icon: Icons.edit_outlined,
                  height: 52,
                  expand: true,
                  onPressed: () => editPost(context, ref, e)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DsButton('삭제', key: const Key('detail-delete'), kind: DsButtonKind.outline, icon: Icons.delete_outline_rounded, height: 52, expand: true,
                  onPressed: () async {
                if (await deletePost(context, ref, e) && mounted) Navigator.of(context).pop();
              }),
            ),
          ]),
        ],
        if (canFixTemp) ...[
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: DsButton('다시 재기', kind: DsButtonKind.gray, icon: Icons.thermostat_rounded, height: 52, expand: true, onPressed: () {
                if (blockedWithoutClass(context, ref)) return;
                Navigator.of(context).pop();
                ref.read(quickTempProvider.notifier).openFor(m.residentId);
              }),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DsButton('잘못 잰 값', kind: DsButtonKind.outline, icon: Icons.block_rounded, height: 52, expand: true,
                  onPressed: () => _voidTemp(repo, me, m)),
            ),
          ]),
          const SizedBox(height: 8),
          const Text('체온 기록은 지우지 않고 "무효"로 남겨요.', textAlign: TextAlign.center, style: TextStyle(fontSize: T.caption, color: Ds.gray500)),
        ],
      ],
    );
  }

  /// 잘못 잰 체온: 지우지 않고 무효 표시. 이 측정으로 새로 생긴 이상 건은 오측정으로 끝낸다.
  Future<void> _voidTemp(InMemoryRepository repo, String me, Measurement m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${fmtC(m.value)}를 잘못 잰 값으로 표시할까요?'),
        content: const Text('기록은 남고 "무효"로 보여요. 다시 재려면 [다시 재기]를 눌러 주세요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('무효로 표시')),
        ],
      ),
    );
    if (ok != true) return;
    final at = repo.now();
    repo.voidMeasurement(m.id, by: me, at: at);
    final c = m.caseId == null ? null : repo.allCases.where((x) => x.id == m.caseId).firstOrNull;
    if (c != null && c.isOpen && c.firstMeasurementId == m.id) repo.close(c.id, me, at, '잘못 잰 값 (오측정)');
    if (mounted) showDsToast(context, '잘못 잰 값으로 표시했어요');
  }
}

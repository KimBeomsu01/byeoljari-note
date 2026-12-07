// 복약 가이드: 시설 전체에 보이는 한 장. 글 · 사진 · PDF 블록을 섞어 쓴다.
// - 보기: 모든 선생님. 사진은 바로, PDF는 페이지마다 그림으로 바로 보인다 (웹, pdf.js).
// - 고치기: 간호 선생님 · 관리자. 아래 [블록 추가하기] → 글 · 사진 · PDF, 블록 오른쪽 위 [편집] → 수정 · 위로 · 아래로 · 삭제.
// 투약 용량 계산 · 추천은 하지 않는다. 쓴 글과 올린 파일을 그대로 보여 준다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/pdf.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';

Future<void> openMedGuide(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MedGuideScreen()));

class MedGuideScreen extends StatelessWidget {
  const MedGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Ds.bg,
        appBar: AppBar(title: const Text('복약 가이드')),
        body: MedGuideView(padding: EdgeInsets.fromLTRB(20, 8, 20, 32 + MediaQuery.paddingOf(context).bottom)),
      );
}

/// 복약 가이드 본문 (앱 화면 · 관리자 페이지가 같이 쓴다).
class MedGuideView extends ConsumerStatefulWidget {
  const MedGuideView({super.key, this.padding = const EdgeInsets.all(20), this.maxWidth = 720});
  final EdgeInsets padding;
  final double maxWidth;

  @override
  ConsumerState<MedGuideView> createState() => _MedGuideViewState();
}

class _MedGuideViewState extends ConsumerState<MedGuideView> {
  bool _busy = false;

  InMemoryRepository get _repo => ref.read(repoProvider);
  String get _me => ref.read(currentUserProvider);

  void _save(List<MedGuideBlock> blocks, String toast) {
    _repo.saveMedGuideBlocks(blocks, by: _me);
    showDsToast(context, toast);
  }

  Future<String?> _editText(String initial) {
    final c = TextEditingController(text: initial);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('글', style: TextStyle(fontSize: T.title, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('med-block-text'),
            controller: c,
            autofocus: true,
            minLines: 5,
            maxLines: 14,
            style: const TextStyle(fontSize: T.bodyMd, height: 1.6),
            decoration: const InputDecoration(hintText: '예: 아침 약은 식후 30분에 드려요.'),
          ),
          const SizedBox(height: 14),
          DsButton('저장', key: const Key('med-block-save'), height: 52, expand: true, onPressed: () => Navigator.pop(sheet, c.text.trim())),
        ]),
      ),
    );
  }

  /// 사진 · PDF를 골라 서버에 올린다. (주소, 파일 이름)
  Future<(String, String?)?> _pickFile(MedBlockType type) async {
    setState(() => _busy = true);
    try {
      if (type == MedBlockType.image) {
        final picked = await ref.read(photoPickerProvider)();
        if (picked == null) return null;
        return (await ref.read(photoUploadProvider)(picked), null);
      }
      final pdf = await pickPdf();
      if (pdf == null) return null;
      return (await ref.read(photoUploadProvider)(pdf.url), pdf.name);
    } catch (e) {
      if (mounted) {
        showDsToast(context, '파일을 올리지 못했어요. 다시 해 주세요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final type = await showModalBottomSheet<MedBlockType>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              key: const Key('med-add-text'),
              leading: const Icon(Icons.notes_rounded, color: Ds.violet500),
              title: const Text('글'),
              onTap: () => Navigator.pop(sheet, MedBlockType.text),
            ),
            ListTile(
              key: const Key('med-add-image'),
              leading: const Icon(Icons.image_outlined, color: Ds.violet500),
              title: const Text('사진'),
              onTap: () => Navigator.pop(sheet, MedBlockType.image),
            ),
            ListTile(
              key: const Key('med-add-pdf'),
              leading: const Icon(Icons.picture_as_pdf_outlined, color: Ds.violet500),
              title: const Text('PDF'),
              subtitle: kIsWeb ? null : const Text('PDF는 웹에서 올려 주세요'),
              enabled: kIsWeb,
              onTap: () => Navigator.pop(sheet, MedBlockType.pdf),
            ),
          ]),
        ),
      ),
    );
    if (type == null || !mounted) return;
    final blocks = [..._repo.medGuideBlocks];
    if (type == MedBlockType.text) {
      final text = await _editText('');
      if (text == null || text.isEmpty) return;
      blocks.add(MedGuideBlock(id: _repo.newBlockId(), type: type, text: text));
    } else {
      final file = await _pickFile(type);
      if (file == null) return;
      blocks.add(MedGuideBlock(id: _repo.newBlockId(), type: type, url: file.$1, name: file.$2));
    }
    if (mounted) _save(blocks, '블록을 추가했어요');
  }

  Future<void> _menu(MedGuideBlock b, String action) async {
    final blocks = [..._repo.medGuideBlocks];
    final i = blocks.indexWhere((x) => x.id == b.id);
    if (i < 0) return;
    switch (action) {
      case 'edit':
        if (b.type == MedBlockType.text) {
          final text = await _editText(b.text);
          if (text == null || text.isEmpty) return;
          blocks[i] = b.copyWith(text: text);
        } else {
          final file = await _pickFile(b.type);
          if (file == null) return;
          blocks[i] = b.copyWith(url: file.$1, name: file.$2);
        }
        if (mounted) _save(blocks, '블록을 고쳤어요');
      case 'up' when i > 0:
        blocks.insert(i - 1, blocks.removeAt(i));
        _save(blocks, '위로 옮겼어요');
      case 'down' when i < blocks.length - 1:
        blocks.insert(i + 1, blocks.removeAt(i));
        _save(blocks, '아래로 옮겼어요');
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('이 블록을 지울까요?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
              FilledButton(
                  key: const Key('med-block-delete-ok'),
                  style: FilledButton.styleFrom(backgroundColor: Ds.red500),
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('지우기')),
            ],
          ),
        );
        if (ok != true) return;
        blocks.removeAt(i);
        if (mounted) _save(blocks, '블록을 지웠어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final g = repo.medGuide;
    final blocks = repo.medGuideBlocks;
    final canEdit = repo.canEditMedGuide(me);

    return ListView(padding: widget.padding, children: [
      Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (g != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10, left: 4),
                child: Text(
                  '${repo.staff(g.updatedBy).displayName} · ${g.updatedAt.month}월 ${g.updatedAt.day}일 ${hhmm(g.updatedAt)} 고침',
                  style: const TextStyle(fontSize: T.caption, color: Ds.gray500),
                ),
              ),
            if (blocks.isEmpty)
              DsCard(
                child: Text(
                  canEdit ? '아직 작성된 복약 가이드가 없어요.\n아래 [블록 추가하기]로 글 · 사진 · PDF를 넣어 주세요.' : '아직 작성된 복약 가이드가 없어요.\n간호 선생님이 쓰면 여기에 보여요.',
                  style: const TextStyle(fontSize: T.body, height: 1.6, color: Ds.gray500),
                ),
              ),
            for (final b in blocks)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BlockCard(
                  key: ValueKey('med-block-${b.id}'),
                  block: b,
                  canEdit: canEdit,
                  onMenu: (action) => _menu(b, action),
                ),
              ),
            if (canEdit) ...[
              const SizedBox(height: 4),
              DsButton(_busy ? '올리는 중…' : '블록 추가하기',
                  key: const Key('med-add-block'),
                  icon: Icons.add_rounded,
                  kind: DsButtonKind.tonal,
                  height: 52,
                  expand: true,
                  onPressed: _busy ? null : _add),
            ] else ...[
              const SizedBox(height: 8),
              const Text('복약 가이드는 간호 선생님과 관리자만 고칠 수 있어요.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: T.caption, color: Ds.gray500)),
            ],
          ]),
        ),
      ),
    ]);
  }
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({super.key, required this.block, required this.canEdit, required this.onMenu});
  final MedGuideBlock block;
  final bool canEdit;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final b = block;
    final Widget content = switch (b.type) {
      MedBlockType.text => SelectableText(b.text, style: const TextStyle(fontSize: T.bodyMd, height: 1.7, color: Ds.gray900)),
      MedBlockType.image => ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: b.url == null ? const SizedBox(height: 120) : ResidentPhotoImage(b.url!, fit: BoxFit.fitWidth),
        ),
      MedBlockType.pdf => b.url == null ? const SizedBox.shrink() : _PdfPages(url: b.url!, name: b.name),
    };
    return DsCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(
            switch (b.type) {
              MedBlockType.text => Icons.notes_rounded,
              MedBlockType.image => Icons.image_outlined,
              MedBlockType.pdf => Icons.picture_as_pdf_outlined,
            },
            size: 16,
            color: Ds.gray400,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              switch (b.type) { MedBlockType.text => '글', MedBlockType.image => '사진', MedBlockType.pdf => b.name ?? 'PDF' },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray500),
            ),
          ),
          if (canEdit)
            PopupMenuButton<String>(
              key: ValueKey('med-block-menu-${b.id}'),
              tooltip: '편집',
              onSelected: onMenu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('수정')),
                PopupMenuItem(value: 'up', child: Text('위로')),
                PopupMenuItem(value: 'down', child: Text('아래로')),
                PopupMenuItem(value: 'delete', child: Text('삭제', style: TextStyle(color: Ds.red500))),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.edit_outlined, size: 15, color: Ds.gray600),
                  SizedBox(width: 3),
                  Text('편집', style: TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray600)),
                ]),
              ),
            )
          else
            const SizedBox(height: 30),
        ]),
        const SizedBox(height: 6),
        Padding(padding: const EdgeInsets.only(right: 8), child: content),
      ]),
    );
  }
}

/// PDF를 페이지마다 그림으로 바로 보여 준다 (웹). 설치형 앱에서는 안내만.
class _PdfPages extends StatefulWidget {
  const _PdfPages({required this.url, this.name});
  final String url;
  final String? name;

  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  Future<({List<String> pages, int total})?>? _load;
  double _width = 0;

  @override
  void didUpdateWidget(_PdfPages old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _load = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return const Text('PDF는 웹 화면에서 바로 볼 수 있어요.', style: TextStyle(fontSize: T.caption, color: Ds.gray500));
    }
    return LayoutBuilder(builder: (context, c) {
      if (_load == null || (c.maxWidth - _width).abs() > 80) {
        _width = c.maxWidth;
        _load = renderPdfPages(widget.url, c.maxWidth);
      }
      return FutureBuilder(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Text('PDF를 열지 못했어요.', style: TextStyle(fontSize: T.caption, color: Ds.red500));
          }
          final r = snap.data;
          if (r == null) {
            return const SizedBox(
                height: 160, child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: Ds.gray300)));
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in r.pages.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: Ds.gray200)),
                child: Image.memory(base64Decode(p.substring(p.indexOf(',') + 1)), fit: BoxFit.fitWidth, gaplessPlayback: true),
              ),
            ],
            if (r.total > r.pages.length)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('앞 ${r.pages.length}쪽만 보여요 (전체 ${r.total}쪽)',
                    style: const TextStyle(fontSize: T.caption, color: Ds.gray500)),
              ),
          ]);
        },
      );
    });
  }
}

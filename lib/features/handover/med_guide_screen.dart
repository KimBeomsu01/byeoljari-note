// 복약 가이드: 시설 전체에 보이는 한 장. 글 · 사진 · PDF 블록을 섞어 쓴다.
// - 보기: 모든 선생님. 사진은 바로, PDF는 페이지마다 그림으로 바로 보인다 (웹, pdf.js).
// - 고치기: 간호 선생님 · 관리자. 아래 [블록 추가하기] → 바로 글 쓰는 창. 그 안에서 사진 · PDF를 붙이면 커서 자리에 들어간다 (복사한 사진 붙여넣기도).
//   블록 오른쪽 위 [편집] → 수정 · 위로 · 아래로 · 삭제.
// 투약 용량 계산 · 추천은 하지 않는다. 쓴 글과 올린 파일을 그대로 보여 준다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/paste.dart';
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
  InMemoryRepository get _repo => ref.read(repoProvider);
  String get _me => ref.read(currentUserProvider);

  void _save(List<MedGuideBlock> blocks, String toast) {
    _repo.saveMedGuideBlocks(blocks, by: _me);
    showDsToast(context, toast);
  }

  /// 블록 하나 = 글과 붙인 파일이 섞인 문서 한 덩이. 저장할 때는 같은 group 의 조각들로 나란히 둔다.
  /// (group 이 없는 예전 조각은 하나가 한 블록이다.)
  static List<List<MedGuideBlock>> groupsOf(List<MedGuideBlock> blocks) {
    final out = <List<MedGuideBlock>>[];
    for (final b in blocks) {
      if (b.group != null && out.isNotEmpty && out.last.first.group == b.group) {
        out.last.add(b);
      } else {
        out.add([b]);
      }
    }
    return out;
  }

  Future<List<MedGuideBlock>?> _edit(List<MedGuideBlock> initial) => showDialog<List<MedGuideBlock>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _MedGuideEditor(initial: initial, newId: _repo.newBlockId),
      );

  /// [블록 추가하기]: 바로 글 쓰는 창이 열린다. 사진 · PDF는 그 안에서 붙인다.
  Future<void> _add() async {
    final parts = await _edit(const []);
    if (parts == null || parts.isEmpty || !mounted) return;
    _save([..._repo.medGuideBlocks, ...parts], '블록을 추가했어요');
  }

  Future<void> _menu(List<MedGuideBlock> group, String action) async {
    final groups = groupsOf(_repo.medGuideBlocks);
    final i = groups.indexWhere((g) => g.first.id == group.first.id);
    if (i < 0) return;
    List<MedGuideBlock> flat() => [for (final g in groups) ...g];
    switch (action) {
      case 'edit':
        final parts = await _edit(group);
        if (parts == null || parts.isEmpty) return;
        groups[i] = parts;
        if (mounted) _save(flat(), '블록을 고쳤어요');
      case 'up' when i > 0:
        groups.insert(i - 1, groups.removeAt(i));
        _save(flat(), '위로 옮겼어요');
      case 'down' when i < groups.length - 1:
        groups.insert(i + 1, groups.removeAt(i));
        _save(flat(), '아래로 옮겼어요');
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
        groups.removeAt(i);
        if (mounted) _save(flat(), '블록을 지웠어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final g = repo.medGuide;
    final groups = groupsOf(repo.medGuideBlocks);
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
            if (groups.isEmpty)
              DsCard(
                child: Text(
                  canEdit ? '아직 작성된 복약 가이드가 없어요.\n아래 [블록 추가하기]로 글을 쓰고 사진 · PDF를 붙여 주세요.' : '아직 작성된 복약 가이드가 없어요.\n간호 선생님이 쓰면 여기에 보여요.',
                  style: const TextStyle(fontSize: T.body, height: 1.6, color: Ds.gray500),
                ),
              ),
            for (final parts in groups)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BlockCard(
                  key: ValueKey('med-block-${parts.first.id}'),
                  parts: parts,
                  canEdit: canEdit,
                  onMenu: (action) => _menu(parts, action),
                ),
              ),
            if (canEdit) ...[
              const SizedBox(height: 4),
              DsButton('블록 추가하기',
                  key: const Key('med-add-block'), icon: Icons.add_rounded, kind: DsButtonKind.tonal, height: 52, expand: true, onPressed: _add),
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

/// 글 · 사진 · PDF 조각 하나를 그린다 (보기 · 편집 창이 같이 쓴다).
Widget _partView(MedGuideBlock b) {
  final Widget child = switch (b.type) {
    MedBlockType.text => SelectableText(b.text, style: const TextStyle(fontSize: T.bodyMd, height: 1.7, color: Ds.gray900)),
    MedBlockType.image => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: b.url == null ? const SizedBox(height: 120) : ResidentPhotoImage(b.url!, fit: BoxFit.fitWidth),
      ),
    MedBlockType.pdf => b.url == null ? const SizedBox.shrink() : _PdfPages(url: b.url!, name: b.name),
  };
  final w = b.width;
  if (b.type == MedBlockType.text || w == null || w >= 100) return child;
  // 줄인 사진 · PDF: 왼쪽에 붙여 정한 폭만큼
  return Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: w.clamp(20, 100) / 100, child: child));
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({super.key, required this.parts, required this.canEdit, required this.onMenu});

  /// 이 블록의 조각들 (글 · 사진 · PDF가 쓴 순서대로).
  final List<MedGuideBlock> parts;
  final bool canEdit;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final hasFile = parts.any((p) => p.type != MedBlockType.text);
    final hasText = parts.any((p) => p.type == MedBlockType.text);
    final only = parts.length == 1 ? parts.single : null;
    final label = only != null
        ? switch (only.type) { MedBlockType.text => '글', MedBlockType.image => '사진', MedBlockType.pdf => only.name ?? 'PDF' }
        : (hasText ? '글 · 파일' : '파일');
    return DsCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(
            hasFile && !hasText
                ? (only?.type == MedBlockType.pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined)
                : Icons.notes_rounded,
            size: 16,
            color: Ds.gray400,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: T.caption, fontWeight: FontWeight.w600, color: Ds.gray500)),
          ),
          if (canEdit)
            PopupMenuButton<String>(
              key: ValueKey('med-block-menu-${parts.first.id}'),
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
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in parts.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              _partView(p),
            ],
          ]),
        ),
      ]),
    );
  }
}

// ── 편집 창: 문서를 쓰듯이 글을 쓰고, 커서 자리에 사진 · PDF를 붙인다.

/// 편집 중인 조각: 글 칸이거나 붙인 파일.
class _Seg {
  _Seg.text(String text)
      : type = MedBlockType.text,
        controller = TextEditingController(text: text),
        focus = FocusNode(),
        url = null,
        name = null;
  _Seg.file(this.type, this.url, this.name, [int? width])
      : controller = null,
        focus = null,
        width = (width ?? 100).toDouble();

  /// 사진 · PDF의 폭 (%, 20~100). 편집 창에서 오른쪽 아래 손잡이를 끌어 바꾼다.
  double width = 100;
  final MedBlockType type;
  final TextEditingController? controller;
  final FocusNode? focus;
  final String? url;
  final String? name;
  bool get isText => type == MedBlockType.text;
  void dispose() {
    controller?.dispose();
    focus?.dispose();
  }
}

class _MedGuideEditor extends ConsumerStatefulWidget {
  const _MedGuideEditor({required this.initial, required this.newId});
  final List<MedGuideBlock> initial;
  final String Function() newId;

  @override
  ConsumerState<_MedGuideEditor> createState() => _MedGuideEditorState();
}

class _MedGuideEditorState extends ConsumerState<_MedGuideEditor> {
  /// 글 칸과 파일이 번갈아 놓인다. 처음과 끝, 파일과 파일 사이에는 늘 글 칸이 있어 어디에나 커서를 둘 수 있다.
  final List<_Seg> _segs = [];

  /// 마지막으로 커서가 있던 글 칸.
  _Seg? _active;
  bool _busy = false;
  void Function()? _stopPaste;

  @override
  void initState() {
    super.initState();
    for (final b in widget.initial) {
      if (b.type == MedBlockType.text) {
        if (_segs.isNotEmpty && _segs.last.isText) {
          final c = _segs.last.controller!;
          c.text = '${c.text}\n${b.text}';
        } else {
          _segs.add(_newText(b.text));
        }
      } else {
        if (_segs.isEmpty || !_segs.last.isText) _segs.add(_newText(''));
        _segs.add(_Seg.file(b.type, b.url, b.name, b.width));
      }
    }
    if (_segs.isEmpty || !_segs.last.isText) _segs.add(_newText(''));
    _active = _segs.first;
    // 웹: 복사한 사진을 붙여넣으면(Ctrl+V) 커서 자리에 들어간다.
    _stopPaste = listenImagePaste((dataUrl) => _attach(MedBlockType.image, dataUrl, null));
  }

  _Seg _newText(String text) {
    final s = _Seg.text(text);
    s.focus!.addListener(() {
      if (s.focus!.hasFocus) _active = s;
    });
    return s;
  }

  @override
  void dispose() {
    _stopPaste?.call();
    for (final s in _segs) {
      s.dispose();
    }
    super.dispose();
  }

  /// 파일을 올려 지금 커서 자리에 넣는다: 커서가 있는 글 칸을 둘로 나누고 그 사이에 둔다.
  Future<void> _attach(MedBlockType type, String dataUrl, String? name) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final url = await ref.read(photoUploadProvider)(dataUrl);
      if (!mounted) return;
      var i = _active == null ? -1 : _segs.indexOf(_active!);
      if (i < 0) i = _segs.lastIndexWhere((s) => s.isText);
      final c = _segs[i].controller!;
      var at = c.selection.baseOffset;
      if (at < 0 || at > c.text.length) at = c.text.length;
      final before = c.text.substring(0, at), after = c.text.substring(at);
      final next = _newText(after.startsWith('\n') ? after.substring(1) : after);
      setState(() {
        c.text = before.endsWith('\n') ? before.substring(0, before.length - 1) : before;
        _segs.insert(i + 1, _Seg.file(type, url, name));
        _segs.insert(i + 2, next);
        _active = next;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        next.focus!.requestFocus();
        next.controller!.selection = const TextSelection.collapsed(offset: 0);
      });
    } catch (_) {
      if (mounted) showDsToast(context, '파일을 올리지 못했어요. 다시 해 주세요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() async {
    final picked = await ref.read(photoPickerProvider)();
    if (picked != null) await _attach(MedBlockType.image, picked, null);
  }

  Future<void> _pickPdf() async {
    try {
      final pdf = await pickPdf();
      if (pdf != null) await _attach(MedBlockType.pdf, pdf.url, pdf.name);
    } catch (_) {
      if (mounted) showDsToast(context, '파일을 올리지 못했어요. 다시 해 주세요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
    }
  }

  /// 붙인 파일을 뺀다: 앞뒤 글 칸을 하나로 잇는다.
  void _removeFile(_Seg file) {
    final i = _segs.indexOf(file);
    if (i <= 0 || i >= _segs.length - 1) return;
    final a = _segs[i - 1], b = _segs[i + 1];
    final at = a.controller!.text.length;
    setState(() {
      final joined = [a.controller!.text, b.controller!.text].where((t) => t.isNotEmpty).join('\n');
      a.controller!.text = joined;
      a.controller!.selection = TextSelection.collapsed(offset: at.clamp(0, joined.length));
      _segs.removeAt(i + 1);
      _segs.removeAt(i);
      _active = a;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => b.dispose());
  }

  void _done() {
    final existing = widget.initial.isEmpty ? null : widget.initial.first.group;
    final group = existing ?? widget.newId();
    final out = <MedGuideBlock>[];
    for (final s in _segs) {
      if (!s.isText) {
        final w = s.width.round();
        out.add(MedGuideBlock(id: widget.newId(), type: s.type, url: s.url, name: s.name, group: group, width: w >= 100 ? null : w));
      } else if (s.controller!.text.trim().isNotEmpty) {
        out.add(MedGuideBlock(id: widget.newId(), type: MedBlockType.text, text: s.controller!.text.trim(), group: group));
      }
    }
    if (out.isEmpty) {
      showDsToast(context, '글을 쓰거나 파일을 붙여 주세요', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
      return;
    }
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 640;
    final firstText = _segs.first;
    final single = _segs.length == 1;
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
        child: Row(children: [
          Expanded(child: Text(widget.initial.isEmpty ? '블록 추가' : '블록 고치기', style: const TextStyle(fontSize: T.title, fontWeight: FontWeight.w700))),
          IconButton(key: const Key('med-edit-close'), tooltip: '닫기', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
        ]),
      ),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in _segs)
              if (s.isText)
                TextField(
                  key: identical(s, firstText) ? const Key('med-block-text') : ObjectKey(s),
                  controller: s.controller,
                  focusNode: s.focus,
                  autofocus: identical(s, firstText),
                  minLines: single ? 6 : 1,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(fontSize: T.bodyMd, height: 1.6),
                  // 설치형 앱: 자판에서 복사한 사진을 넣으면 커서 자리에 들어간다.
                  contentInsertionConfiguration: ContentInsertionConfiguration(
                    allowedMimeTypes: const ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
                    onContentInserted: (content) {
                      final bytes = content.data;
                      if (bytes == null) return;
                      _active = s;
                      _attach(MedBlockType.image, 'data:${content.mimeType};base64,${base64Encode(bytes)}', null);
                    },
                  ),
                  decoration: InputDecoration(
                    hintText: single ? '예: 아침 약은 식후 30분에 드려요.' : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: LayoutBuilder(
                    builder: (context, box) => Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: box.maxWidth * s.width / 100,
                        child: Stack(children: [
                    _partView(MedGuideBlock(id: 'edit', type: s.type, url: s.url, name: s.name)),
                    // 크기 조절 손잡이 (오른쪽 아래): 끌면 폭이 바뀐다 (20~100%)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: GestureDetector(
                        key: const Key('med-file-resize'),
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) => setState(() => s.width = (s.width + d.delta.dx / box.maxWidth * 100).clamp(20, 100)),
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Ds.violet500,
                            borderRadius: BorderRadius.only(topLeft: Radius.circular(12), bottomRight: Radius.circular(12)),
                          ),
                          child: const Icon(Icons.open_in_full_rounded, size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                        child: Text('${s.width.round()}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white)),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Material(
                        color: Colors.black54,
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: ObjectKey(s),
                          customBorder: const CircleBorder(),
                          onTap: () => _removeFile(s),
                          child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close_rounded, size: 18, color: Colors.white)),
                        ),
                      ),
                    ),
                        ]),
                      ),
                    ),
                  ),
                ),
          ]),
        ),
      ),
      const Divider(height: 1),
      Padding(
        padding: EdgeInsets.fromLTRB(12, 8, 16, 12 + (narrow ? MediaQuery.viewInsetsOf(context).bottom : 0)),
        child: Row(children: [
          TextButton.icon(
            key: const Key('med-attach-image'),
            onPressed: _busy ? null : _pickPhoto,
            icon: const Icon(Icons.image_outlined, size: 20),
            label: const Text('사진'),
          ),
          if (kIsWeb)
            TextButton.icon(
              key: const Key('med-attach-pdf'),
              onPressed: _busy ? null : _pickPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
              label: const Text('PDF'),
            ),
          if (_busy) ...[
            const SizedBox(width: 8),
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            const Text('올리는 중…', style: TextStyle(fontSize: T.caption, color: Ds.gray500)),
          ],
          const Spacer(),
          DsButton('저장', key: const Key('med-block-save'), height: 44, onPressed: _busy ? null : _done),
        ]),
      ),
    ]);
    return narrow
        ? Dialog.fullscreen(child: SafeArea(child: body))
        : Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760), child: body),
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

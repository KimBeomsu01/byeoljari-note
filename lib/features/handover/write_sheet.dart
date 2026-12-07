// 인수인계 [기록하기]: [관찰 기록] · [확인해 주세요] 중 하나 → 어느 반 → 어떤 별님 → 내용 → 저장.
// "확인해 주세요"로 쓰면 그 글에 [확인했어요]가 생기고, 같은 반 담당 선생님(나 빼고) 알림에 숫자로 쌓인다.
// 체온 숫자는 여기서 받지 않는다. 체온 입력은 퀵 체온 하나뿐이다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';

/// 글 종류: 관찰 기록 · 확인해 주세요.
const writeKinds = ['관찰 기록', '확인해 주세요'];

Future<void> showWriteSheet(BuildContext context, WidgetRef ref, {String? classId, String? residentId}) {
  final repo = ref.read(repoProvider);
  final me = ref.read(currentUserProvider);
  final visible = repo.myClasses(me);
  final initialClass = [
    classId,
    if (residentId != null) repo.resident(residentId).classId,
    repo.homeClassOf(me),
  ].whereType<String>().where(visible.contains).firstOrNull ??
      repo.classes.firstWhere((c) => visible.contains(c.id), orElse: () => repo.classes.first).id;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => WriteSheet(classId: initialClass, residentId: residentId),
  );
}

class WriteSheet extends ConsumerStatefulWidget {
  const WriteSheet({super.key, required this.classId, this.residentId});
  final String classId;
  final String? residentId;

  @override
  ConsumerState<WriteSheet> createState() => _WriteSheetState();
}

class _WriteSheetState extends ConsumerState<WriteSheet> {
  String _kind = writeKinds.first;
  late String _classId = widget.classId;
  late String? _residentId = widget.residentId;
  final _body = TextEditingController();
  String? _error;
  bool _saving = false;

  bool get _confirm => _kind == '확인해 주세요';

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  void _save() {
    if (_saving) return;
    if (_residentId == null) {
      setState(() => _error = '어떤 별님의 기록인지 골라 주세요');
      return;
    }
    final body = _body.text.trim();
    if (body.isEmpty) {
      setState(() => _error = '내용을 한 줄이라도 적어 주세요');
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(repoProvider);
    repo.addEntry(Entry(
      id: '',
      scope: EntryScope.resident,
      authorId: ref.read(currentUserProvider),
      kindLabel: _kind,
      createdAt: repo.now(),
      classId: _classId,
      residentId: _residentId,
      body: body,
      needsConfirm: _confirm,
    ));
    final name = repo.resident(_residentId!).name;
    // 토스트는 앱 맨 위 겹(root overlay)에 붙어서 시트가 닫혀도 남는다.
    showDsToast(context, _confirm ? '$name 별님 확인 요청을 올렸어요 · 같은 반 선생님 알림에 떠요' : '$name 별님 기록을 남겼어요');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final residents = repo.residentsOf(_classId);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
          child: Row(children: [
            const Expanded(
              child: Text('기록하기',
                  style: TextStyle(fontSize: T.title, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900, letterSpacing: -0.5)),
            ),
            IconButton(
              tooltip: '닫기',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Ds.gray700),
            ),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in writeKinds)
                  _Chip(key: ValueKey('write-kind-$k'), label: k, selected: _kind == k, onTap: () => setState(() => _kind = k)),
              ]),
              const SizedBox(height: 20),
              const _Label('어느 반인가요?'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(children: [
                  for (final c in repo.classes.where((c) => repo.myClasses(me).contains(c.id)))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _Chip(
                        label: c.name,
                        selected: c.id == _classId,
                        onTap: () => setState(() {
                          if (_classId != c.id) _residentId = null;
                          _classId = c.id;
                          _error = null;
                        }),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 20),
              const _Label('어떤 별님인가요?'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in residents)
                  _Chip(
                    label: r.name,
                    selected: r.id == _residentId,
                    onTap: () => setState(() {
                      _residentId = r.id;
                      _error = null;
                    }),
                  ),
              ]),
              const SizedBox(height: 20),
              const _Label('내용'),
              TextField(
                key: const Key('write-body'),
                controller: _body,
                minLines: 3,
                maxLines: 6,
                style: const TextStyle(fontSize: T.body, height: 1.5, color: Ds.gray900),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              if (_confirm) ...[
                const SizedBox(height: 10),
                const Text('같은 반 담당 선생님 알림에 떠요. 글에 [확인했어요]가 생겨요.',
                    style: TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray500)),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    const Icon(Icons.error_outline_rounded, size: 16, color: Ds.red500),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(_error!, style: const TextStyle(fontSize: T.label, fontWeight: FontWeight.w600, color: Ds.red500)),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
        Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Ds.gray100))),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: DsButton('저장하기',
                  key: const Key('write-save'), kind: DsButtonKind.violet, height: 52, expand: true, onPressed: _saving ? null : _save),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: T.body, height: 1.43, fontWeight: FontWeight.w700, color: Ds.gray900)),
      );
}

/// DsChip은 Wrap 안에서 줄 끝까지 늘어나므로 글자 크기만큼으로 묶는다.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(child: DsChip(label: label, selected: selected, onTap: onTap));
}

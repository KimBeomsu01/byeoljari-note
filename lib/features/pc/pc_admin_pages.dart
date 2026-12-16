// 관리자 페이지 (/pc, 관리자 권한 계정). 오피스 웹 디자인(파랑 · 흰 판)을 그대로 쓴다.
// - 별님 관리: 별님반 만들기 · 담당 선생님(여러 명) · 별님 추가(사진 · 생년월일 · 성별 · 입소일) · 아카이브(퇴소) · 되돌리기
// - 선생님 관리: 가입 신청 승인 · 거절, 직종, 담당 반, 관리자 페이지 권한
// - 관리 기록: 별님 추가 · 입소 · 내용 변경 · 퇴소 · 복원 · 반 · 선생님 변경 (글자로 찾기)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/class_guard.dart';
import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/password_dialog.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import '../handover/med_guide_screen.dart';
import '../resident_card/resident_form.dart';
import 'pc_calls_common.dart';
import 'pc_dashboard_ui.dart' show showPcDialog;

String _ymd(DateTime? d) => d == null ? '-' : InMemoryRepository.ymd(d);
String _when(DateTime d) => '${_ymd(d)} ${hhmm(d)}';

/// 글 한 줄 묻기 (반 이름 등).
Future<String?> _askText(BuildContext context, String title, {String initial = '', String hint = ''}) {
  final c = TextEditingController(text: initial);
  return showPcDialog<String>(
    context,
    maxWidth: 420,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: mcText(16, weight: FontWeight.w700)),
        const SizedBox(height: 14),
        TextField(key: const Key('ask-text'), controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          McGrayButton(label: '취소', onTap: () => Navigator.pop(ctx)),
          const SizedBox(width: 8),
          McBlueButton(key: const Key('ask-ok'), label: '확인', onTap: () => Navigator.pop(ctx, c.text.trim())),
        ]),
      ]),
    ),
  );
}

/// 여러 개 고르기 (담당 선생님 · 담당 반).
Future<Set<String>?> _pickMany(BuildContext context, String title, List<(String, String)> options, Set<String> initial) {
  final picked = {...initial};
  return showPcDialog<Set<String>>(
    context,
    maxWidth: 520,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: mcText(16, weight: FontWeight.w700)),
          const SizedBox(height: 14),
          if (options.isEmpty) Text('고를 항목이 없어요', style: mcText(13, color: Ds.gray500)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, label) in options)
              IntrinsicWidth(
                child: DsChip(
                  label: label,
                  selected: picked.contains(id),
                  onTap: () => set(() => picked.contains(id) ? picked.remove(id) : picked.add(id)),
                ),
              ),
          ]),
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            McGrayButton(label: '취소', onTap: () => Navigator.pop(ctx)),
            const SizedBox(width: 8),
            McBlueButton(key: const Key('pick-ok'), label: '저장', onTap: () => Navigator.pop(ctx, picked)),
          ]),
        ]),
      ),
    ),
  );
}

Future<bool> _confirm(BuildContext context, String title, String body, String ok) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          FilledButton(key: const Key('confirm-ok'), onPressed: () => Navigator.pop(d, true), child: Text(ok)),
        ],
      ),
    ) ==
    true;

Widget _pageFrame({required String title, required String sub, Widget? action, required Widget child}) => Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: mcText(22, weight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(sub, style: mcText(13, color: Ds.gray500)),
            ]),
          ),
          ?action,
        ]),
        const SizedBox(height: 18),
        Expanded(child: child),
      ]),
    );

// ─────────────────────────────── 별님 관리

final _selectedClassProvider = NotifierProvider<_Sel, String?>(_Sel.new);
final _selectedResidentProvider = NotifierProvider<_Sel, String?>(_Sel.new);

class _Sel extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? v) => state = v;
}

/// 별님 관리: 왼쪽 별님반 목록(담당 선생님 이름) · 가운데 별님 목록 · 오른쪽 별님 정보와 기록.
class PcResidentsPage extends ConsumerStatefulWidget {
  const PcResidentsPage({super.key});

  @override
  ConsumerState<PcResidentsPage> createState() => _PcResidentsPageState();
}

class _PcResidentsPageState extends ConsumerState<PcResidentsPage> {
  bool _archive = false;

  Future<void> _addClass(InMemoryRepository repo, String me) async {
    final name = await _askText(context, '별님반 추가', hint: '예: 왜요쌤 자리');
    if (name == null || name.isEmpty) return;
    // 생활관 선생님이 만든 반은 그 선생님이 담당한다.
    final mine = repo.staff(me).role == Role.care;
    final c = repo.addClass(name: name, by: me, homeroomId: mine ? me : null, teacherIds: mine ? [me] : const []);
    ref.read(_selectedClassProvider.notifier).set(c.id);
    setState(() => _archive = false);
  }

  Future<void> _addResident(String classId) async {
    // 생활관 선생님은 내 담당 반에만 별님을 추가한다.
    if (blockedForClass(context, ref, classId)) return;
    final id = await showPcDialog<String>(
      context,
      maxWidth: 560,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: ResidentForm(classId: classId, full: true, onDone: (id) => Navigator.pop(ctx, id)),
      ),
    );
    if (id != null) ref.read(_selectedResidentProvider.notifier).set(id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    // 생활관 · 간호 선생님에게는 내 담당 반만 보인다 (담당 반이 없으면 모든 반).
    final visible = repo.adminVisibleClasses(me);
    final classes = repo.classes.where((c) => visible.contains(c.id)).toList();
    final archived = repo.archivedResidents.where((r) => visible.contains(r.classId)).toList();
    // 고칠 수 없는 반에서는 버튼이 꺼진다.
    final editable = repo.editableClasses(me);
    var selClass = ref.watch(_selectedClassProvider);
    if (!classes.any((c) => c.id == selClass)) selClass = classes.firstOrNull?.id;
    final residents = _archive ? archived : (selClass == null ? const <Resident>[] : repo.residentsOf(selClass));
    var selRes = ref.watch(_selectedResidentProvider);
    if (!residents.any((r) => r.id == selRes)) selRes = residents.firstOrNull?.id;

    return _pageFrame(
      title: '별님 관리',
      sub: '별님반 · 별님 · 아카이브(퇴소)를 관리해요. 바꾼 내용은 관리 기록에 남아요.',
      // 간호 선생님은 반 · 별님을 만들거나 고치지 않는다.
      action: McBlueButton(
          key: const Key('admin-add-class'),
          label: '별님반 추가',
          icon: Icons.add_rounded,
          onTap: repo.staff(me).role == Role.nurse ? null : () => _addClass(repo, me)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 별님반 목록
        SizedBox(
          width: 300,
          child: McPanel(
            child: ListView(padding: const EdgeInsets.all(12), children: [
              if (classes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('아직 별님반이 없어요. 오른쪽 위 [별님반 추가]로 만들어 주세요.', style: mcText(13, color: Ds.gray500)),
                ),
              for (final c in classes)
                _ClassTile(
                  key: ValueKey('admin-class-${c.id}'),
                  cls: c,
                  count: repo.residentsOf(c.id).length,
                  // 관리자 역할은 담당 목록에 보이지 않는다. 이름순이고, 간호 선생님은 항상 맨 뒤(오른쪽).
                  teachers: [
                    for (final t in repo.teachersOf(c.id))
                      if (repo.staff(t).role != Role.office) (repo.staff(t).name, repo.staff(t).role == Role.nurse),
                  ]..sort((a, b) => a.$2 != b.$2 ? (a.$2 ? 1 : -1) : a.$1.compareTo(b.$1)),
                  selected: !_archive && c.id == selClass,
                  onTap: () {
                    ref.read(_selectedClassProvider.notifier).set(c.id);
                    setState(() => _archive = false);
                  },
                  onRename: !editable.contains(c.id)
                      ? null
                      : () async {
                    final name = await _askText(context, '별님반 이름 바꾸기', initial: c.name);
                    if (name != null && name.isNotEmpty) repo.renameClass(c.id, name, by: me);
                  },
                  // 담당 선생님 정하기는 관리자 역할만 (다른 선생님의 담당 반이 바뀌므로).
                  onTeachers: !repo.isManager(me) ? null : () async {
                    final picked = await _pickMany(
                      context,
                      '${c.name} 담당 선생님',
                      [for (final s in repo.allStaff.where((s) => s.role != Role.doctor)) (s.id, s.name)],
                      repo.teachersOf(c.id),
                    );
                    if (picked != null) repo.setClassTeachers(c.id, picked.toList(), by: me);
                  },
                ),
              const Divider(height: 24),
              _ArchiveTile(
                count: archived.length,
                selected: _archive,
                onTap: () => setState(() => _archive = true),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 16),
        // 별님 목록
        Expanded(
          child: McPanel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      _archive ? '아카이브 (퇴소한 별님)' : (selClass == null ? '별님' : '${repo.classOf(selClass).name} 별님 ${residents.length}명'),
                      style: mcText(15, weight: FontWeight.w700),
                    ),
                  ),
                  if (!_archive && selClass != null)
                    McBlueButton(
                        key: const Key('admin-add-resident'),
                        label: '별님 추가',
                        icon: Icons.person_add_alt_1_rounded,
                        onTap: editable.contains(selClass) ? () => _addResident(selClass!) : null),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: residents.isEmpty
                    ? Center(child: Text(_archive ? '아카이브한 별님이 없어요' : '아직 별님이 없어요', style: mcText(13, color: Ds.gray500)))
                    : ListView(children: [
                        for (final r in residents)
                          _ResidentRow(
                            key: ValueKey('admin-res-${r.id}'),
                            repo: repo,
                            r: r,
                            selected: r.id == selRes,
                            onTap: () => ref.read(_selectedResidentProvider.notifier).set(r.id),
                            onRestore: r.archived && editable.contains(r.classId)
                                ? () async {
                                    if (await _confirm(context, '${r.name} 별님을 되돌릴까요?', '다시 입소로 기록되고 앱과 반 목록에 다시 보여요.', '되돌리기')) {
                                      repo.restoreResident(r.id, by: me);
                                      if (context.mounted) showDsToast(context, '${r.name} 별님을 되돌렸어요');
                                    }
                                  }
                                : null,
                          ),
                      ]),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 16),
        // 별님 정보 · 기록
        SizedBox(
          width: 400,
          child: McPanel(
            child: selRes == null
                ? Center(child: Text('별님을 고르면 정보와 기록이 보여요', style: mcText(13, color: Ds.gray500)))
                : _ResidentDetail(residentId: selRes),
          ),
        ),
      ]),
    );
  }
}

class _ClassTile extends StatelessWidget {
  const _ClassTile({
    super.key,
    required this.cls,
    required this.count,
    required this.teachers,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onTeachers,
  });
  final Class cls;
  final int count;
  /// (이름, 간호 선생님인지). 간호 선생님 이름은 다른 색으로 보인다.
  final List<(String, bool)> teachers;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRename;
  final VoidCallback? onTeachers;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: selected ? Ds.blue50 : Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: BorderSide(color: selected ? Ds.blue500 : Ds.gray200)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(cls.name, style: mcText(14, weight: FontWeight.w700))),
                  Text('$count명', style: mcText(12, color: Ds.gray500)),
                  PopupMenuButton<String>(
                    key: ValueKey('class-menu-${cls.id}'),
                    tooltip: '반 관리',
                    icon: const Icon(Icons.more_vert_rounded, size: 18, color: Ds.gray500),
                    onSelected: (v) => v == 'rename' ? onRename?.call() : onTeachers?.call(),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'teachers', enabled: onTeachers != null, child: const Text('담당 선생님 정하기')),
                      PopupMenuItem(value: 'rename', enabled: onRename != null, child: const Text('이름 바꾸기')),
                    ],
                  ),
                ]),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: teachers.isEmpty ? '담당 선생님 없음' : '담당 '),
                    for (final (i, (name, nurse)) in teachers.indexed) ...[
                      if (i > 0) const TextSpan(text: ', '),
                      // 간호 선생님은 초록색
                      TextSpan(text: name, style: nurse ? const TextStyle(color: Color(0xFF067A4C)) : null),
                    ],
                  ]),
                  key: ValueKey('class-teachers-${cls.id}'),
                  style: mcText(12, color: teachers.isEmpty ? Ds.gray400 : Ds.blue500, weight: FontWeight.w600),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _ArchiveTile extends StatelessWidget {
  const _ArchiveTile({required this.count, required this.selected, required this.onTap});
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? Ds.gray100 : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Ds.gray200)),
        child: InkWell(
          key: const Key('admin-archive'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.inventory_2_outlined, size: 18, color: Ds.gray600),
              const SizedBox(width: 8),
              Expanded(child: Text('아카이브 (퇴소)', style: mcText(14, weight: FontWeight.w700))),
              Text('$count명', style: mcText(12, color: Ds.gray500)),
            ]),
          ),
        ),
      );
}

class _ResidentRow extends StatelessWidget {
  const _ResidentRow({super.key, required this.repo, required this.r, required this.selected, required this.onTap, this.onRestore});
  final InMemoryRepository repo;
  final Resident r;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final age = r.ageAt(repo.now());
    final info = [
      if (r.sex != null) r.sex == '남' ? '남성' : '여성',
      if (r.birthDate != null) '${_ymd(r.birthDate)}생${age == null ? '' : ' (만 $age세)'}',
      if (r.archived) '${repo.classOf(r.classId).name} · ${_ymd(r.archivedAt)} 퇴소' else if (r.admittedAt != null) '${_ymd(r.admittedAt)} 입소',
    ].join(' · ');
    return Material(
      color: selected ? Ds.blue50 : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Ds.gray100))),
          child: Row(children: [
            ResidentCircle(label: r.shortName, url: repo.profilePhotoOf(r.id)?.url, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name, style: mcText(14, weight: FontWeight.w700)),
                Text(info.isEmpty ? '정보 없음' : info, style: mcText(12, color: Ds.gray500)),
              ]),
            ),
            if (onRestore != null)
              McBlueButton(key: ValueKey('restore-${r.id}'), label: '되돌리기', icon: Icons.unarchive_outlined, height: 32, onTap: onRestore),
          ]),
        ),
      ),
    );
  }
}

/// 오른쪽: 별님 정보 + [정보 고치기] [아카이브로 보내기] + 기록 (이 별님의 관리 기록).
class _ResidentDetail extends ConsumerWidget {
  const _ResidentDetail({required this.residentId});
  final String residentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final r = repo.resident(residentId);
    final age = r.ageAt(repo.now());
    final logs = repo.logsOf(r.id);
    // 내 담당 반이 아니면 (담당 반이 없을 때도 · 간호 선생님도) 고치는 버튼이 꺼진다.
    final can = repo.editableClasses(me).contains(r.classId);
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 84, child: Text(k, style: mcText(12.5, color: Ds.gray500))),
            Expanded(child: Text(v, style: mcText(13, weight: FontWeight.w600))),
          ]),
        );
    return ListView(padding: const EdgeInsets.all(18), children: [
      Row(children: [
        ResidentCircle(label: r.shortName, url: repo.profilePhotoOf(r.id)?.url, size: 64),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.name, style: mcText(18, weight: FontWeight.w800)),
            Text(r.archived ? '아카이브 (퇴소)' : repo.classOf(r.classId).name,
                style: mcText(13, color: r.archived ? Ds.gray500 : Ds.blue500, weight: FontWeight.w600)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      row('반', repo.classOf(r.classId).name),
      row('성별', r.sex == null ? '-' : (r.sex == '남' ? '남성' : '여성')),
      row('생년월일', r.birthDate == null ? '-' : '${_ymd(r.birthDate)}${age == null ? '' : ' (만 $age세)'}'),
      row('입소일', _ymd(r.admittedAt)),
      if (r.archived) row('퇴소일', _ymd(r.archivedAt)),
      row('담당 선생님', r.managerIds.isEmpty ? '-' : r.managerIds.map((s) => repo.staff(s).name).join(', ')),
      const SizedBox(height: 12),
      Row(children: [
        if (!r.archived) ...[
          Expanded(
            child: McGrayButton(
              key: const Key('admin-edit-resident'),
              label: '정보 고치기',
              icon: Icons.edit_outlined,
              onTap: !can ? null : () => showPcDialog<String>(
                context,
                maxWidth: 560,
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: ResidentForm(residentId: r.id, full: true, onDone: (id) => Navigator.pop(ctx, id)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: McGrayButton(
              key: const Key('admin-archive-resident'),
              label: '아카이브로 보내기',
              icon: Icons.archive_outlined,
              onTap: !can ? null : () async {
                if (await _confirm(context, '${r.name} 별님을 아카이브로 보낼까요?', '퇴소로 기록되고 앱과 반 목록에서 보이지 않아요. 기록은 모두 남고 버튼 하나로 되돌릴 수 있어요.',
                    '아카이브로 보내기')) {
                  repo.archiveResident(r.id, by: me);
                }
              },
            ),
          ),
        ] else
          Expanded(
            child: McBlueButton(
              label: '되돌리기 (다시 입소)',
              icon: Icons.unarchive_outlined,
              onTap: !can ? null : () => repo.restoreResident(r.id, by: me),
            ),
          ),
      ]),
      const SizedBox(height: 22),
      McCardTitle('기록', icon: Icons.history_rounded, size: 14),
      const SizedBox(height: 8),
      if (logs.isEmpty) Text('기록이 없어요', style: mcText(12.5, color: Ds.gray500)),
      for (final l in logs) _LogLine(repo: repo, log: l),
    ]);
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine({required this.repo, required this.log});
  final InMemoryRepository repo;
  final RosterLog log;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Ds.gray100))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(log.text, style: mcText(13, weight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text('${_when(log.at)} · ${repo.staff(log.by).name}', style: mcText(11.5, color: Ds.gray500, mono: true)),
        ]),
      );
}

// ─────────────────────────────── 선생님 관리 (가입 승인)

class PcTeachersPage extends ConsumerStatefulWidget {
  const PcTeachersPage({super.key});

  @override
  ConsumerState<PcTeachersPage> createState() => _PcTeachersPageState();
}

class _PcTeachersPageState extends ConsumerState<PcTeachersPage> {
  List<Map<String, dynamic>>? _users;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(memberApiProvider);
    if (api == null) {
      setState(() => _users = const []);
      return;
    }
    try {
      final list = await api.list();
      if (mounted) {
        setState(() {
          _users = list;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '회원 목록을 불러오지 못했어요.');
    }
  }

  Future<void> _decide(Map<String, dynamic> u, bool approve) async {
    final api = ref.read(memberApiProvider)!;
    final repo = ref.read(repoProvider);
    final me = ref.read(currentUserProvider);
    try {
      await api.update(u['id'] as String, status: approve ? 'approved' : 'rejected');
      if (approve) {
        final wanted = {for (final c in (u['classIds'] as List)) c as String}.where((c) => repo.classes.any((x) => x.id == c)).toSet();
        repo.approveMember(u['id'] as String, u['name'] as String, wanted, by: me);
      }
      if (mounted) showDsToast(context, approve ? '${u['name']} 선생님 가입을 승인했어요' : '${u['name']} 선생님 가입을 거절했어요');
      await _load();
    } catch (_) {
      if (mounted) showDsToast(context, '처리하지 못했어요. 다시 해 주세요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
    }
  }

  /// 아카이브로 보내기 (로그인 · 모든 기능 정지) · 되돌리기. 기록은 그대로 남는다.
  Future<void> _setArchived(Map<String, dynamic> u, bool archive) async {
    final name = u['name'] as String, id = u['id'] as String;
    final ok = archive
        ? await _confirm(context, '$name 선생님을 아카이브로 보낼까요?',
            '로그인할 수 없고 모든 기능이 멈춰요. 담당 반에서도 빠져요. 남긴 기록은 모두 남고 버튼 하나로 되돌릴 수 있어요.', '아카이브로 보내기')
        : await _confirm(context, '$name 선생님을 되돌릴까요?', '다시 로그인할 수 있어요. 담당 반은 다시 정해 주세요.', '되돌리기');
    if (!ok || !mounted) return;
    final repo = ref.read(repoProvider);
    final me = ref.read(currentUserProvider);
    try {
      await ref.read(memberApiProvider)!.update(id, status: archive ? 'archived' : 'approved');
      if (archive && repo.allStaff.any((s) => s.id == id)) repo.setStaffClasses(id, const {}, by: me);
      repo.logNote(me, '$name 선생님 ${archive ? '아카이브로 보냄' : '아카이브에서 되돌림'}');
      if (mounted) showDsToast(context, archive ? '$name 선생님을 아카이브로 보냈어요' : '$name 선생님을 되돌렸어요');
      await _load();
    } catch (_) {
      if (mounted) showDsToast(context, '처리하지 못했어요. 다시 해 주세요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
    }
  }

  Future<void> _setAdmin(Map<String, dynamic> u, bool admin) async {
    try {
      await ref.read(memberApiProvider)!.update(u['id'] as String, admin: admin);
      ref.read(repoProvider).logNote(ref.read(currentUserProvider), '${u['name']} 선생님 관리자 페이지 권한 ${admin ? '켬' : '끔'}');
      await _load();
    } catch (_) {
      if (mounted) showDsToast(context, '바꾸지 못했어요.', icon: Icons.error_outline_rounded, iconColor: Ds.red500);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final users = _users;
    if (ref.watch(memberApiProvider) == null) {
      return _pageFrame(
        title: '선생님 관리',
        sub: '회원 계정(운영 DB)으로 로그인해야 쓸 수 있어요.',
        child: const SizedBox.shrink(),
      );
    }
    final pending = users?.where((u) => u['status'] == 'pending').toList() ?? const [];
    final approved = users?.where((u) => u['status'] == 'approved').toList() ?? const [];
    final rejected = users?.where((u) => u['status'] == 'rejected').toList() ?? const [];
    final archived = users?.where((u) => u['status'] == 'archived').toList() ?? const [];
    // 아카이브 · 되돌리기: 관리자 역할만. 관리자 역할인 계정은 admin 만.
    bool canArchive(Map<String, dynamic> u) =>
        repo.isManager(me) && u['id'] != me && u['id'] != 'admin' && (me == 'admin' || !repo.isManager(u['id'] as String));
    String classNames(Iterable ids) =>
        [for (final c in ids) repo.classes.where((x) => x.id == c).firstOrNull?.name].whereType<String>().join(', ');

    return _pageFrame(
      title: '선생님 관리',
      sub: '가입 신청을 확인하고 승인해요. 직종 · 담당 반 · 관리자 페이지 권한을 정해요.',
      action: McGrayButton(label: '새로고침', icon: Icons.refresh_rounded, onTap: _load),
      child: users == null
          ? Center(child: Text(_error ?? '불러오는 중…', style: mcText(13, color: Ds.gray500)))
          : ListView(children: [
              McCardTitle('가입 신청 ${pending.length}명', icon: Icons.how_to_reg_rounded, size: 15),
              const SizedBox(height: 10),
              if (pending.isEmpty) Text('새 가입 신청이 없어요', style: mcText(13, color: Ds.gray500)),
              for (final u in pending)
                _UserCard(
                  key: ValueKey('pending-${u['id']}'),
                  title: '${u['name']}  (${u['id']})',
                  sub: '신청 ${_when(DateTime.parse(u['createdAt'] as String).toLocal())} · 희망 반: '
                      '${(u['classIds'] as List).isEmpty ? '선택 안 함' : classNames(u['classIds'] as List)}',
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    McGrayButton(key: ValueKey('reject-${u['id']}'), label: '거절', onTap: () => _decide(u, false)),
                    const SizedBox(width: 8),
                    McBlueButton(key: ValueKey('approve-${u['id']}'), label: '승인', icon: Icons.check_rounded, onTap: () => _decide(u, true)),
                  ]),
                ),
              const SizedBox(height: 24),
              McCardTitle('선생님 ${approved.length}명', icon: Icons.groups_rounded, size: 15),
              const SizedBox(height: 10),
              for (final u in approved) _approvedCard(repo, me, u),
              if (rejected.isNotEmpty) ...[
                const SizedBox(height: 24),
                McCardTitle('거절한 신청 ${rejected.length}명', icon: Icons.block_rounded, size: 15),
                const SizedBox(height: 10),
                for (final u in rejected)
                  _UserCard(
                    title: '${u['name']}  (${u['id']})',
                    sub: '거절함',
                    trailing: McGrayButton(label: '다시 승인', onTap: () => _decide(u, true)),
                  ),
              ],
              if (archived.isNotEmpty) ...[
                const SizedBox(height: 24),
                McCardTitle('아카이브 ${archived.length}명', icon: Icons.archive_outlined, size: 15),
                const SizedBox(height: 10),
                for (final u in archived)
                  _UserCard(
                    key: ValueKey('archived-${u['id']}'),
                    title: '${u['name']}  (${u['id']})',
                    sub: '사용 중지 · 로그인할 수 없어요',
                    trailing: McBlueButton(
                      key: ValueKey('unarchive-${u['id']}'),
                      label: '되돌리기',
                      icon: Icons.unarchive_outlined,
                      height: 32,
                      onTap: canArchive(u) ? () => _setArchived(u, false) : null,
                    ),
                  ),
              ],
            ]),
    );
  }

  Widget _approvedCard(InMemoryRepository repo, String me, Map<String, dynamic> u) {
    final id = u['id'] as String;
    final inRoster = repo.allStaff.any((s) => s.id == id);
    final role = inRoster ? repo.staff(id).role : Role.care;
    final classes = repo.classesOf(id);
    final admin = u['admin'] == true;
    // 관리자 역할(직종 관리자 · admin)만: 비밀번호 다시 정하기 · 관리자 페이지 권한. 관리자 역할은 admin 만 준다.
    final manager = repo.isManager(me);
    // 역할: admin 은 누구든, 관리자 역할은 관리자가 아닌 다른 선생님만. 내 역할은 스스로 못 바꾼다.
    final canRole = id != 'admin' && (me == 'admin' || (manager && id != me && role != Role.office));
    final canSwitch = manager && id != me && id != 'admin';
    final roleName = role == Role.nurse ? '간호 선생님' : (role == Role.office ? '관리자' : '생활 선생님');
    return _UserCard(
      key: ValueKey('teacher-$id'),
      title: '${u['name']}  ($id)',
      sub: '담당 반: ${classes.isEmpty ? '없음 (모든 반이 보여요)' : classes.map((c) => repo.classOf(c).name).join(', ')}',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        // 첫 관리자(admin) 줄의 버튼(담당 반 · 비밀번호)은 admin 본인에게만 보인다.
        if (id != 'admin' || me == 'admin') ...[
          // 역할: 바꿀 수 없는 사람에게는 글자로만 보인다 (누르는 모양이 아니다).
          if (!canRole)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(roleName, key: ValueKey('role-text-$id'), style: mcText(13, color: Ds.gray700, weight: FontWeight.w600)),
            )
          else
            DropdownButton<Role>(
              key: ValueKey('role-$id'),
              value: role == Role.nurse ? Role.nurse : (role == Role.office ? Role.office : Role.care),
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem(value: Role.care, child: Text('생활 선생님')),
                const DropdownMenuItem(value: Role.nurse, child: Text('간호 선생님')),
                if (me == 'admin' || role == Role.office) const DropdownMenuItem(value: Role.office, child: Text('관리자')),
              ],
              onChanged: (r) {
                if (r == null) return;
                repo.ensureMember(id, u['name'] as String);
                repo.setStaffRole(id, r, by: me);
              },
            ),
          const SizedBox(width: 8),
          McGrayButton(
            key: ValueKey('classes-$id'),
            label: '담당 반',
            icon: Icons.meeting_room_outlined,
            // 다른 선생님의 담당 반은 관리자 역할만 바꾼다 (내 담당 반은 스스로 바꾼다).
            onTap: !manager && id != me ? null : () async {
              final picked = await _pickMany(context, '${u['name']} 선생님 담당 반', [for (final c in repo.classes) (c.id, c.name)], classes);
              if (picked == null) return;
              repo.ensureMember(id, u['name'] as String);
              repo.setStaffClasses(id, picked, by: me);
            },
          ),
          // 내 카드: 내 비밀번호 바꾸기. 다른 선생님 비밀번호 다시 정하기는 관리자 역할에게만 보인다.
          if (id == me) ...[
            const SizedBox(width: 8),
            McGrayButton(
              key: ValueKey('password-$id'),
              label: '비밀번호',
              icon: Icons.lock_outline_rounded,
              onTap: () async {
                final ok = await showPasswordDialog(
                  context,
                  title: '비밀번호 바꾸기',
                  note: '바꾸면 다른 기기에서는 다시 로그인해야 해요.',
                  askCurrent: true,
                  submit: ref.read(memberApiProvider)!.changeMyPassword,
                );
                if (ok && mounted) showDsToast(context, '비밀번호를 바꿨어요');
              },
            ),
          ],
          if (id != me && manager) const SizedBox(width: 8),
          if (id != me && manager)
          McGrayButton(
            key: ValueKey('password-$id'),
            label: '비밀번호',
            icon: Icons.lock_reset_rounded,
            onTap: () async {
              final ok = await showPasswordDialog(
                context,
                title: '${u['name']} 선생님 비밀번호 다시 정하기',
                note: '잊어버렸을 때 새 비밀번호를 정해 알려 주세요. 그 선생님은 모든 기기에서 다시 로그인해야 해요.',
                askCurrent: false,
                submit: (_, next) => ref.read(memberApiProvider)!.setPassword(id, next),
              );
              if (!ok || !mounted) return;
              repo.logNote(me, '${u['name']} 선생님 비밀번호 다시 정함');
              showDsToast(context, '${u['name']} 선생님 비밀번호를 다시 정했어요');
            },
          ),
          if (manager && id != me && (me == 'admin' || role != Role.office)) ...[
            const SizedBox(width: 8),
            McGrayButton(
              key: ValueKey('archive-$id'),
              label: '아카이브',
              icon: Icons.archive_outlined,
              onTap: () => _setArchived(u, true),
            ),
          ],
          const SizedBox(width: 12),
        ],
        Text('관리자 페이지', style: mcText(12, color: Ds.gray600)),
        // 못 바꾸는 스위치는 색은 그대로 두고 눌리지만 않게 한다.
        IgnorePointer(
          ignoring: !canSwitch,
          child: Switch(
            key: ValueKey('admin-$id'),
            value: admin,
            onChanged: (v) {
              if (canSwitch) _setAdmin(u, v);
            },
          ),
        ),
      ]),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({super.key, required this.title, required this.sub, required this.trailing});
  final String title;
  final String sub;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Ds.gray200)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: mcText(14, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(sub, style: mcText(12, color: Ds.gray500)),
            ]),
          ),
          trailing,
        ]),
      );
}

// ─────────────────────────────── 관리 기록

class PcLogsPage extends ConsumerStatefulWidget {
  const PcLogsPage({super.key});

  @override
  ConsumerState<PcLogsPage> createState() => _PcLogsPageState();
}

class _PcLogsPageState extends ConsumerState<PcLogsPage> {
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final logs = repo.searchLogs(_q.text);
    return _pageFrame(
      title: '관리 기록',
      sub: '별님 추가 · 입소 · 내용 변경 · 퇴소(아카이브) · 되돌리기 · 반과 선생님 변경이 모두 남아요.',
      child: McPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              key: const Key('log-search'),
              controller: _q,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: '찾을 글자 (예: 퇴소, 유태안, 왜요쌤 자리)'),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: logs.isEmpty
                ? Center(child: Text('기록이 없어요', style: mcText(13, color: Ds.gray500)))
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    children: [for (final l in logs) _LogLine(repo: repo, log: l)],
                  ),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────── 복약 가이드

/// 복약 가이드 (앱 인수인계 맨 위와 같은 한 장). 관리자 · 간호 선생님이 글 · 사진 · PDF 블록으로 고친다.
class PcMedGuidePage extends StatelessWidget {
  const PcMedGuidePage({super.key});

  @override
  Widget build(BuildContext context) => _pageFrame(
        title: '복약 가이드',
        sub: '앱 인수인계 맨 위에 보이는 한 장이에요. 글 · 사진 · PDF를 블록으로 넣고, 블록 오른쪽 위 [편집]으로 고쳐요.',
        child: const MedGuideView(padding: EdgeInsets.only(bottom: 24), maxWidth: 760),
      );
}

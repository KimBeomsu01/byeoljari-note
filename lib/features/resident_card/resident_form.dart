// 별님 등록 · 고치기 (앱 별님카드의 [별님 추가하기], 관리자 페이지 별님 관리가 같이 쓴다).
// 앱: 프로필 사진 · 이름 · 반 · 담당 선생님.  관리자 페이지([full]): 여기에 생년월일 · 성별 · 입소일까지.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';

/// 별님 추가 · 고치기 시트. 저장하면 별님 id.
Future<String?> showResidentForm(BuildContext context, {String? classId, String? residentId, bool full = false}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ResidentForm(classId: classId, residentId: residentId, full: full),
    );

class ResidentForm extends ConsumerStatefulWidget {
  const ResidentForm({super.key, this.classId, this.residentId, this.full = false, this.onDone});
  final String? classId;

  /// 있으면 그 별님 고치기.
  final String? residentId;

  /// 생년월일 · 성별 · 입소일까지 받는다 (관리자 페이지).
  final bool full;

  /// 저장 뒤 (없으면 시트를 닫는다).
  final ValueChanged<String>? onDone;

  @override
  ConsumerState<ResidentForm> createState() => _ResidentFormState();
}

class _ResidentFormState extends ConsumerState<ResidentForm> {
  final _name = TextEditingController();
  String? _classId;
  final Set<String> _managers = {};
  String? _sex;
  DateTime? _birth;
  DateTime? _admitted;
  String? _photo; // 고른 사진 (data: 주소)
  bool _saving = false;
  String? _error;

  Resident? get _editing {
    final id = widget.residentId;
    return id == null ? null : ref.read(repoProvider).resident(id);
  }

  @override
  void initState() {
    super.initState();
    final repo = ref.read(repoProvider);
    final r = _editing;
    if (r != null) {
      _name.text = r.name;
      _classId = r.classId;
      _managers.addAll(r.managerIds);
      _sex = r.sex;
      _birth = r.birthDate;
      _admitted = r.admittedAt;
    } else {
      final me = ref.read(currentUserProvider);
      _classId = widget.classId ?? repo.homeClassOf(me) ?? repo.classes.firstOrNull?.id;
      _admitted = widget.full ? DateTime(repo.now().year, repo.now().month, repo.now().day) : null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await ref.read(photoPickerProvider)();
    if (picked != null && mounted) setState(() => _photo = picked);
  }

  Future<DateTime?> _pickDate(DateTime? initial, {DateTime? first}) => showDatePicker(
        context: context,
        initialDate: initial ?? DateTime(2000, 1, 1),
        firstDate: first ?? DateTime(1930),
        lastDate: DateTime(2100),
        initialEntryMode: DatePickerEntryMode.input,
      );

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = '이름을 적어 주세요');
    if (_classId == null) return setState(() => _error = '별님반을 골라 주세요');
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(repoProvider);
    final me = ref.read(currentUserProvider);
    try {
      String id;
      final r = _editing;
      if (r == null) {
        id = repo
            .addResident(
              classId: _classId!,
              name: name,
              sex: _sex,
              birthDate: _birth,
              admittedAt: _admitted ?? DateTime(repo.now().year, repo.now().month, repo.now().day),
              managerIds: _managers.toList(),
              by: me,
            )
            .id;
      } else {
        id = r.id;
        repo.updateResident(id,
            by: me, name: name, classId: _classId, sex: _sex, birthDate: _birth, admittedAt: _admitted, managerIds: _managers.toList());
      }
      if (_photo != null) {
        final url = await ref.read(photoUploadProvider)(_photo!);
        repo.addPhoto(id, url, by: me, registering: true);
      }
      if (!mounted) return;
      showDsToast(context, r == null ? '$name 별님을 추가했어요' : '$name 별님 정보를 고쳤어요');
      if (widget.onDone != null) {
        widget.onDone!(id);
      } else {
        Navigator.of(context).pop(id);
      }
    } catch (e) {
      setState(() {
        _saving = false;
        _error = '저장하지 못했어요. 다시 해 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final classes = repo.classes;
    final teachers = repo.allStaff.where((s) => s.role != Role.doctor).toList();
    final editing = widget.residentId != null;
    final current = editing ? repo.profilePhotoOf(widget.residentId!)?.url : null;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(t, style: const TextStyle(fontSize: T.body, fontWeight: FontWeight.w700, color: Ds.gray900)),
        );
    String ymd(DateTime? d) => d == null ? '고르기' : InMemoryRepository.ymd(d);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(editing ? '별님 정보 고치기' : '별님 추가하기',
              style: const TextStyle(fontSize: T.title, fontWeight: FontWeight.w700, color: Ds.gray900)),
          const SizedBox(height: 16),
          Center(
            child: Semantics(
              button: true,
              label: '프로필 사진 고르기',
              child: InkWell(
                key: const Key('rf-photo'),
                customBorder: const CircleBorder(),
                onTap: _pickPhoto,
                child: Stack(children: [
                  _photo != null
                      ? ResidentCircle(label: '', url: _photo, size: 88)
                      : (current != null
                          ? ResidentCircle(label: '', url: current, size: 88)
                          : Container(
                              width: 88,
                              height: 88,
                              decoration: const BoxDecoration(color: Ds.gray100, shape: BoxShape.circle),
                              child: const Icon(Icons.person_rounded, size: 44, color: Ds.gray400),
                            )),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: Ds.violet500, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: const Icon(Icons.photo_camera_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text('프로필 사진 (선택)', textAlign: TextAlign.center, style: TextStyle(fontSize: T.caption, color: Ds.gray500)),
          label('이름'),
          TextField(key: const Key('rf-name'), controller: _name, decoration: const InputDecoration(hintText: '별님 이름')),
          label('별님반'),
          if (classes.isEmpty)
            const Text('먼저 관리자 페이지에서 별님반을 만들어 주세요.', style: TextStyle(fontSize: T.caption, color: Ds.red500))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in classes)
                IntrinsicWidth(child: DsChip(label: c.name, selected: _classId == c.id, onTap: () => setState(() => _classId = c.id))),
            ]),
          label('담당 선생님 (여러 명 고를 수 있어요)'),
          if (teachers.isEmpty)
            const Text('가입한 선생님이 없어요.', style: TextStyle(fontSize: T.caption, color: Ds.gray500))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in teachers)
                IntrinsicWidth(
                  child: DsChip(
                    label: s.name,
                    selected: _managers.contains(s.id),
                    onTap: () => setState(() => _managers.contains(s.id) ? _managers.remove(s.id) : _managers.add(s.id)),
                  ),
                ),
            ]),
          if (widget.full) ...[
            label('성별'),
            Wrap(spacing: 8, children: [
              for (final s in const ['남', '여'])
                IntrinsicWidth(child: DsChip(label: s == '남' ? '남성' : '여성', selected: _sex == s, onTap: () => setState(() => _sex = s))),
            ]),
            label('생년월일'),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('rf-birth'),
                icon: const Icon(Icons.cake_outlined, size: 18),
                label: Text(ymd(_birth)),
                onPressed: () async {
                  final d = await _pickDate(_birth);
                  if (d != null) setState(() => _birth = d);
                },
              ),
            ),
            label('입소일'),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('rf-admitted'),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(ymd(_admitted)),
                onPressed: () async {
                  final d = await _pickDate(_admitted ?? repo.now(), first: DateTime(1980));
                  if (d != null) setState(() => _admitted = d);
                },
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontSize: T.label, fontWeight: FontWeight.w600, color: Ds.red500)),
          ],
          const SizedBox(height: 20),
          DsButton(editing ? '저장' : '별님 추가',
              key: const Key('rf-save'), height: 52, expand: true, onPressed: _saving || classes.isEmpty ? null : _save),
        ]),
      ),
    );
  }
}

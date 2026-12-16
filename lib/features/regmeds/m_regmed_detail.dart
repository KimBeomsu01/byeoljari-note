// 별님 한 명의 정기약 (휴대폰): 약 줄을 그 자리에서 고친다. [저장] 단추는 없고, 뒤로 가면 저장된다.
// - 약 줄: 별(중요) · 약품명 · 투약일수 · 남은 날 · [완료]. 고치는 화면이 따로 없다.
// - [완료]는 묻지 않고 바로 저장한다. "완료한 약 N개 보기"에서 돌려보낼 수 있다.
// - 아래 "다음 예약": 날짜 + 병원 이름(안 써도 된다).
// - 보기만 하는 선생님(간호 선생님 · 관리자가 아닌): 같은 자리에 같은 모양으로 보이지만 고칠 수 없다.
//   [완료] · [+ 약 추가하기] · "돌려보내기"가 없고, 다음 예약은 글로만 보인다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/font_scale.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import 'm_regmed_common.dart';
import 'regmed_store.dart';

/// [addLine]: 빈 약 줄 하나를 열어 둔다 (처방전을 못 읽어 직접 적을 때).
Future<void> openRegMedDetail(BuildContext context, String residentId, {bool addLine = false}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RegMedDetailScreen(residentId: residentId, addLine: addLine)));

/// 고치는 중인 약 한 줄.
class _Line {
  _Line(this.item)
      : name = TextEditingController(text: item.name),
        days = TextEditingController(text: item.days > 0 ? '${item.days}' : '');
  RegItem item;
  final TextEditingController name;
  final TextEditingController days;
  final nameFocus = FocusNode();
  final daysFocus = FocusNode();

  int get dayCount => (int.tryParse(days.text) ?? 0).clamp(0, 3660);

  /// 지금 적혀 있는 값.
  RegItem get current => item.copyWith(name: name.text.trim(), days: dayCount);

  void dispose() {
    name.dispose();
    days.dispose();
    nameFocus.dispose();
    daysFocus.dispose();
  }
}

class RegMedDetailScreen extends ConsumerStatefulWidget {
  const RegMedDetailScreen({super.key, required this.residentId, this.addLine = false});
  final String residentId;
  final bool addLine;

  @override
  ConsumerState<RegMedDetailScreen> createState() => _RegMedDetailScreenState();
}

class _RegMedDetailScreenState extends ConsumerState<RegMedDetailScreen> {
  final _lines = <_Line>[];

  /// 이 별님의 처방전 (날짜를 고치면 여기만 바뀌고, [저장]할 때 서버로 간다).
  final _docs = <String, RegDoc>{};
  final _hospital = TextEditingController();
  final _planHospital = TextEditingController();
  String? _planDate;
  bool _saving = false;

  RegMedStore get _store => ref.read(regMedStoreProvider);
  String get _me => ref.read(currentUserProvider);
  String get _rid => widget.residentId;
  String get _residentName => ref.read(repoProvider).resident(_rid).name;

  @override
  void initState() {
    super.initState();
    _fill();
    _hospital.addListener(_changed);
    _planHospital.addListener(_changed);
    if (widget.addLine && _store.canEdit) _addLine();
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _hospital.dispose();
    _planHospital.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  _Line _newLine(RegItem item) {
    final line = _Line(item);
    line.name.addListener(_changed);
    line.days.addListener(_changed);
    return line;
  }

  /// 저장된 값으로 화면을 채운다.
  void _fill() {
    for (final l in _lines) {
      l.dispose();
    }
    _lines
      ..clear()
      ..addAll([for (final x in _store.items) if (x.residentId == _rid && !x.done) _newLine(x)]);
    _docs
      ..clear()
      ..addAll({for (final d in _store.docsOf(_rid)) d.id: d});
    _hospital.text = _latestDoc?.hospital ?? '';
    final plan = _store.plans[_rid];
    _planDate = plan?.date;
    _planHospital.text = plan?.hospital ?? '';
  }

  /// 가장 최근 처방전 (날짜를 고치는 중이면 고친 날짜로 본다).
  RegDoc? get _latestDoc {
    RegDoc? latest;
    for (final d in _docs.values) {
      if (latest == null || d.issuedOn.compareTo(latest.issuedOn) > 0) latest = d;
    }
    return latest;
  }

  RegItem? _saved(String id) {
    for (final x in _store.items) {
      if (x.id == id) return x;
    }
    return null;
  }

  static bool _blank(RegItem x) => x.name.isEmpty && x.days == 0 && !x.important;

  static bool _sameItem(RegItem a, RegItem b) =>
      a.name == b.name && a.days == b.days && a.important == b.important && a.receivedOn == b.receivedOn;

  /// 고친 약 줄 (새 줄 포함. 아무것도 안 적은 새 줄은 뺀다).
  List<RegItem> get _changedItems {
    final out = <RegItem>[];
    for (final l in _lines) {
      final cur = l.current;
      final old = _saved(cur.id);
      if (old == null ? !_blank(cur) : !_sameItem(old, cur)) out.add(cur);
    }
    return out;
  }

  /// 고친 처방전 (날짜 · 병원).
  List<RegDoc> get _changedDocs {
    final latest = _latestDoc;
    final out = <RegDoc>[];
    for (final old in _store.docsOf(_rid)) {
      var cur = _docs[old.id] ?? old;
      if (latest != null && cur.id == latest.id) cur = cur.copyWith(hospital: _hospital.text.trim());
      if (cur.issuedOn != old.issuedOn || cur.hospital != old.hospital) out.add(cur);
    }
    return out;
  }

  bool get _planChanged {
    final old = _store.plans[_rid];
    return _planDate != old?.date || (_planDate != null && _planHospital.text.trim() != (old?.hospital ?? ''));
  }

  bool get _dirty =>
      _changedItems.isNotEmpty || _changedDocs.isNotEmpty || _planChanged || (_planDate == null && _planHospital.text.trim().isNotEmpty);

  // ── 동작

  void _addLine() {
    final line = _newLine(_store.newManualItem(_rid, by: _me));
    setState(() => _lines.add(line));
    // 새 줄의 약품명 칸에 바로 적을 수 있게.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lines.contains(line)) line.nameFocus.requestFocus();
    });
  }

  Future<DateTime?> _pickDate(DateTime initial, {required DateTime first, required DateTime last}) => showDatePicker(
        context: context,
        initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial),
        firstDate: first,
        lastDate: last,
      );

  /// 묶음의 날짜 단추: 처방전이면 교부일, 직접 추가한 약이면 받은 날. 그 묶음의 약이 같이 바뀐다.
  Future<void> _changeGroupDate(_Group g) async {
    final today = _store.today;
    final picked = await _pickDate(g.date, first: DateTime(today.year - 10), last: DateTime(today.year + 1, 12, 31));
    if (picked == null || !mounted) return;
    final next = ymd(picked);
    setState(() {
      final doc = g.doc;
      if (doc != null) _docs[doc.id] = (_docs[doc.id] ?? doc).copyWith(issuedOn: next);
      for (final l in g.lines) {
        l.item = l.item.copyWith(receivedOn: next);
      }
    });
  }

  /// [완료]: 묻지 않고 바로 목록에서 빼고 저장한다.
  Future<void> _done(_Line line) async {
    final cur = line.current;
    final old = _saved(cur.id);
    final at = _lines.indexOf(line);
    setState(() => _lines.remove(line));
    String? error;
    if (old != null) {
      // 날짜는 [저장]할 때 처방전과 같이 바뀌므로 여기서는 저장된 날짜 그대로 둔다.
      error = await _store.markDone(cur.copyWith(receivedOn: old.receivedOn), by: _me, residentName: _residentName);
    } else if (!_blank(cur)) {
      // 아직 저장하지 않은 새 줄: 완료한 약으로 바로 저장한다.
      error = await _store.saveDetail(
        residentName: _residentName,
        items: [cur.copyWith(doneAt: DateTime.now(), doneBy: _me)],
        docs: const [],
      );
    }
    if (!mounted) return;
    if (error != null) {
      setState(() => _lines.insert(at.clamp(0, _lines.length), line));
      showRegError(context, error);
    } else {
      line.dispose();
    }
  }

  Future<void> _showDone() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DoneSheet(
        residentId: _rid,
        residentName: _residentName,
        canEdit: _store.canEdit,
        onRestored: (id) {
          // 돌려보낸 약을 목록 맨 아래에 다시 넣는다.
          final x = _saved(id);
          if (!mounted || x == null || _lines.any((l) => l.item.id == id)) return;
          setState(() => _lines.add(_newLine(x)));
        },
      ),
    );
  }

  Future<void> _pickPlanDate() async {
    final today = _store.today;
    final picked = await _pickDate(_planDate == null ? today : parseYmd(_planDate!), first: today, last: DateTime(today.year + 3, 12, 31));
    if (picked != null && mounted) setState(() => _planDate = ymd(picked));
  }

  /// 고친 것을 저장한다. 안 되면 까닭을 돌려준다 (되면 null).
  Future<String?> _save() async {
    final planHospital = _planHospital.text.trim();
    if (_planDate == null && planHospital.isNotEmpty) return '예약 날짜를 골라 주세요.';
    final items = _changedItems;
    final docs = _changedDocs;
    // 처방전 날짜를 고치면 그 처방전의 완료한 약도 같은 날짜로 맞춘다.
    for (final d in docs) {
      for (final x in _store.items) {
        if (x.docId == d.id && x.done && x.receivedOn != d.issuedOn) items.add(x.copyWith(receivedOn: d.issuedOn));
      }
    }
    final planChanged = _planChanged;
    final name = _residentName;
    final before = _store.items;
    setState(() => _saving = true);
    String? error;
    if (items.isNotEmpty || docs.isNotEmpty) {
      error = await _store.saveDetail(residentName: name, items: items, docs: docs);
    }
    if (error == null && planChanged) {
      error = _planDate == null
          ? await _store.clearPlan(_rid, residentName: name)
          : await _store.setPlan(_rid, date: _planDate!, hospital: planHospital, by: _me, residentName: name);
    }
    if (!mounted) return error;
    setState(() => _saving = false);
    // 다른 곳에서 먼저 저장해 새로 불러왔으면 그 값으로 다시 채운다.
    if (error != null && !identical(before, _store.items)) setState(_fill);
    return error;
  }

  /// 뒤로 가기: 고친 것이 있으면 저장하고 나간다. 저장이 안 되면 까닭을 알리고, 그냥 나갈지 묻는다.
  Future<void> _leave() async {
    if (_saving) return;
    final error = await _save();
    if (!mounted) return;
    if (error == null) {
      // 위쪽의 뒤로 가기 단추를 가리지 않게 아래쪽에 띄운다.
      showDsToast(context, '저장했어요', bottom: true);
      Navigator.of(context).pop();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('저장하지 못했어요'),
        content: Text(error),
        actions: [
          TextButton(key: const Key('regmed-leave-stay'), onPressed: () => Navigator.pop(d, false), child: const Text('계속 고치기')),
          FilledButton(key: const Key('regmed-leave-ok'), onPressed: () => Navigator.pop(d, true), child: const Text('저장하지 않고 닫기')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  void _openPhoto(String url) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('처방전')),
          body: SafeArea(
            child: InteractiveViewer(maxScale: 5, child: Center(child: ResidentPhotoImage(url, fit: BoxFit.contain))),
          ),
        ),
      ));

  // ── 화면

  /// 약 줄을 묶는다: 처방전마다 (새것부터), 그다음 직접 추가한 약을 받은 날마다.
  List<_Group> get _groups {
    final latest = _latestDoc;
    final docs = _docs.values.toList()..sort((a, b) => b.issuedOn.compareTo(a.issuedOn));
    final out = <_Group>[
      for (final d in docs)
        if (_lines.any((l) => l.item.docId == d.id))
          _Group(
            key: 'doc-${d.id}',
            date: parseYmd(d.issuedOn),
            label: d.id == latest?.id ? '처방전' : '처방전 · 남은 약',
            doc: d,
            lines: [for (final l in _lines) if (l.item.docId == d.id) l],
          ),
    ];
    final manual = <String, List<_Line>>{};
    for (final l in _lines) {
      if (l.item.docId == null || !_docs.containsKey(l.item.docId)) (manual[l.item.receivedOn] ??= []).add(l);
    }
    for (final day in manual.keys.toList()..sort()) {
      out.add(_Group(key: 'manual-$day', date: parseYmd(day), label: '직접 추가', lines: manual[day]!));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    final r = repo.resident(_rid);
    final today = store.today;
    final groups = _groups;
    final doneCount = store.doneOf(_rid).length;
    final photoUrl = store.latestDocOf(_rid)?.photoUrl;
    // 보기만 하는 선생님: 고치는 단추가 없고 칸에 적을 수 없다. 나갈 때 저장하지도 않는다.
    final readOnly = !store.canEdit;
    final dirty = !readOnly && _dirty;
    final plan = store.plans[_rid];

    // 아래 파란 상자: 중요한 약이 있으면 그 가운데 가장 가까운 날, 없으면 가장 늦은 날.
    final current = [for (final l in _lines) l.current]..sort((a, b) => a.dueOn.compareTo(b.dueOn));
    final important = [for (final x in current) if (x.important) x];

    return PopScope(
      // 고친 것이 있으면 뒤로 갈 때 먼저 저장한다.
      canPop: !dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Ds.bg,
        appBar: AppBar(
          title: Row(children: [
            Flexible(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 6),
            // 머리는 한 줄이라 반 이름 · 단추 글자는 키우지 않는다.
            Flexible(
              child: FontCap(
                maxStep: 0,
                child: Text(repo.classOf(r.classId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: T.label, height: 1.4, fontWeight: FontWeight.w500, color: Ds.gray700)),
              ),
            ),
          ]),
          actions: [
            if (photoUrl != null)
              Padding(
                padding: const EdgeInsets.only(right: 20),
                child: Center(
                  child: FontCap(
                    maxStep: 0,
                    child: Material(
                      color: Ds.surface,
                      shape: const StadiumBorder(side: BorderSide(color: Ds.gray200)),
                      clipBehavior: Clip.hardEdge,
                      child: InkWell(
                        key: const Key('regmed-view-photo'),
                        onTap: () => _openPhoto(photoUrl),
                        child: const SizedBox(
                          height: 36,
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Center(
                              widthFactor: 1,
                              child: Text('처방전 보기', style: TextStyle(fontSize: T.label, fontWeight: FontWeight.w700, color: Ds.gray800)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: Column(children: [
          if (_saving) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.paddingOf(context).bottom),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                DsCard(
                  shadow: Ds.shadowCard,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // 보기만 할 때 병원 이름이 없으면 빈 칸을 보여 주지 않는다.
                    if (_docs.isNotEmpty && !(readOnly && _hospital.text.trim().isEmpty)) ...[
                      Row(children: [
                        const Text('병원', style: TextStyle(fontSize: T.label, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray800)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            key: const Key('regmed-hospital'),
                            controller: _hospital,
                            readOnly: readOnly,
                            canRequestFocus: !readOnly,
                            enableInteractiveSelection: !readOnly,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(fontSize: T.bodyMd, color: Ds.gray900),
                            decoration: const InputDecoration(
                              hintText: '예약할 때 쓴 이름',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            ),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                    ],
                    for (final (i, g) in groups.indexed) ...[
                      if (i > 0) const Padding(padding: EdgeInsets.only(top: 8, bottom: 14), child: Divider(height: 1, thickness: 1, color: Ds.gray100)),
                      Row(children: [
                        _DateButton(key: Key('regmed-group-date-${g.key}'), text: dotDate(g.date), onTap: readOnly ? null : () => _changeGroupDate(g)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(g.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: T.label, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray800)),
                        ),
                      ]),
                      for (final l in g.lines)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: _LineRow(
                            key: ValueKey('regmed-line-${l.item.id}'),
                            line: l,
                            today: today,
                            onStar: readOnly ? null : () => setState(() => l.item = l.item.copyWith(important: !l.item.important)),
                            onDone: readOnly ? null : () => _done(l),
                          ),
                        ),
                    ],
                    if (readOnly)
                      SizedBox(height: groups.isEmpty ? 0 : 6)
                    else ...[
                      SizedBox(height: groups.isEmpty ? 0 : 16),
                      _AddButton(key: const Key('regmed-add'), onTap: _addLine),
                    ],
                    if (doneCount > 0)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: const Key('regmed-done-list'),
                          onPressed: _showDone,
                          style: TextButton.styleFrom(foregroundColor: Ds.gray700, padding: const EdgeInsets.symmetric(horizontal: 4)),
                          child: Text('완료한 약 $doneCount개 보기',
                              style: const TextStyle(
                                  fontSize: T.label, fontWeight: FontWeight.w500, color: Ds.gray700, decoration: TextDecoration.underline)),
                        ),
                      )
                    else
                      const SizedBox(height: 10),
                    if (current.isNotEmpty)
                      RegDueBox(
                        key: const Key('regmed-due-box'),
                        label: important.isEmpty ? '가장 늦게 떨어지는 날' : '중요한 약이 떨어지는 날',
                        date: important.isEmpty ? current.last.dueOn : important.first.dueOn,
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                DsCard(
                  shadow: Ds.shadowCard,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('다음 예약', style: TextStyle(fontSize: T.bodyLg, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
                    const SizedBox(height: 14),
                    // 보기만 할 때: 잡혀 있는 예약을 글로만 보여 준다.
                    if (readOnly && plan == null)
                      const Text('예약이 없어요',
                          key: Key('regmed-plan-none'), style: TextStyle(fontSize: T.body, height: 1.5, color: Ds.gray500))
                    else if (readOnly) ...[
                      Text(monthDayWeek(parseYmd(plan!.date)),
                          key: const Key('regmed-plan-text'),
                          style: const TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900, fontFeatures: tabular)),
                      if (plan.hospital.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(plan.hospital,
                            key: const Key('regmed-plan-text-hospital'),
                            style: const TextStyle(fontSize: T.body, height: 1.5, color: Ds.gray700)),
                      ],
                    ] else ...[
                    // 글자가 커서 한 줄에 안 들어가면 단추가 아래로 내려간다.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const Text('예약 날짜', style: TextStyle(fontSize: T.body, height: 1.5, fontWeight: FontWeight.w600, color: Ds.gray800)),
                        _DateButton(
                          key: const Key('regmed-plan-date'),
                          text: _planDate == null ? '날짜 고르기' : monthDayWeek(parseYmd(_planDate!)),
                          icon: Icons.calendar_today_outlined,
                          height: 36,
                          filled: true,
                          onTap: _pickPlanDate,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('regmed-plan-hospital'),
                      controller: _planHospital,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(fontSize: T.bodyMd, color: Ds.gray900),
                      decoration: const InputDecoration(hintText: '병원 이름 (안 써도 돼요)'),
                    ),
                    if (_planDate != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const Key('regmed-plan-clear'),
                          onPressed: () => setState(() {
                            _planDate = null;
                            _planHospital.clear();
                          }),
                          style: TextButton.styleFrom(foregroundColor: Ds.gray600),
                          child: const Text('예약 지우기'),
                        ),
                      ),
                    ],
                  ]),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// 약 줄 묶음 (처방전 한 장 또는 직접 추가한 날).
class _Group {
  const _Group({required this.key, required this.date, required this.label, required this.lines, this.doc});
  final String key;
  final DateTime date;
  final String label;
  final RegDoc? doc;
  final List<_Line> lines;
}

/// 날짜 단추: "2026.11.21" · "날짜 고르기".
class _DateButton extends StatelessWidget {
  const _DateButton({super.key, required this.text, required this.onTap, this.icon, this.height = 30, this.filled = false});
  final String text;

  /// null 이면 눌리지 않는다 (보기만 할 때).
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;
  final bool filled;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: Material(
          color: filled ? Ds.gray100 : Ds.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(filled ? 12 : 10), side: const BorderSide(color: Ds.gray200)),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: filled ? 14 : 10, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[Icon(icon, size: 15, color: Ds.gray800), const SizedBox(width: 6)],
                  // 날짜가 길어서 한 단계까지만 커진다.
                  FontCap(
                    maxStep: 1,
                    child: Text(text,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: filled ? T.body : T.label,
                            fontWeight: FontWeight.w700,
                            color: filled ? Ds.gray800 : Ds.gray900,
                            fontFeatures: tabular)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// "+ 약 추가하기"
class _AddButton extends StatelessWidget {
  const _AddButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: Ds.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button), side: const BorderSide(color: Ds.gray400)),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: const Center(
                child: Text('+ 약 추가하기', style: TextStyle(fontSize: T.body, fontWeight: FontWeight.w600, color: Ds.gray700)),
              ),
            ),
          ),
        ),
      );
}

/// 약 한 줄: 별 · [약품명 / 투약일수 + 남은 날] · 완료.
class _LineRow extends StatelessWidget {
  const _LineRow({super.key, required this.line, required this.today, required this.onStar, required this.onDone});
  final _Line line;
  final DateTime today;

  /// 둘 다 null 이면 보기만 하는 줄: 별이 눌리지 않고, 칸에 적을 수 없고, [완료]가 없다.
  final VoidCallback? onStar;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final readOnly = onStar == null;
    final id = line.item.id;
    final on = line.item.important;
    final cur = line.current;
    final left = cur.leftOn(today);
    final step = fontStepOf(context);

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        button: !readOnly,
        toggled: on,
        label: '중요한 약',
        excludeSemantics: true,
        child: Material(
          color: on ? Ds.orange50 : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            key: Key('regmed-star-$id'),
            onTap: onStar,
            child: SizedBox(
              width: 32,
              height: 44,
              child: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: 20, color: on ? Ds.orange500 : Ds.gray400),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: Key('regmed-name-$id'),
            controller: line.name,
            focusNode: line.nameFocus,
            readOnly: readOnly,
            canRequestFocus: !readOnly,
            enableInteractiveSelection: !readOnly,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => line.daysFocus.requestFocus(),
            style: const TextStyle(fontSize: T.bodyMd, color: Ds.gray900),
            decoration: InputDecoration(
              hintText: readOnly ? null : '약품명 (안 써도 돼요)',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            // 투약일수: 숫자만 적는다. "일"은 옆에 붙어 있다. 어디를 눌러도 숫자 칸에 커서가 간다.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: readOnly ? null : line.daysFocus.requestFocus,
              child: Container(
                width: 64.0 + 12 * step,
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Ds.gray50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Ds.gray200),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Expanded(
                    child: TextField(
                      key: Key('regmed-days-$id'),
                      controller: line.days,
                      focusNode: line.daysFocus,
                      readOnly: readOnly,
                      canRequestFocus: !readOnly,
                      enableInteractiveSelection: !readOnly,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      textAlign: TextAlign.right,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, _MaxDays()],
                      style: const TextStyle(fontSize: T.body, fontWeight: FontWeight.w700, color: Ds.gray900, fontFeatures: tabular),
                      decoration: const InputDecoration(
                        hintText: '0',
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Text('일', style: TextStyle(fontSize: T.body, fontWeight: FontWeight.w700, color: Ds.gray900)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            // 남은 날: 일수 · 날짜를 고치는 대로 바로 바뀐다.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: cur.days == 0
                    ? RegLeftPill(readOnly ? '일수 없음' : '일수 입력', key: Key('regmed-tag-$id'), tone: RegTone.gray, fontSize: T.caption)
                    : RegLeftPill(leftWords(left), key: Key('regmed-tag-$id'), tone: toneOf(left), fontSize: T.caption),
              ),
            ),
          ]),
        ]),
      ),
      if (onDone != null) const SizedBox(width: 6),
      if (onDone != null)
      Material(
        color: Ds.gray100,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Ds.gray200)),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          key: Key('regmed-done-$id'),
          onTap: onDone,
          child: const SizedBox(
            width: 48,
            height: 44,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('완료', maxLines: 1, style: TextStyle(fontSize: T.label, fontWeight: FontWeight.w700, color: Ds.gray800)),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// 투약일수는 0–3660.
class _MaxDays extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) return newValue;
    final n = int.tryParse(newValue.text);
    return n == null || n > 3660 ? oldValue : newValue;
  }
}

/// "완료한 약 N개": 돌려보내면 다시 목록에 나온다.
class _DoneSheet extends ConsumerWidget {
  const _DoneSheet({required this.residentId, required this.residentName, required this.canEdit, required this.onRestored});
  final String residentId;
  final String residentName;

  /// false 면 보기만 한다 ("돌려보내기"가 없다).
  final bool canEdit;
  final ValueChanged<String> onRestored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(regMedStoreProvider);
    final done = store.doneOf(residentId);
    final docs = {for (final d in store.docs) d.id: d};

    String where(RegItem x) {
      final doc = docs[x.docId];
      return '${doc == null ? '직접 추가' : '${monthDay(parseYmd(doc.issuedOn))} 처방전'} · ${x.days}일치';
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('완료한 약 ${done.length}개', style: const TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
        const SizedBox(height: 4),
        const Text('새 처방전을 올리면 여기는 비워져요.', style: TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray700)),
        const SizedBox(height: 14),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, x) in done.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                  decoration: BoxDecoration(color: Ds.gray50, borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(x.name.isEmpty ? '약' : x.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w600, color: Ds.gray800)),
                        const SizedBox(height: 2),
                        Text(where(x), style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray700)),
                      ]),
                    ),
                    if (canEdit) const SizedBox(width: 10),
                    // 단추 글자는 한 단계까지만 커진다 (약 이름 자리를 남긴다).
                    if (canEdit)
                    FontCap(
                      maxStep: 1,
                      child: Material(
                        color: Ds.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Ds.gray200)),
                        clipBehavior: Clip.hardEdge,
                        child: InkWell(
                          key: Key('regmed-restore-${x.id}'),
                          onTap: () async {
                            final error = await store.restore(x, residentName: residentName);
                            if (error == null) {
                              onRestored(x.id);
                            } else if (context.mounted) {
                              showRegError(context, error);
                            }
                          },
                          child: const SizedBox(
                            height: 44,
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14),
                              child: Center(
                                widthFactor: 1,
                                child: Text('돌려보내기', style: TextStyle(fontSize: T.label, fontWeight: FontWeight.w700, color: Color(0xFF5B3FD1))),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 14),
        DsButton('닫기', key: const Key('regmed-done-close'), kind: DsButtonKind.gray, height: 52, expand: true, onPressed: () => Navigator.pop(context)),
      ]),
    );
  }
}

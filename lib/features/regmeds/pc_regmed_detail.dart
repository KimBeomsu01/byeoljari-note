// 정기약 (PC 관리자 페이지) 상세 창 "고치기": 별님 한 명의 약 줄을 그 자리에서 고친다.
// 고친 것은 [저장]을 누를 때 한 번에 저장하고, [완료]만 누르는 즉시 저장한다.
// 보기만 하는 선생님(RegMedStore.canEdit 가 false)에게는 같은 창을 고칠 수 없게 보여 준다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../pc/pc_calls_common.dart';
import '../pc/pc_dashboard_ui.dart' show showPcDialog;
import 'pc_regmed_dialogs.dart';
import 'regmed_store.dart';

/// 상세 창을 연다. [startWithNewLine]: 처방전을 읽지 못해 직접 적을 때, 빈 줄 하나를 미리 둔다.
Future<void> showRegDetailDialog(BuildContext context, {required Resident resident, bool startWithNewLine = false}) =>
    showPcDialog<void>(context, maxWidth: 640, builder: (ctx) => _DetailBody(resident: resident, startWithNewLine: startWithNewLine));

/// 한 줄에서 고친 값 (저장 전). 저장소의 줄 위에 덮어 보여 준다.
class _Patch {
  String? name;
  int? days;
  bool? important;
  String? receivedOn;
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({required this.resident, required this.startWithNewLine});
  final Resident resident;
  final bool startWithNewLine;

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  final _patch = <String, _Patch>{};

  /// 새로 추가한 줄 (아직 저장하지 않았다).
  final _added = <RegItem>[];

  /// 처방전 날짜를 바꾼 것 (처방전 id → YYYY-MM-DD).
  final _docIssued = <String, String>{};
  final _names = <String, TextEditingController>{};
  final _days = <String, TextEditingController>{};
  final _focus = <String, FocusNode>{};
  TextEditingController? _hospital;
  String _hospitalWas = '';
  bool _saving = false;

  String get _rid => widget.resident.id;

  @override
  void initState() {
    super.initState();
    if (widget.startWithNewLine && ref.read(regMedStoreProvider).canEdit) _addLine(notify: false);
  }

  @override
  void dispose() {
    for (final c in [..._names.values, ..._days.values]) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _hospital?.dispose();
    super.dispose();
  }

  RegItem _view(RegItem x) {
    final p = _patch[x.id];
    return p == null ? x : x.copyWith(name: p.name, days: p.days, important: p.important, receivedOn: p.receivedOn);
  }

  _Patch _p(String id) => _patch.putIfAbsent(id, _Patch.new);

  void _addLine({bool notify = true}) {
    final item = ref.read(regMedStoreProvider).newManualItem(_rid, by: ref.read(currentUserProvider));
    final node = _focus[item.id] = FocusNode();
    _added.add(item);
    if (notify) setState(() {});
    // 새 줄의 약품명 칸에 바로 적을 수 있게
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  bool _blank(RegItem v) => v.name.trim().isEmpty && v.days == 0 && !v.important;

  /// 저장하지 않은 고침이 있다 (손대지 않은 빈 줄은 세지 않는다).
  bool get _dirty =>
      _patch.keys.any((id) => !_added.any((a) => a.id == id)) ||
      _docIssued.isNotEmpty ||
      _added.any((a) => !_blank(_view(a))) ||
      (_hospital != null && _hospital!.text.trim() != _hospitalWas);

  Future<void> _done(RegItem line) async {
    // 아직 저장하지 않은 새 줄은 그냥 뺀다
    if (_added.any((a) => a.id == line.id)) {
      setState(() {
        _added.removeWhere((a) => a.id == line.id);
        _patch.remove(line.id);
      });
      return;
    }
    final error = await ref
        .read(regMedStoreProvider)
        .markDone(line.copyWith(name: line.name.trim()), by: ref.read(currentUserProvider), residentName: widget.resident.name);
    if (!mounted) return;
    if (error != null) return regToastError(context, error);
    // 이 줄에서 고친 것은 완료와 함께 저장됐다
    setState(() => _patch.remove(line.id));
  }

  Future<void> _pickDate(String current, void Function(String next) apply) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseYmd(current),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() => apply(ymd(picked)));
  }

  Future<void> _save() async {
    final store = ref.read(regMedStoreProvider);
    final items = <RegItem>[];
    for (final id in _patch.keys) {
      final stored = store.items.where((x) => x.id == id).firstOrNull;
      if (stored == null) continue;
      final v = _view(stored);
      items.add(v.copyWith(name: v.name.trim()));
    }
    for (final a in _added) {
      final v = _view(a);
      // 아무것도 적지 않은 빈 줄은 저장하지 않는다
      if (_blank(v)) continue;
      items.add(v.copyWith(name: v.name.trim()));
    }
    final latest = store.latestDocOf(_rid);
    final docs = <RegDoc>[];
    for (final d in store.docsOf(_rid)) {
      final hospital = d.id == latest?.id && _hospital != null ? _hospital!.text.trim() : d.hospital;
      final issued = _docIssued[d.id] ?? d.issuedOn;
      if (hospital != d.hospital || issued != d.issuedOn) docs.add(d.copyWith(issuedOn: issued, hospital: hospital));
    }
    if (items.isEmpty && docs.isEmpty) return Navigator.pop(context);
    setState(() => _saving = true);
    final error = await store.saveDetail(residentName: widget.resident.name, items: items, docs: docs);
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) return regToastError(context, error);
    Navigator.pop(context);
    showDsToast(context, '${widget.resident.name} 별님 정기약을 저장했어요');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    final r = widget.resident;
    final today = store.today;
    final canEdit = store.canEdit;

    // 줄은 넣은 순서 그대로 둔다 (일수를 적는 동안 줄이 자리를 옮기지 않게)
    final stored = [for (final x in store.items) if (x.residentId == _rid && !x.done) x];
    final lines = [for (final x in [...stored, ..._added.where((a) => !stored.any((s) => s.id == a.id))]) _view(x)];
    final docs = [for (final d in store.docsOf(_rid)) d.copyWith(issuedOn: _docIssued[d.id])]..sort((a, b) => b.issuedOn.compareTo(a.issuedOn));
    final latest = store.latestDocOf(_rid);
    final docIds = {for (final d in docs) d.id};
    final doneCount = store.doneOf(_rid).length;

    if (latest != null && _hospital == null) {
      _hospitalWas = latest.hospital;
      _hospital = TextEditingController(text: latest.hospital);
    }

    final groups = <Widget>[];
    void group(String date, String label, Key key, void Function(String next) onDate, List<RegItem> of) {
      final chip = Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Ds.gray200)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: canEdit ? () => _pickDate(date, onDate) : null,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: Text(dotDate(parseYmd(date)), style: mcText(13, weight: FontWeight.w700, height: 1.2, mono: true)),
          ),
        ),
      );
      groups.add(Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: Row(children: [
          canEdit ? Tooltip(message: '날짜 바꾸기', child: chip) : chip,
          const SizedBox(width: 8),
          Text(label, style: mcText(13, weight: FontWeight.w700, color: Ds.gray800)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1, color: Ds.gray200)),
        ]),
      ));
      for (final x in of) {
        groups.add(_line(x, today, canEdit));
      }
    }

    // 처방전마다 (새것부터). 남은 약이 없는 처방전은 보이지 않는다.
    for (final d in docs) {
      final of = [for (final x in lines) if (x.docId == d.id) x];
      if (of.isEmpty) continue;
      group(d.issuedOn, d.id == latest?.id ? '처방전' : '처방전 · 남은 약', ValueKey('regmed-date-${d.id}'), (next) {
        _docIssued[d.id] = next;
        // 그 처방전의 약은 받은 날도 같이 바뀐다 (완료한 약도)
        for (final x in store.items) {
          if (x.docId == d.id) _p(x.id).receivedOn = next;
        }
      }, of);
    }
    // 직접 추가한 약은 받은 날마다
    final manual = [for (final x in lines) if (x.docId == null || !docIds.contains(x.docId)) x];
    for (final date in {for (final x in manual) x.receivedOn}.toList()..sort()) {
      final of = [for (final x in manual) if (x.receivedOn == date) x];
      group(date, '직접 추가', ValueKey('regmed-date-manual-$date'), (next) {
        for (final x in of) {
          _p(x.id).receivedOn = next;
        }
      }, of);
    }

    // 아래 상자: 중요한 약이 있으면 그 약이 떨어지는 가장 가까운 날, 없으면 가장 늦게 떨어지는 날
    final counted = [for (final x in lines) if (x.days > 0) x]..sort((a, b) => a.dueOn.compareTo(b.dueOn));
    final important = [for (final x in counted) if (x.important) x];
    final refDue = counted.isEmpty ? null : (important.isEmpty ? counted.last.dueOn : important.first.dueOn);

    // 보기만 할 때는 고친 것이 있을 수 없다 (닫을 때 묻지 않는다)
    final dirty = canEdit && _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await regConfirm(context, '저장하지 않고 닫을까요?', ok: '닫기') && mounted) nav.pop();
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height - 80).clamp(360, 920)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Flexible(
              child: Text('${r.name} 정기약', maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(21, weight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Text(repo.classOf(r.classId).name, style: mcText(13, color: Ds.gray500)),
            const Spacer(),
            if (latest != null && latest.photoUrl != null)
              McGrayButton(
                key: const Key('regmed-photo'),
                label: '처방전 보기',
                onTap: () => showRegPhotoDialog(context,
                    title: '${r.name} 처방전 · ${dotDate(parseYmd(latest.issuedOn))}', url: latest.photoUrl!),
              ),
          ]),
          const SizedBox(height: 18),
          Flexible(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_hospital != null) ...[
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '병원 ', style: mcText(14, weight: FontWeight.w700)),
                    TextSpan(text: '예약할 때 쓴 이름', style: mcText(12, color: Ds.gray500)),
                  ])),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('regmed-doc-hospital'),
                    controller: _hospital,
                    maxLength: 40,
                    readOnly: !canEdit,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(hintText: '병원 이름', counterText: '', isDense: true),
                  ),
                  const SizedBox(height: 20),
                ],
                Row(children: [
                  SizedBox(width: 36, child: Text('중요', textAlign: TextAlign.center, style: mcText(12, color: Ds.gray500))),
                  const SizedBox(width: 8),
                  Expanded(child: Text('약', style: mcText(14, weight: FontWeight.w700))),
                  const SizedBox(width: 8),
                  SizedBox(width: _daysW, child: Text('투약일수', textAlign: TextAlign.center, style: mcText(12, color: Ds.gray500))),
                  const SizedBox(width: 8),
                  SizedBox(width: _leftW, child: Text('남은 날', textAlign: TextAlign.center, style: mcText(12, color: Ds.gray500))),
                  if (canEdit) const SizedBox(width: 8 + _doneW),
                ]),
                if (lines.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(canEdit ? '남은 약이 없어요. [약 추가하기]로 적을 수 있어요.' : '남은 약이 없어요.', style: mcText(13, color: Ds.gray500)),
                  ),
                ...groups,
                const SizedBox(height: 8),
                Row(children: [
                  if (canEdit)
                    Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Ds.gray400, style: BorderStyle.solid)),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const Key('regmed-add'),
                        onTap: _addLine,
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          child: Text('+ 약 추가하기', style: mcText(14, weight: FontWeight.w600, color: Ds.gray700, height: 1.2)),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (doneCount > 0)
                    TextButton(
                      key: const Key('regmed-show-done'),
                      onPressed: () => showRegDoneDialog(context, resident: r),
                      style: TextButton.styleFrom(foregroundColor: Ds.gray700, padding: const EdgeInsets.symmetric(horizontal: 4)),
                      child: Text('완료한 약 $doneCount개 보기',
                          style: mcText(13, color: Ds.gray700).copyWith(decoration: TextDecoration.underline)),
                    ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          RegDueBox(
            key: const Key('regmed-refdue'),
            label: important.isEmpty ? '가장 늦게 떨어지는 날' : '중요한 약이 떨어지는 날',
            value: refDue == null ? '-' : monthDayWeek(refDue),
          ),
          const SizedBox(height: 14),
          if (canEdit)
            DsButton('저장', key: const Key('regmed-save'), height: 52, expand: true, onPressed: _saving ? null : _save)
          else
            DsButton('닫기', key: const Key('regmed-close'), height: 52, expand: true, onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }

  static const double _daysW = 72;
  static const double _leftW = 76;
  static const double _doneW = 54;

  /// 약 한 줄: 별(중요) · 약품명 · 투약일수 · 남은 날 · 완료. 처방전에서 온 약도 직접 추가한 약도 같은 모양.
  /// [canEdit] 가 false 면 같은 자리에 보여 주기만 한다 (칸은 읽기 전용, 별은 눌리지 않고, 완료는 없다).
  Widget _line(RegItem x, DateTime today, bool canEdit) {
    final name = _names.putIfAbsent(x.id, () => TextEditingController(text: x.name));
    final days = _days.putIfAbsent(x.id, () => TextEditingController(text: x.days == 0 ? '' : '${x.days}'));
    final left = x.leftOn(today);
    return Padding(
      key: ValueKey('regmed-line-${x.id}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Tooltip(
          message: '중요한 약',
          child: Material(
            color: x.important ? Ds.orange50 : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('regmed-star-${x.id}'),
              onTap: canEdit ? () => setState(() => _p(x.id).important = !x.important) : null,
              child: SizedBox(
                width: 36,
                height: 44,
                child: Icon(x.important ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 20, color: x.important ? Ds.orange500 : Ds.gray400),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            key: ValueKey('regmed-name-${x.id}'),
            controller: name,
            focusNode: _focus[x.id],
            maxLength: 80,
            readOnly: !canEdit,
            style: mcText(14, height: 1.3),
            onChanged: (v) => setState(() => _p(x.id).name = v),
            decoration: InputDecoration(
              hintText: canEdit ? '약품명 (안 써도 돼요)' : '이름 없는 약',
              counterText: '',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: _daysW,
          child: TextField(
            key: ValueKey('regmed-days-${x.id}'),
            controller: days,
            textAlign: TextAlign.center,
            readOnly: !canEdit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            style: mcText(14, weight: FontWeight.w700, height: 1.3),
            onChanged: (v) {
              final n = int.tryParse(v) ?? 0;
              // 3660일(10년)까지만
              if (n > 3660) {
                days.value = const TextEditingValue(text: '3660', selection: TextSelection.collapsed(offset: 4));
              }
              setState(() => _p(x.id).days = n.clamp(0, 3660));
            },
            decoration: InputDecoration(
              hintText: '일수',
              // 단위 "일"은 숫자 옆에 보여 주기만 한다 (적지 않는다)
              suffixText: '일',
              suffixStyle: mcText(13, weight: FontWeight.w600, color: Ds.gray600, height: 1.3),
              counterText: '',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            ),
          ),
        ),
        const SizedBox(width: 8),
        PcRegTag(
          x.days == 0 ? (canEdit ? '일수 입력' : '일수 없음') : leftWords(left),
          key: ValueKey('regmed-left-${x.id}'),
          tone: x.days == 0 ? RegTone.gray : toneOf(left),
          width: _leftW,
        ),
        if (canEdit) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: _doneW,
            child: McGrayButton(key: ValueKey('regmed-done-${x.id}'), label: '완료', onTap: () => _done(x)),
          ),
        ],
      ]),
    );
  }
}

// 정기약 (PC 관리자 페이지)의 작은 창들: 올린 뒤 확인 · 별님 고르기 · 예약 날짜 · 완료한 약 보기 · 처방전 사진.
// 모양은 관리자 페이지의 다른 창(showPcDialog · Mc 버튼)을 그대로 쓴다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../pc/pc_calls_common.dart';
import '../pc/pc_dashboard_ui.dart' show showPcDialog;
import 'regmed_store.dart';

/// 안 됐을 때의 토스트 (빨간 표시).
void regToastError(BuildContext context, String text) =>
    showDsToast(context, text, icon: Icons.error_outline_rounded, iconColor: Ds.red500);

/// 올해가 아니면 해까지 적는다: "2027년 2월 8일 (월)".
String regDateWords(DateTime d, DateTime today) => d.year == today.year ? monthDayWeek(d) : '${d.year}년 ${monthDayWeek(d)}';

/// 남은 날 표시 (둥근 꼬리표). 색은 앱의 빨강 · 주황 · 회색 꼬리표 색 그대로.
class PcRegTag extends StatelessWidget {
  const PcRegTag(this.text, {super.key, required this.tone, this.star = false, this.width});
  final String text;
  final RegTone tone;

  /// 중요한 약이 떨어지는 날이면 앞에 작은 별.
  final bool star;

  /// 정해 주면 그 폭에 가운데로 (상세 창의 줄 맞춤).
  final double? width;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = DsTag.colors(switch (tone) {
      RegTone.red => TagTone.red,
      RegTone.orange => TagTone.orange,
      RegTone.gray => TagTone.gray,
    });
    return Container(
      width: width,
      alignment: width == null ? null : Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: width == null ? 10 : 2, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (star) ...[Icon(Icons.star_rounded, size: 13, color: fg), const SizedBox(width: 2)],
        Flexible(
          child: Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(12, weight: FontWeight.w700, color: fg, height: 1.33)),
        ),
      ]),
    );
  }
}

/// 둥근 색 버튼 (파랑 · 초록 · 회색 바탕). 목록 줄의 "받아 왔어요" · 예약 표시에 쓴다.
class PcRegPill extends StatelessWidget {
  const PcRegPill({super.key, required this.label, required this.onTap, required this.bg, required this.fg, this.icon, this.maxWidth});
  final String label;
  final VoidCallback? onTap;
  final Color bg;
  final Color fg;
  final IconData? icon;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? double.infinity),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 4)],
                Flexible(
                  child: Text(label,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(12, weight: FontWeight.w700, color: fg, height: 1.2)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// 작은 확인 창 (취소 / [ok]).
Future<bool> regConfirm(BuildContext context, String title, {String? body, required String ok}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          FilledButton(key: const Key('regmed-confirm-ok'), onPressed: () => Navigator.pop(d, true), child: Text(ok)),
        ],
      ),
    ) ==
    true;

/// "처방전을 읽고 있어요" (읽는 동안 닫을 수 없다). 끝나면 부른 쪽이 닫는다.
void showRegBusy(BuildContext context) {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x66000000),
    builder: (_) => PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Ds.gray200)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Ds.blue500)),
            const SizedBox(width: 14),
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('처방전을 읽고 있어요', style: mcText(15, weight: FontWeight.w700)),
                Text('1분쯤 걸릴 수 있어요.', style: mcText(12.5, color: Ds.gray500)),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}

// ─────────────────────────────── 올린 뒤 확인

/// 처방전을 올린 뒤: 누구의 약을 언제 며칠치 받아 왔는지. [고치기]를 누르면 true.
Future<bool> showRegUploadedDialog(BuildContext context, {required Resident resident, required RegDoc doc}) async =>
    await showPcDialog<bool>(
      context,
      maxWidth: 480,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final repo = ref.watch(repoProvider);
        final store = ref.watch(regMedStoreProvider);
        final days = {for (final x in store.items) if (x.docId == doc.id) x.days}.toList()..sort();
        final row = store.rowOf(resident.id);
        final issued = parseYmd(doc.issuedOn);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ResidentCircle(label: resident.shortName, url: repo.profilePhotoOf(resident.id)?.url, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${resident.name} 별님', style: mcText(17, weight: FontWeight.w700)),
                Text(repo.classOf(resident.classId).name, style: mcText(12, color: Ds.gray500)),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          Text.rich(
            key: const Key('regmed-uploaded-line'),
            TextSpan(children: [
              TextSpan(text: '${monthDay(issued)}에 '),
              TextSpan(text: '${days.join(' · ')}일치', style: const TextStyle(color: Ds.blue500)),
              const TextSpan(text: ' 받아 왔어요'),
            ]),
            style: mcText(20, weight: FontWeight.w700, height: 1.45),
          ),
          if (row != null) ...[
            const SizedBox(height: 20),
            RegDueBox(label: '가장 늦게 떨어지는 날', value: regDateWords(row.lastDue, store.today), valueSize: 15),
          ],
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            McGrayButton(key: const Key('regmed-uploaded-edit'), label: '고치기', onTap: () => Navigator.pop(ctx, true)),
            const SizedBox(width: 8),
            McBlueButton(key: const Key('regmed-uploaded-ok'), label: '확인', padH: 20, onTap: () => Navigator.pop(ctx, false)),
          ]),
        ]);
      }),
    ) ==
    true;

/// 파란 상자: 왼쪽 설명, 오른쪽 날짜.
class RegDueBox extends StatelessWidget {
  const RegDueBox({super.key, required this.label, required this.value, this.valueSize = 17});
  final String label;
  final String value;
  final double valueSize;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(color: Ds.blue50, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(child: Text(label, style: mcText(13, weight: FontWeight.w500, color: Ds.gray800))),
          Text(value, style: mcText(valueSize, weight: FontWeight.w700, color: Ds.blue500)),
        ]),
      );
}

// ─────────────────────────────── 별님 고르기

/// 처방전의 별님 고르기 (이름 · 생년월일이 겹치거나, 이름이 맞는 별님이 없을 때).
Future<Resident?> showRegPickDialog(BuildContext context, {required String title, required String sub, required List<Resident> candidates}) =>
    showPcDialog<Resident>(context, maxWidth: 480, builder: (ctx) => _PickBody(title: title, sub: sub, candidates: candidates));

class _PickBody extends ConsumerStatefulWidget {
  const _PickBody({required this.title, required this.sub, required this.candidates});
  final String title;
  final String sub;
  final List<Resident> candidates;

  @override
  ConsumerState<_PickBody> createState() => _PickBodyState();
}

class _PickBodyState extends ConsumerState<_PickBody> {
  String? _picked;
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final q = _q.text.replaceAll(' ', '');
    final shown = [for (final r in widget.candidates) if (q.isEmpty || r.name.replaceAll(' ', '').contains(q)) r];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.title, style: mcText(17, weight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(widget.sub, style: mcText(13, color: Ds.gray500)),
      // 모든 별님에서 고를 때만 찾기 칸을 둔다
      if (widget.candidates.length > 6) ...[
        const SizedBox(height: 14),
        TextField(
          key: const Key('regmed-pick-search'),
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: '별님 찾기', isDense: true),
        ),
      ],
      const SizedBox(height: 16),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 340),
        child: ListView(shrinkWrap: true, children: [
          if (shown.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text('찾는 별님이 없어요', style: mcText(13, color: Ds.gray500))),
          for (final r in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: r.id == _picked ? Ds.blue50 : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: r.id == _picked ? Ds.blue500 : Ds.gray200, width: r.id == _picked ? 1.5 : 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('regmed-pick-${r.id}'),
                  onTap: () => setState(() => _picked = r.id),
                  child: Container(
                    height: 72,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(children: [
                      ResidentCircle(label: r.shortName, url: repo.profilePhotoOf(r.id)?.url, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(15, weight: FontWeight.w700)),
                          Text(
                            [repo.classOf(r.classId).name, if (r.admittedAt != null) '${dotDate(r.admittedAt!)} 입소'].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: mcText(12, color: r.id == _picked ? Ds.gray700 : Ds.gray500),
                          ),
                        ]),
                      ),
                      if (r.id == _picked) const Icon(Icons.check_rounded, size: 20, color: Ds.blue500),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        McGrayButton(label: '취소', onTap: () => Navigator.pop(context)),
        const SizedBox(width: 8),
        McBlueButton(
          key: const Key('regmed-pick-ok'),
          label: '확인',
          padH: 20,
          onTap: _picked == null ? null : () => Navigator.pop(context, widget.candidates.firstWhere((r) => r.id == _picked)),
        ),
      ]),
    ]);
  }
}

// ─────────────────────────────── 예약 날짜

/// 다음 병원 예약 날짜 (병원 이름은 안 적어도 된다). 저장 · 지우기까지 이 창에서 한다.
Future<void> showRegReserveDialog(BuildContext context, {required Resident resident}) =>
    showPcDialog<void>(context, maxWidth: 400, builder: (ctx) => _ReserveBody(resident: resident));

class _ReserveBody extends ConsumerStatefulWidget {
  const _ReserveBody({required this.resident});
  final Resident resident;

  @override
  ConsumerState<_ReserveBody> createState() => _ReserveBodyState();
}

class _ReserveBodyState extends ConsumerState<_ReserveBody> {
  late DateTime _month;
  DateTime? _picked;
  late final TextEditingController _hospital;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final store = ref.read(regMedStoreProvider);
    final plan = store.plans[widget.resident.id];
    _picked = plan == null ? null : parseYmd(plan.date);
    final base = _picked ?? store.today;
    _month = DateTime(base.year, base.month);
    // 병원 이름은 지금 예약에 적은 것만 보여 준다 (지난 처방전에서 가져오지 않는다)
    _hospital = TextEditingController(text: plan?.hospital ?? '');
  }

  @override
  void dispose() {
    _hospital.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() work, String done) async {
    setState(() => _saving = true);
    final error = await work();
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) return regToastError(context, error);
    Navigator.pop(context);
    showDsToast(context, done);
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(regMedStoreProvider);
    final r = widget.resident;
    final row = store.rowOf(r.id);
    final plan = store.plans[r.id];
    final today = store.today;
    final me = ref.watch(currentUserProvider);
    final lead = DateTime(_month.year, _month.month, 1).weekday % 7; // 일요일부터
    final count = DateTime(_month.year, _month.month + 1, 0).day;

    Widget cell(int n) {
      final d = DateTime(_month.year, _month.month, n);
      bool same(DateTime? x) => x != null && ymd(x) == ymd(d);
      final picked = same(_picked);
      final due = same(row?.lastDue);
      final isToday = same(today);
      return Center(
        child: Material(
          color: picked ? Ds.blue500 : (due ? Ds.red50 : Colors.transparent),
          shape: CircleBorder(side: isToday && !picked ? const BorderSide(color: Ds.gray400, width: 1.5) : BorderSide.none),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('regmed-day-${ymd(d)}'),
            onTap: () => setState(() => _picked = d),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: Text('$n',
                    style: mcText(14,
                        weight: picked || due || isToday ? FontWeight.w700 : FontWeight.w400,
                        color: picked ? Colors.white : (due ? Ds.red500 : Ds.gray900),
                        height: 1.2)),
              ),
            ),
          ),
        ),
      );
    }

    Widget arrow(IconData icon, String tip, int step) => Tooltip(
          message: tip,
          child: Material(
            color: Ds.gray100,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _month = DateTime(_month.year, _month.month + step)),
              child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 20, color: Ds.gray800)),
            ),
          ),
        );

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${r.name} 예약 날짜', style: mcText(17, weight: FontWeight.w700)),
      if (row != null) ...[
        const SizedBox(height: 4),
        Text('목록 날짜는 ${monthDayWeek(row.lastDue)}예요.', style: mcText(13, color: Ds.gray500)),
      ],
      const SizedBox(height: 16),
      Row(children: [
        arrow(Icons.chevron_left_rounded, '이전 달', -1),
        Expanded(
          child: Text('${_month.year}년 ${_month.month}월',
              key: const Key('regmed-month'), textAlign: TextAlign.center, style: mcText(15, weight: FontWeight.w700)),
        ),
        arrow(Icons.chevron_right_rounded, '다음 달', 1),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        for (final w in const ['일', '월', '화', '수', '목', '금', '토'])
          Expanded(child: Text(w, textAlign: TextAlign.center, style: mcText(12, color: Ds.gray500))),
      ]),
      const SizedBox(height: 4),
      // 달마다 줄 수가 달라도 창 높이가 흔들리지 않게 여섯 줄 자리를 둔다
      SizedBox(
        height: 6 * 44,
        child: Column(children: [
          for (var week = 0; week * 7 < lead + count; week++)
            SizedBox(
              height: 44,
              child: Row(children: [
                for (var i = week * 7; i < week * 7 + 7; i++)
                  Expanded(child: i < lead || i >= lead + count ? const SizedBox.shrink() : cell(i - lead + 1)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Text.rich(TextSpan(children: [
        TextSpan(text: '병원 ', style: mcText(14, weight: FontWeight.w700)),
        TextSpan(text: '안 써도 돼요', style: mcText(12, color: Ds.gray500)),
      ])),
      const SizedBox(height: 8),
      TextField(
        key: const Key('regmed-hospital'),
        controller: _hospital,
        maxLength: 40,
        decoration: const InputDecoration(hintText: '병원 이름', counterText: '', isDense: true),
      ),
      const SizedBox(height: 20),
      Row(children: [
        if (plan != null)
          TextButton(
            key: const Key('regmed-plan-clear'),
            onPressed: _saving ? null : () => _run(() => store.clearPlan(r.id, residentName: r.name), '예약을 지웠어요'),
            style: TextButton.styleFrom(foregroundColor: Ds.gray700, padding: const EdgeInsets.symmetric(horizontal: 4)),
            child: Text('예약 지우기', style: mcText(13, color: Ds.gray700).copyWith(decoration: TextDecoration.underline)),
          ),
        const Spacer(),
        McGrayButton(label: '취소', onTap: () => Navigator.pop(context)),
        const SizedBox(width: 8),
        McBlueButton(
          key: const Key('regmed-plan-save'),
          label: '저장',
          padH: 20,
          onTap: _picked == null || _saving
              ? null
              : () => _run(
                    () => store.setPlan(r.id, date: ymd(_picked!), hospital: _hospital.text, by: me, residentName: r.name),
                    '${monthDay(_picked!)} 예약을 저장했어요',
                  ),
        ),
      ]),
    ]);
  }
}

// ─────────────────────────────── 완료한 약 보기

/// 완료한 약 목록. [돌려보내기]를 누르면 다시 목록으로 간다 (보기만 하는 선생님에게는 그 버튼이 없다).
Future<void> showRegDoneDialog(BuildContext context, {required Resident resident}) => showPcDialog<void>(
      context,
      maxWidth: 520,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final store = ref.watch(regMedStoreProvider);
        final done = store.doneOf(resident.id);
        final docs = {for (final d in store.docsOf(resident.id)) d.id: d};
        String from(RegItem x) {
          final doc = docs[x.docId];
          return '${doc == null ? '직접 추가' : '${monthDay(parseYmd(doc.issuedOn))} 처방전'} · ${x.days}일치';
        }

        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${resident.name} · 완료한 약 ${done.length}개', style: mcText(17, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('새 처방전을 올리면 여기는 비워져요.', style: mcText(13, color: Ds.gray500)),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView(shrinkWrap: true, children: [
              if (done.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text('완료한 약이 없어요', style: mcText(13, color: Ds.gray500))),
              for (final x in done)
                Container(
                  height: 60,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  decoration: BoxDecoration(color: Ds.gray50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Ds.gray200)),
                  child: Row(children: [
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.name.isEmpty ? '이름 없는 약' : x.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(14, weight: FontWeight.w600, color: Ds.gray800, height: 1.4)),
                        Text(from(x), maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(12, color: Ds.gray500, height: 1.4)),
                      ]),
                    ),
                    if (store.canEdit) ...[
                      const SizedBox(width: 12),
                      Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Ds.gray200)),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('regmed-restore-${x.id}'),
                          onTap: () async {
                            final error = await store.restore(x, residentName: resident.name);
                            if (error != null && ctx.mounted) regToastError(ctx, error);
                          },
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            child: Text('돌려보내기', style: mcText(12, weight: FontWeight.w700, color: Ds.blue500, height: 1.2)),
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            McGrayButton(key: const Key('regmed-done-close'), label: '닫기', onTap: () => Navigator.pop(ctx)),
          ]),
        ]);
      }),
    );

// ─────────────────────────────── 처방전 사진

/// 처방전 사진 크게 보기 (바퀴 · 두 손가락으로 키운다). 사진은 앱의 다른 사진처럼 로그인 헤더를 붙여 받는다.
Future<void> showRegPhotoDialog(BuildContext context, {required String title, required String url}) => showPcDialog<void>(
      context,
      maxWidth: 760,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title, style: mcText(17, weight: FontWeight.w700))),
          McGrayButton(label: '닫기', onTap: () => Navigator.pop(ctx)),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: (MediaQuery.sizeOf(ctx).height - 200).clamp(240, 900),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: Ds.gray100,
              child: InteractiveViewer(maxScale: 5, child: ResidentPhotoImage(url, fit: BoxFit.contain)),
            ),
          ),
        ),
      ]),
    );

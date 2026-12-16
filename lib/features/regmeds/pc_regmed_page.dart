// 정기약 (PC 관리자 페이지 /pc): 별님마다 약이 떨어지는 날을 가까운 순서로 보여 주고, 처방전을 올린다.
// 틀 · 줄 카드 · 버튼은 관리자 페이지의 다른 화면(선생님 관리)과 같은 모양으로 맞췄다.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import '../pc/pc_calls_common.dart';
import '../pc/pc_shell.dart';
import 'm_regmed_camera.dart';
import 'pc_regmed_detail.dart';
import 'pc_regmed_dialogs.dart';
import 'regmed_store.dart';

/// 정기약 화면에 보이는 별님. 고칠 수 있는 사람(간호 선생님 · 관리자)은 모든 별님,
/// 보기만 하는 다른 선생님은 내 담당 별님만.
List<Resident> pcRegMedResidents(InMemoryRepository repo, RegMedStore store, String me) {
  if (store.canEdit) return repo.residents;
  final mine = repo.myClasses(me);
  return [for (final r in repo.residents) if (mine.contains(r.classId)) r];
}

/// 왼쪽 메뉴의 정기약 아이콘 위에 얹는 빨간 숫자: 2주 안에 약이 떨어지는 별님 수 (보이는 별님만 센다).
class PcRegMedRailBadge extends ConsumerStatefulWidget {
  const PcRegMedRailBadge({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PcRegMedRailBadge> createState() => _PcRegMedRailBadgeState();
}

class _PcRegMedRailBadgeState extends ConsumerState<PcRegMedRailBadge> {
  @override
  void initState() {
    super.initState();
    // 정기약 화면을 열기 전에도 숫자가 보이게 한 번 불러온다 (그리는 중에는 알리지 못하니 한 박자 뒤에)
    Future.microtask(() {
      if (!mounted) return;
      final store = ref.read(regMedStoreProvider);
      if (!store.loaded && !store.loading) store.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    final count = store.urgentCount(pcRegMedResidents(repo, store, ref.watch(currentUserProvider)).map((r) => r.id));
    return Stack(clipBehavior: Clip.none, children: [
      widget.child,
      if (count > 0)
        Positioned(
          top: -6,
          right: -6,
          child: IgnorePointer(
            child: Container(
              key: const Key('regmed-rail-badge'),
              constraints: const BoxConstraints(minWidth: 20),
              height: 20,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Ds.red500,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Text('$count', style: mcText(11, weight: FontWeight.w700, color: Colors.white, height: 1.1)),
            ),
          ),
        ),
    ]);
  }
}

class PcRegMedPage extends ConsumerStatefulWidget {
  const PcRegMedPage({super.key});

  @override
  ConsumerState<PcRegMedPage> createState() => _PcRegMedPageState();
}

class _PcRegMedPageState extends ConsumerState<PcRegMedPage> {
  final _q = TextEditingController();

  /// "여유 있어요" 묶음을 접었다.
  bool _folded = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    // 화면을 열 때마다 서버에서 다시 불러온다 (다른 기기에서 고친 것이 보이게)
    Future.microtask(() {
      if (mounted) ref.read(regMedStoreProvider).load();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  // ── 처방전 올리기

  Future<void> _upload() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      await _uploadFlow();
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _uploadFlow() async {
    // 1. 사진 고르기 (처방전은 작은 글씨를 읽어야 해서 긴 쪽 2000픽셀까지 둔다. 앱 화면과 같은 고르기)
    RxImage? picked;
    try {
      picked = await ref.read(regMedImagePickerProvider)(RxSource.gallery);
    } catch (_) {
      if (mounted) regToastError(context, '사진을 읽지 못했어요. 다른 사진으로 다시 해 주세요.');
      return;
    }
    if (picked == null || !mounted) return;
    final mime = picked.mime;
    final bytes = picked.bytes;

    // 2. 서버가 읽는다
    showRegBusy(context);
    final nav = Navigator.of(context, rootNavigator: true);
    RxRead read;
    try {
      read = await ref.read(regMedApiProvider).read(mime, Uint8List.fromList(bytes));
    } on RegMedError catch (e) {
      nav.pop();
      if (mounted) regToastError(context, e.message);
      return;
    } catch (_) {
      nav.pop();
      if (mounted) regToastError(context, '처방전을 올리지 못했어요. 다시 해 주세요.');
      return;
    }
    nav.pop();
    if (!mounted) return;

    final repo = ref.read(repoProvider);
    final store = ref.read(regMedStoreProvider);
    final residents = repo.residents;
    if (residents.isEmpty) return regToastError(context, '별님이 없어요. 별님 관리에서 먼저 추가해 주세요.');

    // 3 · 4. 별님 찾기. 못 읽었으면 까닭을 보여 주고 고르게 한다.
    Resident? resident;
    if (!read.ai) {
      resident = await showRegPickDialog(context,
          title: '별님을 골라 주세요', sub: read.error ?? '처방전을 읽지 못했어요. 직접 적어 주세요.', candidates: residents);
    } else {
      final found = matchResident(residents, read.name, read.birth6);
      resident = found.match;
      if (resident == null) {
        final wanted = read.name.replaceAll(RegExp(r'\s'), '');
        final sameName = wanted.isNotEmpty && found.candidates.every((r) => r.name.replaceAll(RegExp(r'\s'), '') == wanted);
        final birth = read.birth6.length == 6
            ? ' · ${read.birth6.substring(0, 2)}.${read.birth6.substring(2, 4)}.${read.birth6.substring(4)}생'
            : '';
        // 이름은 읽었는데 그 이름의 별님이 없다: 고르게 하지 않고, 등록되어 있지 않다고 알린다.
        if (wanted.isNotEmpty && !sameName) {
          final go = await regConfirm(context, '${read.name.trim()} 님은 별님으로 등록되어 있지 않아요',
              body: '별님 관리에서 먼저 등록한 뒤 처방전을 다시 올려 주세요.', ok: '등록하러 가기');
          if (go && mounted) ref.read(pcPageProvider.notifier).go(PcPage.residents);
          return;
        }
        resident = await showRegPickDialog(
          context,
          title: found.sameNameAndBirth ? '이름과 생년월일이 같은 별님이 있어요' : (sameName ? '이름이 같은 별님이 있어요' : '별님을 골라 주세요'),
          sub: read.name.isEmpty ? '처방전의 별님을 골라 주세요.' : '${read.name}$birth · 처방전의 별님을 골라 주세요.',
          candidates: found.candidates,
        );
      }
    }
    if (resident == null || !mounted) return;

    // 5. 같은 날짜의 처방전을 이미 올렸으면 한 번 묻는다
    final issued = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(read.issued) ? read.issued : ymd(store.today);
    if (store.hasDoc(resident.id, issued)) {
      if (!await regConfirm(context, '이미 올린 처방전이에요. 그래도 올릴까요?', ok: '올리기') || !mounted) return;
    }

    // 6. 한 번에 저장
    final applied = await store.applyPrescription(
      residentId: resident.id,
      issuedOn: issued,
      photoUrl: read.photoUrl,
      drugs: read.ai ? read.drugs : const [],
      by: ref.read(currentUserProvider),
      residentName: resident.name,
    );
    if (!mounted) return;
    if (applied.doc == null) return regToastError(context, applied.error ?? '저장하지 못했어요. 다시 해 주세요.');

    // 생년월일이 다르면 알리기만 한다 (약은 이미 등록했다)
    final wrongBirth = read.ai ? birthMismatch(resident, read.birth6) : null;
    if (wrongBirth != null) {
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('약은 등록했어요. 생년월일이 달라요'),
          content: Text(wrongBirth),
          actions: [FilledButton(key: const Key('regmed-birth-ok'), onPressed: () => Navigator.pop(d), child: const Text('확인'))],
        ),
      );
      if (!mounted) return;
    }

    // 7. 읽은 약이 있으면 확인 창, 없으면 바로 적는 창
    if (!read.ai || read.drugs.isEmpty) {
      await showRegDetailDialog(context, resident: resident, startWithNewLine: true);
      return;
    }
    final edit = await showRegUploadedDialog(context, resident: resident, doc: applied.doc!);
    if (edit && mounted) await showRegDetailDialog(context, resident: resident);
  }

  // ── 화면

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    final canEdit = store.canEdit;
    final byId = {for (final r in pcRegMedResidents(repo, store, ref.watch(currentUserProvider))) r.id: r};
    final q = _q.text.replaceAll(' ', '');
    final rows = [
      for (final row in store.rows(byId.keys))
        if (q.isEmpty || byId[row.residentId]!.name.replaceAll(' ', '').contains(q)) row,
    ];
    final urgent = [for (final r in rows) if (r.urgent) r];
    final rest = [for (final r in rows) if (!r.urgent) r];
    final allDone = [
      for (final id in store.allDoneIds(byId.keys))
        if (q.isEmpty || byId[id]!.name.replaceAll(' ', '').contains(q)) id,
    ];

    Widget body;
    if (!store.loaded) {
      body = Center(
        child: store.loadError == null
            ? Text('불러오는 중…', style: mcText(13, color: Ds.gray500))
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(store.loadError!, style: mcText(13, color: Ds.gray500)),
                const SizedBox(height: 12),
                McGrayButton(label: '다시 불러오기', icon: Icons.refresh_rounded, onTap: store.load),
              ]),
      );
    } else {
      body = LayoutBuilder(builder: (context, box) {
        // 좁은 화면(1280)에서는 이름 칸을 줄여 남은 날 표시 자리를 지킨다
        final nameWidth = box.maxWidth >= 1240 ? 300.0 : 200.0;
        Widget card(RegRow row) => _RowCard(
              key: ValueKey('regmed-row-${row.residentId}'),
              row: row,
              resident: byId[row.residentId]!,
              repo: repo,
              today: store.today,
              nameWidth: nameWidth,
              canEdit: canEdit,
            );
        return ListView(key: const Key('regmed-list'), padding: const EdgeInsets.only(bottom: 24), children: [
          _GroupTitle(key: const Key('regmed-group-urgent'), text: '2주 안에 떨어져요 ${urgent.length}명', dot: Ds.red500),
          if (urgent.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 14, bottom: 8),
              child: Text(q.isEmpty ? '2주 안에 떨어지는 약이 없어요' : '찾는 별님이 없어요', style: mcText(13, color: Ds.gray500)),
            ),
          for (final row in urgent) card(row),
          const SizedBox(height: 20),
          _GroupTitle(
            key: const Key('regmed-group-rest'),
            text: '여유 있어요 ${rest.length}명',
            dot: Ds.gray400,
            trailing: McIconButton(
              key: const Key('regmed-fold'),
              icon: _folded ? Icons.expand_more_rounded : Icons.expand_less_rounded,
              tooltip: _folded ? '펼치기' : '접기',
              onTap: () => setState(() => _folded = !_folded),
            ),
          ),
          if (!_folded) for (final row in rest) card(row),
          // 약을 모두 완료한 별님: 목록에서 사라지지 않고 여기 남는다 (눌러서 다시 보고 돌려보낸다).
          if (allDone.isNotEmpty) ...[
            const SizedBox(height: 20),
            _GroupTitle(key: const Key('regmed-group-done'), text: '모두 완료했어요 ${allDone.length}명', dot: Ds.gray300),
            for (final id in allDone)
              Container(
                key: ValueKey('regmed-row-$id'),
                height: 72,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration:
                    BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Ds.gray200)),
                child: Row(children: [
                  ResidentCircle(label: byId[id]!.shortName, url: repo.profilePhotoOf(id)?.url, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(byId[id]!.name, style: mcText(15, weight: FontWeight.w700)),
                      Text(repo.classOf(byId[id]!.classId).name, style: mcText(12, color: Ds.gray500)),
                    ]),
                  ),
                  PcRegPill(
                    key: ValueKey('regmed-done-$id'),
                    label: '완료한 약 ${store.doneOf(id).length}개 보기',
                    bg: Ds.gray100,
                    fg: Ds.gray700,
                    onTap: () => showRegDetailDialog(context, resident: byId[id]!),
                  ),
                ]),
              ),
          ],
        ]);
      });
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('정기약', style: mcText(22, weight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('줄로 이어진 날짜가 가까운 순서예요.', style: mcText(13, color: Ds.gray500)),
            ]),
          ),
          // 별님 찾기
          Container(
            width: 190,
            height: 36,
            padding: const EdgeInsets.only(left: 12, right: 14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: Ds.gray200)),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 18, color: Ds.gray600),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  key: const Key('regmed-search'),
                  controller: _q,
                  onChanged: (_) => setState(() {}),
                  style: mcText(13, height: 1.3),
                  decoration: InputDecoration.collapsed(hintText: '별님 찾기', hintStyle: mcText(13, color: Ds.gray500, height: 1.3)),
                ),
              ),
            ]),
          ),
          // 보기만 하는 선생님에게는 올리기 버튼이 없다
          if (canEdit) ...[
            const SizedBox(width: 8),
            McBlueButton(
              key: const Key('regmed-upload'),
              label: '처방전 올리기',
              icon: Icons.photo_camera_outlined,
              onTap: _uploading ? null : _upload,
            ),
          ],
        ]),
        const SizedBox(height: 18),
        Expanded(child: body),
      ]),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({super.key, required this.text, required this.dot, this.trailing});
  final String text;
  final Color dot;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: mcText(15, weight: FontWeight.w700))),
          ?trailing,
        ]),
      );
}

/// 목록의 한 줄 (별님 한 명): 얼굴 · 이름 · 남은 날 표시들 ─ 마지막 날짜 · 예약 · 받아 온 날.
class _RowCard extends StatelessWidget {
  const _RowCard({
    super.key,
    required this.row,
    required this.resident,
    required this.repo,
    required this.today,
    required this.nameWidth,
    required this.canEdit,
  });
  final RegRow row;
  final Resident resident;
  final InMemoryRepository repo;
  final DateTime today;
  final double nameWidth;

  /// false 면 보기만 한다: 예약 날짜 버튼이 없고, 있는 예약은 눌리지 않는다.
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final r = resident;
    final plan = row.plan;
    final shown = row.tags.take(4).toList();
    final more = row.tags.length - shown.length;

    Widget planButton() {
      if (plan == null) {
        return McGrayButton(
          key: ValueKey('regmed-plan-${r.id}'),
          label: '예약 날짜',
          icon: Icons.event_outlined,
          onTap: () => showRegReserveDialog(context, resident: r),
        );
      }
      final date = parseYmd(plan.date);
      final past = daysBetween(today, date) < 0;
      final (bg, fg) = DsTag.colors(past ? TagTone.gray : TagTone.green);
      return PcRegPill(
        key: ValueKey('regmed-plan-${r.id}'),
        label: past ? '예약 지남 · ${monthDay(date)}' : '${monthDay(date)} 예약${plan.hospital.isEmpty ? '' : ' · ${plan.hospital}'}',
        icon: past ? null : Icons.check_rounded,
        bg: bg,
        fg: fg,
        maxWidth: 240,
        onTap: canEdit ? () => showRegReserveDialog(context, resident: r) : null,
      );
    }

    return Container(
      height: 72,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Ds.gray200)),
      child: Row(children: [
        ResidentCircle(label: r.shortName, url: repo.profilePhotoOf(r.id)?.url, size: 40),
        const SizedBox(width: 12),
        SizedBox(
          width: nameWidth,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(15, weight: FontWeight.w700, height: 1.4)),
            Text(repo.classOf(r.classId).name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mcText(12, color: Ds.gray500, height: 1.4)),
          ]),
        ),
        const SizedBox(width: 12),
        // 남은 날 표시가 많아도 줄이 넘치지 않게 (모자라면 옆으로 민다)
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (i, tag) in shown.indexed) ...[
                PcRegTag(leftWords(tag.left), key: ValueKey('regmed-tag-${r.id}-$i'), tone: tag.tone, star: tag.important),
                const SizedBox(width: 10),
              ],
              if (more > 0) ...[
                Text('+$more', style: mcText(12, weight: FontWeight.w700, color: Ds.gray500)),
                const SizedBox(width: 10),
              ],
              Container(width: 14, height: 2, color: Ds.gray400),
              const SizedBox(width: 6),
              Text(monthDayWeek(row.lastDue), key: ValueKey('regmed-last-${r.id}'), style: mcText(15, weight: FontWeight.w600)),
            ]),
          ),
        ),
        if (canEdit || plan != null) ...[
          const SizedBox(width: 12),
          planButton(),
        ],
        const SizedBox(width: 12),
        PcRegPill(
          key: ValueKey('regmed-received-${r.id}'),
          label: '${monthDay(row.lastReceived)} 받아 왔어요',
          bg: Ds.blue50,
          fg: Ds.blue500,
          onTap: () => showRegDetailDialog(context, resident: r),
        ),
      ]),
    );
  }
}

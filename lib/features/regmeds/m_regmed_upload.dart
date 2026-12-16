// 처방전 올리기 (휴대폰):
// [카메라로 찍기 · 사진에서 고르기] → "잘 찍혔나요?" → 서버가 읽는 동안 기다림 → 별님 찾기(같은 이름이면 고르기)
// → 이미 올린 날짜면 한 번 물어봄 → 저장 → "○월 ○일에 ○일치 받아 왔어요" 확인 창.
// 서버가 못 읽었으면 안내를 보여 주고, 별님을 고른 뒤 정기약 화면에서 직접 적게 한다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import 'm_regmed_camera.dart';
import 'm_regmed_common.dart';
import 'm_regmed_detail.dart';
import 'regmed_store.dart';

/// [처방전 올리기]를 눌렀다.
Future<void> startRegMedUpload(BuildContext context, WidgetRef ref) async {
  final source = await showModalBottomSheet<RxSource>(context: context, builder: (_) => const _SourceSheet());
  if (source == null || !context.mounted) return;

  RxRead? read;
  while (read == null) {
    RxImage? image;
    try {
      image = await ref.read(regMedImagePickerProvider)(source);
    } catch (_) {
      if (context.mounted) showRegError(context, '사진을 가져오지 못했어요. 다시 해 주세요.');
      return;
    }
    if (image == null || !context.mounted) return;
    final picked = image;
    final result = await Navigator.of(context).push<Object>(MaterialPageRoute(builder: (_) => RegMedPreviewScreen(image: picked)));
    if (!context.mounted) return;
    if (result is RxRead) {
      read = result;
    } else if (result != _retry) {
      return; // 뒤로 나갔다.
    }
  }
  await _applyRead(context, ref, read);
}

const _retry = 'retry';

/// 서버가 읽은 값으로 별님을 찾고 저장한다.
Future<void> _applyRead(BuildContext context, WidgetRef ref, RxRead read) async {
  final repo = ref.read(repoProvider);
  final store = ref.read(regMedStoreProvider);
  final me = ref.read(currentUserProvider);
  final residents = repo.residents;

  Resident? who;
  if (!read.ai) {
    // 못 읽었다: 까닭을 보여 주고, 별님을 고른 뒤 직접 적게 한다.
    who = await showRegResidentPicker(context,
        title: '별님을 골라 주세요', note: read.error ?? '처방전을 읽지 못했어요. 직접 적어 주세요.', candidates: residents);
  } else {
    final m = matchResident(residents, read.name, read.birth6);
    who = m.match;
    if (who == null) {
      String clean(String s) => s.replaceAll(RegExp(r'\s'), '');
      final sameName = clean(read.name).isNotEmpty && m.candidates.every((r) => clean(r.name) == clean(read.name));
      final birth = m.sameNameAndBirth ? m.candidates.first.birthDate : null;
      // 이름은 읽었는데 그 이름의 별님이 없다: 고르게 하지 않고, 등록되어 있지 않다고 알린다.
      if (clean(read.name).isNotEmpty && !sameName) {
        await showDialog<void>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text('${read.name.trim()} 님은 별님으로 등록되어 있지 않아요'),
            content: const Text('별님 등록은 PC 관리자 페이지에서 할 수 있어요. 등록한 뒤 처방전을 다시 올려 주세요.'),
            actions: [FilledButton(key: const Key('regmed-unknown-ok'), onPressed: () => Navigator.pop(d), child: const Text('확인'))],
          ),
        );
        return;
      }
      who = await showRegResidentPicker(
        context,
        title: m.sameNameAndBirth
            ? '이름과 생년월일이 같은 별님이 있어요'
            : sameName
                ? '이름이 같은 별님이 있어요'
                : '별님을 골라 주세요',
        note: sameName
            ? '${read.name.trim()}${birth == null ? '' : ' · ${dotDate(birth)}생'}'
            : read.name.trim().isEmpty
                ? '처방전에서 이름을 읽지 못했어요.'
                : '처방전 이름: ${read.name.trim()}',
        candidates: m.candidates,
      );
    }
  }
  if (who == null || !context.mounted) return;
  final resident = who;

  final issuedOn = _validYmd(read.issued) ? read.issued : ymd(store.today);
  if (store.hasDoc(resident.id, issuedOn)) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('이미 올린 처방전이에요. 그래도 올릴까요?'),
        content: Text('${resident.name} 별님 · ${monthDay(parseYmd(issuedOn))} 처방전'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          FilledButton(key: const Key('regmed-dup-ok'), onPressed: () => Navigator.pop(d, true), child: const Text('올리기')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }

  final drugs = read.ai ? read.drugs : const <({String name, int days})>[];
  final applied = await store.applyPrescription(
    residentId: resident.id,
    issuedOn: issuedOn,
    photoUrl: read.photoUrl,
    drugs: drugs,
    by: me,
    residentName: resident.name,
  );
  if (!context.mounted) return;
  if (applied.error != null) return showRegError(context, applied.error!);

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
    if (!context.mounted) return;
  }

  // 약을 하나도 못 읽었으면 바로 정기약 화면에서 적게 한다 (빈 줄 하나를 열어 둔다).
  if (drugs.isEmpty) {
    await openRegMedDetail(context, resident.id, addLine: true);
    return;
  }
  final fix = await showDialog<bool>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      child: _ConfirmBody(resident: resident, issuedOn: issuedOn, drugs: drugs),
    ),
  );
  if (fix == true && context.mounted) await openRegMedDetail(context, resident.id);
}

bool _validYmd(String s) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return false;
  // 13월 32일 같은 날짜는 받지 않는다.
  return ymd(parseYmd(s)) == s;
}

/// 아래에서 올라오는 창: 카메라로 찍기 · 사진에서 고르기.
class _SourceSheet extends StatelessWidget {
  const _SourceSheet();

  @override
  Widget build(BuildContext context) {
    Widget choice(Key key, String label, IconData icon, Color bg, Color fg, RxSource source) => Expanded(
          child: Semantics(
            button: true,
            child: PressScale(
              scale: 0.96,
              builder: (onDown) => Material(
                color: bg,
                borderRadius: BorderRadius.circular(Radii.inner),
                clipBehavior: Clip.hardEdge,
                child: InkWell(
                  key: key,
                  onTap: () => Navigator.pop(context, source),
                  onHighlightChanged: onDown,
                  child: SizedBox(
                    height: 120,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, size: 32, color: fg),
                        const SizedBox(height: 10),
                        // 글자를 키워도 단추 밖으로 나가지 않게 줄여 맞춘다.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, maxLines: 1, style: TextStyle(fontSize: T.bodyMd, height: 1.4, fontWeight: FontWeight.w700, color: fg)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('처방전 올리기', style: TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
          const SizedBox(height: 16),
          Row(children: [
            choice(const Key('regmed-src-camera'), '카메라로 찍기', Icons.photo_camera_outlined, Ds.violet50, const Color(0xFF5B3FD1), RxSource.camera),
            const SizedBox(width: 10),
            choice(const Key('regmed-src-gallery'), '사진에서 고르기', Icons.image_outlined, Ds.gray100, Ds.gray800, RxSource.gallery),
          ]),
          const SizedBox(height: 16),
          DsButton('취소', kind: DsButtonKind.gray, height: 52, expand: true, onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}

/// "잘 찍혔나요?": 올리기 전에 사진을 한 번 본다. [확인 · 올리기]를 누르면 서버가 읽을 때까지 기다린다.
/// 읽은 값([RxRead])을 돌려준다. [다시 하기]는 'retry'.
class RegMedPreviewScreen extends ConsumerStatefulWidget {
  const RegMedPreviewScreen({super.key, required this.image});
  final RxImage image;

  @override
  ConsumerState<RegMedPreviewScreen> createState() => _RegMedPreviewScreenState();
}

class _RegMedPreviewScreenState extends ConsumerState<RegMedPreviewScreen> {
  bool _busy = false;

  Future<void> _upload() async {
    setState(() => _busy = true);
    try {
      final read = await ref.read(regMedApiProvider).read(widget.image.mime, widget.image.bytes);
      if (mounted) Navigator.of(context).pop(read);
    } on RegMedError catch (e) {
      if (mounted) showRegError(context, e.message);
    } catch (_) {
      if (mounted) showRegError(context, '서버에 연결하지 못했어요. 다시 해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      // 읽는 동안에는 나가지 않는다 (읽은 결과를 잃지 않게).
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: Ds.bg,
        appBar: AppBar(automaticallyImplyLeading: false, title: const Text('잘 찍혔나요?')),
        body: Stack(children: [
          Column(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Center(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 2))]),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(widget.image.bytes,
                          key: const Key('regmed-preview-image'),
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox(
                              width: 200, height: 200, child: ColoredBox(color: Ds.gray100, child: Icon(Icons.broken_image_outlined, color: Ds.gray400)))),
                    ),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text('글자가 흐리거나 잘렸으면 다시 찍어 주세요.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray700)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottom),
              child: Row(children: [
                Expanded(
                  child: DsButton('다시 하기',
                      key: const Key('regmed-preview-retry'),
                      kind: DsButtonKind.outline,
                      height: 52,
                      expand: true,
                      onPressed: _busy ? null : () => Navigator.of(context).pop(_retry)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DsButton('확인 · 올리기', key: const Key('regmed-preview-ok'), height: 52, expand: true, onPressed: _busy ? null : _upload),
                ),
              ]),
            ),
          ]),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0xB3FFFFFF),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 3, color: Ds.violet500)),
                    SizedBox(height: 16),
                    Text('처방전을 읽고 있어요', style: TextStyle(fontSize: T.bodyLg, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
                    SizedBox(height: 2),
                    Text('1분쯤 걸릴 수 있어요', style: TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray600)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// 별님 고르기 (가운데 창). 고른 별님을 돌려준다.
Future<Resident?> showRegResidentPicker(
  BuildContext context, {
  required String title,
  required String note,
  required List<Resident> candidates,
}) =>
    showDialog<Resident>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
        child: _ResidentPicker(title: title, note: note, candidates: candidates),
      ),
    );

class _ResidentPicker extends ConsumerStatefulWidget {
  const _ResidentPicker({required this.title, required this.note, required this.candidates});
  final String title;
  final String note;
  final List<Resident> candidates;

  @override
  ConsumerState<_ResidentPicker> createState() => _ResidentPickerState();
}

class _ResidentPickerState extends ConsumerState<_ResidentPicker> {
  Resident? _picked;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: const TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
        const SizedBox(height: 6),
        Text(widget.note, style: const TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray700)),
        const SizedBox(height: 18),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, r) in widget.candidates.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                _PickRow(
                  key: Key('regmed-pick-${r.id}'),
                  resident: r,
                  photoUrl: repo.profilePhotoOf(r.id)?.url,
                  detail: '${repo.classOf(r.classId).name}${r.admittedAt == null ? '' : ' · ${dotDate(r.admittedAt!)} 입소'}',
                  selected: _picked?.id == r.id,
                  onTap: () => setState(() => _picked = r),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 18),
        RegDialogButtons(
          cancelLabel: '취소',
          okLabel: '확인',
          okKey: const Key('regmed-pick-ok'),
          onCancel: () => Navigator.pop(context),
          onOk: _picked == null ? null : () => Navigator.pop(context, _picked),
        ),
      ]),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({super.key, required this.resident, required this.photoUrl, required this.detail, required this.selected, required this.onTap});
  final Resident resident;
  final String? photoUrl;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? Ds.violet50 : Ds.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: selected ? Ds.violet500 : Ds.gray200, width: selected ? 1.5 : 1),
          ),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  ResidentCircle(label: resident.shortName, url: photoUrl, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(resident.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: T.bodyLg, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
                      const SizedBox(height: 2),
                      Text(detail, style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray700)),
                    ]),
                  ),
                  if (selected) const Icon(Icons.check_rounded, size: 22, color: Color(0xFF5B3FD1)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// 올린 뒤 확인 창: "김하람 별님 · 11월 10일에 60 · 90일치 받아 왔어요". [고치기]를 누르면 true.
class _ConfirmBody extends ConsumerWidget {
  const _ConfirmBody({required this.resident, required this.issuedOn, required this.drugs});
  final Resident resident;
  final String issuedOn;
  final List<({String name, int days})> drugs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final issued = parseYmd(issuedOn);
    final days = {for (final d in drugs) if (d.days > 0) d.days}.toList()..sort();
    final longest = days.isEmpty ? 0 : days.last;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ResidentCircle(label: resident.shortName, url: repo.profilePhotoOf(resident.id)?.url, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${resident.name} 별님',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: T.heading, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900)),
                const SizedBox(height: 2),
                Text(repo.classOf(resident.classId).name, style: const TextStyle(fontSize: T.label, height: 1.4, color: Ds.gray700)),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          Text.rich(
            key: const Key('regmed-confirm-line'),
            TextSpan(children: [
              TextSpan(text: '${monthDay(issued)}에 '),
              if (days.isNotEmpty) TextSpan(text: '${days.join(' · ')}일치', style: const TextStyle(color: Ds.blue600)),
              TextSpan(text: days.isEmpty ? '받아 왔어요' : ' 받아 왔어요'),
            ]),
            style: const TextStyle(fontSize: T.title, height: 1.45, fontWeight: FontWeight.w700, color: Ds.gray900, letterSpacing: -0.5),
          ),
          const SizedBox(height: 18),
          RegDueBox(label: '가장 늦게 떨어지는 날', date: issued.add(Duration(days: longest))),
          const SizedBox(height: 18),
          RegDialogButtons(
            cancelLabel: '고치기',
            okLabel: '확인',
            cancelKey: const Key('regmed-confirm-fix'),
            okKey: const Key('regmed-confirm-ok'),
            onCancel: () => Navigator.pop(context, true),
            onOk: () => Navigator.pop(context, false),
          ),
        ]),
      ),
    );
  }
}

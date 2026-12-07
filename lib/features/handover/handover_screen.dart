// 01 인수인계.
// 머리(고정) → 복약 가이드 → 긴급 카드 → 할 일 → 최신 기록, 오른쪽 아래 [기록하기].
// - 체온 기록 글: [재측정하기] → 퀵 체온 → 다시 재면 그 글이 새 값 · 새 시각으로 바뀐다.
// - "확인해 주세요" 글: 같은 반 담당 선생님(쓴 사람 빼고)에게 [확인했어요] + 노란 느낌표. 알림에도 숫자로 쌓인다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart' show MobileAppBar, goResidentCard;
import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import '../quick_temp/quick_temp_controller.dart';
import 'entry_detail_screen.dart';
import 'handover_cards.dart';
import 'entry_confirm_bar.dart';
import 'handover_data.dart';
import 'med_guide_screen.dart';
import 'write_sheet.dart';

class HandoverScreen extends ConsumerStatefulWidget {
  const HandoverScreen({super.key});

  @override
  ConsumerState<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends ConsumerState<HandoverScreen> {
  /// 처음엔 오늘 기록만. [이전 기록 더보기]를 누를 때마다 20개씩 더.
  static const _pageSize = 20;
  int _older = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  InMemoryRepository get _repo => ref.read(repoProvider);
  String get _me => ref.read(currentUserProvider);

  // ── 동작
  void _read(Entry e) => _repo.markRead(e.id, _me, _repo.now());

  /// 글을 누르면 한 화면에 크게 (읽음 표시도).
  void _open(Entry e) {
    _read(e);
    openEntryDetail(context, e.id);
  }

  void _openResident(String residentId, [Entry? e]) {
    if (e != null) _read(e);
    goResidentCard(ref, residentId);
  }

  /// [재측정하기]: 퀵 체온을 연다. [e]가 있으면 다시 잰 값으로 그 글을 덮어쓴다.
  void _remeasure(String residentId, [Entry? e]) {
    if (e != null) _read(e);
    ref.read(quickTempProvider.notifier).openFor(residentId, replaceEntryId: e?.id);
  }

  void _completeTodo(Entry e) {
    final t = e.task!;
    if (t.kind == TaskKind.temp && e.residentId != null) {
      _remeasure(e.residentId!, e);
      return;
    }
    _repo.completeTask(e.id, _me, _repo.now());
    showDsToast(context, '할 일을 완료했어요');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final me = ref.watch(currentUserProvider);
    final now = repo.now();
    final d = HandoverData(repo, me, now);
    final view = d.viewFor(HoFilter.all);
    final pad = MediaQuery.paddingOf(context);
    final guide = repo.medGuide;

    Widget side(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w);

    // 한 번에 보이는 기록: 오늘 하루치 + [이전 기록 더보기]로 연 만큼 (렉 방지).
    final today = DateTime(now.year, now.month, now.day);
    final todayCount = view.feed.takeWhile((e) => !e.createdAt.isBefore(today)).length;
    final shown = (todayCount + _older).clamp(0, view.feed.length);
    final feed = view.feed.take(shown).toList();
    final hiddenOlder = view.feed.length - shown;

    // 카드는 화면에 보일 때만 만든다 (기록이 수백 개여도 스크롤이 가볍게).
    final items = <Widget Function()>[
      () => side(MedGuideTile(
        preview: guide == null || guide.body.trim().isEmpty
            ? '아직 작성된 복약 가이드가 없어요'
            : guide.body.trim().split('\n').first,
        meta: guide == null ? '' : '${repo.staff(guide.updatedBy).displayName} · ${relTime(guide.updatedAt, now)} 고침',
        onTap: () => openMedGuide(context),
      )),
      for (final e in view.todos) () => side(_todoRow(repo, d, now, e)),
      if (view.feed.isNotEmpty) () => side(const DsSectionTitle('최신 기록')),
      if (feed.isEmpty && hiddenOlder > 0) () => side(const HoEmpty('오늘 기록은 아직 없어요')),
      for (final e in feed) () => side(_feedCard(repo, d, now, e)),
      if (hiddenOlder > 0)
        () => side(DsButton(
              '이전 기록 더보기 (${hiddenOlder < _pageSize ? hiddenOlder : _pageSize}개)',
              key: const Key('feed-more'),
              kind: DsButtonKind.gray,
              height: 48,
              expand: true,
              onPressed: () => setState(() => _older += _pageSize),
            )),
      if (view.isEmpty) () => side(const HoEmpty('아직 기록이 없어요')),
    ];

    return ColoredBox(
      color: Ds.bg,
      child: Stack(children: [
        Scrollbar(
          controller: _scroll,
          child: ListView.separated(
            controller: _scroll,
            // 화면 밖 아래위 1.5화면만큼 카드를 미리 만들어 둔다 (빠르게 넘길 때 한 장면에 몰리지 않게).
            cacheExtent: 1200,
            padding: EdgeInsets.only(top: pad.top + 56 + 8, bottom: 112 + pad.bottom),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (_, i) => items[i](),
          ),
        ),
        // 머리: 위에 고정.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          // 흐림(블러) 대신 바탕색: 폰에서 스크롤이 더 가볍다.
          child: ColoredBox(
            color: const Color(0xF7F2F4F6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (pad.top > 0) SizedBox(height: pad.top),
              const MobileAppBar(section: '인수인계'),
            ]),
          ),
        ),
        if (repo.classes.isNotEmpty)
          Positioned(
            right: 20,
            bottom: 16 + pad.bottom,
            child: WriteFab(onTap: () => showWriteSheet(context, ref)),
          ),
      ]),
    );
  }

  // ── 실제 자료 → 카드

  /// 이름 앞 동그란 프로필 사진 (없으면 이름 두 글자).
  static Widget? _face(InMemoryRepository repo, String? rid, double size) {
    if (rid == null) return null;
    return ResidentCircle(label: repo.resident(rid).shortName, url: repo.profilePhotoOf(rid)?.url, size: size);
  }

  static Measurement? _measurementOrNull(InMemoryRepository repo, String id) {
    try {
      return repo.measurement(id);
    } catch (_) {
      return null;
    }
  }

  Widget _todoRow(InMemoryRepository repo, HandoverData d, DateTime now, Entry e) {
    final rid = e.residentId;
    final body = (e.body ?? '').replaceAll('\n', ' ').trim();
    return TodoRow(
      key: ValueKey('todo-${e.id}'),
      classTag: e.classId != null ? repo.classOf(e.classId!).name : '전체',
      name: rid != null ? repo.resident(rid).name : repo.staff(e.authorId).name,
      avatar: _face(repo, rid, 24),
      timeText: relTime(e.createdAt, now),
      line: body.isEmpty ? e.task!.label : body,
      unread: d.isUnread(e),
      onDone: () => _completeTodo(e),
      onName: rid == null ? null : () => _openResident(rid, e),
      onTap: () => _open(e),
    );
  }

  /// "확인해 주세요" 글이면 아래 줄.
  Widget? _confirmBar(InMemoryRepository repo, String me, Entry e) => e.needsConfirm ? EntryConfirmBar(e) : null;

  Widget _feedCard(InMemoryRepository repo, HandoverData d, DateTime now, Entry e) {
    final key = ValueKey('feed-${e.id}');
    final time = relTime(e.createdAt, now);
    final unread = d.isUnread(e);
    final rid = e.residentId;
    final cls = e.classId != null ? repo.classOf(e.classId!) : (rid != null ? repo.classOf(repo.resident(rid).classId) : null);
    final author = repo.staff(e.authorId);
    final VoidCallback? more = repo.canEditEntry(e, d.me) ? () => showPostActions(context, ref, e.id) : null;

    if (e.measurementId != null) {
      final m = _measurementOrNull(repo, e.measurementId!);
      final base = m == null ? null : repo.baselineBefore(m);
      final diff = m == null ? 0 : m.value - base!.value;
      return VitalFeedCard(
        key: key,
        classTag: cls?.name ?? '',
        name: rid != null ? repo.resident(rid).name : '',
        avatar: _face(repo, rid, 28),
        timeText: time,
        tempText: m == null ? '-' : fmtC(m.value),
        judgeText: m == null ? '' : (m.isVoided ? '무효' : diffWords(diff)),
        judgeColor: m == null || m.isVoided ? Ds.gray500 : deviationColor(base!.sideOf(m.value)),
        voided: m?.isVoided ?? false,
        sideText: base == null ? '' : '평소 ${fmtC(base.value)}',
        checked: false,
        onRemeasure: rid == null ? null : () => _remeasure(rid, e),
        onName: rid == null ? null : () => _openResident(rid, e),
        onTap: () => _open(e),
        unread: unread,
      );
    }

    if (e.scope == EntryScope.facility || (e.scope == EntryScope.classScope && cls == null)) {
      return NoticeAllFeedCard(
        key: key,
        timeText: time,
        title: e.title,
        body: e.body ?? '',
        pinned: e.pinned,
        onTap: () => _open(e),
        onMore: more,
        unread: unread,
      );
    }

    if (e.scope == EntryScope.classScope) {
      return NoticeClassFeedCard(
        key: key,
        classTag: cls!.name,
        author: repo.teachersOf(cls.id).contains(e.authorId) ? '${author.name} 담당' : author.displayName,
        timeText: time,
        body: e.body ?? '',
        highlight: RegExp('${RegExp.escape(cls.name)}(\\s?\\d+순위)?'),
        onTap: () => _open(e),
        onMore: more,
        unread: unread,
        footer: _confirmBar(repo, d.me, e),
      );
    }

    return ObservationFeedCard(
      key: key,
      classTag: cls?.name ?? '',
      name: rid != null ? repo.resident(rid).name : '',
      avatar: _face(repo, rid, 24),
      author: author.name,
      timeText: time,
      body: e.body ?? '',
      onMore: more,
      onName: rid == null ? null : () => _openResident(rid, e),
      onTap: () => _open(e),
      unread: unread,
      footer: _confirmBar(repo, d.me, e),
    );
  }
}

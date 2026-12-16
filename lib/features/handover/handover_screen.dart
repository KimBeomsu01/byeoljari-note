// 01 인수인계.
// 머리(고정) → 복약 가이드 → 긴급 카드 → 할 일 → 최신 기록, 오른쪽 아래 [기록하기].
// - 체온 기록 글: [재측정하기] → 퀵 체온 → 다시 재면 그 글이 새 값 · 새 시각으로 바뀐다.
// - "확인해 주세요" 글: 같은 반 담당 선생님(쓴 사람 빼고)에게 [확인했어요] + 노란 느낌표. 알림에도 숫자로 쌓인다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart' show MobileAppBar, goResidentCard;
import '../../core/class_guard.dart';
import '../../core/ds.dart';
import '../../core/models.dart';
import '../../core/photo.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/theme.dart';
import '../quick_temp/quick_temp_controller.dart';
import '../regmeds/m_regmed_common.dart';
import '../regmeds/m_regmed_tile.dart';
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
  /// 처음엔 오늘 기록만. 맨 아래 [12월 8일 기록 보기]를 누를 때마다 하루씩 더 (기록이 없는 날은 건너뛴다).
  /// 이 날 0시부터 보여 준다. null 이면 오늘.
  DateTime? _from;

  /// 접어 둔 날 (제목 줄만 보인다).
  final _closed = <DateTime>{};

  /// 선생님이 직접 접거나 편 날. 손대지 않은 날은 기본값을 따른다:
  /// 오늘은 펴져 있고, 오늘이 아닌 가장 최근 날은 접힌 제목 줄로 보인다.
  final _touched = <DateTime>{};

  bool _isClosed(DateTime day, DateTime? recent) => _touched.contains(day) ? _closed.contains(day) : day == recent;

  /// 날짜 제목을 눌렀다: 접힌 날은 펴고, 펴진 날은 접는다. [days] = 지금 목록에 있는 날 (최신순).
  /// 맨 아래(가장 오래된) 날이 접히면 목록에서 빼고 맨 아래 [○월 ○일 기록 보기] 단추로 돌린다.
  /// 그 위의 날도 접혀 있었으면 같이 뺀다. 오늘은 접혀도 목록에 남는다.
  /// [recent] = 오늘이 아닌 가장 최근 날. 이 날은 접혀도 제목 줄로 남는다 (기본이 접힌 모습).
  void _toggleDay(DateTime day, List<DateTime> days, DateTime today, DateTime? recent) {
    setState(() {
      final was = _isClosed(day, recent);
      _touched.add(day);
      was ? _closed.remove(day) : _closed.add(day);
      final left = [...days];
      while (left.isNotEmpty && left.last != today && left.last != recent && _isClosed(left.last, recent)) {
        final gone = left.removeLast();
        _closed.remove(gone);
        _touched.remove(gone);
      }
      _from = left.isEmpty || left.last == today || left.last == recent ? null : left.last;
    });
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// "12월 8일". 올해가 아니면 "2025년 12월 31일".
  static String _dayLabel(DateTime day, DateTime now) =>
      '${day.year == now.year ? '' : '${day.year}년 '}${day.month}월 ${day.day}일';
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
    if (blockedWithoutClass(context, ref)) return;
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

    // 한 번에 보이는 기록: 오늘 하루치 + 맨 아래 [○월 ○일 기록 보기]로 연 날들 (렉 방지).
    final today = _dayOf(now);
    final all = d.history;
    // 오늘이 아닌 가장 최근 날: 기본으로 접힌 제목 줄 하나로 보인다 (누르면 펴진다).
    final recent = all.map((e) => _dayOf(e.createdAt)).where((x) => x.isBefore(today)).firstOrNull;
    final from = _from ?? recent ?? today;
    final shown = all.takeWhile((e) => !e.createdAt.isBefore(from)).length;
    final feed = all.take(shown).toList();
    // 다음에 열 날 = 아직 안 보인 기록 가운데 가장 최근 날.
    final nextDay = shown < all.length ? _dayOf(all[shown].createdAt) : null;
    // 날짜별로 묶는다 (최신순). 날마다 제목 줄이 있고, 누르면 접히고 펴진다.
    final days = <DateTime>[];
    final byDay = <DateTime, List<Entry>>{};
    for (final e in feed) {
      final day = _dayOf(e.createdAt);
      (byDay[day] ??= () {
        days.add(day);
        return <Entry>[];
      }())
          .add(e);
    }

    // 카드는 화면에 보일 때만 만든다 (기록이 수백 개여도 스크롤이 가볍게).
    final items = <Widget Function()>[
      () => side(MedGuideTile(
        preview: guide == null || guide.body.trim().isEmpty
            ? '아직 작성된 복약 가이드가 없어요'
            : guide.body.trim().split('\n').first,
        meta: guide == null ? '' : '${repo.staff(guide.updatedBy).displayName} · ${relTime(guide.updatedAt, now)} 고침',
        onTap: () => openMedGuide(context),
      )),
      // 정기약: 모든 선생님에게 (간호 선생님 · 관리자가 아니면 내 담당 별님 것을 보기만 한다).
      if (regMedVisibleTo(repo, me)) () => side(const RegMedTile()),
      for (final e in view.todos) () => side(_todoRow(repo, d, now, e)),
      if (all.isNotEmpty) () => side(const DsSectionTitle('최신 기록')),
      if (all.isNotEmpty && !byDay.containsKey(today)) () => side(const HoEmpty('오늘 기록은 아직 없어요')),
      for (final day in days) ...[
        () => side(_DayHeader(
              key: Key('day-${day.year}-${day.month}-${day.day}'),
              label: day == today ? '오늘 · ${_dayLabel(day, now)}' : _dayLabel(day, now),
              count: byDay[day]!.length,
              open: !_isClosed(day, recent),
              onTap: () => _toggleDay(day, days, today, recent),
            )),
        if (!_isClosed(day, recent))
          for (final e in byDay[day]!) () => side(_feedCard(repo, d, now, e)),
      ],
      if (nextDay != null)
        () => side(DsButton(
              '${_dayLabel(nextDay, now)} 기록 보기',
              key: const Key('feed-more'),
              kind: DsButtonKind.gray,
              height: 48,
              expand: true,
              onPressed: () => setState(() {
                _from = nextDay;
                _closed.remove(nextDay);
                _touched.add(nextDay);
              }),
            )),
      if (view.todos.isEmpty && all.isEmpty) () => side(const HoEmpty('아직 기록이 없어요')),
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
            child: WriteFab(onTap: () {
              if (!blockedWithoutClass(context, ref)) showWriteSheet(context, ref);
            }),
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
        avatar: _face(repo, rid, 24),
        teachers: cls == null ? '' : '담임 ${repo.teacherNamesOf(cls.id)}',
        timeText: time,
        tempText: m == null ? '-' : fmtC(m.value),
        judgeText: m == null ? '' : (m.isVoided ? '무효' : diffWords(diff)),
        judgeColor: m == null || m.isVoided ? Ds.gray500 : deviationColor(base!.sideOf(m.value)),
        voided: m?.isVoided ?? false,
        sideText: base == null ? '' : '평소 ${fmtC(base.value)}',
        checked: false,
        // [재측정하기]는 별님마다 가장 최근 체온 기록 하나에만 있다.
        onRemeasure: rid == null || m == null || repo.latestOf(rid)?.id != m.id ? null : () => _remeasure(rid, e),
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
      author: cls == null ? author.name : '담임 ${repo.teacherNamesOf(cls.id)}',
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

/// 날짜 제목 줄: "12월 8일  3개  ⌄". 누르면 그 날 기록이 접히고 펴진다.
class _DayHeader extends StatelessWidget {
  const _DayHeader({super.key, required this.label, required this.count, required this.open, required this.onTap});
  final String label;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        expanded: open,
        label: '$label 기록 ${open ? '접기' : '펴기'}',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(children: [
              Expanded(
                child: Row(children: [
                  // 날짜가 길어 줄에 안 들어가면 그만큼만 줄여 맞춘다.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(label,
                          maxLines: 1,
                          style: const TextStyle(fontSize: T.bodyLg, height: 1.5, fontWeight: FontWeight.w700, color: Ds.gray900)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('$count개', style: const TextStyle(fontSize: T.label, color: Ds.gray500)),
                ]),
              ),
              const SizedBox(width: 8),
              Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 24, color: Ds.gray500),
            ]),
          ),
        ),
      );
}

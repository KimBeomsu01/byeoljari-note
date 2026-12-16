// 인수인계 맨 위, 복약 가이드 아래의 [정기약] 블록 (모든 선생님에게 보인다).
// 2주 안에 약이 떨어지는 별님 수와 가까운 두 명을 보여 주고, 누르면 정기약 목록이 열린다.
// 보기만 하는 선생님(간호 선생님 · 관리자가 아닌)에게는 내 담당 별님만 센다.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ds.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import 'm_regmed_common.dart';
import 'm_regmed_screen.dart';
import 'regmed_store.dart';

class RegMedTile extends ConsumerStatefulWidget {
  const RegMedTile({super.key});

  @override
  ConsumerState<RegMedTile> createState() => _RegMedTileState();
}

class _RegMedTileState extends ConsumerState<RegMedTile> {
  @override
  void initState() {
    super.initState();
    // 처음 보일 때 한 번 불러온다 (화면을 그리는 도중에는 알리지 않게 한 박자 뒤에).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final store = ref.read(regMedStoreProvider);
      if (!store.loaded && !store.loading) store.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final store = ref.watch(regMedStoreProvider);
    final me = ref.watch(currentUserProvider);
    final urgent = store.rows(regMedResidentIds(repo, store, me)).where((r) => r.urgent).toList();

    final String preview;
    if (!store.loaded) {
      preview = store.loadError ?? '불러오고 있어요';
    } else if (urgent.isEmpty) {
      preview = '2주 안에 떨어지는 약이 없어요';
    } else {
      // "한가람 3일 · 서다온 11일 남음": 가까운 두 명.
      final two = urgent.take(2).toList();
      final parts = [for (final r in two) '${repo.resident(r.residentId).name} ${leftShort(r.refLeft)}'];
      preview = '${parts.join(' · ')}${two.last.refLeft > 0 ? ' 남음' : ''}';
    }

    return Semantics(
      button: true,
      label: '정기약 열기',
      child: DsCard(
        key: const Key('regmed-tile'),
        shadow: Ds.shadowCard,
        onTap: () => openRegMeds(context),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Ds.blue50, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.event_available_rounded, color: Ds.blue500, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Flexible(
                      child: Text(
                        '정기약',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: T.title, height: 1.4, fontWeight: FontWeight.w700, color: Ds.gray900, letterSpacing: -0.5),
                      ),
                    ),
                    if (urgent.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        key: const Key('regmed-tile-count'),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: Ds.red50, borderRadius: BorderRadius.circular(Radii.pill)),
                        child: Text('${urgent.length}명',
                            maxLines: 1,
                            style: const TextStyle(fontSize: T.caption, height: 1.33, fontWeight: FontWeight.w700, color: Ds.red500)),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    key: const Key('regmed-tile-preview'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: T.caption, height: 1.4, color: Ds.gray600),
                  ),
                  if (urgent.isNotEmpty)
                    const Text(
                      '2주 안에 약이 떨어져요',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: T.micro, height: 1.5, color: Ds.gray500),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 24, color: Ds.gray300),
          ],
        ),
      ),
    );
  }
}

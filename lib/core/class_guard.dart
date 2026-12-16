// 담당 반 확인: 담당 반이 없는 생활관 선생님은 모든 반을 보기만 하고 기록 · 고치기는 못 한다.
// 막을 때는 까닭을 창으로 알린다 (앱 · 관리자 페이지 공통).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'repository.dart';

Future<void> showClassDenied(BuildContext context, ClassDenied denied) => showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(denied.title),
        content: Text(denied.body),
        actions: [FilledButton(key: const Key('class-denied-ok'), onPressed: () => Navigator.pop(d), child: const Text('확인'))],
      ),
    );

/// 기록하려 할 때: 담당 반이 없으면 창을 띄우고 true (하던 일을 멈춘다).
bool blockedWithoutClass(BuildContext context, WidgetRef ref) {
  final denied = ref.read(repoProvider).classDenied(ref.read(currentUserProvider));
  if (denied == null) return false;
  showClassDenied(context, denied);
  return true;
}

/// 별님 · 반 정보를 고치려 할 때: 내 담당 반이 아니면 창을 띄우고 true.
bool blockedForClass(BuildContext context, WidgetRef ref, String classId) {
  final denied = ref.read(repoProvider).classDenied(ref.read(currentUserProvider), classId);
  if (denied == null) return false;
  showClassDenied(context, denied);
  return true;
}

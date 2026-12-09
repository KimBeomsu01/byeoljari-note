import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'repository.dart';

/// 저장소. main.dart / server_app.dart에서 서버 저장소를 붙인 것으로 덮어쓴다 (overrideWith).
final repoProvider = ChangeNotifierProvider<InMemoryRepository>((ref) => InMemoryRepository());

/// 지금 화면이 모바일(mobile)인지 PC(pc)인지. PC 셸에서 덮어쓴다.
final screenKindProvider = Provider<String>((ref) => 'mobile');

/// 주소 → 화면 종류: `/pc` 오피스 웹(PC), 그 밖 모바일.
String screenKindOf(String path) {
  bool under(String p) => path == p || path.startsWith('$p/');
  if (under('/pc')) return 'pc';
  return 'mobile';
}

/// 지금 앱을 쓰는 사람. 처음엔 그 화면의 기본 사용자 (모바일 = 생활관 선생님, PC = 수석간호사).
final currentUserProvider = StateProvider<String>((ref) => ref.read(repoProvider).defaultUser(ref.read(screenKindProvider)));

/// 시계 (실제 시각).
final clockProvider = Provider<DateTime Function()>((ref) => ref.read(repoProvider).now);

/// 회원 관리 (관리자 페이지): 가입 신청 목록 · 승인 · 거절 · 관리자 페이지 권한. 서버 연결 앱에서만 채운다.
class MemberApi {
  const MemberApi({required this.list, required this.update, required this.setPassword, required this.changeMyPassword});

  /// 모든 회원: {id, name, status(pending · approved · rejected), admin, classIds, createdAt}.
  final Future<List<Map<String, dynamic>>> Function() list;

  /// 상태 · 관리자 권한 바꾸기. 바뀐 회원을 돌려준다.
  final Future<Map<String, dynamic>> Function(String id, {String? status, bool? admin}) update;

  /// 관리자가 선생님 비밀번호를 다시 정한다 (잊어버렸을 때). 안 되면 안내 글, 되면 null.
  final Future<String?> Function(String id, String password) setPassword;

  /// 내 비밀번호 바꾸기 (지금 비밀번호를 알아야 한다). 안 되면 안내 글, 되면 null.
  final Future<String?> Function(String current, String next) changeMyPassword;
}

final memberApiProvider = Provider<MemberApi?>((ref) => null);

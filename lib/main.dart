import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/repository.dart';
import 'core/storage.dart';
import 'core/viewport.dart';
import 'server_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 안드로이드: 화면 전체를 쓰고(뒤로가기 막대 아래까지 앱 바탕), 막대 높이만큼 탭을 올린다.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ));
  }
  watchWebViewport();
  final path = kIsWeb ? Uri.base.path : '/';
  final kind = screenKindOf(path);
  const configured = String.fromEnvironment('API_BASE_URL');
  if (configured.isNotEmpty) {
    // 웹은 같은 주소의 /api/, 설치형 앱은 서버 전체 주소 (예: http://<서버 PC IP>:8093/api/). 끝의 / 는 꼭 있어야 한다.
    final base = configured.endsWith('/') ? configured : '$configured/';
    final api = kIsWeb ? Uri.base.resolve(base) : Uri.parse(base);
    runApp(ServerApp(api: api, path: path));
    return;
  }
  // 서버 없이 실행 (개발용): 기기 안에 시연 자료를 저장한다.
  final store = await PrefsSnapshotStore.open();
  final snapshot = await store.load();
  final repo = InMemoryRepository(dataset: Dataset.demo, snapshot: snapshot, store: store);
  runApp(ProviderScope(
    overrides: [
      repoProvider.overrideWith((ref) => repo),
      screenKindProvider.overrideWithValue(kind),
    ],
    child: ByeoljariApp(pc: kind != 'mobile'),
  ));
}

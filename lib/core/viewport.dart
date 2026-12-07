// 모바일 브라우저(아이폰 사파리 등)의 아래 도구 막대가 화면 위에 떠서 앱 아래쪽을 가릴 때 그 높이.
// 설치형 앱 · PC에서는 늘 0. 웹에서는 web/viewport.js 가 막대가 나오고 들어갈 때마다 알려 준다.
import 'package:flutter/foundation.dart';

import 'viewport_stub.dart' if (dart.library.js_interop) 'viewport_web.dart' as impl;

/// 가려진 높이 (논리 픽셀). 모바일 탭이 이만큼 위로 올라간다.
final ValueNotifier<double> webBottomInset = ValueNotifier<double>(0);

/// 앱을 시작할 때 한 번 부른다.
void watchWebViewport() => impl.watch((v) => webBottomInset.value = v);

/// 설치형 앱: PDF는 웹에서만 바로 보인다 (페이지 그림 없음).
Future<({List<String> pages, int total})?> renderPdfPages(String url, double width) async => null;

/// 설치형 앱에서는 PDF를 고르지 않는다.
Future<({String url, String name})?> pickPdf() async => null;

import 'dart:convert';
import 'dart:js_interop';

@JS('byeoljariPdf.render')
external JSPromise<JSString> _render(JSString url, JSNumber width);

@JS('byeoljariPdf.pick')
external JSPromise<JSString> _pick();

/// PDF 페이지를 폭 [width]에 맞춘 그림(data: 주소)으로 (web/pdf_view.js · pdf.js).
Future<({List<String> pages, int total})?> renderPdfPages(String url, double width) async {
  final j = jsonDecode((await _render(url.toJS, width.toJS).toDart).toDart) as Map<String, dynamic>;
  return (pages: [for (final p in j['pages'] as List) p as String], total: j['total'] as int);
}

/// PDF 하나 고르기. 고르지 않으면 null.
Future<({String url, String name})?> pickPdf() async {
  final s = (await _pick().toDart).toDart;
  if (s.isEmpty) return null;
  final j = jsonDecode(s) as Map<String, dynamic>;
  return (url: j['url'] as String, name: j['name'] as String);
}

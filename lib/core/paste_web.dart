import 'dart:js_interop';

@JS('byeoljariPaste.on')
external void _on(JSFunction onImage);

@JS('byeoljariPaste.off')
external void _off();

/// 웹: 화면에 사진을 붙여넣으면(Ctrl+V · 길게 눌러 붙여넣기) 줄인 JPEG data: 주소로 알려 준다.
/// 글을 붙여넣을 때는 끼어들지 않는다. 돌려주는 함수를 부르면 듣기를 멈춘다.
void Function() listenImagePaste(void Function(String dataUrl) onImage) {
  _on(((JSString dataUrl) => onImage(dataUrl.toDart)).toJS);
  return () => _off();
}

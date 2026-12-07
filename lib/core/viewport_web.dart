import 'dart:js_interop';

@JS('byeoljariViewport.listen')
external void _listen(JSFunction callback);

/// web/viewport.js 가 가려진 높이(CSS px)를 알려 준다. 스크립트가 없으면 아무것도 안 한다.
void watch(void Function(double) onChange) {
  try {
    _listen(((JSNumber px) => onChange(px.toDartDouble)).toJS);
  } catch (_) {}
}

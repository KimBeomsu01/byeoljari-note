// 처방전 사진 가져오기 (휴대폰): 카메라로 찍기 · 사진에서 고르기.
// - 안드로이드 앱의 [카메라로 찍기]: 구글 문서 스캐너 (네모 안내선 · 맞으면 자동으로 찍힘 · 반듯하게 잘라 줌).
//   구글 플레이 서비스가 화면을 띄우므로 앱에 카메라 권한이 필요 없다.
// - 웹, 아이폰, 스캐너가 안 되는 기기: 기본 카메라 (image_picker).
// 올리기 전에 긴 쪽 2000px JPEG로 줄인다 (서버는 5MB까지만 받는다).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// 올릴 사진 한 장.
typedef RxImage = ({String mime, Uint8List bytes});

enum RxSource { camera, gallery }

/// 사진 가져오기. 고르지 않았으면 null. 테스트에서 덮어쓴다.
final regMedImagePickerProvider = Provider<Future<RxImage?> Function(RxSource source)>((ref) => pickRxImage);

const _maxSide = 2000;
const _quality = 85;

/// 이보다 크면 서버에 보내기 전에 다시 줄인다.
const _maxBytes = 3 * 1024 * 1024;

Future<RxImage?> pickRxImage(RxSource source) async {
  if (source == RxSource.camera && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      return await _scanDocument();
    } on _ScannerUnavailable {
      // 스캐너를 못 쓰는 기기 (구글 플레이 서비스 없음 · 메모리 부족 등): 아래 기본 카메라로.
    }
  }
  final file = await ImagePicker().pickImage(
    source: source == RxSource.camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: _maxSide.toDouble(),
    maxHeight: _maxSide.toDouble(),
    imageQuality: _quality,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final name = file.name.toLowerCase();
  final mime = file.mimeType ?? (name.endsWith('.png') ? 'image/png' : (name.endsWith('.webp') ? 'image/webp' : 'image/jpeg'));
  // 서버가 받는 형식이고 크기도 작으면 그대로.
  if (const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime) && bytes.length <= _maxBytes) {
    return (mime: mime, bytes: bytes);
  }
  return (mime: 'image/jpeg', bytes: await shrinkToJpeg(bytes, force: true));
}

class _ScannerUnavailable implements Exception {
  const _ScannerUnavailable();
}

/// 구글 문서 스캐너를 띄운다. 그만두면 null, 스캐너를 쓸 수 없으면 [_ScannerUnavailable].
Future<RxImage?> _scanDocument() async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(documentFormats: const {DocumentFormat.jpeg}, mode: ScannerMode.full, pageLimit: 1),
  );
  try {
    final result = await scanner.scanDocument();
    final path = result.images?.firstOrNull;
    if (path == null) return null;
    final bytes = await XFile(path).readAsBytes();
    return (mime: 'image/jpeg', bytes: await shrinkToJpeg(bytes));
  } on PlatformException catch (e) {
    // 사용자가 스캐너를 닫았다.
    if ((e.message ?? '').toLowerCase().contains('cancel')) return null;
    throw const _ScannerUnavailable();
  } on MissingPluginException {
    throw const _ScannerUnavailable();
  } finally {
    // 닫다가 난 오류는 넘어간다 (이미 닫힌 스캐너).
    scanner.close().then((_) {}, onError: (_) {});
  }
}

/// 긴 쪽이 2000px를 넘거나 용량이 크면 줄인 JPEG로 바꾼다. 못 바꾸면 받은 그대로 돌려준다.
/// [force]: 크기가 작아도 JPEG로 바꾼다 (서버가 받지 않는 형식일 때).
Future<Uint8List> shrinkToJpeg(Uint8List bytes, {bool force = false}) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final longest = math.max(desc.width, desc.height);
    if (!force && longest <= _maxSide && bytes.length <= _maxBytes) return bytes;
    final scale = longest > _maxSide ? _maxSide / longest : 1.0;
    final codec = await desc.instantiateCodec(
      targetWidth: math.max(1, (desc.width * scale).round()),
      targetHeight: math.max(1, (desc.height * scale).round()),
    );
    final image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width, height = image.height;
    image.dispose();
    codec.dispose();
    if (rgba == null) return bytes;
    // JPEG로 만드는 일은 오래 걸려서 화면이 멈추지 않게 따로 돌린다.
    return await compute(_encodeJpeg, (rgba.buffer.asUint8List(), width, height));
  } catch (_) {
    return bytes;
  }
}

Uint8List _encodeJpeg((Uint8List, int, int) job) {
  final (rgba, width, height) = job;
  final image = img.Image.fromBytes(width: width, height: height, bytes: rgba.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
  return img.encodeJpg(image, quality: _quality);
}

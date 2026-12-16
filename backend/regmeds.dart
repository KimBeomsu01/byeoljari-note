part of 'server.dart';

// 정기약: 별님마다 받아 온 약 · 처방전 · 다음 예약.
//
// 앱 상태(snapshot)와 따로 둔다. 예전 앱(APK)은 모르는 칸을 저장할 때 버리므로,
// 같이 두면 예전 앱이 저장할 때 정기약이 지워진다.
//
// 자료(data) 모양 (화면이 통째로 읽고 통째로 저장한다):
//   items: [{id, residentId, name, days, receivedOn, docId, important, doneAt, doneBy, cleared, createdBy, createdAt}]
//   docs:  [{id, residentId, issuedOn, photoUrl, hospital, uploadedBy, uploadedAt}]
//   plans: {별님 id: {date, hospital, by, at}}
// 약과 처방전은 지우지 않는다. "완료"는 doneAt 을 적는 것이고, 목록에서만 안 보인다.
//
// 주소:
//   GET  /api/regmeds        → {version, data, ai, canEdit}   (보기는 로그인한 누구나)
// 아래 둘은 간호 선생님 · 관리자만 (canEdit):
//   PUT  /api/regmeds        ← {version, data, note?}  → {version}
//   POST /api/regmeds/read   ← 처방전 사진 (image/jpeg · png · webp)  → {photoUrl, ai, name, birth6, issued, drugs}

/// 처방전을 읽는 모델. 가장 싼 모델로 충분하다 (가상 처방전 10장을 모두 맞게 읽었다).
const rxModel = 'claude-haiku-5-5';

/// backend/.env 의 ANTHROPIC_API_KEY. 비어 있으면 처방전을 읽지 않고, 화면에서 직접 적게 한다.
final anthropicKey = (Platform.environment['ANTHROPIC_API_KEY'] ?? '').trim();

const _rxPrompt = '이 사진은 한국 병원의 처방전입니다. 표에서 환자 성명, 주민등록번호 앞 6자리, 교부 연월일, '
    '그리고 처방 의약품마다 명칭과 총 투약일수를 읽어 주세요. '
    '빈 줄은 넣지 말고, 표에 적힌 약만 순서대로 넣어 주세요. '
    '1회 투약량이나 1일 투여횟수를 총 투약일수와 헷갈리지 않도록 "총 투약일수" 칸의 숫자를 쓰세요. '
    '읽을 수 없는 값은 추측하지 말고 문자열은 빈 값으로, 숫자는 0으로 두세요. '
    '처방전이 아닌 사진이면 모든 값을 비워 주세요.';

const _rxSchema = {
  'type': 'object',
  'properties': {
    'patient_name': {'type': 'string', 'description': '환자 성명. 글자 그대로'},
    'birth6': {'type': 'string', 'description': '주민등록번호 앞 6자리 (YYMMDD). 안 보이면 빈 문자열'},
    'issued_date': {'type': 'string', 'description': '교부 연월일, YYYY-MM-DD'},
    'drugs': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '처방 의약품의 명칭. 표에 적힌 그대로'},
          'days': {'type': 'integer', 'description': '총 투약일수'},
        },
        'required': ['name', 'days'],
        'additionalProperties': false,
      },
    },
  },
  'required': ['patient_name', 'birth6', 'issued_date', 'drugs'],
  'additionalProperties': false,
};

Future<void> createRegMedTable(Connection db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.regmed (
      id integer PRIMARY KEY CHECK (id = 1),
      version integer NOT NULL DEFAULT 0,
      data jsonb
    )
  ''');
  await db.execute('INSERT INTO byeoljari_new2.regmed (id) VALUES (1) ON CONFLICT DO NOTHING');
}

/// 정기약을 고칠 수 있는 사람: 간호 선생님 · 관리자(사무 직종). 다른 선생님은 보기만 한다.
/// [practice]: 테스트 계정 (연습용이라 누구나 고친다).
Future<bool> canEditRegMeds(Connection db, String me, bool practice) async {
  if (practice || me == 'admin') return true;
  final row = (await db.execute('SELECT state FROM byeoljari_new2.snapshot WHERE id=1')).single;
  final state = row[0];
  if (state is! Map) return false;
  final staff = (state['roster'] as Map?)?['staff'];
  if (staff is! List) return false;
  for (final s in staff) {
    if (s is Map && s['id'] == me) return s['role'] == 'nurse' || s['role'] == 'office';
  }
  return false;
}

Future<void> handleRegMeds(HttpRequest req, Connection db, {required String me, required bool practice}) async {
  final res = req.response;
  final path = req.uri.path;
  final canEdit = await canEditRegMeds(db, me, practice);
  if (path == '/api/regmeds' && req.method == 'GET') {
    final row = (await db.execute('SELECT version,data FROM byeoljari_new2.regmed WHERE id=1')).single;
    json(res, 200, {'version': row[0], 'data': row[1], 'ai': anthropicKey.isNotEmpty, 'canEdit': canEdit});
    return;
  }
  if (!canEdit) {
    json(res, 403, {'error': '정기약은 간호 선생님과 관리자만 고칠 수 있어요.'});
    return;
  }
  if (path == '/api/regmeds' && req.method == 'PUT') {
    final body = await readJson(req);
    final version = body['version'], data = body['data'];
    if (version is! int) {
      json(res, 400, {'error': '저장 형식을 확인해 주세요.'});
      return;
    }
    final current = (await db.execute('SELECT version,data FROM byeoljari_new2.regmed WHERE id=1')).single;
    if (current[0] != version) {
      json(res, 409, {'error': '다른 창에서 먼저 저장했어요. 새로고침한 뒤 다시 해 주세요.'});
      return;
    }
    final denied = checkRegMeds(current[1], data);
    if (denied != null) {
      json(res, 400, {'error': denied});
      return;
    }
    final updated = await db.execute(
      Sql.named('UPDATE byeoljari_new2.regmed SET version=version+1,data=@data::jsonb WHERE id=1 AND version=@version RETURNING version'),
      parameters: {'version': version, 'data': jsonEncode(data)},
    );
    if (updated.isEmpty) {
      json(res, 409, {'error': '다른 창에서 먼저 저장했어요. 새로고침한 뒤 다시 해 주세요.'});
      return;
    }
    final note = body['note'];
    await audit(req, 'regmed.save', login: me, detail: 'v${updated.single[0]}${note is String && note.isNotEmpty ? ' · $note' : ''}');
    json(res, 200, {'version': updated.single[0]});
    return;
  }
  if (path == '/api/regmeds/read' && req.method == 'POST') {
    // 한 사람이 한 시간에 40장까지 (잘못 눌러 비용이 새는 것을 막는다).
    if (tooMany('rx|$me', 40, const Duration(hours: 1))) {
      json(res, 429, {'error': '처방전을 너무 많이 올렸어요. 잠시 뒤에 다시 해 주세요.'});
      return;
    }
    final mime = req.headers.contentType?.mimeType;
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime)) {
      json(res, 400, {'error': '사진(JPG·PNG·WEBP)만 올릴 수 있어요.'});
      return;
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in req) {
      if (builder.length + chunk.length > maxPhotoBytes) {
        json(res, 413, {'error': '사진이 너무 커요.'});
        return;
      }
      builder.add(chunk);
    }
    if (builder.isEmpty) throw const FormatException('Empty photo');
    final bytes = builder.takeBytes();
    noteAttempt('rx|$me');
    final id = randomId();
    await db.execute(
      Sql.named('INSERT INTO byeoljari_new2.photo (id,mime,bytes) VALUES (@id,@mime,@bytes)'),
      parameters: {'id': id, 'mime': mime, 'bytes': TypedValue(Type.byteArray, bytes)},
    );
    final photoUrl = '/api/photo/$id';
    final read = await readPrescription(bytes, mime!);
    await audit(req, 'regmed.read', login: me, detail: read.error ?? '약 ${(read.data?['drugs'] as List?)?.length ?? 0}개');
    if (read.data == null) {
      json(res, 200, {'photoUrl': photoUrl, 'ai': false, 'error': read.error});
      return;
    }
    json(res, 200, {'photoUrl': photoUrl, 'ai': true, ...read.data!});
    return;
  }
  json(res, 404, {'error': '요청을 찾을 수 없어요.'});
}

/// 처방전 사진을 Claude 에게 읽힌다. 읽은 값(name · birth6 · issued · drugs) 또는 안 된 까닭.
/// 사진과 열쇠(API key)는 기록(로그)에 남기지 않는다.
Future<({Map<String, Object?>? data, String? error})> readPrescription(Uint8List bytes, String mime) async {
  if (anthropicKey.isEmpty) return (data: null, error: '처방전 읽기가 설정되지 않았어요. 직접 적어 주세요.');
  final body = jsonEncode({
    'model': rxModel,
    'max_tokens': 4000,
    'output_config': {
      'effort': 'low',
      'format': {'type': 'json_schema', 'schema': _rxSchema},
    },
    'messages': [
      {
        'role': 'user',
        'content': [
          {
            'type': 'image',
            'source': {'type': 'base64', 'media_type': mime, 'data': base64Encode(bytes)},
          },
          {'type': 'text', 'text': _rxPrompt},
        ],
      },
    ],
  });
  const failed = '처방전을 읽지 못했어요. 직접 적어 주세요.';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    // 잠깐 막힌 경우(429 · 5xx)만 한 번 더 해 본다.
    for (var attempt = 0; attempt < 2; attempt++) {
      final request = await client.postUrl(Uri.https('api.anthropic.com', '/v1/messages'));
      request.headers
        ..set('content-type', 'application/json')
        ..set('x-api-key', anthropicKey)
        ..set('anthropic-version', '2026-10-21');
      request.add(utf8.encode(body));
      final response = await request.close().timeout(const Duration(seconds: 90));
      final text = await utf8.decodeStream(response).timeout(const Duration(seconds: 90));
      final status = response.statusCode;
      if (status == 429 || status >= 500) {
        stderr.writeln('rx read: status $status');
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
        return (data: null, error: '처방전 읽기가 잠시 막혔어요. 조금 뒤에 다시 하거나 직접 적어 주세요.');
      }
      if (status != 200) {
        stderr.writeln('rx read: status $status');
        return (data: null, error: status == 401 || status == 403 ? '처방전 읽기 설정(열쇠)을 확인해 주세요. 직접 적을 수 있어요.' : failed);
      }
      final message = jsonDecode(text);
      if (message is! Map || message['stop_reason'] != 'end_turn') {
        stderr.writeln('rx read: stop ${message is Map ? message['stop_reason'] : '?'}');
        return (data: null, error: failed);
      }
      final content = message['content'];
      final block = content is List ? content.where((b) => b is Map && b['type'] == 'text').firstOrNull : null;
      final parsed = block is Map && block['text'] is String ? jsonDecode(block['text'] as String) : null;
      if (parsed is! Map) return (data: null, error: failed);
      return (data: cleanPrescription(parsed), error: null);
    }
    return (data: null, error: failed);
  } on TimeoutException {
    return (data: null, error: '처방전 읽기가 오래 걸려요. 다시 하거나 직접 적어 주세요.');
  } on FormatException {
    return (data: null, error: failed);
  } on IOException {
    return (data: null, error: '처방전을 읽는 곳에 연결하지 못했어요. 직접 적어 주세요.');
  } finally {
    client.close(force: true);
  }
}

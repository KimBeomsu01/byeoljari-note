import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

import 'guard.dart';

part 'members.dart';
part 'passkey.dart';
part 'regmeds.dart';

/// 로그인 계정 하나: 쓰는 DB · 자료 종류(demo 시연 / dev 개발)
/// · 자료 처음으로 버튼을 막는지 · 모바일 기본 사용자 이름(없으면 자료 그대로).
typedef Account = ({String database, String dataset, bool noReset, String? userName});

/// 계정은 저장소에 두지 않고 backend/.env 의 APP_ACCOUNTS 에서 읽는다 (공개 저장소).
/// 형식: `아이디:DB이름:demo|dev[:옵션...]` 를 쉼표로. 옵션:
///   noreset  = 프로필의 "시연 자료 처음 상태로"(개발 DB는 "비우기")를 막는다 (사용해 보기 계정).
///   name=이름 = 모바일 기본 사용자 이름을 바꿔 보여 준다 (예: name=1조 → "1조 선생님").
late final Map<String, Account> accounts;

Map<String, Account> parseAccounts(String? raw) {
  final out = <String, Account>{};
  for (final item in (raw ?? '').split(',')) {
    final parts = item.trim().split(':');
    if (parts.length < 3 || parts[0].isEmpty || parts[1].isEmpty) continue;
    if (parts[2] != 'demo' && parts[2] != 'dev') continue;
    final options = parts.skip(3).map((o) => o.trim()).toList();
    final name = options.where((o) => o.startsWith('name=')).map((o) => o.substring(5).trim()).firstOrNull;
    out[parts[0]] = (
      database: parts[1],
      dataset: parts[2],
      noReset: options.contains('noreset'),
      userName: name == null || name.isEmpty ? null : name,
    );
  }
  // 회원 계정(운영 DB)만 쓰는 서버면 테스트 계정이 없어도 된다.
  return out;
}
/// 로그인 토큰 → 계정. member: 회원 계정(운영 DB), 아니면 .env 의 테스트 계정.
final sessions = <String, ({String login, DateTime expires, bool member})>{};
final random = Random.secure();
/// 올릴 수 있는 파일: 별님 사진 · 복약 가이드의 사진과 PDF.
const photoTypes = {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'};
const maxPhotoBytes = 5 * 1024 * 1024;
const maxPdfBytes = 20 * 1024 * 1024;

/// 회원 비밀번호 최소 길이 (가입 · 관리자가 다시 정할 때).
const minPasswordLength = 8;

/// 저장 기록을 몇 개까지 둘지.
const historyKept = 300;

/// 앞에 HTTPS 문지기(Caddy)를 둔 서버에서만 켠다 (compose.server.yaml 의 TRUST_PROXY=1).
final trustProxy = Platform.environment['TRUST_PROXY'] == '1';

/// 요청을 보낸 쪽 주소. 문지기 뒤에서는 연결 주소가 늘 문지기라서, 문지기가 적어 준
/// X-Forwarded-For 의 마지막 값을 쓴다 (앞쪽 값은 보낸 쪽이 지어낼 수 있다).
String clientIp(HttpRequest req) {
  if (trustProxy) {
    final forwarded = req.headers.value('x-forwarded-for')?.split(',').last.trim();
    if (forwarded != null && forwarded.isNotEmpty) return forwarded;
  }
  return req.connectionInfo?.remoteAddress.address ?? '';
}

// ── 시도 횟수 제한 (서버 메모리에만 둔다. 서버를 다시 켜면 풀린다.)
/// 열쇠 → 실패(또는 신청) 시각들. 창(window) 안의 것만 센다.
final _attempts = <String, List<DateTime>>{};

/// [key]로 [window] 안에 [max]번 넘게 했으면 true. 넘지 않았으면 false.
bool tooMany(String key, int max, Duration window) {
  final now = DateTime.now();
  final list = _attempts[key];
  if (list == null) return false;
  list.removeWhere((t) => now.difference(t) > window);
  if (list.isEmpty) _attempts.remove(key);
  return list.length >= max;
}

void noteAttempt(String key) {
  if (_attempts.length > 20000) _attempts.clear(); // 메모리 보호
  (_attempts[key] ??= []).add(DateTime.now());
}

const loginWindow = Duration(minutes: 10);

/// 로그인 실패가 많으면 잠깐 막는다: 같은 주소에서 같은 아이디 5번, 한 아이디 20번, 한 주소 40번 (10분).
bool loginBlocked(String ip, String login) =>
    tooMany('login|$ip|$login', 5, loginWindow) || tooMany('login-id|$login', 20, loginWindow) || tooMany('login-ip|$ip', 40, loginWindow);

void noteLoginFailure(String ip, String login) {
  noteAttempt('login|$ip|$login');
  noteAttempt('login-id|$login');
  noteAttempt('login-ip|$ip');
}

void clearLoginFailures(String ip, String login) => _attempts.remove('login|$ip|$login');

Future<void> main() async {
  final env = Platform.environment;
  accounts = parseAccounts(env['APP_ACCOUNTS']);
  await openMainDb(env);
  final databases = <String, Connection>{};
  final byName = <String, Connection>{}; // 같은 DB를 쓰는 계정은 연결 하나를 같이 쓴다
  for (final account in accounts.entries) {
    final opened = byName[account.value.database];
    if (opened != null) {
      databases[account.key] = opened;
      continue;
    }
    final db = await Connection.open(
      Endpoint(
        host: env['POSTGRES_HOST']!,
        database: account.value.database,
        username: 'postgres',
        password: env['POSTGRES_PASSWORD']!,
      ),
      settings: const ConnectionSettings(sslMode: SslMode.disable),
    );
    await prepareDb(db);
    databases[account.key] = db;
    byName[account.value.database] = db;
  }
  final server = await HttpServer.bind(InternetAddress.anyIPv4, 8080);
  // 테스트 계정(APP_ACCOUNTS)이 없으면 쓰지 않는다. 비어 있으면 테스트 계정 로그인은 막는다.
  final password = env['APP_TEST_PASSWORD'] ?? '';
  await for (final req in server) {
    unawaited(handle(req, databases, password));
  }
}

/// DB 하나에 앱 표(상태 · 패스키 · 사진)를 준비한다.
Future<void> prepareDb(Connection db) async {
  await db.execute('CREATE SCHEMA IF NOT EXISTS byeoljari_new2');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.snapshot (
      id integer PRIMARY KEY CHECK (id = 1),
      version integer NOT NULL DEFAULT 0,
      state jsonb
    )
  ''');
  await db.execute('INSERT INTO byeoljari_new2.snapshot (id) VALUES (1) ON CONFLICT DO NOTHING');
  // 저장 기록: 누가 · 언제 · 어떤 자료로 저장했는지 (최근 것만 둔다). 잘못 바뀐 자료를 되돌릴 때 쓴다.
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.snapshot_history (
      version integer PRIMARY KEY,
      saved_by text NOT NULL,
      saved_at timestamptz NOT NULL DEFAULT now(),
      state jsonb
    )
  ''');
  await createPasskeyTable(db);
  await createRegMedTable(db);
  // 별님 프로필 사진 파일. 누가·언제 올렸는지는 앱 상태(snapshot)에 있다.
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.photo (
      id text PRIMARY KEY,
      mime text NOT NULL,
      bytes bytea NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now()
    )
  ''');
}

Future<Map<String, dynamic>> readJson(HttpRequest req) async {
  if (req.headers.contentType?.mimeType != 'application/json') {
    throw const FormatException('JSON required');
  }
  final buffer = <int>[];
  await for (final bytes in req) {
    if (buffer.length + bytes.length > 4 * 1024 * 1024) {
      throw const FormatException('Request too large');
    }
    buffer.addAll(bytes);
  }
  final value = jsonDecode(utf8.decode(buffer));
  if (value is! Map<String, dynamic>)
    throw const FormatException('Malformed JSON');
  return value;
}

void json(HttpResponse response, int status, Map<String, Object?> body) {
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(body));
}

Future<void> serveWeb(HttpRequest req) async {
  final path = req.uri.path;
  final segments = req.uri.pathSegments;
  if (!const {'GET', 'HEAD'}.contains(req.method) ||
      segments.any(
        (s) =>
            s.startsWith('.') ||
            s.contains('/') ||
            s.contains(r'\') ||
            s.contains(':'),
      )) {
    req.response.statusCode = 404;
    return;
  }
  // /m: 휴대폰용 일반 웹(HTML) 화면 (web/m). 그 밖의 주소는 Flutter 웹.
  final file = File(
    '/web/' +
        (const {'/', '/pc', '/pc/', '/login', '/login/'}.contains(path)
            ? 'index.html'
            : const {'/m', '/m/'}.contains(path)
                ? 'm/index.html'
                : segments.join('/')),
  );
  if (!await file.exists()) {
    req.response.statusCode = 404;
    return;
  }
  final res = req.response;
  final ext = file.path.split('.').last;
  res.headers.contentType = switch (ext) {
    'html' => ContentType.html,
    'css' => ContentType('text', 'css', charset: 'utf-8'),
    'js' || 'mjs' => ContentType('application', 'javascript', charset: 'utf-8'),
    'wasm' => ContentType('application', 'wasm'),
    'json' => ContentType.json,
    'png' => ContentType('image', 'png'),
    'svg' => ContentType('image', 'svg+xml'),
    'otf' || 'ttf' => ContentType('font', ext),
    _ => ContentType.binary,
  };
  // 웹어셈블리(skwasm) 여러 스레드로 빠르게 그리려면 이 두 줄이 필요하다 (모든 파일이 같은 주소라 막히는 것 없음).
  res.headers.set('Cross-Origin-Opener-Policy', 'same-origin');
  res.headers.set('Cross-Origin-Embedder-Policy', 'require-corp');

  // 다시 받을 필요가 없으면 304 (휴대폰이 같은 파일을 매번 받지 않게).
  final stat = await file.stat();
  final etag = '"${stat.modified.millisecondsSinceEpoch.toRadixString(36)}-${stat.size.toRadixString(36)}"';
  res.headers.set('ETag', etag);
  // 엔진(canvaskit) · pdf.js 는 빌드가 바뀌어도 그대로라 오래 둔다. 나머지는 바뀌었는지 묻고 쓴다.
  final first = segments.isEmpty ? '' : segments.first;
  res.headers.set(
      'Cache-Control', const {'canvaskit', 'pdfjs'}.contains(first) ? 'public, max-age=604800' : 'no-cache');
  if (req.headers.value('if-none-match') == etag) {
    res.statusCode = 304;
    return;
  }

  // 글자 파일(js · wasm · html · json · 글꼴)은 gzip으로 줄여 보낸다 (3~4배 작아진다). 줄인 결과는 기억해 둔다.
  final compressible = const {'html', 'css', 'js', 'mjs', 'wasm', 'json', 'otf', 'ttf', 'svg'}.contains(ext);
  final gzipOk = (req.headers.value('accept-encoding') ?? '').contains('gzip');
  if (compressible && gzipOk) {
    final key = '${file.path}|$etag';
    final bytes = _gzipCache[key] ??= await () async {
      _gzipCache.removeWhere((k, _) => k.startsWith('${file.path}|'));
      return gzip.encode(await file.readAsBytes());
    }();
    res.headers.set('Content-Encoding', 'gzip');
    res.headers.set('Vary', 'Accept-Encoding');
    res.contentLength = bytes.length;
    if (req.method == 'GET') res.add(bytes);
    return;
  }
  if (req.method == 'GET') await res.addStream(file.openRead());
}

/// 줄인(gzip) 웹 파일: '경로|ETag' → 바이트.
final _gzipCache = <String, List<int>>{};

Future<void> handle(
  HttpRequest req,
  Map<String, Connection> dbs,
  String password,
) async {
  final res = req.response;
  res.headers.set('Cache-Control', 'no-store');
  res.headers.set('X-Content-Type-Options', 'nosniff');
  final path = req.uri.path;
  try {
    if (!path.startsWith('/api/')) {
      await serveWeb(req);
      return;
    }
    final origin = req.headers.value('origin');
    if (req.method != 'GET' &&
        origin != null &&
        origin != req.requestedUri.origin) {
      json(res, 403, {'error': '같은 앱 주소에서 요청해 주세요.'});
      return;
    }
    final cookie = req.cookies
        .where((c) => c.name == 'byeoljari_new2')
        .firstOrNull;
    final now = DateTime.now();
    sessions.removeWhere((_, session) => !now.isBefore(session.expires));
    if (path == '/api/signup' && req.method == 'POST') {
      await handleSignup(req);
      return;
    }
    if (path == '/api/signup/classes' && req.method == 'GET') {
      await handleSignupClasses(req);
      return;
    }
    if (path == '/api/login' && req.method == 'POST') {
      final body = await readJson(req);
      final login = body['login'];
      final ip = clientIp(req);
      final who = login is String ? login.toLowerCase() : '';
      final screen = body['screen'] is String ? body['screen'] as String : 'mobile';
      if (loginBlocked(ip, who)) {
        await audit(req, 'login.fail', login: who, detail: '잠김 (여러 번 틀림) · $screen');
        json(res, 429, {'error': '로그인을 여러 번 틀렸어요. 10분 뒤에 다시 해 주세요.'});
        return;
      }
      // 회원 계정 (운영 DB): 가입 승인 · 관리자 페이지 권한을 본다.
      if (login is String && !accounts.containsKey(login)) {
        // 아이디는 대소문자를 가리지 않는다 (휴대폰이 첫 글자를 대문자로 바꾸기도 한다).
        final login = await memberIdOf(body['login'] as String) ?? body['login'] as String;
        final denied = await checkMemberLogin(login, body['password'], body['screen'] as String? ?? 'mobile');
        if (denied != null) {
          if (denied.$1 == 401) noteLoginFailure(ip, who);
          await audit(req, 'login.fail', login: who, detail: '${denied.$1 == 401 ? '아이디 · 비밀번호 틀림' : denied.$2} · $screen');
          json(res, denied.$1, {'error': denied.$2});
          return;
        }
        clearLoginFailures(ip, who);
        await audit(req, 'login.ok', login: login, detail: screen);
        startSession(req, login, cookie, member: true);
        return;
      }
      if (login is! String ||
          !accounts.containsKey(login) ||
          password.isEmpty ||
          body['password'] != password) {
        noteLoginFailure(ip, who);
        json(res, 401, {'error': '아이디와 비밀번호를 확인해 주세요.'});
        return;
      }
      startSession(req, login, cookie);
      return;
    }

    if (path.startsWith('/api/passkey/') && req.method == 'POST') {
      await handlePasskey(req, dbs, password, cookie);
      return;
    }

    final authorization = req.headers.value('authorization');
    final token = authorization != null && authorization.startsWith('Bearer ')
        ? authorization.substring(7)
        : cookie?.value;
    final session = sessions[token];
    if (session == null) {
      json(res, 401, {'error': '로그인해 주세요.'});
      return;
    }
    final db = session.member ? mainDb! : dbs[session.login]!;
    if (path == '/api/logout' && req.method == 'POST') {
      sessions.remove(token);
      if (session.member) await audit(req, 'logout', login: session.login);
      res.cookies.add(
        Cookie('byeoljari_new2', '')
          ..path = '/api/'
          ..httpOnly = true
          ..sameSite = SameSite.strict
          ..maxAge = 0,
      );
      json(res, 200, {'ok': true});
      return;
    }
    if (session.member) {
      // 승인이 취소된 계정은 바로 끊는다.
      final me = await findMember(session.login);
      if (me == null || me.status != 'approved') {
        sessions.remove(token);
        json(res, 401, {'error': '로그인해 주세요.'});
        return;
      }
      if (path == '/api/users') {
        await handleUsers(req, session.login);
        return;
      }
      if (path == '/api/me/password' && req.method == 'POST') {
        await handleMyPassword(req, session.login, token);
        return;
      }
      if (path.startsWith('/api/regmeds')) {
        await handleRegMeds(req, db, me: me.id, practice: false);
        return;
      }
      if (path == '/api/state' && req.method == 'GET') {
        final row = (await db.execute('SELECT version,state FROM byeoljari_new2.snapshot WHERE id=1')).single;
        json(res, 200, {
          ...row.toColumnMap(),
          'login': session.login,
          'dataset': 'dev',
          'noReset': true,
          'userName': null,
          'member': {'id': me.id, 'name': me.name, 'admin': me.admin, 'classIds': me.classIds},
        });
        return;
      }
      if (path == '/api/state' && req.method == 'PUT') {
        final body = await readJson(req);
        final version = body['version'], state = body['state'];
        if (version is! int) {
          json(res, 400, {'error': '저장 형식을 확인해 주세요.'});
          return;
        }
        // 지금 자료와 견주어, 이 사람이 해도 되는 변경인지 본다 (backend/guard.dart).
        final current = (await db.execute('SELECT version,state FROM byeoljari_new2.snapshot WHERE id=1')).single;
        if (current[0] != version) {
          json(res, 409, {'error': '다른 창에서 먼저 저장했어요. 최신 기록을 불러오려면 새로고침해 주세요.'});
          return;
        }
        final denied = checkStateChange(current[1], state, me: me.id, admin: me.admin);
        if (denied != null) {
          stderr.writeln('save denied: ${me.id}: $denied');
          await audit(req, 'save.denied', login: me.id, detail: denied);
          json(res, 403, {'error': denied});
          return;
        }
        final updated = await db.execute(
          Sql.named('''
          UPDATE byeoljari_new2.snapshot SET version=version+1,state=@state::jsonb
          WHERE id=1 AND version=@version RETURNING version
        '''),
          parameters: {'version': version, 'state': jsonEncode(state)},
        );
        if (updated.isEmpty) {
          json(res, 409, {'error': '다른 창에서 먼저 저장했어요. 최신 기록을 불러오려면 새로고침해 주세요.'});
          return;
        }
        final saved = updated.single[0] as int;
        await db.execute(
          Sql.named('''
          INSERT INTO byeoljari_new2.snapshot_history (version,saved_by,state)
          SELECT version,@by,state FROM byeoljari_new2.snapshot WHERE id=1 ON CONFLICT DO NOTHING
        '''),
          parameters: {'by': me.id},
        );
        if (saved % 20 == 0) {
          await db.execute(Sql.named('DELETE FROM byeoljari_new2.snapshot_history WHERE version < @keep'), parameters: {'keep': saved - historyKept});
        }
        await audit(req, 'save.ok', login: me.id, detail: 'v$saved');
        json(res, 200, {'version': saved});
        return;
      }
    }
    // 테스트 계정 (APP_ACCOUNTS): 연습용이라 누구나 정기약을 쓴다.
    if (path.startsWith('/api/regmeds')) {
      await handleRegMeds(req, db, me: session.login, practice: true);
      return;
    }
    if (path == '/api/state' && req.method == 'GET') {
      final row = (await db.execute(
        'SELECT version,state FROM byeoljari_new2.snapshot WHERE id=1',
      )).single;
      final account = accounts[session.login]!;
      json(res, 200, {
        ...row.toColumnMap(),
        'login': session.login,
        'dataset': account.dataset,
        'noReset': account.noReset,
        'userName': account.userName,
      });
      return;
    }
    if (path == '/api/state' && req.method == 'PUT') {
      final body = await readJson(req);
      final version = body['version'], state = body['state'];
      if (version is! int ||
          !body.containsKey('state') ||
          (state != null && (state is! Map || state['v'] != 1))) {
        json(res, 400, {'error': '저장 형식을 확인해 주세요.'});
        return;
      }
      final updated = await db.execute(
        Sql.named('''
        UPDATE byeoljari_new2.snapshot SET version=version+1,state=@state::jsonb
        WHERE id=1 AND version=@version RETURNING version
      '''),
        parameters: {
          'version': version,
          'state': state == null ? null : jsonEncode(state),
        },
      );
      if (updated.isEmpty) {
        json(res, 409, {'error': '다른 창에서 먼저 저장했어요. 최신 기록을 불러오려면 새로고침해 주세요.'});
        return;
      }
      json(res, 200, updated.single.toColumnMap());
      return;
    }
    if (path == '/api/photo' && req.method == 'POST') {
      final mime = req.headers.contentType?.mimeType;
      if (!photoTypes.contains(mime)) {
        json(res, 400, {'error': '사진(JPG·PNG·WEBP)이나 PDF만 올릴 수 있어요.'});
        return;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in req) {
        if (bytes.length + chunk.length > (mime == 'application/pdf' ? maxPdfBytes : maxPhotoBytes)) {
          json(res, 413, {'error': mime == 'application/pdf' ? 'PDF는 20MB까지 올릴 수 있어요.' : '사진이 너무 커요.'});
          return;
        }
        bytes.add(chunk);
      }
      if (bytes.isEmpty) throw const FormatException('Empty photo');
      final id = randomId();
      await db.execute(
        Sql.named(
          'INSERT INTO byeoljari_new2.photo (id,mime,bytes) VALUES (@id,@mime,@bytes)',
        ),
        parameters: {
          'id': id,
          'mime': mime,
          'bytes': TypedValue(Type.byteArray, bytes.takeBytes()),
        },
      );
      json(res, 200, {'id': id, 'url': '/api/photo/$id'});
      return;
    }
    if (path.startsWith('/api/photo/') && req.method == 'GET') {
      final id = path.substring('/api/photo/'.length);
      final rows = await db.execute(
        Sql.named('SELECT mime,bytes FROM byeoljari_new2.photo WHERE id=@id'),
        parameters: {'id': id},
      );
      if (rows.isEmpty) {
        json(res, 404, {'error': '사진을 찾을 수 없어요.'});
        return;
      }
      final row = rows.single.toColumnMap();
      final mime = (row['mime'] as String).split('/');
      res.headers.contentType = ContentType(mime.first, mime.last);
      // 사진은 한 번 올리면 바뀌지 않는다.
      res.headers.set('Cache-Control', 'private, max-age=31536000, immutable');
      res.add(row['bytes'] as List<int>);
      return;
    }
    json(res, 404, {'error': '요청을 찾을 수 없어요.'});
  } on FormatException {
    json(res, 400, {'error': '입력 형식을 확인해 주세요.'});
  } catch (error) {
    stderr.writeln(error.runtimeType);
    if (path.startsWith('/api/')) json(res, 503, {'error': 'DB에 연결하지 못했어요.'});
  } finally {
    await res.close();
  }
}

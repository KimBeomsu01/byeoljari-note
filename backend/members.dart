part of 'server.dart';

// 회원 계정 (운영 DB 하나). 선생님이 직접 가입하고, 관리자가 승인하면 로그인할 수 있다.
// - 운영 DB 이름: APP_MAIN_DB (기본 byeoljari_main). 없으면 서버가 만든다.
// - 처음 관리자 계정: 아이디 admin, 비밀번호 APP_ADMIN_PASSWORD (backend/.env, 저장소에 두지 않음).
// - 비밀번호는 PBKDF2-SHA256(무작위 소금, 12만 번)으로만 저장한다.
// - 관리자 페이지(/pc) 로그인은 admin 표시가 있는 계정만. 관리자가 다른 계정에 켜고 끌 수 있다.

Connection? mainDb;

/// 회원 한 명 (비밀번호 빼고).
typedef Member = ({String id, String name, String status, bool admin, List<String> classIds, DateTime createdAt});

final _memberId = RegExp(r'^[A-Za-z0-9_.-]{3,20}$');
final _dbName = RegExp(r'^[a-z_][a-z0-9_]{0,40}$');

/// 운영 DB를 열고(없으면 만들고) 회원 표 · 첫 관리자 계정을 준비한다.
Future<void> openMainDb(Map<String, String> env) async {
  final name = env['APP_MAIN_DB'] ?? 'byeoljari_main';
  if (!_dbName.hasMatch(name)) throw StateError('APP_MAIN_DB 이름이 올바르지 않아요.');
  Endpoint at(String database) => Endpoint(
        host: env['POSTGRES_HOST']!,
        database: database,
        username: 'postgres',
        password: env['POSTGRES_PASSWORD']!,
      );
  const settings = ConnectionSettings(sslMode: SslMode.disable);
  final admin = await Connection.open(at('postgres'), settings: settings);
  try {
    final exists = await admin.execute(Sql.named('SELECT 1 FROM pg_database WHERE datname=@n'), parameters: {'n': name});
    if (exists.isEmpty) await admin.execute('CREATE DATABASE "$name"');
  } finally {
    await admin.close();
  }
  final db = await Connection.open(at(name), settings: settings);
  await prepareDb(db);
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.app_user (
      id text PRIMARY KEY,
      name text NOT NULL,
      salt text NOT NULL,
      hash text NOT NULL,
      status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
      admin boolean NOT NULL DEFAULT false,
      class_ids jsonb NOT NULL DEFAULT '[]',
      created_at timestamptz NOT NULL DEFAULT now(),
      decided_at timestamptz,
      decided_by text
    )
  ''');
  // 아카이브(그만둔 선생님: 로그인 · 모든 기능 정지, 되돌릴 수 있다) 상태를 받도록 검사를 바꾼다.
  await db.execute('ALTER TABLE byeoljari_new2.app_user DROP CONSTRAINT IF EXISTS app_user_status_check');
  await db.execute(
      "ALTER TABLE byeoljari_new2.app_user ADD CONSTRAINT app_user_status_check CHECK (status IN ('pending','approved','rejected','archived'))");
  await db.execute('ALTER TABLE byeoljari_new2.app_user ADD COLUMN IF NOT EXISTS own_password boolean NOT NULL DEFAULT false');
  // 첫 관리자(admin) 비밀번호: 처음에는 .env 의 APP_ADMIN_PASSWORD. admin 이 화면에서 스스로 바꾼 뒤로는 그 값을 지킨다.
  // 잊어버렸을 때: .env 에 APP_ADMIN_RESET=1 을 적고 서버를 다시 켜면 APP_ADMIN_PASSWORD 로 되돌아간다 (되돌린 뒤 그 줄은 지운다).
  final adminReset = env['APP_ADMIN_RESET'] == '1';
  final adminPassword = env['APP_ADMIN_PASSWORD'];
  if (adminPassword != null && adminPassword.isNotEmpty) {
    final (salt, hash) = hashPassword(adminPassword);
    await db.execute(
      Sql.named('''
        INSERT INTO byeoljari_new2.app_user (id,name,salt,hash,status,admin,decided_at,decided_by)
        VALUES ('admin','관리자',@salt,@hash,'approved',true,now(),'system')
        ON CONFLICT (id) DO UPDATE SET salt=EXCLUDED.salt, hash=EXCLUDED.hash, own_password=false
          WHERE @reset OR NOT byeoljari_new2.app_user.own_password
      '''),
      parameters: {'salt': salt, 'hash': hash, 'reset': adminReset},
    );
  }
  // 접속 기록: 누가 · 언제 · 어디서 · 무엇을 (로그인 · 저장 · 계정 관리). 서버에만 남기고 화면에는 보여 주지 않는다.
  await db.execute('''
    CREATE TABLE IF NOT EXISTS byeoljari_new2.access_log (
      id bigserial PRIMARY KEY,
      at timestamptz NOT NULL DEFAULT now(),
      login text NOT NULL DEFAULT '',
      ip text NOT NULL DEFAULT '',
      action text NOT NULL,
      detail text NOT NULL DEFAULT ''
    )
  ''');
  await db.execute('CREATE INDEX IF NOT EXISTS access_log_at ON byeoljari_new2.access_log (at)');
  mainDb = db;
  await trimAccessLog();
  Timer.periodic(const Duration(days: 1), (_) => trimAccessLog());
}

// ── 접속 기록

/// 접속 기록을 두는 날 수. 이보다 오래된 줄은 하루에 한 번 지운다.
const accessLogDays = 400;

Future<void> trimAccessLog() async {
  try {
    await mainDb?.execute("DELETE FROM byeoljari_new2.access_log WHERE at < now() - interval '$accessLogDays days'");
  } catch (e) {
    stderr.writeln('access log trim failed: $e');
  }
}

String _short(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// 접속 기록 한 줄. 기록에 실패해도 요청은 그대로 처리한다. 비밀번호는 절대 넣지 않는다.
/// action 예: login.ok · login.fail · logout · save.ok · save.denied · signup · user.status · user.admin ·
/// user.password(관리자가 다시 정함) · password.change · password.fail
Future<void> audit(HttpRequest? req, String action, {String login = '', String detail = ''}) async {
  final db = mainDb;
  if (db == null) return;
  try {
    await db.execute(
      Sql.named('INSERT INTO byeoljari_new2.access_log (login,ip,action,detail) VALUES (@login,@ip,@action,@detail)'),
      parameters: {
        'login': _short(login, 40),
        'ip': req == null ? '' : _short(clientIp(req), 60),
        'action': action,
        'detail': _short(detail, 300),
      },
    );
  } catch (e) {
    stderr.writeln('access log failed: $action: $e');
  }
}

/// 내 비밀번호 바꾸기 (지금 비밀번호를 알아야 한다). 바꾸면 다른 기기의 로그인은 끊는다.
Future<void> handleMyPassword(HttpRequest req, String me, String? token) async {
  final db = mainDb!;
  final res = req.response;
  final body = await readJson(req);
  final current = body['current'], next = body['password'];
  if (tooMany('pwchange|$me', 5, loginWindow)) {
    json(res, 429, {'error': '지금 비밀번호를 여러 번 틀렸어요. 10분 뒤에 다시 해 주세요.'});
    return;
  }
  if (next is! String || next.length < minPasswordLength || next.length > 64) {
    json(res, 400, {'error': '새 비밀번호는 $minPasswordLength자 이상으로 적어 주세요.'});
    return;
  }
  final rows = await db.execute(Sql.named('SELECT salt,hash FROM byeoljari_new2.app_user WHERE id=@id'), parameters: {'id': me});
  final row = rows.single.toColumnMap();
  if (current is! String || !_sameBytes(hashPassword(current, row['salt'] as String).$2, row['hash'] as String)) {
    noteAttempt('pwchange|$me');
    await audit(req, 'password.fail', login: me);
    json(res, 403, {'error': '지금 비밀번호가 맞지 않아요.'});
    return;
  }
  if (keyboardPassword(current) == keyboardPassword(next)) {
    json(res, 400, {'error': '지금 비밀번호와 다른 비밀번호를 적어 주세요.'});
    return;
  }
  final (salt, hash) = hashPassword(next);
  await db.execute(
    // own_password: 스스로 바꾼 비밀번호 (첫 관리자는 이 뒤로 서버를 다시 켜도 .env 값으로 덮어쓰지 않는다)
    Sql.named('UPDATE byeoljari_new2.app_user SET salt=@salt, hash=@hash, own_password=true WHERE id=@id'),
    parameters: {'id': me, 'salt': salt, 'hash': hash},
  );
  sessions.removeWhere((t, s) => s.member && s.login == me && t != token);
  await audit(req, 'password.change', login: me);
  json(res, 200, {'ok': true});
}

// ── 비밀번호

const _iterations = 120000;

(String salt, String hash) hashPassword(String password, [String? salt]) {
  final s = salt ?? base64UrlEncode(List.generate(16, (_) => random.nextInt(256)));
  return (s, base64UrlEncode(_pbkdf2(utf8.encode(keyboardPassword(password)), utf8.encode(s), _iterations)));
}

List<int> _pbkdf2(List<int> password, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, password);
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return out;
}

bool _sameBytes(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

Member _member(Map<String, dynamic> row) => (
      id: row['id'] as String,
      name: row['name'] as String,
      status: row['status'] as String,
      admin: row['admin'] as bool,
      classIds: [for (final c in (row['class_ids'] as List? ?? const [])) c as String],
      createdAt: row['created_at'] as DateTime,
    );

Future<Member?> findMember(String id) async {
  final db = mainDb;
  if (db == null) return null;
  final rows = await db.execute(
    Sql.named('SELECT id,name,status,admin,class_ids,created_at FROM byeoljari_new2.app_user WHERE id=@id'),
    parameters: {'id': id},
  );
  return rows.isEmpty ? null : _member(rows.single.toColumnMap());
}

Map<String, Object?> memberJson(Member m) => {
      'id': m.id,
      'name': m.name,
      'status': m.status,
      'admin': m.admin,
      'classIds': m.classIds,
      'createdAt': m.createdAt.toIso8601String(),
    };

/// 적은 아이디(앞뒤 빈칸 · 대소문자 무시)에 맞는 실제 아이디. 없으면 null.
Future<String?> memberIdOf(String typed) async {
  final db = mainDb;
  if (db == null) return null;
  final rows = await db.execute(
    Sql.named('SELECT id FROM byeoljari_new2.app_user WHERE lower(id)=lower(@id) ORDER BY (id=@id) DESC LIMIT 1'),
    parameters: {'id': typed.trim()},
  );
  return rows.isEmpty ? null : rows.single[0] as String;
}

/// 회원 로그인. 성공하면 null, 아니면 [상태코드, 안내].
Future<(int, String)?> checkMemberLogin(String id, Object? password, String screen) async {
  final db = mainDb;
  if (db == null || password is! String) return (401, '아이디와 비밀번호를 확인해 주세요.');
  final rows = await db.execute(
    Sql.named('SELECT salt,hash,status,admin FROM byeoljari_new2.app_user WHERE id=@id'),
    parameters: {'id': id},
  );
  if (rows.isEmpty) return (401, '아이디와 비밀번호를 확인해 주세요.');
  final row = rows.single.toColumnMap();
  final (_, hash) = hashPassword(password, row['salt'] as String);
  if (!_sameBytes(hash, row['hash'] as String)) return (401, '아이디와 비밀번호를 확인해 주세요.');
  if (row['status'] == 'pending') return (403, '가입 승인을 기다리고 있어요. 관리자가 승인하면 로그인할 수 있어요.');
  if (row['status'] == 'rejected') return (403, '가입이 승인되지 않았어요. 관리자에게 물어봐 주세요.');
  if (row['status'] == 'archived') return (403, '사용이 중지된 계정이에요. 관리자에게 물어봐 주세요.');
  if (screen == 'pc' && row['admin'] != true) return (403, '관리자 페이지 권한이 없는 계정이에요. 관리자에게 권한을 받아 주세요.');
  return null;
}

/// 가입 신청 (로그인 없이). 관리자가 승인해야 로그인된다.
Future<void> handleSignup(HttpRequest req) async {
  final db = mainDb;
  final res = req.response;
  if (db == null) {
    json(res, 404, {'error': '가입을 받지 않는 서버예요.'});
    return;
  }
  // 도배 막기: 한 주소에서 1시간에 5번까지, 기다리는 신청은 모두 100개까지.
  final ip = clientIp(req);
  if (tooMany('signup|$ip', 5, const Duration(hours: 1))) {
    json(res, 429, {'error': '가입 신청을 너무 많이 보냈어요. 1시간 뒤에 다시 해 주세요.'});
    return;
  }
  final pending = await db.execute("SELECT count(*) FROM byeoljari_new2.app_user WHERE status='pending'");
  if ((pending.single[0] as int) >= 100) {
    json(res, 429, {'error': '승인을 기다리는 신청이 너무 많아요. 관리자에게 알려 주세요.'});
    return;
  }
  final body = await readJson(req);
  final id = (body['id'] as String? ?? '').trim();
  final name = (body['name'] as String? ?? '').trim();
  final password = body['password'] as String? ?? '';
  final classIds = [for (final c in (body['classIds'] as List? ?? const [])) if (c is String && c.length <= 60) c];
  if (!_memberId.hasMatch(id)) {
    json(res, 400, {'error': '아이디는 영문 · 숫자 3~20자로 적어 주세요.'});
    return;
  }
  if (name.isEmpty || name.length > 20) {
    json(res, 400, {'error': '이름을 적어 주세요 (20자까지).'});
    return;
  }
  if (password.length < minPasswordLength || password.length > 64) {
    json(res, 400, {'error': '비밀번호는 $minPasswordLength자 이상으로 적어 주세요.'});
    return;
  }
  if (accounts.containsKey(id)) {
    json(res, 409, {'error': '이미 쓰고 있는 아이디예요.'});
    return;
  }
  noteAttempt('signup|$ip');
  await audit(req, 'signup', login: id, detail: name);
  final (salt, hash) = hashPassword(password);
  final added = await db.execute(
    Sql.named('''
      INSERT INTO byeoljari_new2.app_user (id,name,salt,hash,class_ids) VALUES (@id,@name,@salt,@hash,@classes::jsonb)
      ON CONFLICT DO NOTHING RETURNING id
    '''),
    parameters: {'id': id, 'name': name, 'salt': salt, 'hash': hash, 'classes': jsonEncode(classIds.take(20).toList())},
  );
  if (added.isEmpty) {
    json(res, 409, {'error': '이미 쓰고 있는 아이디예요.'});
    return;
  }
  json(res, 200, {'ok': true});
}

/// 가입 화면의 반 고르기 (로그인 없이): 운영 DB의 반 이름만.
Future<void> handleSignupClasses(HttpRequest req) async {
  final db = mainDb;
  if (db == null) {
    json(req.response, 200, {'classes': []});
    return;
  }
  final rows = await db.execute("SELECT state->'roster'->'classes' FROM byeoljari_new2.snapshot WHERE id=1");
  final list = rows.isEmpty ? null : rows.single[0];
  json(req.response, 200, {
    'classes': [
      if (list is List)
        for (final c in list)
          if (c is Map && c['example'] != true && c['archivedAt'] == null) {'id': c['id'], 'name': c['name']}
    ],
  });
}

/// 관리자 역할: 명단의 직종이 관리자(office)이거나 첫 관리자(admin).
Future<bool> isManager(String id) async {
  if (id == 'admin') return true;
  final rows = await mainDb!.execute("SELECT state->'roster'->'staff' FROM byeoljari_new2.snapshot WHERE id=1");
  final staff = rows.isEmpty ? null : rows.single[0];
  if (staff is! List) return false;
  return staff.any((s) => s is Map && s['id'] == id && s['role'] == 'office');
}

/// 관리자: 회원 목록 · 승인 · 거절 · 관리자 페이지 권한. 요청할 때마다 관리자인지 DB에서 다시 본다.
Future<void> handleUsers(HttpRequest req, String me) async {
  final db = mainDb!;
  final res = req.response;
  final self = await findMember(me);
  if (self == null || !self.admin || self.status != 'approved') {
    json(res, 403, {'error': '관리자만 할 수 있어요.'});
    return;
  }
  if (req.method == 'GET') {
    final rows = await db.execute(
      'SELECT id,name,status,admin,class_ids,created_at FROM byeoljari_new2.app_user ORDER BY created_at',
    );
    json(res, 200, {
      'users': [for (final r in rows) memberJson(_member(r.toColumnMap()))],
    });
    return;
  }
  if (req.method != 'POST') {
    json(res, 404, {'error': '요청을 찾을 수 없어요.'});
    return;
  }
  final body = await readJson(req);
  final id = body['id'];
  final target = id is String ? await findMember(id) : null;
  if (target == null) {
    json(res, 404, {'error': '그런 계정이 없어요.'});
    return;
  }
  // 비밀번호 다시 정하기 · 관리자 페이지 권한은 관리자 역할(직종 관리자 · admin)만. 첫 관리자(admin) 계정은 누구도 바꾸지 못한다.
  final newPassword = body['password'];
  if (newPassword != null || body['admin'] is bool) {
    if (!await isManager(me)) {
      json(res, 403, {'error': '관리자 역할인 선생님만 할 수 있어요.'});
      return;
    }
  }
  if (target.id == 'admin' && me != 'admin') {
    json(res, 403, {'error': '첫 관리자 계정은 바꿀 수 없어요.'});
    return;
  }
  if (newPassword != null) {
    if (newPassword is! String || newPassword.length < minPasswordLength || newPassword.length > 64) {
      json(res, 400, {'error': '비밀번호는 $minPasswordLength자 이상으로 적어 주세요.'});
      return;
    }
    if (target.id == 'admin') {
      json(res, 400, {'error': '첫 관리자 비밀번호는 서버 설정(.env)에서 바꿔요.'});
      return;
    }
    final (salt, hash) = hashPassword(newPassword);
    await db.execute(
      Sql.named('UPDATE byeoljari_new2.app_user SET salt=@salt, hash=@hash WHERE id=@id'),
      parameters: {'id': target.id, 'salt': salt, 'hash': hash},
    );
    // 그 계정으로 로그인해 있던 기기는 모두 끊는다
    sessions.removeWhere((_, s) => s.member && s.login == target.id);
    await audit(req, 'user.password', login: me, detail: target.id);
  }
  final status = body['status'];
  final adminFlag = body['admin'];
  if (target.id == me && (adminFlag == false || (status != null && status != 'approved'))) {
    json(res, 400, {'error': '내 계정의 관리자 권한은 끌 수 없어요.'});
    return;
  }
  if (status != null && !const {'approved', 'rejected', 'pending', 'archived'}.contains(status)) {
    json(res, 400, {'error': '상태를 확인해 주세요.'});
    return;
  }
  // 아카이브로 보내기 · 되돌리기: 관리자 역할(직종 관리자 · admin)만. 관리자 역할인 계정은 admin 만.
  if (status != null && status != target.status && (status == 'archived' || target.status == 'archived')) {
    if (!await isManager(me)) {
      json(res, 403, {'error': '관리자 역할인 선생님만 할 수 있어요.'});
      return;
    }
    if (me != 'admin' && await isManager(target.id)) {
      json(res, 403, {'error': '관리자 역할인 계정은 첫 관리자(admin)만 아카이브할 수 있어요.'});
      return;
    }
    // 그 계정으로 로그인해 있던 기기는 모두 끊는다
    if (status == 'archived') sessions.removeWhere((_, s) => s.member && s.login == target.id);
  }
  await db.execute(
    Sql.named('''
      UPDATE byeoljari_new2.app_user SET
        status = COALESCE(@status::text, status),
        admin = COALESCE(@admin::boolean, admin),
        decided_at = CASE WHEN @status::text IS NULL THEN decided_at ELSE now() END,
        decided_by = CASE WHEN @status::text IS NULL THEN decided_by ELSE @me END
      WHERE id=@id
    '''),
    parameters: {
      'id': target.id,
      'status': status as String?,
      'admin': adminFlag is bool ? adminFlag : null,
      'me': me,
    },
  );
  if (status != null) await audit(req, 'user.status', login: me, detail: '${target.id} → $status');
  if (adminFlag is bool) await audit(req, 'user.admin', login: me, detail: '${target.id} → ${adminFlag ? '켬' : '끔'}');
  json(res, 200, {'user': memberJson((await findMember(target.id))!)});
}

// ── 한글 비밀번호: 브라우저는 비밀번호 칸에서 한글 입력(IME)을 막는다.
// "가나1234"를 치면 영문 자판 그대로 "rksk1234"가 들어오므로, 한글은 두벌식 자판 글쇠로 바꿔서 비교 · 저장한다.
const _cho = ['r', 'R', 's', 'e', 'E', 'f', 'a', 'q', 'Q', 't', 'T', 'd', 'w', 'W', 'c', 'z', 'x', 'v', 'g'];
const _jung = ['k', 'o', 'i', 'O', 'j', 'p', 'u', 'P', 'h', 'hk', 'ho', 'hl', 'y', 'n', 'nj', 'np', 'nl', 'b', 'm', 'ml', 'l'];
const _jong = ['', 'r', 'R', 'rt', 's', 'sw', 'sg', 'e', 'f', 'fr', 'fa', 'fq', 'ft', 'fx', 'fv', 'fg', 'a', 'q', 'qt', 't', 'T', 'd', 'w', 'c', 'z', 'x', 'v', 'g'];
// 한글 낱자 (ㄱ U+3131 ~ ㅣ U+3163)
const _jamo = ['r', 'R', 'rt', 's', 'sw', 'sg', 'e', 'E', 'f', 'fr', 'fa', 'fq', 'ft', 'fx', 'fv', 'fg', 'a', 'q', 'Q', 'qt', 't', 'T', 'd', 'w',
  'W', 'c', 'z', 'x', 'v', 'g', 'k', 'o', 'i', 'O', 'j', 'p', 'u', 'P', 'h', 'hk', 'ho', 'hl', 'y', 'n', 'nj', 'np', 'nl', 'b', 'm', 'ml', 'l'];

String keyboardPassword(String password) {
  final out = StringBuffer();
  for (final r in password.runes) {
    if (r >= 0xAC00 && r <= 0xD7A3) {
      final i = r - 0xAC00;
      out..write(_cho[i ~/ 588])..write(_jung[(i % 588) ~/ 28])..write(_jong[i % 28]);
    } else if (r >= 0x3131 && r <= 0x3163) {
      out.write(_jamo[r - 0x3131]);
    } else {
      out.writeCharCode(r);
    }
  }
  return out.toString();
}

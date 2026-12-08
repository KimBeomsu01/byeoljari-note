// 회원가입: 이름 · 아이디 · 비밀번호 · (담당 반, 안 골라도 됨).
// 가입하면 "승인 대기". 관리자가 관리자 페이지에서 승인하면 로그인할 수 있다. 담당 반은 나중에 관리자 페이지에서도 정한다.
import 'package:flutter/material.dart';

import 'core/ds.dart';
import 'core/theme.dart';

typedef SignupClass = ({String id, String name});

class SignupPage extends StatefulWidget {
  const SignupPage({super.key, required this.loadClasses, required this.submit});

  final Future<List<SignupClass>> Function() loadClasses;

  /// 보내고 성공하면 null, 아니면 안내 글.
  final Future<String?> Function(Map<String, Object?> body) submit;

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  final Set<String> _classes = {};
  List<SignupClass>? _all;
  String? _error;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    widget.loadClasses().then((v) {
      if (mounted) setState(() => _all = v);
    }).catchError((Object _) {
      if (mounted) setState(() => _all = const []);
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _id, _pw, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final name = _name.text.trim(), id = _id.text.trim();
    String? problem;
    if (name.isEmpty) {
      problem = '이름을 적어 주세요';
    } else if (!RegExp(r'^[A-Za-z0-9_.-]{3,20}$').hasMatch(id)) {
      problem = '아이디는 영문 · 숫자 3~20자로 적어 주세요';
    } else if (_pw.text.length < 8) {
      problem = '비밀번호는 8자 이상으로 적어 주세요';
    } else if (_pw.text != _pw2.text) {
      problem = '비밀번호 확인이 달라요';
    }
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.submit({'name': name, 'id': id, 'password': _pw.text, 'classIds': _classes.toList()});
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _done = error == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration field(String label, IconData icon) =>
        InputDecoration(labelText: label, prefixIcon: Icon(icon, size: 20, color: Ds.gray500), floatingLabelBehavior: FloatingLabelBehavior.never);
    return Scaffold(
      backgroundColor: Ds.bg,
      appBar: AppBar(title: const Text('회원가입')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: DsCard(
                shadow: Ds.shadowCard,
                child: _done
                    ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Icon(Icons.mark_email_read_rounded, size: 48, color: Ds.violet500),
                        const SizedBox(height: 12),
                        const Text('가입 신청을 보냈어요',
                            key: Key('signup-done'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: T.title, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        const Text('관리자가 승인하면 로그인할 수 있어요.',
                            textAlign: TextAlign.center, style: TextStyle(fontSize: T.body, color: Ds.gray600)),
                        const SizedBox(height: 20),
                        DsButton('로그인으로 돌아가기', height: 52, expand: true, onPressed: () => Navigator.of(context).pop()),
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('선생님 가입', style: TextStyle(fontSize: T.title, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        const Text('가입하면 관리자가 확인하고 승인해요.', style: TextStyle(fontSize: T.caption, color: Ds.gray500)),
                        const SizedBox(height: 20),
                        TextField(key: const Key('su-name'), controller: _name, decoration: field('이름', Icons.badge_outlined)),
                        const SizedBox(height: 10),
                        TextField(key: const Key('su-id'), controller: _id, decoration: field('아이디 (영문 · 숫자)', Icons.person_outline_rounded)),
                        const SizedBox(height: 10),
                        TextField(
                            key: const Key('su-pw'), controller: _pw, obscureText: true, decoration: field('비밀번호 (8자 이상)', Icons.lock_outline_rounded)),
                        const SizedBox(height: 10),
                        TextField(
                            key: const Key('su-pw2'), controller: _pw2, obscureText: true, decoration: field('비밀번호 확인', Icons.lock_outline_rounded)),
                        const SizedBox(height: 18),
                        const Text('담당 반 (안 골라도 돼요 · 나중에 관리자 페이지에서 정해요)',
                            style: TextStyle(fontSize: T.label, fontWeight: FontWeight.w700, color: Ds.gray800)),
                        const SizedBox(height: 8),
                        if (_all == null)
                          const Text('반 목록을 불러오는 중…', style: TextStyle(fontSize: T.caption, color: Ds.gray500))
                        else if (_all!.isEmpty)
                          const Text('아직 만들어진 반이 없어요.', style: TextStyle(fontSize: T.caption, color: Ds.gray500))
                        else
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final c in _all!)
                              IntrinsicWidth(
                                child: DsChip(
                                  label: c.name,
                                  selected: _classes.contains(c.id),
                                  onTap: () => setState(() => _classes.contains(c.id) ? _classes.remove(c.id) : _classes.add(c.id)),
                                ),
                              ),
                          ]),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!, style: const TextStyle(fontSize: T.label, fontWeight: FontWeight.w600, color: Ds.red500)),
                        ],
                        const SizedBox(height: 20),
                        DsButton(_busy ? '보내는 중…' : '가입 신청',
                            key: const Key('su-send'), height: 52, expand: true, onPressed: _busy ? null : _send),
                      ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

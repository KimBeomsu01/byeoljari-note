// 비밀번호 바꾸기 창. 프로필(내 비밀번호: 지금 비밀번호를 물음)과 관리자 페이지(선생님 비밀번호 다시 정하기)가 같이 쓴다.
import 'package:flutter/material.dart';

import 'theme.dart';

/// 서버 규칙(backend/server.dart minPasswordLength)과 같은 값.
const passwordMinLength = 8;

/// [submit]이 null 을 돌려주면 성공(창을 닫고 true), 글을 돌려주면 그 글을 빨갛게 보여 준다.
Future<bool> showPasswordDialog(
  BuildContext context, {
  required String title,
  required String note,
  required bool askCurrent,
  required Future<String?> Function(String current, String next) submit,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(title: title, note: note, askCurrent: askCurrent, submit: submit),
    ) ??
    false;

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.title, required this.note, required this.askCurrent, required this.submit});
  final String title;
  final String note;
  final bool askCurrent;
  final Future<String?> Function(String current, String next) submit;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _next2 = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _next2.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    String? problem;
    if (widget.askCurrent && _current.text.isEmpty) {
      problem = '지금 비밀번호를 적어 주세요.';
    } else if (_next.text.length < passwordMinLength) {
      problem = '새 비밀번호는 $passwordMinLength자 이상으로 적어 주세요.';
    } else if (_next.text != _next2.text) {
      problem = '새 비밀번호 두 칸이 서로 달라요.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? failed;
    try {
      failed = await widget.submit(_current.text, _next.text);
    } catch (_) {
      failed = '바꾸지 못했어요. 다시 해 주세요.';
    }
    if (!mounted) return;
    if (failed == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = failed;
      });
    }
  }

  Widget _field(String key, TextEditingController c, String label, {bool last = false}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          key: Key(key),
          controller: c,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onSubmitted: last ? (_) => _go() : null,
          decoration: InputDecoration(
            hintText: label,
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
            filled: true,
            fillColor: Ds.gray50,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Ds.gray200)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Ds.gray200)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(widget.note, style: const TextStyle(fontSize: T.label, height: 1.5, color: Ds.gray600)),
              if (widget.askCurrent) _field('pw-current', _current, '지금 비밀번호'),
              _field('pw-next', _next, '새 비밀번호 ($passwordMinLength자 이상)'),
              _field('pw-next2', _next2, '새 비밀번호 한 번 더', last: true),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, key: const Key('pw-error'), style: const TextStyle(fontSize: T.label, fontWeight: FontWeight.w600, color: Ds.red500)),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(key: const Key('pw-submit'), onPressed: _busy ? null : _go, child: const Text('바꾸기')),
        ],
      );
}

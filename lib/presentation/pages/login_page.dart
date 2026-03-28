import 'package:flutter/material.dart';

/// Valor de cookie sintético quando não há fluxo real com o proxyapp.
const String kFakeProxySessionCookie = 'CHAT_MINIMO_FAKE=1; Path=/';

/// Formulário de entrada: grava utilizador e URL localmente (sem POST remoto de login).
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.defaultBaseUrl,
    required this.onSuccess,
  });

  final String defaultBaseUrl;

  final Future<void> Function(String cookieHeader, String usuario, String apiBaseUrl)
      onSuccess;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _baseCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _baseCtrl.text = widget.defaultBaseUrl;
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    _userCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final base = _baseCtrl.text.trim();
    final u = _userCtrl.text.trim();
    if (base.isEmpty || u.isEmpty) {
      setState(() => _error = 'Preencha URL do proxy e usuário.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.onSuccess(kFakeProxySessionCookie, u, base);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _baseCtrl,
              decoration: const InputDecoration(
                labelText: 'URL base do proxyapp',
              ),
              keyboardType: TextInputType.url,
              autocorrect: false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _userCtrl,
              decoration: const InputDecoration(
                labelText: 'Usuário (idCorreios)',
              ),
              textInputAction: TextInputAction.done,
              autocorrect: false,
              onSubmitted: (_) {
                if (!_loading) {
                  _submit();
                }
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Entrar'),
            ),
          ],
        ),
      ),
    );
  }
}

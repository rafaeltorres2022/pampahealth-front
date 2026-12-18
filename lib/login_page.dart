import 'package:flutter/material.dart';
import 'auth.dart';
import 'widgets.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _user = TextEditingController();
  final _senha = TextEditingController();
  bool _enviando = false, _ver = false;
  String? _erro;

  @override
  void dispose() {
    _user.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_enviando) return;
    if (_user.text.trim().isEmpty || _senha.text.isEmpty) {
      setState(() => _erro = 'Informe e-mail e senha.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await Auth.entrar(_user.text, _senha.text); // sucesso: o AuthGate troca a tela
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = e.message);
    } catch (_) {
      if (mounted) setState(() => _erro = 'Erro inesperado. Tente novamente.');
    }
    if (mounted) setState(() => _enviando = false);
  }

  InputDecoration _dec(String label, {Widget? suffix}) => InputDecoration(
        labelText: label,
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Box(
                  padding: const EdgeInsets.all(28),
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Center(
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: teal, borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.eco_outlined, color: Colors.white, size: 28),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text('VigiaPampa',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ink)),
                      const SizedBox(height: 4),
                      const Text('Entre para acessar o monitoramento de zoonoses',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted)),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _user,
                        enabled: !_enviando,
                        autofocus: true,
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: _dec('E-mail'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _senha,
                        enabled: !_enviando,
                        obscureText: !_ver,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _entrar(),
                        decoration: _dec(
                          'Senha',
                          suffix: IconButton(
                            tooltip: _ver ? 'Ocultar senha' : 'Mostrar senha',
                            icon: Icon(_ver ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                            onPressed: () => setState(() => _ver = !_ver),
                          ),
                        ),
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 12),
                        Text(_erro!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: red)),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: teal, padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: _enviando ? null : _entrar,
                        child: _enviando
                            ? const SizedBox(
                                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Entrar'),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

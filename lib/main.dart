import 'package:flutter/material.dart';
import 'auth.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'widgets.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Ao perder a sessão (logout ou token expirado), fecha telas abertas por cima da Home.
  Auth.status.addListener(() {
    if (Auth.status.value == AuthStatus.anonimo) {
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
  });
  Auth.restaurar();
  runApp(const VigiaPampaApp());
}

class VigiaPampaApp extends StatelessWidget {
  const VigiaPampaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'VigiaPampa',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: teal,
          scaffoldBackgroundColor: bg,
          fontFamily: 'Roboto',
        ),
        home: const AuthGate(),
      );
}

/// Mostra o login ou a Home conforme a sessão.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AuthStatus>(
        valueListenable: Auth.status,
        builder: (_, s, __) => switch (s) {
          AuthStatus.verificando => const Scaffold(body: Center(child: CircularProgressIndicator())),
          AuthStatus.anonimo => const LoginPage(),
          AuthStatus.autenticado => const HomePage(),
        },
      );
}

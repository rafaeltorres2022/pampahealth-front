import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart' show apiBase;

enum AuthStatus { verificando, anonimo, autenticado }

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

/// Sessão do usuário. O login (e-mail e senha) é feito na API, que valida no
/// Supabase Auth. O token de acesso dura cerca de 1 hora e é renovado sozinho com
/// o refresh token. Ambos ficam no navegador (shared_preferences -> localStorage).
class Auth {
  static const _kToken = 'vp_token', _kRefresh = 'vp_refresh', _kUsuario = 'vp_usuario';
  static const _timeout = Duration(seconds: 20);
  static const _jsonHeaders = {'Content-Type': 'application/json', 'Accept': 'application/json'};

  static final ValueNotifier<AuthStatus> status = ValueNotifier(AuthStatus.verificando);
  static String? token, refreshToken, usuario;

  static Map<String, String> get headers => {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static dynamic _json(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _guardar(Map j, {String? fallbackUsuario}) async {
    token = '${j['token']}';
    refreshToken = '${j['refresh_token']}';
    usuario = '${j['usuario'] ?? fallbackUsuario ?? usuario ?? ''}';
    final p = await SharedPreferences.getInstance();
    await p.setString(_kToken, token!);
    await p.setString(_kRefresh, refreshToken!);
    await p.setString(_kUsuario, usuario!);
  }

  /// Chamado ao abrir o app: recupera a sessão salva e confirma que ainda vale.
  static Future<void> restaurar() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString(_kToken);
    refreshToken = p.getString(_kRefresh);
    usuario = p.getString(_kUsuario);
    if (token == null) {
      status.value = AuthStatus.anonimo;
      return;
    }
    try {
      final r = await http.get(Uri.parse('$apiBase/auth/me/'), headers: headers).timeout(_timeout);
      if (r.statusCode == 401 || r.statusCode == 403) {
        // token de acesso vencido (dura ~1 h): tenta renovar antes de pedir login
        if (!await renovar()) {
          await _limpar();
          return;
        }
      }
    } catch (_) {
      // sem rede/servidor fora do ar: mantém a sessão; as telas mostram o erro e dá para tentar de novo
    }
    status.value = AuthStatus.autenticado;
  }

  static Future<void> entrar(String email, String senha) async {
    final http.Response r;
    try {
      r = await http
          .post(Uri.parse('$apiBase/auth/login/'),
              headers: _jsonHeaders, body: jsonEncode({'email': email.trim(), 'password': senha}))
          .timeout(_timeout);
    } catch (_) {
      throw AuthException('Não foi possível conectar ao servidor. Tente novamente.');
    }
    final j = _json(r);
    if (r.statusCode == 200 && j is Map && j['token'] != null) {
      await _guardar(j, fallbackUsuario: email.trim());
      status.value = AuthStatus.autenticado;
      return;
    }
    final detalhe = j is Map && j['detail'] is String ? j['detail'] as String : null;
    if (r.statusCode == 429) throw AuthException('Muitas tentativas. Aguarde um minuto e tente de novo.');
    if (r.statusCode == 400) throw AuthException('Informe um e-mail válido e a senha.');
    if (r.statusCode == 401) throw AuthException(detalhe ?? 'E-mail ou senha inválidos.');
    if (r.statusCode == 403) throw AuthException(detalhe ?? 'Este usuário não tem permissão de acesso.');
    if (r.statusCode == 503) throw AuthException('Serviço de autenticação indisponível. Tente novamente em instantes.');
    throw AuthException('Falha no login (HTTP ${r.statusCode}).');
  }

  static Future<bool>? _renovando;

  /// Renova o token de acesso. Devolve true se renovou e false se a sessão acabou
  /// (refresh token recusado). Lança exceção se o servidor estiver inacessível, para
  /// não desconectar o usuário por uma falha temporária. Chamadas simultâneas
  /// compartilham a mesma renovação (o refresh token só pode ser usado uma vez).
  static Future<bool> renovar() => _renovando ??= _renovar().whenComplete(() => _renovando = null);

  static Future<bool> _renovar() async {
    final rt = refreshToken;
    if (rt == null) return false;
    final http.Response r;
    try {
      r = await http
          .post(Uri.parse('$apiBase/auth/refresh/'), headers: _jsonHeaders, body: jsonEncode({'refresh_token': rt}))
          .timeout(_timeout);
    } catch (_) {
      throw Exception('Não foi possível renovar a sessão (servidor inacessível).');
    }
    final j = _json(r);
    if (r.statusCode == 200 && j is Map && j['token'] != null) {
      await _guardar(j);
      return true;
    }
    if (r.statusCode == 400 || r.statusCode == 401 || r.statusCode == 403) return false;
    throw Exception('Não foi possível renovar a sessão (HTTP ${r.statusCode}).');
  }

  static Future<void> sair() async {
    if (token != null) {
      try {
        await http.post(Uri.parse('$apiBase/auth/logout/'), headers: headers).timeout(_timeout);
      } catch (_) {} // mesmo sem rede, a sessão local é encerrada
    }
    await _limpar();
  }

  /// A sessão acabou (refresh recusado): volta para o login.
  static Future<void> sessaoExpirou() => _limpar();

  static Future<void> _limpar() async {
    token = null;
    refreshToken = null;
    usuario = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_kToken);
    await p.remove(_kRefresh);
    await p.remove(_kUsuario);
    status.value = AuthStatus.anonimo;
  }
}

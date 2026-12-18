import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth.dart';

/// Altere com: flutter run --dart-define=API_BASE=https://SEUUSUARIO.pythonanywhere.com/api/v1
const apiBase =
    String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8000/api/v1');

// ---------- helpers ----------
int _i(dynamic v) => v is num ? v.round() : int.tryParse('${v ?? ''}') ?? 0;
double? _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
dynamic _pick(Map m, List<String> ks) {
  for (final k in ks) {
    if (m[k] != null) return m[k];
  }
  return null;
}

int? _n(Map m, List<String> ks) {
  final v = _pick(m, ks);
  return v == null ? null : _i(v);
}

List _list(dynamic j) {
  if (j is List) return j;
  if (j is Map) {
    for (final v in j.values) {
      if (v is List) return v;
    }
  }
  return const [];
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
String _2(int n) => n.toString().padLeft(2, '0');

/// Normaliza texto (sem acento, minúsculo). "não informado"/null viram ''.
String norm(String? s) {
  if (s == null) return '';
  const a = 'áàâãäéèêëíìîïóòôõöúùûüçñ', b = 'aaaaaeeeeiiiiooooouuuucn';
  var r = s.toLowerCase().trim();
  for (var i = 0; i < a.length; i++) {
    r = r.replaceAll(a[i], b[i]);
  }
  return r == 'nao informado' ? '' : r;
}

String? _s(dynamic v) => norm(v == null ? null : '$v').isEmpty ? null : '$v'.trim();

// ---------- filtros ----------
class Filtros {
  String? doenca, hospedeiro, pais, estado, cidade; // nomes (exibição)
  int? doencaId, hospedeiroId; // a API filtra zoonose/hospedeiro por ID
  DateTime? inicio, fim;

  Filtros copy() => Filtros()
    ..doenca = doenca
    ..doencaId = doencaId
    ..hospedeiro = hospedeiro
    ..hospedeiroId = hospedeiroId
    ..pais = pais
    ..estado = estado
    ..cidade = cidade
    ..inicio = inicio
    ..fim = fim;

  int get ativos => [doenca, hospedeiro, pais, estado, cidade].where((e) => e != null).length;

  /// Datas vazias = sem limite (envia um intervalo amplo).
  Map<String, String> toQuery() {
    final h = DateTime.now();
    return {
      if (doenca != null) 'doenca': '${doencaId ?? doenca}',
      if (hospedeiro != null) 'hospedeiro': '${hospedeiroId ?? hospedeiro}',
      if (pais != null) 'pais': pais!,
      if (estado != null) 'estado': estado!,
      if (cidade != null) 'cidade': cidade!,
      'data_inicio': _iso(inicio ?? DateTime(2000)),
      'data_fim': _iso(fim ?? DateTime(h.year, h.month, h.day)),
    };
  }
}

// ---------- listas de filtros ----------
class Opcao {
  final int? id;
  final String nome;
  Opcao(this.id, this.nome);
  factory Opcao.from(dynamic v) {
    if (v is Map) {
      final nome = _pick(v, ['nome', 'name']) ?? v['id'];
      return Opcao(v['id'] is num ? (v['id'] as num).toInt() : int.tryParse('${v['id']}'), '$nome');
    }
    return Opcao(null, '$v');
  }
}

bool _ok(Opcao e) => norm(e.nome).isNotEmpty;

class Catalogo {
  final List<Opcao> doencas, hospedeiros, paises;
  List<Opcao> estados, cidades;
  Catalogo(this.doencas, this.hospedeiros, this.paises, this.estados, this.cidades);
  factory Catalogo.vazio() => Catalogo([], [], [], [], []);

  int? idDe(List<Opcao> l, String? nome) {
    for (final o in l) {
      if (o.nome == nome) return o.id;
    }
    return null;
  }

  static Future<Catalogo> load() async {
    List<Opcao> o(dynamic j) => _list(j).map(Opcao.from).where(_ok).toList();
    final r = await Future.wait<dynamic>([
      Api._get('/doencas/', {}),
      Api._get('/hospedeiros/', {}),
      Api._get('/paises/', {}),
      Api.estados(null),
      Api.cidades(null, null),
    ]);
    return Catalogo(o(r[0]), o(r[1]), o(r[2]), r[3] as List<Opcao>, r[4] as List<Opcao>);
  }
}

// ---------- mapa ----------
class BolhaDoenca {
  final int id;
  final String nome;
  final int ocorrencias, humano, animal, mortes;
  BolhaDoenca(this.id, this.nome, this.ocorrencias, this.humano, this.animal, this.mortes);
  factory BolhaDoenca.from(Map m) => BolhaDoenca(
        _i(m['doenca_id']),
        '${m['doenca'] ?? ''}',
        _i(m['ocorrencias']),
        _i(m['ocorrencias_humano']),
        _i(m['ocorrencias_animal']),
        _i(m['mortes']),
      );
}

class Bolha {
  final int localId;
  final String? pais, estado, cidade, regiao;
  final double? lat, lng;
  final int ocorrencias, mortes;
  final List<BolhaDoenca> doencas;
  Bolha(this.localId, this.pais, this.estado, this.cidade, this.regiao, this.lat, this.lng,
      this.ocorrencias, this.mortes, this.doencas);

  String get nomeLocal => cidade ?? regiao ?? estado ?? pais ?? 'Local não informado';

  factory Bolha.from(Map m) {
    final occ = _i(m['ocorrencias']), mor = _i(m['mortes']);
    var ds = _list(m['doencas']).whereType<Map>().map(BolhaDoenca.from).toList();
    if (ds.isEmpty) ds = [BolhaDoenca(0, '', occ, _i(m['ocorrencias_humano']), _i(m['ocorrencias_animal']), mor)];
    return Bolha(_i(m['local_id']), _s(m['pais']), _s(m['estado']), _s(m['cidade']), _s(m['regiao']),
        _d(m['latitude']), _d(m['longitude']), occ, mor, ds);
  }
}

String chave(Bolha b, BolhaDoenca d) => '${b.localId}-${d.id}';

class Totais {
  final int ocorrencias, mortes;
  Totais(this.ocorrencias, this.mortes);
  factory Totais.from(dynamic j) {
    final t = j is Map && j['total'] is Map ? j['total'] as Map : <String, dynamic>{};
    return Totais(_i(t['ocorrencias']), _i(t['mortes']));
  }
}

// ---------- crescimento ----------
class Ponto {
  final String rotulo;
  final int ocorrencias, mortes;
  Ponto(this.rotulo, this.ocorrencias, this.mortes);
  factory Ponto.from(Map m, String gran) {
    var r = '${m['inicio'] ?? ''}';
    final d = DateTime.tryParse(r);
    if (d != null) r = gran == 'mes' ? '${_2(d.month)}/${d.year}' : '${_2(d.day)}/${_2(d.month)}';
    return Ponto(r, _i(m['ocorrencias']), _i(m['mortes']));
  }
}

class Crescimento {
  final int? occ, occAnt, mor, morAnt;
  final double? pctOcc, pctMor; // null = sem base de comparação
  final List<Ponto> serie;
  Crescimento(this.occ, this.occAnt, this.mor, this.morAnt, this.pctOcc, this.pctMor, this.serie);

  factory Crescimento.from(dynamic j, String gran) {
    final m = j is Map ? j : <String, dynamic>{};
    Map sub(dynamic v) => v is Map ? v : {};
    final t = sub(m['total']);
    final o = sub(t['ocorrencias']), mo = sub(t['mortes']);
    return Crescimento(
      _n(o, ['atual']),
      _n(o, ['anterior']),
      _n(mo, ['atual']),
      _n(mo, ['anterior']),
      _d(o['variacao_percentual']),
      _d(mo['variacao_percentual']),
      _list(m['serie_temporal']).whereType<Map>().map((e) => Ponto.from(e, gran)).toList(),
    );
  }
}

// ---------- fontes ----------
class LocalRef {
  final String? pais, estado, cidade;
  LocalRef(this.pais, this.estado, this.cidade);
}

class Fonte {
  final int id;
  final String titulo, resumo, link, origem;
  final List<int> doencas;
  final List<LocalRef> locais;
  Fonte(this.id, this.titulo, this.resumo, this.link, this.origem, this.doencas, this.locais);

  factory Fonte.from(Map m) {
    final ds = _list(m['doencas']).whereType<Map>().toList();
    final nomes = ds.map((e) => '${e['doenca'] ?? ''}').where((e) => e.isNotEmpty).join(', ');
    final d = DateTime.tryParse('${m['data_publicacao'] ?? ''}');
    final data = d == null ? '' : '${_2(d.day)}/${_2(d.month)}/${d.year}';
    return Fonte(
      _i(m['fonte_id']),
      '${m['titulo'] ?? ''}',
      '${m['resumo'] ?? ''}',
      '${m['url'] ?? ''}',
      [nomes, data].where((e) => e.isNotEmpty).join(' · '),
      ds.map((e) => _i(e['doenca_id'])).toList(),
      _list(m['locais'])
          .whereType<Map>()
          .map((e) => LocalRef(_s(e['pais']), _s(e['estado']), _s(e['cidade'])))
          .toList(),
    );
  }

  /// A fonte contribui para esta bolha (local + doença)?
  bool contribui(Bolha b, BolhaDoenca d) {
    final okLocal = locais.any((l) =>
        norm(l.pais) == norm(b.pais) && norm(l.estado) == norm(b.estado) && norm(l.cidade) == norm(b.cidade));
    if (!okLocal) return false;
    return doencas.isEmpty || d.id == 0 || doencas.contains(d.id);
  }
}

// ---------- cliente ----------
class Api {
  static Future<dynamic> _get(String path, Map<String, String> q) async {
    final uri = Uri.parse('$apiBase$path').replace(queryParameters: q.isEmpty ? null : q);
    final usado = Auth.token;
    var r = await http.get(uri, headers: Auth.headers);
    if (r.statusCode == 401 && usado != null) {
      // token de acesso vencido (~1 h): renova e repete uma vez. Se outra chamada já
      // renovou (o token mudou), só repete.
      final renovou = Auth.token != usado || await Auth.renovar();
      if (!renovou) {
        Auth.sessaoExpirou(); // refresh recusado: o AuthGate volta ao login
        throw Exception('Sessão expirada. Faça login novamente.');
      }
      r = await http.get(uri, headers: Auth.headers);
    }
    if (r.statusCode == 401) {
      Auth.sessaoExpirou();
      throw Exception('Sessão expirada. Faça login novamente.');
    }
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        final b = jsonDecode(utf8.decode(r.bodyBytes));
        if (b is Map) {
          msg += ': ${b['detail'] ?? b.values.map((v) => v is List ? v.join(' ') : '$v').join(' | ')}';
        }
      } catch (_) {}
      throw Exception('$msg ($path)');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  static Future<List<Opcao>> estados(String? pais) async =>
      _list(await _get('/estados/', {if (pais != null) 'pais': pais})).map(Opcao.from).where(_ok).toList();

  static Future<List<Opcao>> cidades(String? pais, String? estado) async => _list(await _get('/cidades/', {
        if (pais != null) 'pais': pais,
        if (estado != null) 'estado': estado,
      })).map(Opcao.from).where(_ok).toList();

  static Future<List<Bolha>> mapa(Filtros f) async =>
      _list((await _get('/mapa/', f.toQuery()))['locais']).whereType<Map>().map(Bolha.from).toList();

  static Future<Totais> totais(Filtros f) async => Totais.from(await _get('/estatisticas/doencas/', f.toQuery()));

  static Future<Crescimento> crescimento(Filtros f, String granularidade) async => Crescimento.from(
      await _get('/estatisticas/crescimento/', {...f.toQuery(), 'granularidade': granularidade}), granularidade);

  static Future<List<Fonte>> fontes(Filtros f, {int? doencaId, String idioma = 'pt'}) async {
    final q = {...f.toQuery(), 'idioma': idioma, 'pagina': '1', 'limite': '50'};
    dynamic j;
    if (doencaId != null) {
      q.remove('doenca'); // o ID da rota substitui o parâmetro
      j = await _get('/doencas/$doencaId/fontes/', q);
    } else {
      j = await _get('/fontes/', q);
    }
    return _list(j is Map ? j['resultados'] : j).whereType<Map>().map(Fonte.from).toList();
  }
}

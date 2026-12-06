import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/services.dart' show rootBundle;

/// Polígono geográfico; os pontos são Offset(longitude, latitude).
class GeoPoly {
  final String nome, pais;
  final List<List<Offset>> aneis;
  GeoPoly(this.nome, this.pais, this.aneis);
}

class GeoData {
  final List<GeoPoly> pampa, paises, divisoes;
  final bool embutido;
  late final double minLon, maxLon, minLat, maxLat;

  /// Os limites vêm da área do Pampa (ou dos países), com 2% de folga,
  /// a menos que [limites] = [minLon, maxLon, minLat, maxLat] seja informado.
  GeoData(this.pampa, this.paises, this.divisoes, {this.embutido = false, List<double>? limites}) {
    var a = double.infinity, b = -double.infinity, c = double.infinity, d = -double.infinity;
    if (limites == null) {
      for (final p in (pampa.isNotEmpty ? pampa : paises)) {
        for (final r in p.aneis) {
          for (final o in r) {
            a = min(a, o.dx);
            b = max(b, o.dx);
            c = min(c, o.dy);
            d = max(d, o.dy);
          }
        }
      }
    } else {
      a = limites[0];
      b = limites[1];
      c = limites[2];
      d = limites[3];
    }
    final px = limites == null ? (b - a) * .02 : 0.0, py = limites == null ? (d - c) * .02 : 0.0;
    minLon = a - px;
    maxLon = b + px;
    minLat = c - py;
    maxLat = d + py;
  }

  double get aspect => (maxLon - minLon) * cos((minLat + maxLat) / 2 * pi / 180) / (maxLat - minLat);

  Offset proj(double lon, double lat, Size s) => Offset(
        (lon - minLon) / (maxLon - minLon) * s.width,
        (maxLat - lat) / (maxLat - minLat) * s.height,
      );

  bool contem(double lon, double lat) => lon >= minLon && lon <= maxLon && lat >= minLat && lat <= maxLat;

  /// Contornos APROXIMADOS usados enquanto não houver arquivos em assets/geo/.
  factory GeoData.embutido() {
    GeoPoly p(String pais, List<List<double>> pts) =>
        GeoPoly(pais, pais, [for (final e in [pts]) [for (final c in e) Offset(c[0], c[1])]]);
    return GeoData(
      [],
      [
        p('BRA', [
          [-57.6, -30.2], [-57.0, -29.7], [-55.5, -29.2], [-53.5, -29.3], [-51.0, -29.8], [-50.2, -29.9],
          [-50.9, -31.0], [-51.8, -32.2], [-52.7, -33.3], [-53.4, -33.7], [-53.4, -33.0], [-53.9, -31.9],
          [-55.0, -31.0], [-56.0, -30.1],
        ]),
        p('URY', [
          [-57.6, -30.2], [-56.0, -30.1], [-55.0, -31.0], [-53.9, -31.9], [-53.4, -33.0], [-53.4, -33.7],
          [-54.2, -34.7], [-55.0, -34.9], [-56.0, -34.9], [-57.0, -34.4], [-58.4, -33.9], [-58.2, -33.0],
          [-58.0, -32.2], [-58.1, -31.5],
        ]),
        p('ARG', [
          [-57.6, -30.2], [-58.1, -31.5], [-58.0, -32.2], [-58.2, -33.0], [-58.4, -33.9], [-57.5, -34.6],
          [-57.0, -35.3], [-56.7, -36.4], [-57.5, -37.3], [-57.6, -38.1], [-59.0, -38.8], [-61.5, -38.9],
          [-62.3, -38.8], [-63.5, -38.2], [-63.5, -35.0], [-63.0, -33.0], [-62.0, -31.0], [-60.5, -30.4],
          [-59.5, -30.1], [-58.5, -30.0],
        ]),
      ],
      [],
      embutido: true,
      limites: [-65.0, -49.0, -41.0, -28.5],
    );
  }
}

List<GeoPoly> _parse(String txt) {
  final j = jsonDecode(txt);
  if (j is! Map) return [];
  final feats = j['type'] == 'FeatureCollection' ? (j['features'] as List) : (j['type'] == 'Feature' ? [j] : []);
  final out = <GeoPoly>[];
  for (final f in feats) {
    final g = f['geometry'];
    if (g is! Map) continue;
    final props = f['properties'] is Map ? f['properties'] as Map : {};
    final polys = g['type'] == 'Polygon' ? [g['coordinates']] : (g['type'] == 'MultiPolygon' ? g['coordinates'] as List : []);
    final aneis = <List<Offset>>[];
    for (final poly in polys) {
      for (final ring in poly as List) {
        aneis.add([for (final c in ring as List) Offset((c[0] as num).toDouble(), (c[1] as num).toDouble())]);
      }
    }
    out.add(GeoPoly('${props['nome'] ?? props['shapeName'] ?? ''}', '${props['pais'] ?? props['shapeGroup'] ?? ''}', aneis));
  }
  return out;
}

/// Carrega (uma vez) assets/geo/{pampa,paises,divisoes}.geojson.
/// Sem esses arquivos, usa os contornos aproximados embutidos.
class GeoStore {
  static Future<GeoData>? _f;
  static Future<GeoData> carregar() => _f ??= _load();

  static Future<GeoData> _load() async {
    Future<List<GeoPoly>> ler(String n) async {
      try {
        return _parse(await rootBundle.loadString('assets/geo/$n.geojson'));
      } catch (_) {
        return [];
      }
    }

    final r = await Future.wait([ler('pampa'), ler('paises'), ler('divisoes')]);
    if (r[0].isEmpty && r[1].isEmpty) return GeoData.embutido();
    return GeoData(r[0], r[1], r[2]);
  }
}

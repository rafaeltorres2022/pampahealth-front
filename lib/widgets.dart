import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'geo.dart';

const teal = Color(0xFF0F7F6B);
const red = Color(0xFFC0443A);
const ink = Color(0xFF16302B);
const muted = Color(0xFF6B7F7A);
const bg = Color(0xFFF0F5F4);

String two(int n) => n.toString().padLeft(2, '0');
String fmtData(DateTime? d) => d == null ? 'dd/mm/aaaa' : '${two(d.day)}/${two(d.month)}/${d.year}';
String fmtPct(double? v) =>
    v == null ? '—' : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')}%';

class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool destaque;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.destaque = false});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: padding,
        decoration: BoxDecoration(
          color: destaque ? const Color(0xFFF4FAF8) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: destaque ? teal : const Color(0xFFE2EBE8), width: destaque ? 2 : 1),
        ),
        child: child,
      );
}

class Kpi extends StatelessWidget {
  final String label, valor;
  final String? sub;
  final Color cor;
  const Kpi(this.label, this.valor, {super.key, this.sub, this.cor = ink});
  @override
  Widget build(BuildContext context) => Box(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 4),
          Text(valor, style: TextStyle(fontSize: 28, color: cor, fontWeight: FontWeight.w500)),
          if (sub != null) Text(sub!, style: const TextStyle(fontSize: 11, color: muted)),
        ]),
      );
}

InputDecoration _dec([String? hint]) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD5E0DD))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD5E0DD))),
    );

Widget _label(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
    );

class Drop extends StatelessWidget {
  final String label, hint;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  const Drop(this.label, this.value, this.items, this.onChanged, {super.key, this.hint = 'Todos'});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label(label),
        DropdownButtonFormField<String>(
          value: items.contains(value) ? value : null,
          isExpanded: true,
          decoration: _dec(),
          hint: Text(hint, style: const TextStyle(fontSize: 14)),
          items: [
            DropdownMenuItem<String>(value: null, child: Text(hint, style: const TextStyle(fontSize: 14))),
            ...items.map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)))),
          ],
          onChanged: onChanged,
        ),
      ]);
}

class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  const DateField(this.label, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label(label),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: value ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (d != null) onChanged(d);
          },
          child: InputDecorator(
            decoration: _dec().copyWith(
              prefixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: teal),
              suffixIcon: value == null ? null : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => onChanged(null)),
            ),
            child: Text(fmtData(value), style: TextStyle(fontSize: 14, color: value == null ? muted : ink)),
          ),
        ),
      ]);
}

// ================= MAPA DO PAMPA =================
Color corPais(String p) {
  final n = norm(p);
  if (n.contains('bra')) return const Color(0xFFCFE3BC);
  if (n.contains('ury') || n.contains('uru')) return const Color(0xFFF1DFB5);
  if (n.contains('arg')) return const Color(0xFFBBD5E8);
  return const Color(0xFFE4E9E7);
}

// Paleta por zoonose (cor estável pelo ID da doença; sem vermelho).
const paleta = <Color>[
  Color(0xFF0F7F6B), Color(0xFFD9822B), Color(0xFF7B5EA7), Color(0xFF2F6DB5),
  Color(0xFFB5457F), Color(0xFF7D8A1E), Color(0xFF8B5E3C), Color(0xFF4A6572),
];
Color corDoenca(int id) => paleta[(id - 1).abs() % paleta.length];

Path _caminho(GeoData g, List<GeoPoly> l, Size s) {
  final p = Path()..fillType = PathFillType.evenOdd;
  for (final poly in l) {
    for (final anel in poly.aneis) {
      for (var i = 0; i < anel.length; i++) {
        final o = g.proj(anel[i].dx, anel[i].dy, s);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
    }
  }
  return p;
}

/// Caminhos já projetados (recalculados só quando o tamanho muda, não a cada zoom).
class _Camadas {
  final GeoData g;
  final Size size;
  final Path? pampa;
  final List<(Path, Color)> paises;
  final Path divisoes;
  _Camadas(this.g, this.size, this.pampa, this.paises, this.divisoes);
  factory _Camadas.build(GeoData g, Size s) => _Camadas(
        g,
        s,
        g.pampa.isEmpty ? null : _caminho(g, g.pampa, s),
        [for (final p in g.paises) (_caminho(g, [p], s), corPais(p.pais))],
        _caminho(g, g.divisoes, s),
      );
}

class _MapaPainter extends CustomPainter {
  final _Camadas c;
  final double escala;
  final Offset pan;
  _MapaPainter(this.c, this.escala, this.pan);

  @override
  void paint(Canvas canvas, Size size) {
    const tinta = Color(0xFF4F625D);
    canvas.save();
    canvas.translate(pan.dx, pan.dy);
    canvas.scale(escala);
    canvas.save();
    if (c.pampa != null) canvas.clipPath(c.pampa!);
    if (c.paises.isEmpty && c.pampa != null) {
      canvas.drawPath(c.pampa!, Paint()..color = const Color(0xFFE4E9E7));
    }
    for (final (p, cor) in c.paises) {
      canvas.drawPath(p, Paint()..color = cor);
    }
    // limites municipais / departamentais (espessura constante na tela)
    canvas.drawPath(
      c.divisoes,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .6 / escala
        ..color = tinta.withOpacity(.45),
    );
    // fronteiras entre países
    final borda = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 / escala
      ..strokeJoin = StrokeJoin.round
      ..color = tinta;
    for (final (p, _) in c.paises) {
      canvas.drawPath(p, borda);
    }
    canvas.restore();
    if (c.pampa != null) {
      canvas.drawPath(
        c.pampa!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 / escala
          ..color = tinta.withOpacity(.7),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MapaPainter old) => old.c != c || old.escala != escala || old.pan != pan;
}

typedef _Marc = (Bolha, BolhaDoenca, Offset, int, int);

class PampaMap extends StatefulWidget {
  final List<Bolha> bolhas;
  final bool mostrarMortes; // mantido por compatibilidade: as mortes aparecem no hover
  final Set<String> destaque; // chaves "localId-doencaId" a evidenciar
  const PampaMap({super.key, required this.bolhas, this.mostrarMortes = false, this.destaque = const {}});
  @override
  State<PampaMap> createState() => _PampaMapState();
}

class _PampaMapState extends State<PampaMap> {
  static const _zoomMax = 16.0;
  GeoData? geo;
  String? hover;
  _Camadas? _cam;
  Size _size = Size.zero;
  double _s = 1; // zoom
  Offset _pan = Offset.zero; // deslocamento do mapa (px de tela)
  double _s0 = 1;
  Offset _pan0 = Offset.zero, _f0 = Offset.zero;
  bool _animar = true; // anima o crescimento das bolhas, mas não o pan/zoom

  @override
  void initState() {
    super.initState();
    GeoStore.carregar().then((g) {
      if (mounted) setState(() => geo = g);
    });
  }

  Offset _limita(Offset p, double s) => Offset(
        min(max(p.dx, _size.width * (1 - s)), 0.0),
        min(max(p.dy, _size.height * (1 - s)), 0.0),
      );

  void _zoomEm(Offset foco, double fator) {
    final s2 = min(max(_s * fator, 1.0), _zoomMax);
    final p = (foco - _pan) / _s;
    setState(() {
      _animar = false;
      _pan = _limita(foco - p * s2, s2);
      _s = s2;
    });
  }

  void _reset() => setState(() {
        _animar = false;
        _s = 1;
        _pan = Offset.zero;
      });

  Widget _botao(IconData icone, String dica, VoidCallback f) => Tooltip(
        message: dica,
        child: Material(
          color: Colors.white,
          elevation: 1,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: f,
            child: SizedBox(width: 32, height: 32, child: Icon(icone, size: 18, color: ink)),
          ),
        ),
      );

  Widget _marcador(_Marc e, int maxOcc, bool algum) {
    final (b, d, o, n, i) = e;
    final k = chave(b, d);
    final hov = hover == k;
    final r = hov ? 46.0 : 11 + 12 * sqrt(d.ocorrencias / maxOcc);
    var c = o;
    if (n > 1) {
      final a = -pi / 2 + 2 * pi * i / n;
      c = o + Offset(cos(a), sin(a)) * 16;
    }
    final dest = widget.destaque.contains(k);
    return AnimatedPositioned(
      key: ValueKey(k),
      duration: _animar ? const Duration(milliseconds: 160) : Duration.zero,
      curve: Curves.easeOut,
      left: c.dx - r,
      top: c.dy - r,
      width: 2 * r,
      height: 2 * r,
      child: _BolhaView(
        b: b,
        d: d,
        r: r,
        hover: hov,
        destaque: dest,
        esmaecer: algum && !dest && !hov,
        onHover: (v) => setState(() {
          _animar = true;
          if (v) {
            hover = k;
          } else if (hover == k) {
            hover = null;
          }
        }),
        onTap: () => setState(() {
          _animar = true;
          hover = k;
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = geo;
    if (g == null) return const Center(child: CircularProgressIndicator());
    return LayoutBuilder(builder: (context, c) {
      final h = c.maxHeight.isFinite ? min(c.maxHeight, c.maxWidth / g.aspect) : c.maxWidth / g.aspect;
      final size = Size(h * g.aspect, h);
      if (size != _size) {
        _size = size;
        _s = 1;
        _pan = Offset.zero;
      }
      if (_cam == null || _cam!.size != size || _cam!.g != g) _cam = _Camadas.build(g, size);

      final marcs = <_Marc>[];
      final ocultos = <String>[];
      for (final b in widget.bolhas) {
        final ds = b.doencas.where((d) => d.ocorrencias > 0).toList();
        if (ds.isEmpty) continue;
        final lat = b.lat, lng = b.lng;
        if (lat == null || lng == null) {
          ocultos.add('${b.nomeLocal}: sem coordenadas');
          continue;
        }
        if (!g.contem(lng, lat)) {
          ocultos.add('${b.nomeLocal} (lat ${lat.toStringAsFixed(2)}, lon ${lng.toStringAsFixed(2)}): fora da área do mapa');
          continue;
        }
        final o = g.proj(lng, lat, size) * _s + _pan; // posição na tela; o tamanho da bolha não escala
        for (var i = 0; i < ds.length; i++) {
          marcs.add((b, ds[i], o, ds.length, i));
        }
      }
      int topo(_Marc e) {
        final k = chave(e.$1, e.$2);
        return k == hover ? 2 : (widget.destaque.contains(k) ? 1 : 0);
      }

      marcs.sort((a, b) {
        final k = topo(a) - topo(b);
        return k != 0 ? k : b.$2.ocorrencias - a.$2.ocorrencias; // maiores atrás, menores na frente
      });
      final maxOcc = marcs.fold<int>(1, (m, e) => max(m, e.$2.ocorrencias));
      final algum = widget.destaque.isNotEmpty;
      final centro = size.center(Offset.zero);
      return Center(
        child: Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) _zoomEm(e.localPosition, exp(-e.scrollDelta.dy / 400));
          },
          child: ClipRect(
            child: SizedBox.fromSize(
              size: size,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() {
                      _animar = true;
                      hover = null;
                    }),
                    onScaleStart: (d) {
                      _s0 = _s;
                      _pan0 = _pan;
                      _f0 = d.localFocalPoint;
                    },
                    onScaleUpdate: (d) {
                      final s2 = min(max(_s0 * d.scale, 1.0), _zoomMax);
                      final p = (_f0 - _pan0) / _s0;
                      setState(() {
                        _animar = false;
                        _pan = _limita(d.localFocalPoint - p * s2, s2);
                        _s = s2;
                      });
                    },
                    child: RepaintBoundary(child: CustomPaint(painter: _MapaPainter(_cam!, _s, _pan))),
                  ),
                ),
                for (final e in marcs) _marcador(e, maxOcc, algum),
                if (ocultos.isNotEmpty)
                  Positioned(
                    left: 8,
                    bottom: 6,
                    child: Tooltip(
                      message: ocultos.join('\n'),
                      child: Text('⚠ ${ocultos.length} local(is) não exibido(s)',
                          style: const TextStyle(fontSize: 10, color: muted)),
                    ),
                  ),
                Positioned(
                  right: 8,
                  bottom: 6,
                  child: Text(
                    '${g.embutido ? 'contornos aproximados · ' : ''}roda do mouse = zoom · arraste para mover',
                    style: const TextStyle(fontSize: 9, color: muted),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Column(children: [
                    _botao(Icons.add, 'Aproximar', () => _zoomEm(centro, 1.6)),
                    const SizedBox(height: 4),
                    _botao(Icons.remove, 'Afastar', () => _zoomEm(centro, 1 / 1.6)),
                    const SizedBox(height: 4),
                    _botao(Icons.center_focus_strong_outlined, 'Redefinir zoom', _reset),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

class _BolhaView extends StatefulWidget {
  final Bolha b;
  final BolhaDoenca d;
  final double r;
  final bool hover, destaque, esmaecer;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;
  const _BolhaView({
    required this.b,
    required this.d,
    required this.r,
    required this.hover,
    required this.destaque,
    required this.esmaecer,
    required this.onHover,
    required this.onTap,
  });
  @override
  State<_BolhaView> createState() => _BolhaViewState();
}

class _BolhaViewState extends State<_BolhaView> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _BolhaView old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.destaque) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _conteudo() {
    final b = widget.b, d = widget.d;
    const t = TextStyle(color: Colors.white, height: 1.15);
    if (!widget.hover) {
      return Text('${d.ocorrencias}',
          style: t.copyWith(fontSize: widget.r < 14 ? 9.5 : 11, fontWeight: FontWeight.w700));
    }
    final w = widget.r * 1.5;
    return SizedBox(
      width: w,
      height: w,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: w,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(d.nome.isEmpty ? 'Zoonose' : d.nome,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.copyWith(fontSize: 10, fontWeight: FontWeight.w700)),
            Text(b.nomeLocal,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.copyWith(fontSize: 9)),
            Text('Humanos: ${d.humano}', style: t.copyWith(fontSize: 8.5)),
            Text('Animais: ${d.animal}', style: t.copyWith(fontSize: 8.5)),
            Text('Mortes: ${d.mortes}', style: t.copyWith(fontSize: 8.5)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cor = corDoenca(widget.d.id);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => widget.onHover(true),
      onExit: (_) => widget.onHover(false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedOpacity(
          opacity: widget.esmaecer ? .35 : 1,
          duration: const Duration(milliseconds: 250),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final t = Curves.easeInOut.transform(_c.value);
              return Transform.scale(
                scale: 1 + .07 * t,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cor.withOpacity(.93),
                    border: Border.all(color: Colors.white, width: widget.hover ? 2 : 1.5),
                    boxShadow: widget.destaque
                        ? [BoxShadow(color: cor.withOpacity(.2 + .35 * (1 - t)), blurRadius: 8 + 12 * t, spreadRadius: 2 + 5 * t)]
                        : (widget.hover ? [const BoxShadow(color: Color(0x33000000), blurRadius: 8)] : null),
                  ),
                  child: _conteudo(),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ================= GRÁFICO DE BARRAS =================
class BarChart extends StatelessWidget {
  final List<Ponto> serie;
  const BarChart(this.serie, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 210,
        child: serie.isEmpty
            ? const Center(child: Text('Sem dados no período', style: TextStyle(color: muted)))
            : CustomPaint(painter: _BarPainter(serie), size: Size.infinite),
      );
}

class _BarPainter extends CustomPainter {
  final List<Ponto> s;
  _BarPainter(this.s);

  void _txt(Canvas c, String t, Offset o, {Color cor = muted, double sz = 10, bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: cor, fontSize: sz, fontWeight: bold ? FontWeight.w600 : FontWeight.normal)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(o.dx - tp.width / 2, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 28.0, bottom = 24.0, top = 18.0;
    final w = size.width - left, h = size.height - bottom - top;
    final maxV = max(1, s.map((e) => max(e.ocorrencias, e.mortes)).reduce(max)) * 1.15;
    final grid = Paint()..color = const Color(0xFFE6EEEB);
    for (var i = 0; i <= 4; i++) {
      final y = top + h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      _txt(canvas, (maxV * (4 - i) / 4).round().toString(), Offset(10, y));
    }
    final gw = w / s.length, bw = min(26.0, gw * .28);
    for (var i = 0; i < s.length; i++) {
      final cx = left + gw * (i + .5);
      void bar(double x, int v, Color cor) {
        final bh = h * v / maxV;
        canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, top + h - bh, bw, bh), topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
          Paint()..color = cor,
        );
        _txt(canvas, '$v', Offset(x + bw / 2, top + h - bh - 8), cor: cor, bold: true);
      }

      bar(cx - bw - 1, s[i].ocorrencias, teal);
      bar(cx + 1, s[i].mortes, red);
      _txt(canvas, s[i].rotulo, Offset(cx, size.height - 8));
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => old.s != s;
}

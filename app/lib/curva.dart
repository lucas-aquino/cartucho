import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'controles.dart';
import 'iconos.dart';
import 'motor.dart';
import 'piezas.dart';
import 'tema.dart';

String enTiempo(num v) => v < 1 ? '${(v * 1000).round()} ms' : '${v.toStringAsFixed(2).replaceFirst('.', ',')} s';

/// Las cuentas de motor/nucleo/src/curva.rs. Cada punto es [lo que tarda desde el anterior, valor, comba]
double _combar(double x, num comba) {
  final k = comba * 8;
  return k.abs() < 1e-3 ? x : (1 - exp(-k * x)) / (1 - exp(-k));
}

double curvaEn(List puntos, double s) {
  var t = 0.0;
  num desde = puntos[0][1];
  for (final p in puntos.skip(1)) {
    if (s < t + p[0]) return desde.toDouble() + (p[1] - desde) * _combar((s - t) / p[0], p[2]);
    t += p[0];
    desde = p[1];
  }
  return desde.toDouble();
}

const _maxPuntos = 16;

/// La primera mitad de la vuelta del LFO, que se dibuja: los puntos se arrastran, los tramos se comban y un
/// toque agrega un punto. La otra mitad es la misma dada vuelta.
class EditorDeMediaOnda extends StatefulWidget {
  const EditorDeMediaOnda({super.key, required this.leer, required this.alCambiar, required this.alSoltar, this.activa = true});

  /// La curva de ahora: `{p: puntos}`
  final Json Function() leer;

  /// [vivo]: todavía se está moviendo, y al final viene [alSoltar]
  final void Function(Json curva, {bool vivo}) alCambiar;
  final VoidCallback alSoltar;
  final bool activa;

  @override
  State<EditorDeMediaOnda> createState() => _EditorDeMediaOndaState();
}

List<double> _tiempos(List p) {
  var t = 0.0;
  return [for (final x in p) t += x[0]];
}

/// La comba de un tramo para que su mitad pase por esa altura
double _combaPara(double valor, num a, num b) {
  final f = ((valor - a) / (b - a)).clamp(.02, .98);
  final c = (2 * log(f / (1 - f)) / 8).clamp(-1.0, 1.0);
  // Cerca de la recta se acomoda solo
  return c.abs() < .05 ? 0 : (c * 100).round() / 100;
}

/// Un gráfico en el que algunas cosas se agarran; desde lo demás, la página se desliza.
class _Grafico extends StatelessWidget {
  const _Grafico({
    required this.etiqueta,
    required this.alto,
    required this.vale,
    required this.alAgarrar,
    required this.alMover,
    required this.alSoltar,
    required this.dibujo,
    this.alTocar,
  });
  final String etiqueta;
  final double alto;
  final bool Function(Offset) vale;
  final ValueChanged<Offset> alAgarrar, alMover;
  final VoidCallback alSoltar;

  /// Un toque donde no hay nada que agarrar
  final ValueChanged<Offset>? alTocar;
  final CustomPainter Function(Size) dibujo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      final t = Size(caja.maxWidth, alto);
      return Semantics(
        container: true,
        label: etiqueta,
        child: GestureDetector(
          excludeFromSemantics: true,
          onTapUp: alTocar == null ? null : (t) => alTocar!(t.localPosition),
          child: RawGestureDetector(
            gestures: {Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(() => Agarre(vale: vale), (a) => a.vale = vale)},
            child: Listener(
              onPointerDown: (t) {
                if (t.buttons == kPrimaryButton) alAgarrar(t.localPosition);
              },
              onPointerMove: (t) => alMover(t.localPosition),
              onPointerUp: (_) => alSoltar(),
              onPointerCancel: (_) => alSoltar(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CustomPaint(size: t, painter: dibujo(t)),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// De tiempo y valor a lugar en el gráfico
class _Lugar {
  _Lugar(this.t, this.ventana, {this.media = false});
  static const margen = 14.0, arriba = 16.0, abajo = 26.0;
  final Size t;
  final double ventana;
  final bool media;

  double get ancho => t.width - margen * 2;
  double get alto => t.height - arriba - (media ? arriba : abajo);
  double x(double s) => margen + ancho * s / ventana;
  double y(num v) => arriba + alto * (1 - v);
  double tiempo(double x) => ((x - margen) / ancho).clamp(0.0, 1.0) * ventana;

  double valor(double y) => (1 - (y - arriba) / alto).clamp(0.0, 1.0);
}

/// Lo que queda debajo de una curva: de transparente arriba a un color suave abajo
Paint relleno(double arriba, double abajo, [double opaco = 1]) => Paint()
  ..shader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Tono.rojo.withValues(alpha: 0),
      Tono.rojo.withValues(alpha: .6 * opaco),
    ],
  ).createShader(Rect.fromLTRB(0, arriba, 1, abajo));

typedef _Toma = ({bool tramo, int cual});

class _EditorDeMediaOndaState extends State<EditorDeMediaOnda> {
  int _elegido = 1;
  _Toma? _toma;
  bool _movio = false;
  Size _t = Size.zero;

  List<List<num>> get _puntos => [for (final p in widget.leer()['p']) List<num>.from(p)];
  _Lugar get _lugar => _Lugar(_t, 1, media: true);
  void _mandar(List<List<num>> p, {bool vivo = true}) => widget.alCambiar({'p': p}, vivo: vivo);

  _Toma? _cerca(Offset donde) => widget.activa ? _DibujoDeCurva.cerca(donde, _puntos, _lugar) : null;

  void _mover(Offset donde) {
    final toma = _toma;
    if (toma == null) return;
    _movio = true;
    final p = _puntos, i = toma.cual, l = _lugar;
    if (toma.tramo) {
      p[i][2] = _combaPara(l.valor(donde.dy), p[i - 1][1], p[i][1]);
    } else {
      _correr(p, i, l.tiempo(donde.dx));
      p[i][1] = (l.valor(donde.dy) * 100).round() / 100;
    }
    _mandar(p);
  }

  /// Los de las puntas no se corren
  bool _seCorre(int i, int cuantos) => i > 0 && i < cuantos - 1;

  /// Entre sus vecinos: la media vuelta siempre mide lo mismo
  void _correr(List<List<num>> p, int i, double lugar) {
    if (!_seCorre(i, p.length)) return;
    final juntos = p[i][0] + p[i + 1][0];
    p[i][0] = (((lugar - _tiempos(p)[i - 1]) * 500).round() / 500).clamp(0, juntos);
    p[i + 1][0] = juntos - p[i][0];
  }

  void _soltar() {
    if (_toma == null) return;
    setState(() => _toma = null);
    if (_movio) widget.alSoltar();
    _movio = false;
  }

  void _agregar(Offset donde) {
    final p = _puntos, t = _tiempos(p), l = _lugar, s = l.tiempo(donde.dx);
    final i = t.indexWhere((x) => x > s);
    if (!widget.activa || p.length >= _maxPuntos || i < 1) return;
    final d = (((s - t[i - 1]) * 100).round() / 100).clamp(0, p[i][0]);
    p[i][0] = p[i][0] - d;
    p.insert(i, [d, (l.valor(donde.dy) * 100).round() / 100, 0]);
    _elegido = i;
    _mandar(p, vivo: false);
  }

  void _quitar(int i) {
    final p = _puntos, sale = p.removeAt(i);
    p[i][0] += sale[0];
    _elegido = max(1, i - 1);
    _mandar(p, vivo: false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _puntos, t = _tiempos(p), i = _elegido.clamp(0, p.length - 1);
    String porciento(num v) => '${(v * 100).round()} %';
    Widget perilla(
      String nombre,
      num valor,
      double desde,
      String Function(num) texto,
      bool activa,
      void Function(List<List<num>>, double) poner, {
      List<double> trabas = const [],
    }) => Knob(
      trabas: trabas,
      nombre: nombre,
      valor: valor,
      desde: desde,
      hasta: 1,
      salto: .01,
      texto: texto,
      activa: widget.activa && activa,
      alMover: (v) {
        final p = _puntos;
        poner(p, v);
        _mandar(p);
      },
      alSoltar: widget.alSoltar,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _Grafico(
          etiqueta: 'Media onda del LFO. Los valores del punto elegido están en los controles de abajo.',
          alto: 180,
          vale: (p) => _cerca(p) != null,
          alAgarrar: (p) {
            if (_toma != null) return;
            setState(() {
              _toma = _cerca(p);
              _elegido = _toma?.cual ?? _elegido;
            });
          },
          alMover: _mover,
          alSoltar: _soltar,
          alTocar: _agregar,
          dibujo: (t) {
            _t = t;
            return _DibujoDeCurva(p, _lugar, activa: widget.activa, elegido: i, toma: _toma);
          },
        ),
        Knobs(
          children: [
            perilla('Lugar', t[i], 0, porciento, _seCorre(i, p.length), (p, v) => _correr(p, i, v), trabas: const [.5]),
            perilla('Nivel', p[i][1], 0, porciento, true, (p, v) => p[i][1] = v),
            perilla(
              'Curva',
              p[i][2],
              -1,
              (v) => '${v > 0 ? '+' : ''}${porciento(v)}',
              i > 0 && p[i][0] > 0 && p[i][1] != p[i - 1][1],
              (p, v) => p[i][2] = v,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Center(
                child: Boton(
                  etiqueta: 'Eliminar punto',
                  color: Tono.panel,
                  alTocar: widget.activa && _seCorre(i, p.length) ? () => _quitar(i) : null,
                  child: const Dibujo(Icono.borrar),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Delay, attack, hold, decay, sustain y release: se arrastran en el gráfico o con sus perillas, y cada tramo
/// se comba desde su círculo.
class EditorDeEnvelope extends StatefulWidget {
  const EditorDeEnvelope({
    super.key,
    required this.etiqueta,
    required this.leer,
    required this.alCambiar,
    required this.alSoltar,
    this.larga = false,
    this.activa = true,
  });
  final String etiqueta;

  /// De dónde salen los valores: `delay`, `attack`, `hold`, `decay`, `sus`, `release` y las combas `ca`, `cd` y `cr`
  final Json Function() leer;
  final void Function(String campo, num valor) alCambiar;
  final VoidCallback alSoltar;

  /// Puede ser más lenta (los topes son los de motor/nucleo/src/curva.rs)
  final bool larga;

  final bool activa;

  @override
  State<EditorDeEnvelope> createState() => _EditorDeEnvelopeState();
}

class _EditorDeEnvelopeState extends State<EditorDeEnvelope> {
  /// El tiempo que pone cada punto, después del primero
  static const _campos = ['', 'delay', 'attack', 'hold', 'decay', 'release'];
  static const _combas = {2: 'ca', 4: 'cd', 5: 'cr'};
  _Toma? _toma;
  bool _movio = false;
  Size _t = Size.zero;

  /// Cuánto tiempo entra. Queda quieta mientras se arrastra
  late double _ventana = max(.25, _tiempos(_puntos).last * 1.25);

  /// La que se ve: la sigue de a poco
  late double _vista = _ventana;
  _Lugar get _lugar => _Lugar(_t, _vista);

  /// Se abre o se cierra solo lo que haga falta, sin dar saltos
  void _acomodar() {
    final total = _tiempos(_puntos).last;
    _ventana = max(.25, _ventana.clamp(total / .95, max(total / .95, total / .35)));
  }

  /// Al soltar queda lugar a la derecha para seguir estirando
  void _listo() {
    setState(() => _ventana = max(_ventana, _tiempos(_puntos).last * 1.25));
    widget.alSoltar();
  }

  (double, double) _limites(String campo) => switch (campo) {
    'attack' when !widget.larga => (0, 1),
    'decay' => (.03, widget.larga ? 4 : 2),
    'release' => (.01, widget.larga ? 4 : 2),
    _ => (0, widget.larga ? 4 : 2),
  };

  List<List<num>> get _puntos {
    final e = widget.leer();
    final num sus = e['sus'];
    return [
      [0, 0, 0],
      [e['delay'], 0, 0],
      [e['attack'], 1, e['ca']],
      [e['hold'], 1, 0],
      [e['decay'], sus, e['cd']],
      // Con sustain 0 es un golpe: no hay nada que soltar
      if (sus > 0) [e['release'], 0, e['cr']],
    ];
  }

  // El primero está siempre en cero: ahí se agarra el delay
  _Toma? _cerca(Offset donde) => widget.activa ? _DibujoDeCurva.cerca(donde, _puntos, _lugar, fijos: {0}) : null;

  void _tiempo(String campo, double v) {
    final (desde, hasta) = _limites(campo);
    widget.alCambiar(campo, ((v * 1000).round() / 1000).clamp(desde, hasta));
  }

  void _mover(Offset donde) {
    final toma = _toma;
    if (toma == null) return;
    _movio = true;
    final p = _puntos, i = toma.cual, l = _lugar;
    if (i >= p.length) return;
    if (toma.tramo) {
      widget.alCambiar(_combas[i]!, _combaPara(l.valor(donde.dy), p[i - 1][1], p[i][1]));
    } else {
      // Los que siguen se corren con él
      _tiempo(_campos[i], l.tiempo(donde.dx) - _tiempos(p)[i - 1]);
      if (i == 4) widget.alCambiar('sus', (l.valor(donde.dy) * 100).round() / 100);
    }
  }

  void _soltar() {
    if (_toma == null) return;
    setState(() => _toma = null);
    if (_movio) _listo();
    _movio = false;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.leer(), p = _puntos;
    if (_toma == null) _acomodar();
    Widget tiempo(String campo, String nombre, {bool activa = true}) {
      final (desde, hasta) = _limites(campo);
      // La raíz da más detalle a los cortos
      return Knob(
        nombre: nombre,
        valor: sqrt(e[campo]),
        desde: sqrt(desde),
        hasta: sqrt(hasta),
        salto: .005,
        texto: (v) => enTiempo(v * v),
        activa: widget.activa && activa,
        alMover: (v) => _tiempo(campo, v * v),
        alSoltar: _listo,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        TweenAnimationBuilder(
          tween: Tween<double>(end: _ventana),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) {
            _vista = v;
            return _Grafico(
              etiqueta: '${widget.etiqueta}. Los mismos valores están en los controles de abajo.',
              alto: 170,
              vale: (p) => _cerca(p) != null,
              alAgarrar: (p) {
                if (_toma == null) setState(() => _toma = _cerca(p));
              },
              alMover: _mover,
              alSoltar: _soltar,
              dibujo: (t) {
                _t = t;
                return _DibujoDeCurva(p, _lugar, activa: widget.activa, toma: _toma, sus: p.length > 5 ? 4 : null);
              },
            );
          },
        ),
        Knobs(
          children: [
            tiempo('delay', 'Delay'),
            tiempo('attack', 'Attack'),
            tiempo('hold', 'Hold'),
            tiempo('decay', 'Decay'),
            Knob(
              nombre: 'Sustain',
              valor: e['sus'],
              desde: 0,
              hasta: 1,
              salto: .01,
              texto: (v) => '${(v * 100).round()} %',
              activa: widget.activa,
              alMover: (v) => widget.alCambiar('sus', v),
              alSoltar: _listo,
            ),
            tiempo('release', 'Release', activa: e['sus'] > 0),
          ],
        ),
      ],
    );
  }
}

class _DibujoDeCurva extends CustomPainter {
  _DibujoDeCurva(this.p, this.l, {required this.activa, this.elegido, this.toma, this.sus});
  final List<List<num>> p;
  final _Lugar l;
  final bool activa;

  /// Dónde espera mientras dure la nota
  final int? sus;
  final int? elegido;
  final _Toma? toma;

  /// Lo que se agarra desde ahí. [fijos]: los puntos que no se mueven
  static _Toma? cerca(Offset donde, List<List<num>> p, _Lugar l, {Set<int> fijos = const {}}) {
    final t = _tiempos(p);
    _Toma? mejor;
    // Zona generosa para el dedo; más lejos, la página se desliza
    var menor = 40.0;
    for (var i = 0; i < p.length; i++) {
      final d = (Offset(l.x(t[i]), l.y(p[i][1])) - donde).distance;
      if (!fijos.contains(i) && d < menor) (menor, mejor) = (d, (tramo: false, cual: i));
    }
    for (final (i, c) in medios(p, l)) {
      // Ante la duda, el punto
      final d = (c - donde).distance + 8;
      if (d < menor) (menor, mejor) = (d, (tramo: true, cual: i));
    }
    return mejor;
  }

  /// De dónde se agarra cada tramo para combarlo. En los muy angostos o parejos no hay lugar
  static Iterable<(int, Offset)> medios(List<List<num>> p, _Lugar l) sync* {
    final t = _tiempos(p);
    for (var i = 1; i < p.length; i++) {
      final a = p[i - 1][1], b = p[i][1];
      if (l.x(t[i]) - l.x(t[i - 1]) < 40 || (a - b).abs() < .1) continue;
      yield (i, Offset(l.x(t[i - 1] + p[i][0] / 2), l.y(a + (b - a) * _combar(.5, p[i][2]))));
    }
  }

  void _letra(Canvas c, String s, Offset centro, Color color) {
    final texto = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w600, fontSize: 12, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    texto.paint(c, centro - Offset(texto.width / 2, texto.height / 2));
    texto.dispose();
  }

  @override
  void paint(Canvas c, Size t) {
    final opaco = activa ? 1.0 : .4;
    Paint tinta(Color x) => Paint()..color = x.withValues(alpha: opaco);
    c.drawRect(Offset.zero & t, Paint()..color = Tono.lienzo);
    for (var i = 0; i <= 4; i++) {
      c.drawRect(Rect.fromLTWH(_Lugar.margen, l.y(i / 4), l.ancho, 1), Paint()..color = Tono.apagado);
    }
    final tiempos = _tiempos(p), fin = l.x(tiempos.last);
    if (l.media) {
      for (final v in [.25, .5, .75]) {
        c.drawRect(Rect.fromLTWH(l.x(v), l.y(1), 1, l.alto), Paint()..color = Tono.apagado);
      }
    } else {
      // Una marca cada tanto, en números redondos
      final cada = const [.05, .1, .2, .5, 1, 2, 5].firstWhere((x) => l.ventana / x <= 5.5, orElse: () => 10).toDouble();
      for (var i = 1; l.x(cada * i) < t.width - 20; i++) {
        final v = cada * i, x = l.x(v);
        c.drawRect(Rect.fromLTWH(x, l.y(1), 1, l.alto), Paint()..color = Tono.apagado);
        _letra(c, v < 1 ? '${(v * 1000).round()} ms' : '${v.toStringAsFixed(1).replaceFirst('.', ',')} s', Offset(x, t.height - 12), Tono.suave);
      }
    }
    final linea = Path()..moveTo(l.x(0), l.y(p[0][1]));
    for (var i = 1; i < p.length; i++) {
      final a = p[i - 1][1], b = p[i][1];
      for (var k = 1; k <= 24; k++) {
        linea.lineTo(l.x(tiempos[i - 1] + p[i][0] * k / 24), l.y(a + (b - a) * _combar(k / 24, p[i][2])));
      }
    }
    c.drawPath(
      Path.from(linea)
        ..lineTo(fin, l.y(0))
        ..lineTo(l.x(0), l.y(0))
        ..close(),
      relleno(l.y(1), l.y(0), opaco),
    );
    if (sus case final k?) {
      // Acá espera mientras dure la nota
      final x = l.x(tiempos[k]);
      for (var y = l.y(1); y < l.y(0); y += 7) {
        c.drawRect(Rect.fromLTWH(x - .75, y, 1.5, 4), tinta(Tono.crema));
      }
      _letra(c, 'S', Offset(x + (x > t.width - 20 ? -9 : 9), l.y(1) - 7), Tono.crema);
    }
    c.drawPath(
      linea,
      tinta(Tono.dorado)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2,
    );
    for (final (i, m) in medios(p, l)) {
      final si = toma?.tramo == true && toma?.cual == i;
      c.drawCircle(m, si ? 7 : 4.5, Paint()..color = Tono.lienzo);
      c.drawCircle(
        m,
        si ? 7 : 4.5,
        tinta(si ? Tono.crema : Tono.dorado)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    for (var i = 0; i < p.length; i++) {
      final m = Offset(l.x(tiempos[i]), l.y(p[i][1]));
      final si = i == elegido || (toma?.tramo == false && toma?.cual == i);
      c.drawCircle(m, toma?.tramo == false && si ? 10 : 7, tinta(si ? Tono.crema : Tono.dorado));
      c.drawCircle(m, 2.5, Paint()..color = const Color(0xff000000));
    }
  }

  @override
  bool shouldRepaint(_DibujoDeCurva v) => true;
}

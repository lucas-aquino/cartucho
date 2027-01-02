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

enum ClaseDeCurva {
  /// El volumen de un oscilador: siempre termina en silencio
  volumen,
  libre,

  /// Una vuelta del LFO: el ancho entero es una vuelta, y el medio no mueve nada
  vuelta,
}

const _maxPuntos = 16, _maxTramo = 7.84;

/// Una curva que se dibuja: los puntos se arrastran, los tramos se comban y un toque agrega un punto.
class EditorDeCurva extends StatefulWidget {
  const EditorDeCurva({
    super.key,
    required this.etiqueta,
    required this.clase,
    required this.leer,
    required this.alCambiar,
    required this.alSoltar,
    this.activa = true,
    this.alLado,
  });

  /// Va a la derecha de los botones
  final Widget? alLado;
  final String etiqueta;
  final ClaseDeCurva clase;

  /// La curva de ahora: `{p: puntos, sus: dónde espera}`
  final Json Function() leer;

  /// [vivo]: todavía se está moviendo, y al final viene [alSoltar]
  final void Function(Json curva, {bool vivo}) alCambiar;
  final VoidCallback alSoltar;
  final bool activa;

  @override
  State<EditorDeCurva> createState() => _EditorDeCurvaState();
}

/// De tiempo y valor a lugar en el gráfico
class _Lugar {
  _Lugar(this.t, this.ventana, this.vuelta);
  static const margen = 14.0, arriba = 16.0, abajo = 26.0;
  final Size t;
  final double ventana;
  final bool vuelta;

  double get ancho => t.width - margen * 2;
  double get alto => t.height - arriba - (vuelta ? arriba : abajo);
  double x(double s) => margen + ancho * s / ventana;
  double y(num v) => arriba + alto * (1 - v);
  double tiempo(double x) => ((x - margen) / ancho).clamp(0.0, 1.0) * ventana;

  double valor(double y) => (1 - (y - arriba) / alto).clamp(0.0, 1.0);
}

typedef _Toma = ({bool tramo, int cual});

class _EditorDeCurvaState extends State<EditorDeCurva> {
  static const _alto = 180.0;
  late int _elegido = widget.leer()['sus'] ?? 1;
  _Toma? _toma;
  bool _movio = false;
  Size _t = Size.zero;

  /// Cuánto tiempo entra. Queda quieta mientras se arrastra
  double _ventana = 1;

  bool get _vuelta => widget.clase == ClaseDeCurva.vuelta;
  List<List<num>> get _puntos => [for (final p in widget.leer()['p']) List<num>.from(p)];
  int? get _sus => widget.leer()['sus'];
  _Lugar get _lugar => _Lugar(_t, _vuelta ? 1 : _ventana, _vuelta);

  void _mandar(List<List<num>> p, int? sus, {bool vivo = true}) => widget.alCambiar({'p': p, 'sus': sus}, vivo: vivo);

  static List<double> tiempos(List p) {
    var t = 0.0;
    return [for (final x in p) t += x[0]];
  }

  _Toma? _cerca(Offset donde) {
    if (!widget.activa) return null;
    final p = _puntos, t = tiempos(p), l = _lugar;
    _Toma? mejor;
    // Zona generosa para el dedo; más lejos, la página se desliza
    var menor = 40.0;
    for (var i = 0; i < p.length; i++) {
      // Entre dos que se tocan, el de adelante: el primero no se puede correr
      final d = (Offset(l.x(t[i]), l.y(p[i][1])) - donde).distance - i * .01;
      if (d < menor) (menor, mejor) = (d, (tramo: false, cual: i));
    }
    for (final (i, c) in _DibujoDeCurva.medios(p, l)) {
      // Ante la duda, el punto
      final d = (c - donde).distance + 8;
      if (d < menor) (menor, mejor) = (d, (tramo: true, cual: i));
    }
    return mejor;
  }

  void _mover(Offset donde) {
    final toma = _toma;
    if (toma == null) return;
    _movio = true;
    final p = _puntos, i = toma.cual, l = _lugar;
    if (toma.tramo) {
      final a = p[i - 1][1], b = p[i][1];
      final f = ((l.valor(donde.dy) - a) / (b - a)).clamp(.02, .98);
      final c = (2 * log(f / (1 - f)) / 8).clamp(-1.0, 1.0);
      // Cerca de la recta se acomoda solo
      p[i][2] = c.abs() < .05 ? 0 : (c * 100).round() / 100;
    } else {
      _ponerTiempo(p, i, l.tiempo(donde.dx) - (i > 0 ? tiempos(p)[i - 1] : 0));
      if (!_fijoEnCero(i, p.length)) p[i][1] = (l.valor(donde.dy) * 20).round() / 20;
    }
    _mandar(p, _sus);
  }

  bool _fijoEnCero(int i, int cuantos) => widget.clase == ClaseDeCurva.volumen && i == cuantos - 1;
  bool _seCorre(int i, int cuantos) => i > 0 && !(_vuelta && i == cuantos - 1);

  void _ponerTiempo(List<List<num>> p, int i, double tarda) {
    if (!_seCorre(i, p.length)) return;
    if (_vuelta) {
      // Entre sus vecinos: la vuelta siempre mide lo mismo
      final juntos = p[i][0] + p[i + 1][0];
      p[i][0] = ((tarda * 100).round() / 100).clamp(0, juntos);
      p[i + 1][0] = juntos - p[i][0];
    } else {
      // Los que siguen se corren con él
      final paso = tarda < .1 ? 1000 : 100;
      p[i][0] = ((tarda * paso).round() / paso).clamp(0, _maxTramo);
    }
  }

  void _soltar() {
    if (_toma == null) return;
    setState(() => _toma = null);
    if (_movio) widget.alSoltar();
    _movio = false;
  }

  void _agregar(Offset donde) {
    final p = _puntos, t = tiempos(p), l = _lugar;
    final s = l.tiempo(donde.dx);
    final i = t.indexWhere((x) => x > s);
    if (!widget.activa || p.length >= _maxPuntos || i < 1) return;
    final tarda = s - t[i - 1], redondo = _vuelta ? (tarda * 100).round() / 100 : (tarda * 1000).round() / 1000;
    final d = redondo.clamp(0, p[i][0]);
    p[i][0] = p[i][0] - d;
    p.insert(i, [d, (l.valor(donde.dy) * 20).round() / 20, 0]);
    final sus = _sus;
    _elegido = i;
    _mandar(p, sus == null || i > sus ? sus : sus + 1, vivo: false);
  }

  void _quitar(int i) {
    final p = _puntos, sus = _sus;
    final sale = p.removeAt(i);
    if (_vuelta) p[i][0] += sale[0];
    _elegido = max(1, i - 1);
    // Si era donde esperaba, espera en el anterior
    _mandar(p, sus == null || i > sus ? sus : sus - 1, vivo: false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _puntos, sus = _sus, t = tiempos(p), i = _elegido.clamp(0, p.length - 1);
    if (_toma == null) {
      _ventana = .25;
      while (_ventana < t.last * 1.25) {
        _ventana *= 2;
      }
    }
    Widget perilla(
      String nombre,
      num valor,
      double desde,
      double hasta,
      double salto,
      String Function(num) texto,
      bool activa,
      void Function(List<List<num>>, double) poner,
    ) => Perilla(
      nombre: nombre,
      valor: valor,
      desde: desde,
      hasta: hasta,
      salto: salto,
      texto: texto,
      activa: widget.activa && activa,
      alMover: (v) {
        final p = _puntos;
        poner(p, v);
        _mandar(p, _sus);
      },
      alSoltar: widget.alSoltar,
    );
    String porciento(num v) => '${(v * 100).round()} %';
    String conSigno(num v) => '${v > 0 ? '+' : ''}${porciento(v)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        LayoutBuilder(
          builder: (_, caja) {
            _t = Size(caja.maxWidth, _alto);
            return Semantics(
              container: true,
              label: '${widget.etiqueta}. Los valores del punto elegido están en los controles de abajo.',
              child: GestureDetector(
                excludeFromSemantics: true,
                onTapUp: (t) => _agregar(t.localPosition),
                child: RawGestureDetector(
                  gestures: {
                    Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(
                      () => Agarre(vale: (p) => _cerca(p) != null),
                      (a) => a.vale = (p) => _cerca(p) != null,
                    ),
                  },
                  child: Listener(
                    onPointerDown: (t) {
                      if (t.buttons != kPrimaryButton || _toma != null) return;
                      setState(() {
                        _toma = _cerca(t.localPosition);
                        _elegido = _toma?.cual ?? _elegido;
                      });
                    },
                    onPointerMove: (t) => _mover(t.localPosition),
                    onPointerUp: (_) => _soltar(),
                    onPointerCancel: (_) => _soltar(),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: CustomPaint(size: _t, painter: _DibujoDeCurva(p, sus, _lugar, widget.clase, widget.activa, i, _toma)),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Perillas(
          children: [
            if (_vuelta)
              perilla('Lugar', t[i], 0, 1, .01, porciento, _seCorre(i, p.length), (p, v) => _ponerTiempo(p, i, v - tiempos(p)[i - 1]))
            else
              // La raíz da más detalle a los cortos
              perilla('Tiempo', sqrt(p[i][0]), 0, 2.8, .01, (v) => enTiempo(v * v), _seCorre(i, p.length), (p, v) => _ponerTiempo(p, i, v * v)),
            perilla('Nivel', p[i][1], 0, 1, .01, _vuelta ? (v) => conSigno(v * 2 - 1) : porciento, !_fijoEnCero(i, p.length), (p, v) => p[i][1] = v),
            perilla('Curva', p[i][2], -1, 1, .01, conSigno, i > 0 && p[i][0] > 0 && p[i][1] != p[i - 1][1], (p, v) => p[i][2] = v),
          ],
        ),
        Row(
          spacing: 6,
          children: [
            if (!_vuelta)
              Boton(
                etiqueta: 'Sostener en este punto',
                ancho: 104,
                marcado: sus == i,
                color: sus == i ? Tono.dorado : Tono.panel,
                alTocar: widget.activa && i > 0 && i < p.length - 1 ? () => _mandar(_puntos, sus == i ? null : i, vivo: false) : null,
                child: Text(
                  'Sostener',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: sus == i ? Tono.sobreDorado : Tono.crema),
                ),
              ),
            Boton(
              etiqueta: 'Eliminar punto',
              color: Tono.panel,
              alTocar: widget.activa && i > 0 && i < p.length - 1 ? () => _quitar(i) : null,
              child: const Dibujo(Icono.borrar),
            ),
            const Spacer(),
            ?widget.alLado,
          ],
        ),
      ],
    );
  }
}

class _DibujoDeCurva extends CustomPainter {
  _DibujoDeCurva(this.p, this.sus, this.l, this.clase, this.activa, this.elegido, this.toma);
  final List<List<num>> p;
  final int? sus;
  final _Lugar l;
  final ClaseDeCurva clase;
  final bool activa;
  final int elegido;
  final _Toma? toma;

  /// De dónde se agarra cada tramo para combarlo. En los muy angostos o parejos no hay lugar
  static Iterable<(int, Offset)> medios(List<List<num>> p, _Lugar l) sync* {
    final t = _EditorDeCurvaState.tiempos(p);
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
      c.drawRect(Rect.fromLTWH(_Lugar.margen, l.y(i / 4), l.ancho, 1), Paint()..color = l.vuelta && i == 2 ? Tono.borde : Tono.apagado);
    }
    final tiempos = _EditorDeCurvaState.tiempos(p), fin = l.x(tiempos.last);
    if (l.vuelta) {
      for (final v in [.25, .5, .75]) {
        c.drawRect(Rect.fromLTWH(l.x(v), l.y(1), 1, l.alto), Paint()..color = Tono.apagado);
      }
    } else {
      for (var i = 1; i < 5; i++) {
        final v = l.ventana * i / 5, x = l.x(v);
        c.drawRect(Rect.fromLTWH(x, l.y(1), 1, l.alto), Paint()..color = Tono.apagado);
        _letra(c, v < 1 ? '${(v * 1000).round()} ms' : '${v.toStringAsFixed(1).replaceFirst('.', ',')} s', Offset(x, t.height - 12), Tono.suave);
      }
    }
    // El relleno, en columnas y escalones como en los juegos de 8 bits
    final piso = l.y(l.vuelta ? .5 : 0);
    for (var x = _Lugar.margen; x < fin; x += 6) {
      var v = curvaEn(p, l.tiempo(x + 3));
      if (clase == ClaseDeCurva.volumen) v = (v * 15).round() / 15;
      c.drawRect(Rect.fromLTRB(x, min(piso, l.y(v)), min(x + 5, fin), max(piso, l.y(v))), tinta(Tono.rojo));
    }
    final linea = Path()..moveTo(l.x(0), l.y(p[0][1]));
    for (var i = 1; i < p.length; i++) {
      final a = p[i - 1][1], b = p[i][1];
      for (var k = 1; k <= 24; k++) {
        linea.lineTo(l.x(tiempos[i - 1] + p[i][0] * k / 24), l.y(a + (b - a) * _combar(k / 24, p[i][2])));
      }
    }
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
      final si = i == elegido;
      c.drawCircle(m, toma?.tramo == false && si ? 10 : 7, tinta(si ? Tono.crema : Tono.dorado));
      c.drawCircle(m, 2.5, Paint()..color = const Color(0xff000000));
    }
  }

  @override
  bool shouldRepaint(_DibujoDeCurva v) => true;
}

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../estudio.dart';
import '../iconos.dart';
import '../motor.dart';
import '../piezas.dart';
import '../tema.dart';

/// Las ondas: clave en el archivo, nombre y dibujo en un cuadro de 44 por 18
const _ondas = {
  'p12': ('Pulso 12 %', 'M2 15V3H7V15H24V3H29V15H42'),
  'p25': ('Pulso 25 %', 'M2 15V3H8V15H22V3H28V15H42'),
  'p50': ('Cuadrada', 'M2 15V3H12V15H22V3H32V15H42'),
  'tri': ('Triangular', 'M2 15H5V11H8V7H11V3H15V7H18V11H21V15H25V11H28V7H31V3H35V7H38V11H42'),
  'saw': ('Sierra', 'M2 15L21 3V15L40 3V15'),
  'noise': ('Ruido', 'M2 9V3H5V13H8V6H10V15H15V4H18V11H22V3H24V14H29V7H32V15H35V5H39V12H42'),
  'metal': ('Metálico', 'M2 15V3H4V15H8V3H10V15H16V3H18V15H22V3H24V15H30V3H32V15H36V3H38V15H42'),
};
const _arpegios = {'none': 'Sin arpegio', 'oct': 'Octava', 'maj': 'Mayor', 'min': 'Menor', 'sus': 'Suspendido', 'sept': 'Séptima'};

String _tiempo(num v) => v < 1 ? '${(v * 1000).round()} ms' : '${v.toStringAsFixed(2).replaceFirst('.', ',')} s';
String _porciento(num v) => '${(v * 100).round()} %';
String _conSigno(num v, String unidad) => '${v > 0 ? '+' : ''}${v.round()} $unidad';

/// El editor del instrumento elegido.
class Instrumento extends StatelessWidget {
  const Instrumento(this.e, {super.key});
  final Estudio e;

  @override
  Widget build(BuildContext context) {
    final canales = e.proyecto['ch'] as List, c = canales[e.canal], osciladores = c['osc'] as List;
    final Json o = osciladores[e.osc];
    final bool on = o['on'];
    Widget p(String campo, String nombre, double desde, double hasta, double salto, String Function(num) texto, {bool activa = true}) => Perilla(
      nombre: nombre,
      valor: o[campo],
      desde: desde,
      hasta: hasta,
      salto: salto,
      texto: texto,
      activa: on && activa,
      alMover: (v) => e.oscilador(campo, v),
      alSoltar: () {
        e.confirmar();
        e.probarSonido();
      },
    );
    return Seccion(
      children: [
        Row(
          spacing: 6,
          children: [
            Expanded(child: _Nombre(e)),
            Boton(etiqueta: 'Probar sonido', alTocar: e.probarSonido, child: const Dibujo(Icono.probar)),
            Boton(
              etiqueta: 'Duplicar instrumento',
              alTocar: canales.length < 16 ? () => e.cambiarCanales('duplicar_canal', {'canal': e.canal}) : null,
              child: const Dibujo(Icono.duplicar),
            ),
            Boton(
              etiqueta: 'Eliminar instrumento',
              alTocar: canales.length > 1 ? () => e.cambiarCanales('eliminar_canal', {'canal': e.canal}) : null,
              child: const Dibujo(Icono.borrar),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(spacing: 4, children: [for (var i = 0; i < 3; i++) Expanded(child: _pestana(i, osciladores[i]['on']))]),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: const BoxDecoration(
            color: Tono.boton,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              LayoutBuilder(
                builder: (_, caja) {
                  final columnas = caja.maxWidth < 520 ? 4 : 8, ancho = ((caja.maxWidth - (columnas - 1) * 6) / columnas).floorToDouble();
                  return Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final MapEntry(key: k, value: (nombre, dibujo)) in _ondas.entries)
                        Boton(
                          etiqueta: nombre,
                          ancho: ancho,
                          marcado: on && o['wave'] == k,
                          color: on && o['wave'] == k ? Tono.rojo : Tono.panel,
                          alTocar: () => e.oscilador('wave', k, vivo: false),
                          child: SvgPicture.string(
                            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 44 18"><path fill="none" stroke="#f7ebe0" stroke-width="2" d="$dibujo"/></svg>',
                            width: min(48, ancho - 14),
                          ),
                        ),
                      Boton(
                        etiqueta: 'Oscilador ${e.osc + 1} encendido',
                        ancho: ancho,
                        marcado: on,
                        color: on ? Tono.dorado : Tono.panel,
                        // Tiene que quedar al menos uno
                        alTocar: on && osciladores.where((x) => x['on']).length < 2 ? null : () => e.oscilador('on', !on, vivo: false),
                        child: Text(
                          on ? 'On' : 'Off',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: on ? Tono.sobreDorado : Tono.crema),
                        ),
                      ),
                    ],
                  );
                },
              ),
              Perillas(
                children: [
                  p('vol', 'Vol.', 0, 1, .01, _porciento),
                  p('semi', 'Tono', -24, 24, 1, (v) => _conSigno(v, 'st')),
                  p('fine', 'Fino', -50, 50, 1, (v) => _conSigno(v, 'ct')),
                ],
              ),
              _Envolvente(e, o),
              Perillas(
                children: [
                  p('attack', 'Ataque', 0, 1, .01, _tiempo),
                  p('decay', 'Caída', .03, 2, .01, _tiempo),
                  p('sus', 'Sostenido', 0, 1, .05, _porciento),
                  // Sin sostenido el sonido es un golpe: no hay nada que soltar
                  p('release', 'Liberación', .01, 2, .01, _tiempo, activa: o['sus'] > 0),
                  p('slide', 'Barrido de tono', -36, 36, 1, (v) => _conSigno(v, 'st')),
                  p('vib', 'Vibrato', 0, 1, .05, _porciento),
                ],
              ),
              Opacity(
                opacity: on ? 1 : .4,
                child: IgnorePointer(
                  ignoring: !on,
                  child: Desplegable(
                    etiqueta: 'Arpegio',
                    valor: o['arp'] as String,
                    opciones: _arpegios,
                    alElegir: (v) => e.oscilador('arp', v, vivo: false),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pestana(int i, bool encendido) => Semantics(
    button: true,
    selected: i == e.osc,
    label: 'Oscilador ${i + 1}, ${encendido ? 'encendido' : 'apagado'}',
    excludeSemantics: true,
    onTap: () => e.elegirOsc(i),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => e.elegirOsc(i),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: i == e.osc ? Tono.boton : Tono.panel,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(shape: BoxShape.circle, color: encendido ? Tono.dorado : Tono.borde),
            ),
            const SizedBox(width: 7),
            Text(
              'Osc ${i + 1}',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: i == e.osc ? Tono.crema : Tono.suave),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Nombre extends StatefulWidget {
  const _Nombre(this.e);
  final Estudio e;

  @override
  State<_Nombre> createState() => _NombreState();
}

class _NombreState extends State<_Nombre> {
  Estudio get e => widget.e;
  String get _actual => e.proyecto['ch'][e.canal]['name'];
  late final _texto = TextEditingController(text: _actual);
  late final FocusNode _foco = FocusNode()
    ..addListener(() {
      if (_foco.hasFocus) {
        _canal = e.canal;
      } else {
        _guardar();
      }
    });
  int _canal = 0;

  void _guardar() {
    final n = _texto.text.trim();
    if (n.isNotEmpty && _canal < (e.proyecto['ch'] as List).length && n != e.proyecto['ch'][_canal]['name']) {
      e.editar('nombrar_canal', {'canal': _canal, 'nombre': n});
    }
    if (mounted) _texto.text = _actual;
  }

  @override
  void didUpdateWidget(_Nombre viejo) {
    super.didUpdateWidget(viejo);
    if (!_foco.hasFocus && _texto.text != _actual) _texto.text = _actual;
  }

  @override
  void dispose() {
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Nombre del instrumento',
    child: TextField(
      controller: _texto,
      focusNode: _foco,
      maxLength: 14,
      decoration: const InputDecoration(counterText: ''),
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
      onTapOutside: (_) => _foco.unfocus(),
    ),
  );
}

/// El gráfico ADSR. Cada tramo usa escala de raíz para que los tiempos cortos se vean.
class _Envolvente extends StatefulWidget {
  const _Envolvente(this.e, this.o);
  final Estudio e;
  final Json o;

  @override
  State<_Envolvente> createState() => _EnvolventeState();
}

/// Qué parte del ancho ocupa cada tramo y cuántos segundos son el máximo
const _tramos = {'attack': (.24, 1.0), 'decay': (.3, 2.0), 'release': (.3, 2.0)};

class _Forma {
  _Forma(Json o, Size t) : ancho = t.width - margen * 2, alto = t.height - arriba - abajo {
    double x(String k) => sqrt((o[k] as num) / _tramos[k]!.$2) * _tramos[k]!.$1 * ancho;
    sostenido = (o['sus'] as num).toDouble();
    ataque = margen + x('attack');
    caida = ataque + x('decay');
    suelta = caida + ancho * .16;
    fin = suelta + x('release');
  }
  static const margen = 14.0, arriba = 16.0, abajo = 26.0;
  final double ancho, alto;
  late final double sostenido, ataque, caida, suelta, fin;

  bool get golpe => sostenido <= 0;
  double y(double v) => arriba + alto * (1 - v);
  Map<String, Offset> get puntos => {'attack': Offset(ataque, y(1)), 'decay': Offset(caida, y(sostenido)), if (!golpe) 'release': Offset(fin, y(0))};
}

class _EnvolventeState extends State<_Envolvente> {
  static const _alto = 170.0;
  String? _punto;
  Size _t = Size.zero;
  Estudio get e => widget.e;

  String? _cerca(Offset p) {
    if (widget.o['on'] != true) return null;
    final a = _Forma(widget.o, _t).puntos.entries.toList()..sort((a, b) => (a.value - p).distance.compareTo((b.value - p).distance));
    // Zona generosa para el dedo; más lejos, la página se desliza
    return (a.first.value - p).distance < 52 ? a.first.key : null;
  }

  void _mover(Offset p) {
    final k = _punto;
    if (k == null) return;
    final f = _Forma(widget.o, _t);
    final (parte, tope) = _tramos[k]!;
    final desde = {'attack': _Forma.margen, 'decay': f.ataque, 'release': f.suelta}[k]!;
    final minimo = {'attack': 0.0, 'decay': .03, 'release': .01}[k]!;
    final v = pow(((p.dx - desde) / (parte * f.ancho)).clamp(0.0, 1.0), 2) * tope;
    if (k == 'decay') e.oscilador('sus', ((1 - (p.dy - _Forma.arriba) / f.alto).clamp(0.0, 1.0) * 20).round() / 20);
    e.oscilador(k, ((v * 100).round() / 100).clamp(minimo, tope));
  }

  void _soltar() {
    if (_punto == null) return;
    setState(() => _punto = null);
    e.confirmar();
    e.probarSonido();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      _t = Size(caja.maxWidth, _alto);
      return Semantics(
        container: true,
        label: 'Gráfico ADSR. Los mismos valores están en los controles de abajo.',
        child: RawGestureDetector(
          gestures: {
            Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(
              () => Agarre(vale: (p) => _cerca(p) != null),
              (a) => a.vale = (p) => _cerca(p) != null,
            ),
          },
          child: Listener(
            onPointerDown: (t) {
              if (t.buttons == kPrimaryButton) setState(() => _punto = _cerca(t.localPosition));
            },
            onPointerMove: (t) => _mover(t.localPosition),
            onPointerUp: (_) => _soltar(),
            onPointerCancel: (_) => _soltar(),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CustomPaint(size: _t, painter: _DibujoEnvolvente(widget.o, _punto)),
            ),
          ),
        ),
      );
    },
  );
}

class _DibujoEnvolvente extends CustomPainter {
  _DibujoEnvolvente(this.o, this.punto);
  final Json o;
  final String? punto;

  @override
  void paint(Canvas lienzo, Size t) {
    final f = _Forma(o, t), piso = f.y(0), opaco = o['on'] == true ? 1.0 : .4;
    Paint tinta(Color c) => Paint()..color = c.withValues(alpha: opaco);
    lienzo.drawRect(Offset.zero & t, Paint()..color = const Color(0xff000000));
    for (var i = 0; i <= 4; i++) {
      lienzo.drawRect(Rect.fromLTWH(_Forma.margen, f.y(i / 4), f.ancho, 1), Paint()..color = Tono.apagado);
    }
    final pts = [
      Offset(_Forma.margen, piso),
      Offset(f.ataque, f.y(1)),
      Offset(f.caida, f.y(f.sostenido)),
      if (!f.golpe) ...[Offset(f.suelta, f.y(f.sostenido)), Offset(f.fin, piso)],
    ];
    // El relleno, en columnas y escalones como en los juegos de 8 bits
    final fin = pts.last.dx;
    var i = 1;
    for (var x = _Forma.margen; x < fin; x += 6) {
      while (i < pts.length - 1 && pts[i].dx < x + 3) {
        i++;
      }
      final a = pts[i - 1], b = pts[i];
      final v = b.dx > a.dx ? a.dy + (b.dy - a.dy) * ((x + 3 - a.dx) / (b.dx - a.dx)).clamp(0.0, 1.0) : b.dy;
      final l = ((piso - v) / f.alto * 15).round() / 15 * f.alto;
      lienzo.drawRect(Rect.fromLTWH(x, piso - l, min(5, fin - x), l), tinta(Tono.rojo));
    }
    lienzo.drawPath(
      Path()..addPolygon(pts, false),
      tinta(Tono.dorado)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    var ultima = -9.0;
    for (final (letra, a, b) in [
      ('A', _Forma.margen, f.ataque),
      ('D', f.ataque, f.caida),
      if (!f.golpe) ...[('S', f.caida, f.suelta), ('R', f.suelta, f.fin)],
    ]) {
      final x = max(ultima + 16, (a + b) / 2);
      ultima = x;
      final texto = TextPainter(
        text: TextSpan(
          text: letra,
          style: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w600, fontSize: 13, color: Tono.crema),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      texto.paint(lienzo, Offset(x - texto.width / 2, t.height - 12 - texto.height / 2));
      texto.dispose();
    }
    for (final MapEntry(key: k, value: p) in f.puntos.entries) {
      lienzo.drawCircle(p, k == punto ? 10 : 7, tinta(k == punto ? Tono.crema : Tono.dorado));
      lienzo.drawCircle(p, 2.5, Paint()..color = const Color(0xff000000));
    }
  }

  @override
  bool shouldRepaint(_DibujoEnvolvente v) => v.o != o || v.punto != punto;
}

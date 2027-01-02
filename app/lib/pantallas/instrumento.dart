import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../estudio.dart';
import '../iconos.dart';
import '../motor.dart';
import '../notas.dart';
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

const _formas = {
  'sin': ('Senoidal', 'M2 9C6 1 11 1 15 9S24 17 28 9S37 1 41 9'),
  'tri': ('Triangular', 'M2 9L9 3L22 15L35 3L42 9'),
  'sq': ('Cuadrada', 'M2 15V3H12V15H22V3H32V15H42'),
  'saw': ('Sierra', 'M2 15L21 3V15L40 3V15'),
  'rnd': ('Al azar', 'M2 11H9V4H16V14H23V7H30V15H37V3H42'),
};

/// Las ondas solo se dibujan: el nombre lo dicen el globo y los lectores de pantalla
Widget _onda(String dibujo, double ancho) => SvgPicture.string(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 44 18"><path fill="none" stroke="#f7ebe0" stroke-width="2" d="$dibujo"/></svg>',
  width: min(48, ancho - 12),
);

/// El editor del instrumento elegido.
class Instrumento extends StatelessWidget {
  const Instrumento(this.e, {super.key});
  final Estudio e;

  @override
  Widget build(BuildContext context) {
    final canales = e.proyecto['ch'] as List, c = canales[e.canal], osciladores = c['osc'] as List;
    final pestanas = [
      for (var i = 0; i < 3; i++) ('Osc ${i + 1}', 'Oscilador ${i + 1}', osciladores[i]['on'] as bool),
      ('LFO', 'LFO', c['lfo']['on'] as bool),
      ('EQ', 'Ecualizador', (c['eq'] as List).any((x) => x != 0)),
    ];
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
        Row(
          spacing: 4,
          children: [for (final (i, (corto, nombre, encendido)) in pestanas.indexed) Expanded(child: _pestana(i, corto, nombre, encendido))],
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Tono.boton,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
          ),
          child: switch (e.osc) {
            3 => _Lfo(e),
            4 => _Ecualizador(e),
            _ => _oscilador(osciladores),
          },
        ),
        const SizedBox(height: 12),
        Pianito(e),
      ],
    );
  }

  Widget _oscilador(List osciladores) {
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
    return Column(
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
                    child: _onda(dibujo, ancho),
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
        Perillas(
          children: [
            p('uni', 'Voces', 1, 8, 1, (v) => '${v.round()}'),
            // Con una sola no hay nada que abrir
            p('det', 'Apertura', 0, 100, 1, (v) => '±${v.round()} ct', activa: o['uni'] > 1),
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
    );
  }

  Widget _pestana(int i, String corto, String nombre, bool encendido) => Semantics(
    button: true,
    selected: i == e.osc,
    label: '$nombre, ${encendido ? 'encendido' : 'apagado'}',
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
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: encendido ? Tono.dorado : Tono.borde),
            ),
            const SizedBox(width: 5),
            Text(
              corto,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: i == e.osc ? Tono.crema : Tono.suave),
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
    lienzo.drawRect(Offset.zero & t, Paint()..color = Tono.lienzo);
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

/// El movimiento que se repite, para todo el instrumento.
class _Lfo extends StatelessWidget {
  const _Lfo(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) {
    final c = e.proyecto['ch'][e.canal];
    final Json l = c['lfo'];
    final bool on = l['on'];
    final String destino = l['dest'];
    // Que se alcance a oír al menos una vuelta
    void escuchar() => e.probarSonido((1.5 / e.proyecto['ch'][e.canal]['lfo']['rate'] + e.proyecto['ch'][e.canal]['lfo']['delay']).clamp(.4, 2.0));
    void fijar(String campo, Object v) {
      e.sonido('lfo.$campo', v, vivo: false);
      escuchar();
    }

    Widget p(String nombre, double valor, double desde, double hasta, double salto, String Function(num) texto, ValueChanged<double> mover) =>
        Perilla(
          nombre: nombre,
          valor: valor,
          desde: desde,
          hasta: hasta,
          salto: salto,
          texto: texto,
          activa: on,
          alMover: mover,
          alSoltar: () {
            e.confirmar();
            escuchar();
          },
        );
    final hayPulso = (c['osc'] as List).any((o) => o['on'] && (o['wave'] as String).startsWith('p'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (_, caja) {
            final columnas = caja.maxWidth < 300 ? 3 : 6, ancho = ((caja.maxWidth - (columnas - 1) * 6) / columnas).floorToDouble();
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final MapEntry(key: k, value: (nombre, dibujo)) in _formas.entries)
                  Boton(
                    etiqueta: 'LFO: $nombre',
                    ancho: ancho,
                    marcado: on && l['wave'] == k,
                    color: on && l['wave'] == k ? Tono.rojo : Tono.panel,
                    alTocar: () => fijar('wave', k),
                    child: _onda(dibujo, ancho),
                  ),
                Boton(
                  etiqueta: 'LFO encendido',
                  ancho: ancho,
                  marcado: on,
                  color: on ? Tono.dorado : Tono.panel,
                  alTocar: () => fijar('on', !on),
                  child: Text(
                    on ? 'On' : 'Off',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: on ? Tono.sobreDorado : Tono.crema),
                  ),
                ),
              ],
            );
          },
        ),
        Eleccion(
          titulo: 'Mueve',
          valor: destino,
          opciones: {'pitch': 'Tono', 'vol': 'Volumen', if (hayPulso || destino == 'duty') 'duty': 'Pulso'},
          fondo: Tono.panel,
          alElegir: on ? (String v) => fijar('dest', v) : null,
        ),
        const SizedBox(height: 12),
        Perillas(
          minimo: 2,
          children: [
            // La raíz da más detalle a las lentas
            p('Velocidad', sqrt(l['rate']), sqrt(.1), sqrt(20), .05, (v) => '${(v * v).toStringAsFixed(1).replaceFirst('.', ',')} Hz', (v) {
              e.sonido('lfo.rate', (v * v * 10).round() / 10);
            }),
            p(
              'Cantidad',
              (l['depth'] as num).toDouble(),
              0,
              1,
              .01,
              (v) => destino == 'pitch' ? '±${(12 * v * v).toStringAsFixed(1).replaceFirst('.', ',')} st' : _porciento(v),
              (v) => e.sonido('lfo.depth', v),
            ),
            p('Entrada', (l['delay'] as num).toDouble(), 0, 2, .05, _tiempo, (v) => e.sonido('lfo.delay', v)),
          ],
        ),
      ],
    );
  }
}

const _bandas = ['Graves', 'Medios', 'Agudos'];

/// Tres bandas, que se mueven desde la curva o desde los controles.
class _Ecualizador extends StatefulWidget {
  const _Ecualizador(this.e);
  final Estudio e;

  @override
  State<_Ecualizador> createState() => _EcualizadorState();
}

class _EcualizadorState extends State<_Ecualizador> {
  static const _alto = 170.0;
  Estudio get e => widget.e;
  int? _punto;
  Size _t = Size.zero;

  void _mover(Offset p) {
    final i = _punto;
    if (i != null) e.sonido('eq.$i', _Curva.db(p.dy, _t).round());
  }

  void _soltar() {
    if (_punto == null) return;
    setState(() => _punto = null);
    e.confirmar();
    e.probarSonido();
  }

  int? _cerca(Offset p) {
    // Toda la columna de la banda sirve para agarrarla
    final x = [for (var i = 0; i < 3; i++) (_Curva.x(_Curva.hz[i], _t) - p.dx).abs()];
    final i = x.indexOf(x.reduce(min));
    return (_Curva.y(e.proyecto['ch'][e.canal]['eq'][i], _t) - p.dy).abs() < 52 && x[i] < 60 ? i : null;
  }

  @override
  Widget build(BuildContext context) {
    final db = [for (final x in e.proyecto['ch'][e.canal]['eq']) (x as num).toDouble()];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        LayoutBuilder(
          builder: (_, caja) {
            _t = Size(caja.maxWidth, _alto);
            return Semantics(
              container: true,
              label: 'Curva del ecualizador. Los mismos valores están en los controles de abajo.',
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
                    child: CustomPaint(size: _t, painter: _Curva(db, _punto)),
                  ),
                ),
              ),
            );
          },
        ),
        Perillas(
          children: [
            for (final (i, nombre) in _bandas.indexed)
              Perilla(
                nombre: nombre,
                valor: db[i],
                desde: -12,
                hasta: 12,
                salto: 1,
                texto: (v) => _conSigno(v, 'dB'),
                alMover: (v) => e.sonido('eq.$i', v),
                alSoltar: () {
                  e.confirmar();
                  e.probarSonido();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _Curva extends CustomPainter {
  _Curva(this.bandas, this.punto);
  final List<double> bandas;
  final int? punto;

  /// Las mismas de motor/nucleo/src/sonido/ecualizador.rs
  static const hz = [250.0, 1000.0, 4000.0];
  static const _ancho = .7, _borde = 16.0, _desde = 40.0, _hasta = 16000.0;

  static double x(double f, Size t) => log(f / _desde) / log(_hasta / _desde) * t.width;
  static double y(num db, Size t) => t.height / 2 - db / 12 * (t.height / 2 - _borde);
  static double db(double y, Size t) => ((t.height / 2 - y) / (t.height / 2 - _borde) * 12).clamp(-12.0, 12.0);

  /// Cuánto cambia una banda a una frecuencia, en dB
  static double _mide(int banda, double db, double f) {
    if (db == 0) return 0;
    final g = pow(10, db / 40).toDouble(), w = 2 * pi * hz[banda] / 48000, s = sin(w), c = cos(w);
    final List<double> b, a;
    if (banda == 1) {
      final al = s / (2 * _ancho);
      b = [1 + al * g, -2 * c, 1 - al * g];
      a = [1 + al / g, -2 * c, 1 - al / g];
    } else {
      final v = banda == 0 ? 1 : -1, k = c * v, r = 2 * sqrt(g) * s * sqrt1_2, mas = g + 1, menos = g - 1;
      b = [g * (mas - menos * k + r), v * 2 * g * (menos - mas * k), g * (mas - menos * k - r)];
      a = [mas + menos * k + r, v * -2 * (menos + mas * k), mas + menos * k - r];
    }
    final q = 2 * pi * f / 48000;
    double fuerza(List<double> p) =>
        pow(p[0] + p[1] * cos(q) + p[2] * cos(2 * q), 2).toDouble() + pow(p[1] * sin(q) + p[2] * sin(2 * q), 2).toDouble();
    return 10 * log(fuerza(b) / fuerza(a)) / ln10;
  }

  @override
  void paint(Canvas l, Size t) {
    l.drawRect(Offset.zero & t, Paint()..color = Tono.lienzo);
    for (final v in [-12, -6, 0, 6, 12]) {
      l.drawRect(Rect.fromLTWH(0, y(v, t), t.width, 1), Paint()..color = v == 0 ? Tono.borde : Tono.apagado);
    }
    final curva = Path();
    for (var px = 0.0; px <= t.width; px += 3) {
      final f = _desde * pow(_hasta / _desde, px / t.width);
      var suma = 0.0;
      for (var i = 0; i < 3; i++) {
        suma += _mide(i, bandas[i], f);
      }
      final alto = y(suma, t);
      px == 0 ? curva.moveTo(0, alto) : curva.lineTo(px, alto);
      l.drawRect(Rect.fromLTRB(px, min(alto, y(0, t)), px + 2, max(alto, y(0, t))), Paint()..color = Tono.rojo.withValues(alpha: .6));
    }
    l.drawPath(
      curva,
      Paint()
        ..color = Tono.dorado
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < 3; i++) {
      final p = Offset(x(hz[i], t), y(bandas[i], t));
      l.drawCircle(p, i == punto ? 10 : 7, Paint()..color = i == punto ? Tono.crema : Tono.dorado);
      l.drawCircle(p, 2.5, Paint()..color = const Color(0xff000000));
    }
  }

  @override
  bool shouldRepaint(_Curva v) => true;
}

/// Una octava para probar el instrumento, con el legato a mano.
class Pianito extends StatefulWidget {
  const Pianito(this.e, {super.key});
  final Estudio e;

  @override
  State<Pianito> createState() => _PianitoState();
}

class _PianitoState extends State<Pianito> {
  Estudio get e => widget.e;
  static const _alto = 150.0, _negra = .6;

  /// Semitono y desde qué tecla blanca se dibuja
  static const _blancas = [0, 2, 4, 5, 7, 9, 11, 12], _negras = {1: 1, 3: 2, 6: 4, 8: 5, 10: 6};

  /// Qué nota toca cada dedo
  final _dedos = <int, int>{};
  double _ancho = 0;

  @override
  void dispose() {
    // Avisa recién después: no se puede redibujar mientras se desarma la pantalla
    final l = [..._dedos.values];
    Future.microtask(() => l.forEach(e.soltar));
    super.dispose();
  }

  int _tecla(Offset p) {
    final w = _ancho / 8, x = p.dx.clamp(0.0, _ancho - 1);
    if (p.dy < _alto * _negra) {
      for (final MapEntry(key: s, value: i) in _negras.entries) {
        if ((x - i * w).abs() < w * .33) return s;
      }
    }
    return _blancas[x ~/ w];
  }

  void _apoyar(int dedo, Offset p) {
    final tono = e.octava + _tecla(p), antes = _dedos[dedo];
    if (tono == antes) return;
    _dedos[dedo] = tono;
    // Primero la nueva: con legato, al deslizar el dedo se ligan
    e.apretar(tono);
    if (antes != null && !_dedos.containsValue(antes)) e.soltar(antes);
  }

  void _levantar(int dedo) {
    final tono = _dedos.remove(dedo);
    if (tono != null && !_dedos.containsValue(tono)) e.soltar(tono);
  }

  @override
  Widget build(BuildContext context) {
    final c = e.proyecto['ch'][e.canal];
    final bool legato = c['legato'];
    // A los golpes, que se apagan solos, no hay nada que ligarles
    final tonal = (c['osc'] as List).any((o) => o['on'] && o['sus'] > 0);
    final base = e.octava;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 6,
          children: [
            Boton(
              etiqueta: 'Legato',
              globo: false,
              ancho: 76,
              marcado: legato,
              color: legato ? Tono.dorado : null,
              alTocar: tonal ? () => e.sonido('legato', !legato, vivo: false) : null,
              child: Text(
                'Legato',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: legato ? Tono.sobreDorado : Tono.crema),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Perilla(
                nombre: 'Deslizar',
                valor: c['glide'],
                desde: 0,
                hasta: 1,
                salto: .01,
                texto: _tiempo,
                activa: tonal && legato,
                alMover: (v) => e.sonido('glide', v),
                alSoltar: e.confirmar,
              ),
            ),
            const SizedBox(width: 2),
            for (final (nombre, signo, cuanto) in [('Una octava más grave', '−', -1), ('Una octava más aguda', '+', 1)])
              Boton(
                etiqueta: nombre,
                ancho: 44,
                alTocar: (cuanto < 0 ? base > 24 : base < 84) ? () => e.moverOctava(cuanto) : null,
                child: Text(signo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        LayoutBuilder(
          builder: (_, caja) {
            _ancho = caja.maxWidth;
            final w = _ancho / 8;
            return RawGestureDetector(
              gestures: {Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(() => Agarre(vale: (_) => true), (_) {})},
              child: Listener(
                onPointerDown: (t) => _apoyar(t.pointer, t.localPosition),
                onPointerMove: (t) {
                  if (_dedos.containsKey(t.pointer)) _apoyar(t.pointer, t.localPosition);
                },
                onPointerUp: (t) => _levantar(t.pointer),
                onPointerCancel: (t) => _levantar(t.pointer),
                child: SizedBox(
                  height: _alto,
                  child: ValueListenableBuilder(
                    valueListenable: e.teclas,
                    builder: (_, apretadas, _) => Stack(
                      children: [
                        for (final (i, s) in _blancas.indexed)
                          Positioned(left: i * w, width: w, top: 0, bottom: 0, child: _dibujar(base + s, false, apretadas)),
                        for (final MapEntry(key: s, value: i) in _negras.entries)
                          Positioned(left: (i - .31) * w, width: w * .62, top: 0, height: _alto * _negra, child: _dibujar(base + s, true, apretadas)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _dibujar(int tono, bool negra, List<int> apretadas) {
    final si = apretadas.contains(tono);
    return Semantics(
      button: true,
      label: 'Tecla ${nombreDeNota(tono)}',
      excludeSemantics: true,
      onTap: () => e.sonar(tono),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.only(bottom: 8),
        alignment: Alignment.bottomCenter,
        decoration: BoxDecoration(
          color: si ? Tono.dorado : (negra ? const Color(0xff1b0a0d) : const Color(0xfff4efe4)),
          border: negra ? Border.all(color: Tono.borde) : null,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(7)),
        ),
        child: !negra && tono % 12 == 0
            ? Text(
                nombreDeNota(tono),
                style: const TextStyle(color: Color(0xff8e1b2e), fontSize: 13, fontWeight: FontWeight.w600),
              )
            : null,
      ),
    );
  }
}

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../curva.dart';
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
  'sine': ('Sinusoidal', 'M2 9C6 1 11 1 15 9S24 17 28 9S37 1 41 9'),
  'saw': ('Sierra', 'M2 15L21 3V15L40 3V15'),
  'noise': ('Ruido', 'M2 9V3H5V13H8V6H10V15H15V4H18V11H22V3H24V14H29V7H32V15H35V5H39V12H42'),
  'metal': ('Metálico', 'M2 15V3H4V15H8V3H10V15H16V3H18V15H22V3H24V15H30V3H32V15H36V3H38V15H42'),
};
const _arpegios = {'none': 'Sin arpegio', 'oct': 'Octava', 'maj': 'Mayor', 'min': 'Menor', 'sus': 'Suspendido', 'sept': 'Séptima'};

String _porciento(num v) => '${(v * 100).round()} %';
String _conSigno(num v, String unidad) => '${v > 0 ? '+' : ''}${v.round()} $unidad';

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
      ('ENV', 'Envelope 2', c['mod']['on'] as bool),
      ('LFO', 'LFO', c['lfo']['on'] as bool),
      ('EQ', 'Ecualizador', _actua(c['eq'])),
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
            3 => _Modulacion(e),
            4 => _Lfo(e),
            5 => _Ecualizador(e, key: ValueKey(e.canal), leer: () => e.proyecto['ch'][e.canal]['eq'], poner: e.sonido),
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
    Widget p(
      String campo,
      String nombre,
      double desde,
      double hasta,
      double salto,
      String Function(num) texto, {
      bool activa = true,
      List<double> trabas = const [],
    }) => Knob(
      trabas: trabas,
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
        Row(
          spacing: 6,
          children: [
            Expanded(
              child: Desplegable(
                etiqueta: 'Tipo de onda',
                valor: o['wave'] as String,
                opciones: {for (final MapEntry(key: k, value: (nombre, _)) in _ondas.entries) k: nombre},
                dibujo: (k) => _onda(_ondas[k]!.$2, 56),
                alElegir: (v) => e.oscilador('wave', v, vivo: false),
              ),
            ),
            // Tiene que quedar al menos uno
            _encender(
              'Oscilador ${e.osc + 1} encendido',
              on,
              on && osciladores.where((x) => x['on']).length < 2 ? null : () => e.oscilador('on', !on, vivo: false),
            ),
          ],
        ),
        Knobs(
          children: [
            p('vol', 'Vol.', 0, 1, .01, _porciento),
            p('semi', 'Tono', -24, 24, 1, (v) => _conSigno(v, 'st'), trabas: const [-12, 12]),
            p('fine', 'Fino', -50, 50, 1, (v) => _conSigno(v, 'ct')),
            p('uni', 'Voces', 1, 8, 1, (v) => '${v.round()}'),
            // Con una sola no hay nada que abrir
            p('det', 'Apertura', 0, 100, 1, (v) => '±${v.round()} ct', activa: o['uni'] > 1),
            p('slide', 'Barrido', -36, 36, 1, (v) => _conSigno(v, 'st')),
            p('vib', 'Vibrato', 0, 1, .05, _porciento),
          ],
        ),
        EditorDeEnvelope(
          key: ValueKey(('osc', e.canal, e.osc)),
          etiqueta: 'Envelope del oscilador',
          activa: on,
          leer: () => e.proyecto['ch'][e.canal]['osc'][e.osc],
          alCambiar: e.oscilador,
          alSoltar: () {
            e.confirmar();
            e.probarSonido();
          },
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
        _abrirEcualizador(_actua(o['eq'])),
        if (e.eqAbierto)
          Opacity(
            opacity: on ? 1 : .4,
            child: IgnorePointer(
              ignoring: !on,
              child: _Ecualizador(
                e,
                key: ValueKey(('eq', e.canal, e.osc)),
                de: ' del oscilador ${e.osc + 1}',
                leer: () => e.proyecto['ch'][e.canal]['osc'][e.osc]['eq'],
                poner: e.oscilador,
              ),
            ),
          ),
      ],
    );
  }

  /// El renglón que muestra o guarda el ecualizador del oscilador
  Widget _abrirEcualizador(bool encendido) => Semantics(
    button: true,
    expanded: e.eqAbierto,
    label: 'Ecualizador del oscilador ${e.osc + 1}, ${encendido ? 'encendido' : 'apagado'}',
    excludeSemantics: true,
    onTap: e.abrirEq,
    child: Material(
      color: Tono.boton,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Tono.borde),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: e.abrirEq,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: 10,
            children: [
              const Expanded(child: Text('Ecualizador', style: TextStyle(fontSize: 16))),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: encendido ? Tono.dorado : Tono.borde),
              ),
              Icon(e.eqAbierto ? Icons.expand_less : Icons.expand_more, color: Tono.suave),
            ],
          ),
        ),
      ),
    ),
  );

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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: encendido ? Tono.dorado : Tono.borde),
            ),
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

Widget _encender(String etiqueta, bool on, VoidCallback? alTocar) => Boton(
  etiqueta: etiqueta,
  ancho: 76,
  marcado: on,
  color: on ? Tono.dorado : Tono.panel,
  alTocar: alTocar,
  child: Text(
    on ? 'On' : 'Off',
    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: on ? Tono.sobreDorado : Tono.crema),
  ),
);

/// A cuáles osciladores mueve el LFO o el envelope 2. Los apagados no se pueden elegir
class _Cuales extends StatelessWidget {
  const _Cuales(this.e, this.que, {required this.activa, required this.alCambiar});
  final Estudio e;

  /// `lfo` o `mod`
  final String que;
  final bool activa;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    final c = e.proyecto['ch'][e.canal];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        const Text('Osciladores', style: TextStyle(color: Tono.suave, fontSize: 14)),
        Row(
          spacing: 6,
          children: [
            for (var i = 0; i < 3; i++)
              if (c['osc'][i]['on'] == true && c[que]['osc'][i] == true case final bool si)
                Expanded(
                  child: Boton(
                    etiqueta: 'Mueve el oscilador ${i + 1}',
                    globo: false,
                    ancho: double.infinity,
                    marcado: si,
                    color: si ? Tono.rojo : Tono.panel,
                    alTocar: activa && c['osc'][i]['on']
                        ? () {
                            e.sonido('$que.osc.$i', !si, vivo: false);
                            alCambiar();
                          }
                        : null,
                    child: Text('Osc ${i + 1}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

/// La segunda envolvente: una curva que mueve varias cosas a la vez.
class _Modulacion extends StatelessWidget {
  const _Modulacion(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) {
    final c = e.proyecto['ch'][e.canal];
    final Json m = c['mod'];
    final bool on = m['on'];
    // Los que mueve
    final prendidos = [
      for (final (i, o) in (c['osc'] as List).indexed)
        if (o['on'] && m['osc'][i]) o,
    ];
    final hayPulso = prendidos.any((o) => (o['wave'] as String).startsWith('p'));
    void escuchar() {
      final m = e.proyecto['ch'][e.canal]['mod'];
      final num t = m['delay'] + m['attack'] + m['hold'] + m['decay'];
      e.probarSonido((t + .1).clamp(.4, 4.0).toDouble());
    }

    Widget p(
      String campo,
      String nombre,
      double tope,
      double salto,
      String Function(num) texto, {
      bool sirve = true,
      List<double> trabas = const [],
    }) => Knob(
      trabas: trabas,
      nombre: nombre,
      valor: m[campo],
      desde: -tope,
      hasta: tope,
      salto: salto,
      texto: texto,
      activa: on && (sirve || m[campo] != 0),
      alMover: (v) => e.sonido('mod.$campo', v),
      alSoltar: () {
        e.confirmar();
        escuchar();
      },
    );
    String cuanto(num v) => _conSigno(v * 100, '%');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 6,
          children: [
            Expanded(
              child: _Cuales(e, 'mod', activa: on, alCambiar: escuchar),
            ),
            _encender('Envelope 2 encendido', on, () {
              e.sonido('mod.on', !on, vivo: false);
              escuchar();
            }),
          ],
        ),
        EditorDeEnvelope(
          key: ValueKey(('mod', e.canal)),
          etiqueta: 'Envelope 2',
          larga: true,
          activa: on,
          leer: () => e.proyecto['ch'][e.canal]['mod'],
          alCambiar: (campo, v) => e.sonido('mod.$campo', v),
          alSoltar: () {
            e.confirmar();
            escuchar();
          },
        ),
        const Text('Mueve', style: TextStyle(color: Tono.suave, fontSize: 14)),
        Knobs(
          children: [
            p('pitch', 'Tono', 36, 1, (v) => _conSigno(v, 'st'), trabas: const [-24, -12, 12, 24]),
            p('vol', 'Volumen', 1, .05, cuanto),
            // Lo que ahora no tiene qué mover queda apagado
            p('duty', 'Pulso', 1, .05, cuanto, sirve: hayPulso),
            p('det', 'Apertura', 1, .05, (v) => _conSigno(v * 100, 'ct'), sirve: prendidos.any((o) => o['uni'] > 1)),
            p('lfo', 'LFO', 1, .05, cuanto, sirve: c['lfo']['on']),
          ],
        ),
      ],
    );
  }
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
    void escuchar() {
      final l = e.proyecto['ch'][e.canal]['lfo'];
      e.probarSonido((1.5 / l['rate'] + l['delay']).clamp(.4, 2.0));
    }

    void soltar() {
      e.confirmar();
      escuchar();
    }

    void fijar(String campo, Object v) {
      e.sonido('lfo.$campo', v, vivo: false);
      escuchar();
    }

    Widget p(String nombre, double valor, double desde, double hasta, double salto, String Function(num) texto, ValueChanged<double> mover) =>
        Knob(nombre: nombre, valor: valor, desde: desde, hasta: hasta, salto: salto, texto: texto, activa: on, alMover: mover, alSoltar: soltar);
    final hayPulso = (c['osc'] as List).indexed.any((o) => o.$2['on'] && l['osc'][o.$1] && (o.$2['wave'] as String).startsWith('p'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 6,
          children: [
            Expanded(
              child: _Cuales(e, 'lfo', activa: on, alCambiar: escuchar),
            ),
            _encender('LFO encendido', on, () => fijar('on', !on)),
          ],
        ),
        const SizedBox(height: 10),
        EditorDeMediaOnda(
          key: ValueKey(('lfo', e.canal)),
          activa: on,
          leer: () => e.proyecto['ch'][e.canal]['lfo']['half'],
          alCambiar: (v, {vivo = true}) => vivo ? e.sonido('lfo.half', v) : fijar('half', v),
          alSoltar: soltar,
        ),
        Eleccion(
          titulo: 'Mueve',
          valor: destino,
          opciones: {'pitch': 'Tono', 'vol': 'Volumen', if (hayPulso || destino == 'duty') 'duty': 'Pulso'},
          fondo: Tono.panel,
          alElegir: on ? (String v) => fijar('dest', v) : null,
        ),
        const SizedBox(height: 12),
        Knobs(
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
            p('Entrada', (l['delay'] as num).toDouble(), 0, 2, .05, enTiempo, (v) => e.sonido('lfo.delay', v)),
          ],
        ),
      ],
    );
  }
}

/// Los tipos de banda: clave en el archivo, nombre y dibujo
const _tipos = {
  'hp': ('Corte de graves', 'M3 16C9 16 11 6 19 6H41'),
  'ls': ('Graves', 'M3 4H13C20 4 20 13 27 13H41'),
  'bell': ('Campana', 'M3 14H9C17 14 18 4 22 4S27 14 35 14H41'),
  'hs': ('Agudos', 'M3 13H17C24 13 24 4 31 4H41'),
  'lp': ('Corte de agudos', 'M3 6H25C33 6 35 16 41 16'),
  'notch': ('Muesca', 'M3 5H13C20 5 21 11 22 16C23 11 24 5 31 5H41'),
};

/// Si un ecualizador cambia algo: los cortes y la muesca actúan siempre
bool _actua(List eq) => eq.any((b) => b['db'] != 0 || !['ls', 'bell', 'hs'].contains(b['type']));
bool _esCorte(Json b) => b['type'] == 'hp' || b['type'] == 'lp';
double _enDb(num q) => 20 * log(q) / ln10;

/// Tres bandas: cada una se arrastra a lo ancho (la frecuencia) y a lo alto.
class _Ecualizador extends StatefulWidget {
  const _Ecualizador(this.e, {super.key, this.de = '', required this.leer, required this.poner});
  final Estudio e;

  /// De quién es, para los lectores de pantalla
  final String de;
  final List Function() leer;
  final void Function(String campo, Object valor, {bool vivo}) poner;

  @override
  State<_Ecualizador> createState() => _EcualizadorState();
}

class _EcualizadorState extends State<_Ecualizador> {
  static const _alto = 180.0;
  Estudio get e => widget.e;
  int _banda = 0;
  bool _agarrada = false, _movio = false;
  Size _t = Size.zero;
  List get _bandas => widget.leer();

  void _poner(String campo, Object v, {bool vivo = true}) => widget.poner('eq.$_banda.$campo', v, vivo: vivo);

  void _mover(Offset p) {
    if (!_agarrada) return;
    _movio = true;
    final f = _Curva.frecuencia(p.dx, _t), db = _Curva.db(p.dy, _t);
    final Json b = _bandas[_banda];
    // Cerca de 0 dB se acomoda solo
    final justo = db.abs() < .6 ? 0 : (db * 10).round() / 10;
    _poner('hz', _redonda(f));
    if (_esCorte(b)) {
      _poner('q', pow(10, justo / 20));
    } else if (b['type'] != 'notch') {
      _poner('db', justo);
    }
  }

  static num _redonda(num f) => f < 1000 ? f.round() : (f / 10).round() * 10;

  void _soltar() {
    if (!_agarrada) return;
    setState(() => _agarrada = false);
    if (_movio) {
      e.confirmar();
      e.probarSonido();
    }
    _movio = false;
  }

  int? _cerca(Offset p) {
    // Si están encimadas, primero la elegida
    final d = [for (var i = 0; i < 3; i++) (_Curva.punto(_bandas[i], _t) - p).distance - (i == _banda ? 6 : 0)];
    final i = d.indexOf(d.reduce(min));
    return d[i] < 46 ? i : null;
  }

  @override
  Widget build(BuildContext context) {
    final Json b = _bandas[_banda];
    final String tipo = b['type'];
    Widget p(String nombre, double valor, double desde, double hasta, double salto, String Function(num) texto, ValueChanged<double> mover) => Knob(
      nombre: nombre,
      valor: valor,
      desde: desde,
      hasta: hasta,
      salto: salto,
      texto: texto,
      alMover: mover,
      alSoltar: () {
        e.confirmar();
        e.probarSonido();
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (_, caja) {
            _t = Size(caja.maxWidth, _alto);
            return Semantics(
              container: true,
              label: 'Curva del ecualizador${widget.de}. Los valores de la banda elegida están en los controles de abajo.',
              child: RawGestureDetector(
                gestures: {
                  Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(
                    () => Agarre(vale: (p) => _cerca(p) != null),
                    (a) => a.vale = (p) => _cerca(p) != null,
                  ),
                },
                child: Listener(
                  onPointerDown: (t) {
                    final i = _cerca(t.localPosition);
                    if (t.buttons != kPrimaryButton || i == null || _agarrada) return;
                    setState(() {
                      _banda = i;
                      _agarrada = true;
                    });
                  },
                  onPointerMove: (t) => _mover(t.localPosition),
                  onPointerUp: (_) => _soltar(),
                  onPointerCancel: (_) => _soltar(),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CustomPaint(size: _t, painter: _Curva(_bandas, _banda, _agarrada)),
                  ),
                ),
              ),
            );
          },
        ),
        Eleccion(
          titulo: 'Banda',
          valor: _banda,
          opciones: const {0: '1', 1: '2', 2: '3'},
          fondo: Tono.panel,
          alElegir: (int i) => setState(() => _banda = i),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, caja) {
            final columnas = caja.maxWidth < 300 ? 3 : 6, ancho = ((caja.maxWidth - (columnas - 1) * 6) / columnas).floorToDouble();
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final MapEntry(key: k, value: (nombre, dibujo)) in _tipos.entries)
                  Boton(
                    etiqueta: nombre,
                    ancho: ancho,
                    marcado: tipo == k,
                    color: tipo == k ? Tono.rojo : Tono.panel,
                    alTocar: () {
                      _poner('type', k, vivo: false);
                      e.probarSonido();
                    },
                    child: _onda(dibujo, ancho),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Knobs(
          children: [
            // De a octavas
            p('Frecuencia', log(b['hz']) / ln2, log(40) / ln2, log(16000) / ln2, .05, (v) => _hz(_redonda(pow(2, v))), (v) {
              _poner('hz', _redonda(pow(2, v)).clamp(40, 16000));
            }),
            if (_esCorte(b))
              p('Resonancia', _enDb(b['q']), -12, 12, .5, _decibeles, (v) => _poner('q', pow(10, v / 20)))
            else if (tipo != 'notch')
              p('Ganancia', (b['db'] as num).toDouble(), -12, 12, .5, _decibeles, (v) => _poner('db', v)),
            if (tipo == 'bell' || tipo == 'notch')
              p('Ancho', -log(b['q']) / ln2, -3, 2, .05, (v) => '${_octavas(pow(2, -v)).toStringAsFixed(1).replaceFirst('.', ',')} oct', (v) {
                _poner('q', pow(2, -v));
              }),
          ],
        ),
      ],
    );
  }

  static String _decibeles(num v) {
    final x = (v * 10).round() / 10;
    return '${x > 0 ? '+' : ''}${x % 1 == 0 ? x.round() : '$x'.replaceFirst('.', ',')} dB';
  }

  static String _hz(num f) => f < 1000 ? '${f.round()} Hz' : '${(f / 1000).toStringAsFixed(1).replaceFirst('.', ',')} kHz';
  static double _octavas(num q) {
    final x = 1 / (2 * q);
    return 2 / ln2 * log(x + sqrt(x * x + 1));
  }
}

class _Curva extends CustomPainter {
  _Curva(this.bandas, this.elegida, this.agarrada);
  final List bandas;
  final int elegida;
  final bool agarrada;

  static const _margen = 12.0, _borde = 16.0, _desde = 40.0, _hasta = 16000.0;

  static double x(num f, Size t) => _margen + log(f / _desde) / log(_hasta / _desde) * (t.width - _margen * 2);
  static double frecuencia(double x, Size t) => _desde * pow(_hasta / _desde, ((x - _margen) / (t.width - _margen * 2)).clamp(0.0, 1.0)).toDouble();
  static double y(num db, Size t) => t.height / 2 - db / 12 * (t.height / 2 - _borde);
  static double db(double y, Size t) => ((t.height / 2 - y) / (t.height / 2 - _borde) * 12).clamp(-12.0, 12.0);
  static Offset punto(Json b, Size t) =>
      Offset(x(b['hz'], t), y(_esCorte(b) ? _enDb(b['q']).clamp(-12, 12) : (b['type'] == 'notch' ? 0 : b['db']), t));

  /// Cuánto cambia una banda a una frecuencia, en dB: las fórmulas de motor/nucleo/src/sonido/ecualizador.rs
  static double mide(Json banda, double f) {
    final String tipo = banda['type'];
    final g = pow(10, banda['db'] / 40).toDouble(), w = 2 * pi * banda['hz'] / 48000, c = cos(w), al = sin(w) / (2 * banda['q']);
    final List<double> b, a;
    if (tipo == 'bell') {
      b = [1 + al * g, -2 * c, 1 - al * g];
      a = [1 + al / g, -2 * c, 1 - al / g];
    } else if (tipo == 'notch') {
      b = [1, -2 * c, 1];
      a = [1 + al, -2 * c, 1 - al];
    } else if (_esCorte(banda)) {
      final v = tipo == 'hp' ? 1 : -1, k = 1 + c * v;
      b = [k / 2, -v * k, k / 2];
      a = [1 + al, -2 * c, 1 - al];
    } else {
      final v = tipo == 'ls' ? 1 : -1, k = c * v, r = 2 * sqrt(g) * al, mas = g + 1, menos = g - 1;
      b = [g * (mas - menos * k + r), v * 2 * g * (menos - mas * k), g * (mas - menos * k - r)];
      a = [mas + menos * k + r, v * -2 * (menos + mas * k), mas + menos * k - r];
    }
    final q = 2 * pi * f / 48000;
    double fuerza(List<double> p) =>
        pow(p[0] + p[1] * cos(q) + p[2] * cos(2 * q), 2).toDouble() + pow(p[1] * sin(q) + p[2] * sin(2 * q), 2).toDouble();
    return 10 * log(max(1e-12, fuerza(b)) / fuerza(a)) / ln10;
  }

  @override
  void paint(Canvas l, Size t) {
    l.drawRect(Offset.zero & t, Paint()..color = Tono.lienzo);
    for (final v in [-12, -6, 0, 6, 12]) {
      l.drawRect(Rect.fromLTWH(0, y(v, t), t.width, 1), Paint()..color = v == 0 ? Tono.borde : Tono.apagado);
    }
    for (final f in [100, 1000, 10000]) {
      l.drawRect(Rect.fromLTWH(x(f, t), 0, 1, t.height), Paint()..color = Tono.apagado);
    }
    final curva = Path();
    for (var px = 0.0; px <= t.width; px += 2) {
      // Hasta los bordes, también fuera de lo que se puede elegir
      final f = _desde * pow(_hasta / _desde, (px - _margen) / (t.width - _margen * 2)).toDouble();
      var suma = 0.0;
      for (final Json b in bandas) {
        suma += mide(b, f);
      }
      final alto = y(suma.clamp(-60, 60), t);
      px == 0 ? curva.moveTo(0, alto) : curva.lineTo(px, alto);
    }
    l.drawPath(
      Path.from(curva)
        ..lineTo(t.width, t.height)
        ..lineTo(0, t.height)
        ..close(),
      relleno(0, t.height),
    );
    l.drawPath(
      curva,
      Paint()
        ..color = Tono.dorado
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // La elegida va arriba de las otras
    for (final i in [0, 1, 2]..sort((a, b) => (a == elegida ? 1 : 0) - (b == elegida ? 1 : 0))) {
      final p = punto(bandas[i], t), si = i == elegida;
      l.drawCircle(p, si && agarrada ? 13 : 10, Paint()..color = si ? Tono.crema : Tono.dorado);
      final numero = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xff000000)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      numero.paint(l, p - Offset(numero.width / 2, numero.height / 2));
      numero.dispose();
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
                texto: enTiempo,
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

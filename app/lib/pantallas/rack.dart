import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../estudio.dart';
import '../iconos.dart';
import '../motor.dart';
import '../notas.dart';
import '../piezas.dart';
import '../tema.dart';
import '../visualizador.dart';
import 'instrumento.dart';
import 'mixer.dart';

class Rack extends StatelessWidget {
  const Rack(this.e, {super.key, required this.alPiano});
  final Estudio e;

  /// Abre el piano roll con el instrumento elegido
  final VoidCallback alPiano;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                e.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: -.8),
              ),
            ),
            Text('BPM', style: TextStyle(color: Tono.suave, fontSize: 14)),
            const SizedBox(width: 8),
            Numero(etiqueta: 'Tempo en BPM', valor: (e.proyecto['bpm'] as num).round(), alCambiar: (v) => e.editar('bpm', {'valor': v})),
          ],
        ),
      ),
      _Transporte(e),
      Expanded(
        child: Pagina(
          ancho: 1200,
          children: [
            Seccion(
              children: [
                _Patrones(e),
                const SizedBox(height: 10),
                _Herramientas(e),
                const SizedBox(height: 8),
                Perilla(
                  nombre: 'Swing',
                  valor: e.proyecto['swing'],
                  desde: 0,
                  hasta: 1,
                  salto: .05,
                  texto: (v) => '${(v * 100).round()} %',
                  alMover: (v) => e.editar('swing', {'valor': v, 'vivo': true}),
                  alSoltar: e.confirmar,
                ),
                const SizedBox(height: 4),
                _Pasos(e, alPiano),
                Renglon(
                  icono: Icono.mas,
                  texto: 'Canal',
                  alTocar: (e.proyecto['ch'] as List).length < 16 ? () => e.cambiarCanales('agregar_canal') : null,
                ),
              ],
            ),
            Mixer(e),
            Instrumento(e),
          ],
        ),
      ),
    ],
  );
}

class _Transporte extends StatelessWidget {
  const _Transporte(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: Tono.hondo)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: LayoutBuilder(
        builder: (_, caja) {
          // El visualizador ocupa lo que sobra. En el teléfono los botones se angostan para dejarle lugar, y si
          // ni así entra va abajo
          final ancho = caja.maxWidth < 430 ? 44.0 : 52.0, junto = caja.maxWidth >= 330;
          final fila = Row(
            children: [
              Boton(
                ancho: ancho,
                color: Tono.acento,
                etiqueta: e.sonando ? 'Parar' : 'Tocar',
                alTocar: e.tocar,
                child: Dibujo(e.sonando ? Icono.parar : Icono.tocar, color: Tono.sobreAcento, lado: 28),
              ),
              const SizedBox(width: 6),
              Boton(
                ancho: ancho,
                color: e.cancion ? Tono.cancion : Tono.acento,
                etiqueta: e.cancion ? 'Suena la canción' : 'Suena el patrón',
                alTocar: e.cambiarModo,
                child: Text(
                  e.cancion ? 'C' : 'P',
                  style: TextStyle(color: Tono.sobreAcento, fontWeight: FontWeight.w600, fontSize: 20),
                ),
              ),
              const SizedBox(width: 6),
              Boton(etiqueta: 'Metrónomo', marcado: e.metronomo, ancho: 84, alTocar: e.alternarMetronomo, child: Cuenta(e)),
              const SizedBox(width: 6),
              Expanded(child: junto ? Visualizador(e) : const SizedBox()),
              const SizedBox(width: 6),
              Boton(ancho: ancho, etiqueta: 'Deshacer', alTocar: e.puedeDeshacer ? e.deshacer : null, child: const Dibujo(Icono.deshacer)),
              const SizedBox(width: 6),
              Boton(ancho: ancho, etiqueta: 'Rehacer', alTocar: e.puedeRehacer ? e.rehacer : null, child: const Dibujo(Icono.rehacer)),
            ],
          );
          return junto ? fila : Column(spacing: 6, children: [fila, Visualizador(e, alto: 40)]);
        },
      ),
    ),
  );
}

class _Patrones extends StatefulWidget {
  const _Patrones(this.e);
  final Estudio e;

  @override
  State<_Patrones> createState() => _PatronesState();
}

class _PatronesState extends State<_Patrones> {
  Estudio get e => widget.e;
  final _nombre = TextEditingController();

  /// El patrón al que se le está cambiando el nombre
  int? _cual;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _terminar() {
    final i = _cual, n = _nombre.text.trim();
    if (i == null) return;
    setState(() => _cual = null);
    if (n.isNotEmpty && i < e.patrones.length && n != e.patrones[i]['name']) e.editar('nombrar_patron', {'patron': i, 'nombre': n});
  }

  void _lapiz() {
    if (_cual != null) return _terminar();
    final String n = e.patrones[e.patron]['name'];
    _nombre.value = TextEditingValue(
      text: n,
      selection: TextSelection(baseOffset: 0, extentOffset: n.length),
    );
    setState(() => _cual = e.patron);
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) => _terminar(),
    child: Row(
      children: [
        Expanded(
          child: _cual != null
              ? Semantics(
                  label: 'Nombre del patrón',
                  child: TextField(
                    controller: _nombre,
                    autofocus: true,
                    maxLength: 16,
                    decoration: const InputDecoration(counterText: ''),
                    onSubmitted: (_) => _terminar(),
                  ),
                )
              : Desplegable(
                  etiqueta: 'Patrón',
                  valor: e.patron,
                  opciones: {for (final (i, p) in e.patrones.indexed) i: p['name']},
                  alElegir: e.elegirPatron,
                ),
        ),
        const SizedBox(width: 6),
        Boton(etiqueta: 'Cambiar el nombre del patrón', marcado: _cual != null, alTocar: _lapiz, child: const Dibujo(Icono.lapiz)),
        const SizedBox(width: 6),
        Boton(etiqueta: 'Agregar patrón', alTocar: e.patrones.length < 64 ? e.agregarPatron : null, child: const Dibujo(Icono.mas)),
      ],
    ),
  );
}

class _Herramientas extends StatelessWidget {
  const _Herramientas(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) {
    final String quien = e.proyecto['ch'][e.canal]['name'];
    final enLoop = e.patrones[e.patron]['lp'][e.canal] == true;
    Widget b(Icono i, String etiqueta, VoidCallback? f, {bool? marcado}) => Expanded(
      child: Boton(
        etiqueta: etiqueta,
        ancho: double.infinity,
        marcado: marcado,
        alTocar: f,
        child: Dibujo(i, color: marcado == true ? Tono.acento : Tono.texto),
      ),
    );
    return Row(
      spacing: 6,
      children: [
        b(Icono.copiar, 'Copiar patrón', () {
          e.alPatron('copiar_patron');
          e.decir('Patrón copiado');
        }),
        b(Icono.pegar, 'Pegar patrón', e.puedePegarPatron ? () => e.alPatron('pegar_patron') : null),
        b(Icono.azar, 'Notas al azar en $quien', () => e.alPatron('azar', {'canal': e.canal, 'semilla': Random().nextInt(1 << 32)})),
        b(Icono.repetir, 'Loop: repetir $quien hasta completar el patrón', () => e.alPatron('loop', {'canal': e.canal}), marcado: enLoop),
        b(Icono.vaciar, 'Vaciar patrón', () => e.alPatron('vaciar_patron')),
      ],
    );
  }
}

/// Las filas de instrumentos con sus cajitas.
class _Pasos extends StatefulWidget {
  const _Pasos(this.e, this.alPiano);
  final Estudio e;
  final VoidCallback alPiano;

  @override
  State<_Pasos> createState() => _PasosState();
}

class _PasosState extends State<_Pasos> {
  Estudio get e => widget.e;
  final _x = ScrollController();
  double _ancho = 20;
  int _patron = 0;

  /// Lo que se pinta arrastrando con el mouse: fila, si pone o saca, y el último paso
  ({int canal, bool poner})? _trazo;

  static const _alto = 52.0;

  @override
  void initState() {
    super.initState();
    _patron = e.patron;
    e.pulso.addListener(_acompanar);
  }

  @override
  void didUpdateWidget(_Pasos viejo) {
    super.didUpdateWidget(viejo);
    if (_patron != e.patron) {
      _patron = e.patron;
      if (_x.hasClients) _x.jumpTo(0);
    }
  }

  @override
  void dispose() {
    e.pulso.removeListener(_acompanar);
    _x.dispose();
    super.dispose();
  }

  /// La vista sigue al paso que suena, salvo que se haya deslizado a mano
  void _acompanar() {
    final s = e.pulso.paso;
    if (s < 0 || e.deslizado || !e.seguir || _trazo != null || !_x.hasClients) return;
    final p = _x.position, x = s * _ancho;
    if (x < p.pixels - 2 || x + _ancho > p.pixels + p.viewportDimension + 2) _x.jumpTo(min(x, p.maxScrollExtent));
  }

  int _paso(Offset o, int cuantos) => (o.dx / _ancho).floor().clamp(0, cuantos - 1);

  // Con el dedo se desliza y se toca; con el mouse se pinta arrastrando, y el botón derecho borra
  void _apoyar(PointerDownEvent t, int c, int cuantos) {
    if (t.kind != PointerDeviceKind.mouse) return;
    final s = _paso(t.localPosition, cuantos);
    if (t.buttons == kSecondaryButton) {
      _trazo = (canal: c, poner: false);
      if (e.hay(c, s)) e.pintar(c, s, false);
    } else if (t.buttons == kPrimaryButton) {
      _trazo = (canal: c, poner: e.cajita(c, s, vivo: true));
    }
  }

  void _pasar(PointerMoveEvent t, int cuantos) {
    final z = _trazo;
    if (z == null) return;
    final s = _paso(t.localPosition, cuantos);
    if (e.hay(z.canal, s) != z.poner) e.pintar(z.canal, s, z.poner);
  }

  void _soltar() {
    if (_trazo == null) return;
    _trazo = null;
    e.confirmar();
  }

  @override
  Widget build(BuildContext context) {
    final canales = e.proyecto['ch'] as List, p = e.patrones[e.patron];
    final int largo = p['len'], cuantos = min(1024, largo + 16);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Column(
            children: [
              for (var c = 0; c < canales.length; c++)
                _Nombre(
                  nombre: canales[c]['name'],
                  elegido: c == e.canal,
                  solo: canales[c]['solo'],
                  suena: e.proyecto['suena'][c],
                  enLoop: p['lp'][c],
                  alTocar: () => e.tocarCanal(c),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (_, caja) {
              // En el teléfono entran 16; en pantallas anchas, las que quepan
              _ancho = caja.maxWidth / max(16, caja.maxWidth ~/ 44);
              return Column(
                children: [
                  NotificationListener<UserScrollNotification>(
                    onNotification: (n) {
                      if (n.direction != ScrollDirection.idle) e.deslizado = true;
                      return false;
                    },
                    child: SingleChildScrollView(
                      controller: _x,
                      scrollDirection: Axis.horizontal,
                      child: Column(
                        children: [
                          for (var c = 0; c < canales.length; c++)
                            Opacity(opacity: e.proyecto['suena'][c] ? 1 : .4, child: _fila(c, canales[c], p, cuantos, caja.maxWidth)),
                        ],
                      ),
                    ),
                  ),
                  BarraX(_x, etiqueta: 'Desplazar los pasos', alArrastrar: () => e.deslizado = true),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _fila(int c, Json canal, Json p, int cuantos, double visible) {
    final medida = Size(_ancho * cuantos, _alto);
    if (p['m'][c]) {
      return Semantics(
        button: true,
        label: 'Melodía de ${canal['name']}',
        child: GestureDetector(
          onTap: () {
            e.elegirCanal(c);
            widget.alPiano();
          },
          child: CustomPaint(size: medida, painter: _Melodia(p, c, cuantos, e.pulso)),
        ),
      );
    }
    return Semantics(
      container: true,
      label: 'Pasos de ${canal['name']}',
      child: Listener(
        onPointerDown: (t) => _apoyar(t, c, cuantos),
        onPointerMove: (t) => _pasar(t, cuantos),
        onPointerUp: (_) => _soltar(),
        onPointerCancel: (_) => _soltar(),
        child: GestureDetector(
          supportedDevices: PointerDeviceKind.values.toSet()..remove(PointerDeviceKind.mouse),
          onTapUp: (t) => e.cajita(c, _paso(t.localPosition, cuantos)),
          child: CustomPaint(size: medida, painter: _Cajitas(p, c, canal['base'], cuantos, _x, visible, e.pulso)),
        ),
      ),
    );
  }
}

class _Nombre extends StatelessWidget {
  const _Nombre({required this.nombre, required this.elegido, required this.solo, required this.suena, required this.enLoop, required this.alTocar});
  final String nombre;
  final bool elegido, solo, suena, enLoop;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final tinta = elegido ? Tono.fondo : Tono.texto;
    return Semantics(
      button: true,
      selected: elegido,
      label: '$nombre${solo ? ', solo' : ''}${enLoop ? ', en loop' : ''}',
      excludeSemantics: true,
      onTap: alTocar,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: alTocar,
        child: SizedBox(
          height: _PasosState._alto,
          child: Opacity(
            opacity: suena ? 1 : .5,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                gradient: Degradado.nombre(elegido),
                border: Border.all(color: solo ? Tono.acento : Tono.borde, width: solo ? 3 : 1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  if (enLoop) ...[Dibujo(Icono.repetir, color: tinta, lado: 13), const SizedBox(width: 3)],
                  Expanded(
                    child: Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tinta, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Cajitas extends CustomPainter {
  _Cajitas(this.p, this.canal, this.base, this.cuantos, this.x, this.visible, this.pulso)
    : pasos = p['d'][canal],
      largo = p['len'],
      cada = p['u'][canal] ?? 0,
      super(repaint: Listenable.merge([pulso, x]));
  final Json p;
  final List<dynamic> pasos;
  final int canal, base, cuantos, largo, cada;
  final ScrollController x;
  final double visible;
  final Pulso pulso;

  @override
  void paint(Canvas lienzo, Size t) {
    final ancho = t.width / cuantos;
    // Solo las que se ven: un patrón puede tener más de mil
    final desde = x.hasClients ? x.offset : 0.0;
    final a = max(0, desde ~/ ancho - 1), b = min(cuantos, ((desde + visible) / ancho).ceil() + 1);
    final todo = Rect.fromLTWH(0, 3, t.width, t.height - 6);
    final tono = Degradado.nota.createShader(todo),
        vacios = [
          for (final x in [false, true]) Degradado.paso(x).createShader(todo),
        ];
    for (var s = a; s < b; s++) {
      final r = RRect.fromLTRBR(s * ancho + 1, 3, (s + 1) * ancho - 1, t.height - 3, const Radius.circular(4));
      final dentro = s < largo;
      // Lo que queda después del final del patrón se ve más oscuro
      lienzo.drawRRect(
        r,
        Paint()
          ..shader = vacios[s ~/ 4 % 2]
          ..color = Color.fromRGBO(0, 0, 0, dentro ? 1 : .45),
      );
      final propia = s < pasos.length ? pasos[s] : null;
      final v = propia ?? (dentro && cada > 0 ? pasos[s % cada] : null);
      if (v != null) {
        final alto = r.height * (.3 + .7 * (v[1] as num));
        lienzo.save();
        lienzo.clipRRect(r);
        lienzo.drawRect(
          Rect.fromLTWH(r.left, r.bottom - alto, r.width, alto),
          Paint()
            ..shader = tono
            ..color = Color.fromRGBO(0, 0, 0, propia != null ? 1 : .45),
        );
        lienzo.restore();
        if (ancho >= 28 && v[0] != base) {
          final letra = TextPainter(
            text: TextSpan(
              text: nombreDeNota((v[0] as num).round()),
              style: TextStyle(fontFamily: 'Geist', fontSize: 11, fontWeight: FontWeight.w600, color: Tono.texto),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          letra.paint(lienzo, Offset(r.center.dx - letra.width / 2, r.center.dy - letra.height / 2));
          letra.dispose();
        }
      }
      if (s == pulso.paso) {
        lienzo.drawRRect(
          r.deflate(1),
          Paint()
            ..color = Tono.acento
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Cajitas v) => v.p != p || v.canal != canal || v.cuantos != cuantos || v.base != base || v.visible != visible;
}

/// La melodía en miniatura, en lugar de las cajitas.
class _Melodia extends CustomPainter {
  _Melodia(this.p, this.canal, this.cuantos, this.pulso) : super(repaint: pulso);
  final Json p;
  final int canal, cuantos;
  final Pulso pulso;
  late final notas = notasConEco(p, canal);
  late final rango = alturas(notas);

  @override
  void paint(Canvas lienzo, Size t) {
    final ancho = t.width / cuantos;
    final int largo = p['len'];
    final (bajo, alto) = rango;
    final r = RRect.fromRectAndRadius(Rect.fromLTRB(1, 3, t.width - 1, t.height - 3), const Radius.circular(6));
    lienzo.save();
    lienzo.clipRRect(r);
    lienzo.drawRRect(r, Paint()..shader = Degradado.paso(false).createShader(r.outerRect));
    final banda = Paint()..shader = Degradado.paso(true).createShader(r.outerRect), tono = Degradado.nota.createShader(r.outerRect);
    for (var s = 4; s < cuantos; s += 8) {
      lienzo.drawRect(Rect.fromLTWH(s * ancho, 0, ancho * 4, t.height), banda);
    }
    final fila = (r.height - 6) / (alto - bajo + 1), grueso = max(fila, 4.0);
    for (final n in notas) {
      final y = r.top + 3 + (alto - n.tono + .5) * fila;
      lienzo.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(n.paso * ancho + 1, y - grueso / 2, max(ancho * .5, n.largo * ancho - 2), grueso),
          const Radius.circular(1.5),
        ),
        Paint()
          ..shader = tono
          ..color = Color.fromRGBO(0, 0, 0, n.eco ? .45 : 1),
      );
    }
    lienzo.drawRect(Rect.fromLTRB(largo * ancho, 0, t.width, t.height), Paint()..color = const Color(0x99000000));
    if (pulso.paso >= 0) {
      lienzo.drawRect(Rect.fromLTWH(pulso.paso * ancho, 0, ancho, t.height), Paint()..color = Tono.acento.withValues(alpha: .35));
    }
    lienzo.restore();
  }

  @override
  bool shouldRepaint(_Melodia v) => v.p != p || v.canal != canal || v.cuantos != cuantos;
}

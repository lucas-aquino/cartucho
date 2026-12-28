import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../iconos.dart';
import '../notas.dart';
import '../piezas.dart';
import '../rollo.dart';
import '../tema.dart';

/// El piano roll: ocupa toda la pantalla.
class Piano extends StatelessWidget {
  const Piano(this.r, {super.key});
  final Rollo r;
  Estudio get e => r.e;

  KeyEventResult _teclado(FocusNode foco, KeyEvent t) {
    // Con el foco en un botón o una lista, las teclas son suyas
    if (t is KeyUpEvent || !foco.hasPrimaryFocus) return KeyEventResult.ignored;
    final h = HardwareKeyboard.instance, k = t.logicalKey, octava = h.isShiftPressed ? 12 : 1;
    final VoidCallback? f;
    if (h.isControlPressed || h.isMetaPressed) {
      f = {
        LogicalKeyboardKey.keyC: r.copiar,
        LogicalKeyboardKey.keyX: r.cortar,
        LogicalKeyboardKey.keyV: r.pegar,
        LogicalKeyboardKey.keyA: r.todas,
        LogicalKeyboardKey.keyZ: () => r.viajar(h.isShiftPressed ? e.rehacer : e.deshacer),
        LogicalKeyboardKey.keyY: () => r.viajar(e.rehacer),
      }[k];
    } else {
      f = {
        LogicalKeyboardKey.delete: r.borrar,
        LogicalKeyboardKey.backspace: r.borrar,
        LogicalKeyboardKey.arrowLeft: () => r.mover(-1, 0),
        LogicalKeyboardKey.arrowRight: () => r.mover(1, 0),
        LogicalKeyboardKey.arrowUp: () => r.mover(0, octava),
        LogicalKeyboardKey.arrowDown: () => r.mover(0, -octava),
        LogicalKeyboardKey.space: () => e.tocar(r.barra),
        LogicalKeyboardKey.keyK: r.dividir,
        if (r.elegidas.isNotEmpty) LogicalKeyboardKey.escape: r.soltarTodas,
      }[k];
    }
    if (f == null) return KeyEventResult.ignored;
    if (t is KeyDownEvent || k.keyLabel.startsWith('Arrow')) f();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _teclado,
    child: Builder(
      builder: (context) => Listener(
        // Tocar la grilla o un botón devuelve el teclado al piano roll
        onPointerDown: (_) => Focus.of(context).requestFocus(),
        child: ListenableBuilder(listenable: r, builder: (context, _) => _todo(context)),
      ),
    ),
  );

  Widget _todo(BuildContext context) {
    final medida = MediaQuery.sizeOf(context), costado = medida.height < 500 && medida.width > medida.height;
    final alto = medida.height < 600 ? 44.0 : 50.0, abajo = MediaQuery.paddingOf(context).bottom + (costado ? 4 : 80);
    return Padding(
      padding: EdgeInsets.only(bottom: abajo),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (_, caja) {
              final listas = [
                Expanded(
                  child: Desplegable(
                    etiqueta: 'Instrumento',
                    valor: e.canal,
                    alto: alto,
                    opciones: {for (final (i, c) in (e.proyecto['ch'] as List).indexed) i: c['name']},
                    alElegir: (i) => r.cambiar(() => e.elegirCanal(i)),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Desplegable(
                    etiqueta: 'Patrón',
                    valor: e.patron,
                    alto: alto,
                    opciones: {for (final (i, p) in e.patrones.indexed) i: p['name']},
                    alElegir: (i) => r.cambiar(() => e.elegirPatron(i)),
                  ),
                ),
              ];
              final ancha = caja.maxWidth >= 600;
              return Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 5),
                child: Column(
                  spacing: 5,
                  children: [
                    if (!ancha) Row(children: listas),
                    Row(
                      spacing: 5,
                      children: [
                        if (ancha) Expanded(child: Row(children: listas)),
                        ..._transporte(alto, ancha),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(child: _Zona(r)),
          _Herramientas(r, alto),
        ],
      ),
    );
  }

  List<Widget> _transporte(double alto, bool ancha) {
    Widget b(String etiqueta, Icono i, VoidCallback? f, {bool? marcado, Color color = Tono.boton, Color tinta = Tono.crema}) {
      final x = Boton(
        etiqueta: etiqueta,
        alto: alto,
        ancho: ancha ? 52 : double.infinity,
        marcado: marcado,
        color: color,
        alTocar: f,
        child: Dibujo(i, color: marcado == true ? Tono.dorado : tinta),
      );
      return ancha ? x : Expanded(child: x);
    }

    return [
      b(e.sonando ? 'Parar' : 'Tocar', e.sonando ? Icono.parar : Icono.tocar, () => e.tocar(r.barra), color: Tono.dorado, tinta: Tono.sobreDorado),
      b('Escuchar solo este instrumento', Icono.auriculares, e.alternarSoloUno, marcado: e.soloUno),
      b('Deshacer', Icono.deshacer, e.puedeDeshacer ? () => r.viajar(e.deshacer) : null),
      b('Rehacer', Icono.rehacer, e.puedeRehacer ? () => r.viajar(e.rehacer) : null),
    ];
  }
}

class _Herramientas extends StatelessWidget {
  const _Herramientas(this.r, this.alto);
  final Rollo r;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final alguna = r.tomadas.isNotEmpty, hay = r.notas.isNotEmpty;
    Widget b(String etiqueta, Widget dibujo, VoidCallback? f, [bool? marcado]) =>
        Boton(etiqueta: etiqueta, ancho: double.infinity, alto: alto, marcado: marcado, alTocar: f, child: dibujo);
    Widget h(Herramienta cual, Icono i, String etiqueta) {
      final si = r.herramienta == cual;
      return b(etiqueta, Dibujo(i, color: si ? Tono.dorado : Tono.crema), () => r.elegirHerramienta(cual), si);
    }

    Widget o(int n, String etiqueta, String letra) =>
        b(etiqueta, Text(letra, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)), hay ? () => r.mover(0, n) : null);
    final botones = [
      h(Herramienta.lapiz, Icono.lapiz, 'Dibujar notas'),
      h(Herramienta.mano, Icono.mano, 'Crear y mover notas'),
      h(Herramienta.varias, Icono.elegir, 'Seleccionar varias'),
      b('Seleccionar todas', const Dibujo(Icono.todas), hay ? r.todas : null),
      b('Cortar', const Dibujo(Icono.cortar), alguna ? r.cortar : null),
      b('Copiar notas', const Dibujo(Icono.copiar), alguna ? r.copiar : null),
      b('Pegar en la barra de tiempo', const Dibujo(Icono.pegar), r.e.puedePegarNotas ? r.pegar : null),
      b('Borrar notas', const Dibujo(Icono.borrar), alguna ? r.borrar : null),
      b('Dividir notas en la barra de tiempo', const Dibujo(Icono.dividir), hay ? r.dividir : null),
      b('Mover a la izquierda', const Dibujo(Icono.izquierda), hay ? () => r.mover(-1, 0) : null),
      b('Mover a la derecha', const Dibujo(Icono.derecha), hay ? () => r.mover(1, 0) : null),
      b('Subir un semitono', const Dibujo(Icono.subir), hay ? () => r.mover(0, 1) : null),
      b('Bajar un semitono', const Dibujo(Icono.bajar), hay ? () => r.mover(0, -1) : null),
      o(-12, 'Bajar una octava', '−8'),
      o(12, 'Subir una octava', '+8'),
      b('Ver todo', const Dibujo(Icono.verTodo), r.verTodo),
    ];
    return LayoutBuilder(
      builder: (_, caja) {
        final por = caja.maxWidth >= 640 ? 16 : 8;
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
          child: Column(
            spacing: 4,
            children: [
              for (var i = 0; i < 16; i += por) Row(spacing: 4, children: [for (final x in botones.sublist(i, i + por)) Expanded(child: x)]),
            ],
          ),
        );
      },
    );
  }
}

/// La grilla con sus dos barras para desplazarse.
class _Zona extends StatelessWidget {
  const _Zona(this.r);
  final Rollo r;
  static const _grosor = 30.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      r.medir(Size(max(0, caja.maxWidth - _grosor), max(0, caja.maxHeight - _grosor)));
      return Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _Grilla(r)),
                SizedBox(
                  width: _grosor,
                  child: _Barra(
                    parada: true,
                    etiqueta: 'Desplazar arriba y abajo',
                    ver: r.area.height,
                    sobra: r.maxY,
                    pos: r.y,
                    alMover: (v) => r.deslizar(r.x, v),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: _grosor,
            child: _Barra(etiqueta: 'Desplazar a los lados', ver: r.area.width, sobra: r.maxX, pos: r.x, alMover: (v) => r.deslizar(v, r.y)),
          ),
        ],
      );
    },
  );
}

class _Barra extends StatelessWidget {
  const _Barra({this.parada = false, required this.etiqueta, required this.ver, required this.sobra, required this.pos, required this.alMover});
  final bool parada;
  final String etiqueta;
  final double ver, sobra, pos;
  final ValueChanged<double> alMover;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      final total = parada ? caja.maxHeight : caja.maxWidth, todo = sobra < 1;
      final largo = todo ? total : min(total, max(44.0, total * ver / (ver + sobra))), lugar = max(1.0, total - largo);
      final desde = todo ? 0.0 : pos / sobra * lugar;
      void a(double px) => alMover(px / lugar * sobra);
      void tocar(TapDownDetails t) {
        final p = parada ? t.localPosition.dy : t.localPosition.dx;
        if (p < desde || p > desde + largo) a(p - largo / 2);
      }

      return Semantics(
        label: etiqueta,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: todo ? null : tocar,
          onVerticalDragUpdate: parada && !todo ? (t) => a(desde + t.delta.dy) : null,
          onHorizontalDragUpdate: parada || todo ? null : (t) => a(desde + t.delta.dx),
          child: Stack(
            children: [
              Positioned(
                left: parada ? 9 : desde,
                top: parada ? desde : 9,
                width: parada ? 12 : largo,
                height: parada ? largo : 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: todo ? Tono.borde : const Color(0xffff8597), borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Los dedos: uno edita; dos desplazan y hacen zoom.
class _Grilla extends StatefulWidget {
  const _Grilla(this.r);
  final Rollo r;

  @override
  State<_Grilla> createState() => _GrillaState();
}

class _GrillaState extends State<_Grilla> {
  Rollo get r => widget.r;
  final _dedos = <int, Offset>{};

  /// El primer dedo espera un instante, por si viene el segundo
  Offset? _espera;
  Timer? _reloj;

  /// Hubo dos dedos: hasta soltar todos no se edita
  bool _dos = false;

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  void _empezar() {
    _reloj?.cancel();
    final p = _espera;
    _espera = null;
    if (p != null) r.apoyar(p, dedo: true);
  }

  void _baja(PointerDownEvent t) {
    if (t.buttons != kPrimaryButton) return;
    _dedos[t.pointer] = t.localPosition;
    if (_dedos.length == 2) {
      _reloj?.cancel();
      _espera = null;
      _dos = true;
      return r.empezarPellizco(_dedos.values.first, _dedos.values.last);
    }
    if (_dos) return;
    if (t.kind != PointerDeviceKind.touch) return r.apoyar(t.localPosition, dedo: t.kind != PointerDeviceKind.mouse);
    _espera = t.localPosition;
    _reloj = Timer(const Duration(milliseconds: 90), _empezar);
  }

  void _mueve(PointerMoveEvent t) {
    if (!_dedos.containsKey(t.pointer)) return;
    _dedos[t.pointer] = t.localPosition;
    if (_dos) {
      if (_dedos.length >= 2) r.pellizcar(_dedos.values.first, _dedos.values.elementAt(1));
      return;
    }
    if (_espera != null) {
      if ((t.localPosition - _espera!).distance < 10) return;
      _empezar();
    }
    r.arrastrar(t.localPosition);
  }

  void _sube(int cual, {required bool bien}) {
    if (_dedos.remove(cual) == null) return;
    if (_dos) {
      _dos = _dedos.isNotEmpty;
      return;
    }
    if (bien) _empezar();
    _reloj?.cancel();
    _espera = null;
    bien ? r.soltar() : r.cancelar();
  }

  void _rueda(PointerSignalEvent t) {
    if (t is PointerScaleEvent) return r.acercar(t.localPosition, t.scale, 1);
    if (t is! PointerScrollEvent) return;
    final h = HardwareKeyboard.instance, d = t.scrollDelta, k = exp(-(d.dy != 0 ? d.dy : d.dx) * .002);
    if (h.isControlPressed || h.isMetaPressed) return r.acercar(t.localPosition, k, 1);
    if (h.isAltPressed) return r.acercar(t.localPosition, 1, k);
    h.isShiftPressed ? r.deslizar(r.x + d.dy + d.dx, r.y) : r.deslizar(r.x + d.dx, r.y + d.dy);
  }

  double _escala = 1;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Notas de ${r.e.proyecto['ch'][r.e.canal]['name']}: ${r.notas.length}',
    child: MouseRegion(
      cursor: SystemMouseCursors.precise,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _baja,
        onPointerMove: _mueve,
        onPointerUp: (t) => _sube(t.pointer, bien: true),
        onPointerCancel: (t) => _sube(t.pointer, bien: false),
        onPointerSignal: _rueda,
        // El panel táctil de las portátiles
        onPointerPanZoomStart: (_) => _escala = 1,
        onPointerPanZoomUpdate: (t) {
          r.deslizar(r.x - t.localPanDelta.dx, r.y - t.localPanDelta.dy);
          if (t.scale != _escala) r.acercar(t.localPosition, t.scale / _escala, 1);
          _escala = t.scale;
        },
        child: ClipRect(
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _Dibujante(r)),
          ),
        ),
      ),
    ),
  );
}

class _Dibujante extends CustomPainter {
  _Dibujante(this.r) : super(repaint: Listenable.merge([r, r.e.pulso]));
  final Rollo r;

  static const _w = Rollo.teclas, _h = Rollo.regla, _guia = Color(0xfffff3cf);
  static const _semi = {1, 3, 6, 8, 10};

  /// Medir letras es lo más lento de dibujar, y casi siempre son las mismas
  static final _letras = <(String, double, Color), TextPainter>{};
  static TextPainter _letra(String t, double alto, Color c) {
    if (_letras.length > 400) {
      for (final l in _letras.values) {
        l.dispose();
      }
      _letras.clear();
    }
    return _letras[(t, alto, c)] ??= TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(fontFamily: 'Geist', fontSize: alto, fontWeight: FontWeight.w600, color: c),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas l, Size t) {
    final p = Paint(), ancho = r.pasoAncho, fila = r.fila, a = r.area, piso = _h + a.height, cuantos = r.cuantos;
    double px(num s) => _w + s * ancho - r.x;
    double py(int n) => _h + (Rollo.alto - n) * fila - r.y;
    void caja(double x0, double y0, double w, double h, Color c) => l.drawRect(Rect.fromLTWH(x0, y0, w, h), p..color = c);
    void texto(String s, double x0, double medio, double alto, Color c) {
      final q = _letra(s, alto, c);
      q.paint(l, Offset(x0, medio - q.height / 2));
    }

    final n1 = Rollo.alto - r.y ~/ fila, n0 = max(Rollo.bajo, Rollo.alto - ((r.y + a.height) / fila).ceil());
    final s0 = r.x ~/ ancho, s1 = min(cuantos - 1, ((r.x + a.width) / ancho).ceil());
    final notas = r.notas..sort((x, y) => (_toma(x) ? 1 : 0) - (_toma(y) ? 1 : 0));

    // La grilla
    l.save();
    l.clipRect(Rect.fromLTRB(_w, _h, t.width, piso));
    l.drawColor(const Color(0xff000000), BlendMode.src);
    for (var n = n1; n >= n0; n--) {
      caja(_w, py(n), a.width, fila - 1, _semi.contains(n % 12) ? const Color(0xff140e10) : const Color(0xff231a1d));
      if (n % 12 == 0) caja(_w, py(n) + fila - 1, a.width, 1, const Color(0xff5a4147));
    }
    for (var s = s0; s <= s1; s++) {
      final compas = s > 0 && s % 16 == 0;
      caja(px(s) - (compas ? 1 : 0), _h, compas ? 2 : 1, a.height, Color(compas ? 0xff8a6b6e : (s % 4 == 0 ? 0xff4a353a : 0xff000000)));
    }
    for (final n in notasConEco(r.patron, r.e.canal)) {
      if (n.eco) caja(px(n.paso) + 1, py(n.tono), n.largo * ancho - 2, fila - 1, Tono.dorado.withValues(alpha: .32));
    }
    // Lo que queda después del final del patrón
    caja(max(_w, px(r.largo)), _h, t.width, a.height, const Color(0x80000000));
    final suena = r.e.pulso.paso;
    if (suena >= 0) caja(px(suena), _h, ancho, a.height, Tono.dorado.withValues(alpha: .22));
    final letra = min(13.0, fila - 5);
    for (final n in notas) {
      final x0 = px(n.paso) + 1, w = n.largo * ancho - 2, y0 = py(n.tono), si = _toma(n);
      if (x0 > t.width || x0 + w < _w || y0 > piso || y0 + fila < _h) continue;
      caja(x0, y0, w, fila - 1, si ? const Color(0xffffffff) : Tono.dorado);
      caja(x0, y0, w, 3, si ? Tono.nota : _guia);
      // El borde del que se tira para alargar
      if (w > 18) caja(x0 + w - 5, y0 + 6, 2, max(0, fila - 12), const Color(0x4d000000));
      if (letra >= 9 && w > 34) texto(nombreDeNota(n.tono), x0 + 5, y0 + fila / 2 + 1, letra, Tono.sobreDorado);
    }
    final marco = r.acto?.recuadro;
    if (marco != null) _punteado(l, marco.translate(_w - r.x, _h - r.y));
    l.restore();

    // La intensidad
    if (r.altoFuerza > 0) {
      l.save();
      l.clipRect(Rect.fromLTRB(_w, piso, t.width, t.height));
      caja(_w, piso, a.width, r.altoFuerza, Tono.panel);
      for (final n in notas) {
        final h = (r.altoFuerza - 6) * n.fuerza;
        caja(px(n.paso) + 2, t.height - h, max(3, ancho - 4), h, _toma(n) ? const Color(0xffffffff) : Tono.nota);
      }
      l.restore();
      caja(0, piso, _w, r.altoFuerza, Tono.fondo);
      caja(0, piso, t.width, 1, Tono.borde);
      texto('Vol.', 8, piso + r.altoFuerza / 2, 13, Tono.crema);
    }

    // El teclado
    l.save();
    l.clipRect(Rect.fromLTRB(0, _h, _w, piso));
    caja(0, _h, _w, a.height, Tono.fondo);
    for (var n = n1; n >= n0; n--) {
      final negra = _semi.contains(n % 12), y0 = py(n), tocada = r.acto?.que == Que.tecla && r.acto!.tecla == n;
      caja(0, y0, _w - 3, fila - 1, tocada ? Tono.dorado : (negra ? const Color(0xff1f1518) : const Color(0xfff4efe4)));
      if (n % 12 == 0 || fila >= 17) {
        texto(nombreDeNota(n), 7, y0 + fila / 2, (fila - 6).clamp(9.0, 13.0), negra && !tocada ? Tono.crema : const Color(0xff8e1b2e));
      }
    }
    l.restore();

    // La regla, con el número de paso, y la barra de tiempo
    caja(0, 0, t.width, _h, Tono.panel);
    l.save();
    l.clipRect(Rect.fromLTRB(_w, 0, t.width, t.height));
    final g = r.guia == null ? null : notas.where((n) => Rollo.clave(n) == r.guia).firstOrNull;
    bool tapa(int s) => g != null && px(s) > px(g.paso) - 24 && px(s) < max(px(g.paso + g.largo) + 4, px(g.paso) + 62);
    final cada = ancho >= 34
        ? 1
        : ancho * 4 >= 30
        ? 4
        : 16;
    for (var s = s0 - s0 % cada; s <= s1; s += cada) {
      if (!tapa(s)) texto('${s + 1}', px(s) + 5, _h / 2, 13, s % 4 == 0 ? Tono.crema : const Color(0xff8a7478));
    }
    final b = px(r.cabeza);
    caja(b, 0, 2, piso, Tono.verde);
    l.drawPath(
      Path()..addPolygon([Offset(b - 10, 0), Offset(b + 12, 0), Offset(b + 12, 8), Offset(b + 1, 19), Offset(b - 10, 8)], true),
      p..color = Tono.verde,
    );
    if (g != null) {
      final d = px(g.paso), h = px(g.paso + g.largo), desde = g.paso + 1, hasta = g.paso + g.largo;
      caja(d - 1, 0, 2, t.height, _guia);
      caja(h - 1, 0, 2, t.height, _guia);
      void cartel(String s, {bool alFinal = false}) {
        final q = _letra(s, 14, Tono.sobreDorado), w = q.width + 12;
        final x0 = (alFinal ? h - w : d).clamp(_w, max(_w, t.width - w)).toDouble();
        caja(x0, 4, w, _h - 8, _guia);
        q.paint(l, Offset(x0 + 6, (_h - q.height) / 2));
      }

      if (hasta == desde) {
        cartel('$desde');
      } else if (h - d < 58) {
        cartel('$desde–$hasta');
      } else {
        cartel('$desde');
        cartel('$hasta', alFinal: true);
      }
    }
    l.restore();
  }

  bool _toma(Nota n) => r.elegidas.contains(Rollo.clave(n));

  static void _punteado(Canvas l, Rect c) {
    final p = Paint()
      ..color = const Color(0xffffffff)
      ..strokeWidth = 1.5;
    for (final (a, b) in [(c.topLeft, c.topRight), (c.bottomLeft, c.bottomRight), (c.topLeft, c.bottomLeft), (c.topRight, c.bottomRight)]) {
      final d = (b - a).distance;
      if (d == 0) continue;
      for (var i = 0.0; i < d; i += 9) {
        l.drawLine(a + (b - a) * (i / d), a + (b - a) * (min(d, i + 5) / d), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dibujante v) => true;
}

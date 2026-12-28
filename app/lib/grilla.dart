import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'iconos.dart';
import 'piezas.dart';
import 'rollo.dart';
import 'tema.dart';

/// Una grilla a pantalla completa: arriba lo suyo, en el medio la grilla y abajo las herramientas.
class Tablero extends StatelessWidget {
  const Tablero(this.r, {super.key, required this.arriba, required this.zona, required this.herramientas});
  final Rollo r;

  /// Con el alto de los botones y si la pantalla es ancha
  final Widget Function(double alto, bool ancha) arriba;
  final Widget Function() zona;

  /// Son 16
  final List<Widget> Function(double alto) herramientas;

  KeyEventResult _teclado(FocusNode foco, KeyEvent t) {
    // Con el foco en un botón o una lista, las teclas son suyas
    if (t is KeyUpEvent || !foco.hasPrimaryFocus) return KeyEventResult.ignored;
    final h = HardwareKeyboard.instance, k = t.logicalKey, octava = h.isShiftPressed && !r.cancion ? 12 : 1;
    final VoidCallback? f;
    if (h.isControlPressed || h.isMetaPressed) {
      f = {
        LogicalKeyboardKey.keyC: r.copiar,
        LogicalKeyboardKey.keyX: r.cortar,
        LogicalKeyboardKey.keyV: r.pegar,
        LogicalKeyboardKey.keyA: r.todas,
        LogicalKeyboardKey.keyZ: () => r.viajar(h.isShiftPressed ? r.e.rehacer : r.e.deshacer),
        LogicalKeyboardKey.keyY: () => r.viajar(r.e.rehacer),
      }[k];
    } else {
      f = {
        LogicalKeyboardKey.delete: r.borrar,
        LogicalKeyboardKey.backspace: r.borrar,
        LogicalKeyboardKey.arrowLeft: () => r.mover(-1, 0),
        LogicalKeyboardKey.arrowRight: () => r.mover(1, 0),
        LogicalKeyboardKey.arrowUp: () => r.mover(0, octava),
        LogicalKeyboardKey.arrowDown: () => r.mover(0, -octava),
        LogicalKeyboardKey.space: () => r.e.tocar(r.desdeBarra),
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
    final alto = medida.height < 600 ? 44.0 : 50.0;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + (costado ? 4 : 80)),
      child: LayoutBuilder(
        builder: (_, caja) {
          final botones = herramientas(alto), por = caja.maxWidth >= 640 ? 16 : 8;
          return Column(
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(6, 6, 6, 5), child: arriba(alto, caja.maxWidth >= 600)),
              Expanded(child: zona()),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                child: Column(
                  spacing: 4,
                  children: [
                    for (var i = 0; i < 16; i += por) Row(spacing: 4, children: [for (final x in botones.sublist(i, i + por)) Expanded(child: x)]),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Un botón de la grilla que ocupa el ancho que haya.
class Util extends StatelessWidget {
  const Util(this.etiqueta, this.alTocar, {super.key, this.icono, this.letra, this.marcado, required this.alto});
  final String etiqueta;
  final VoidCallback? alTocar;
  final Icono? icono;
  final String? letra;
  final bool? marcado;
  final double alto;

  @override
  Widget build(BuildContext context) => Boton(
    etiqueta: etiqueta,
    ancho: double.infinity,
    alto: alto,
    marcado: marcado,
    alTocar: alTocar,
    child: icono != null
        ? Dibujo(icono!, color: marcado == true ? Tono.dorado : Tono.crema)
        : Text(letra!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
  );
}

/// Las herramientas de las dos grillas. [que]: cómo se llama lo que se edita; [fila]: por dónde sube y baja.
/// [propias] son las dos que cambian de una a otra.
List<Widget> herramientasDe(Rollo r, double alto, {required String que, required String fila, required List<Widget> propias}) {
  final alguna = r.tomadas.isNotEmpty, hay = r.notas.isNotEmpty;
  Widget b(String etiqueta, Icono i, VoidCallback? f, [bool? marcado]) => Util(etiqueta, f, icono: i, marcado: marcado, alto: alto);
  Widget h(Herramienta cual, Icono i, String etiqueta) => b(etiqueta, i, () => r.elegirHerramienta(cual), r.herramienta == cual);
  return [
    h(Herramienta.lapiz, Icono.lapiz, r.cancion ? 'Poner $que' : 'Dibujar $que'),
    h(Herramienta.mano, Icono.mano, r.cancion ? 'Poner y mover $que' : 'Crear y mover $que'),
    h(Herramienta.varias, Icono.elegir, 'Seleccionar varias'),
    b('Seleccionar todas', Icono.todas, hay ? r.todas : null),
    b('Cortar', Icono.cortar, alguna ? r.cortar : null),
    b('Copiar $que', Icono.copiar, alguna ? r.copiar : null),
    b('Pegar en la barra de tiempo', Icono.pegar, (r.cancion ? r.e.puedePegarBloques : r.e.puedePegarNotas) ? r.pegar : null),
    b('Borrar $que', Icono.borrar, alguna ? r.borrar : null),
    b('Dividir $que en la barra de tiempo', Icono.dividir, hay ? r.dividir : null),
    b('Mover a la izquierda', Icono.izquierda, hay ? () => r.mover(-1, 0) : null),
    b('Mover a la derecha', Icono.derecha, hay ? () => r.mover(1, 0) : null),
    b('Subir un $fila', Icono.subir, hay ? () => r.mover(0, 1) : null),
    b('Bajar un $fila', Icono.bajar, hay ? () => r.mover(0, -1) : null),
    ...propias,
    b('Ver todo', Icono.verTodo, r.verTodo),
  ];
}

/// La grilla con sus dos barras para desplazarse.
class Zona extends StatelessWidget {
  const Zona(this.r, this.dibujante, {super.key, required this.etiqueta});
  final Rollo r;
  final Dibujante dibujante;
  final String etiqueta;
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
                Expanded(child: _Grilla(r, dibujante, etiqueta)),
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
  const _Grilla(this.r, this.dibujante, this.etiqueta);
  final Rollo r;
  final Dibujante dibujante;
  final String etiqueta;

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
    label: widget.etiqueta,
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
            child: CustomPaint(size: Size.infinite, painter: widget.dibujante),
          ),
        ),
      ),
    ),
  );
}

/// Dibuja lo que las dos grillas tienen igual: la regla, la barra de tiempo, las guías y el recuadro.
abstract class Dibujante extends CustomPainter {
  Dibujante(this.r) : super(repaint: Listenable.merge([r, r.e.pulso]));
  final Rollo r;
  static const guia = Color(0xfffff3cf), blanco = Color(0xffffffff), negro = Color(0xff000000);

  late Canvas l;
  late Size t;
  late List<Nota> notas;
  final _p = Paint();

  double get w0 => r.teclas;
  double get h0 => Rollo.regla;

  /// Dónde terminan las filas
  double get piso => h0 + r.area.height;
  int get s0 => r.x ~/ r.pasoAncho;
  int get s1 => min(r.cuantos - 1, ((r.x + r.area.width) / r.pasoAncho).ceil());
  double px(num s) => w0 + s * r.pasoAncho - r.x;
  double py(int tono) => h0 + r.renglon(tono) * r.fila - r.y;
  bool tomada(Nota n) => r.elegidas.contains(Rollo.clave(n));

  /// Medir letras es lo más lento de dibujar, y casi siempre son las mismas
  static final _letras = <(String, double, Color), TextPainter>{};
  static TextPainter letra(String t, double alto, Color c) {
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

  void caja(double x, double y, double w, double h, Color c) => l.drawRect(Rect.fromLTWH(x, y, w, h), _p..color = c);
  void texto(String s, double x, double medio, double alto, Color c) {
    final q = letra(s, alto, c);
    q.paint(l, Offset(x, medio - q.height / 2));
  }

  /// Las filas con sus notas o bloques
  void filas();

  /// El teclado o los nombres de los tracks
  void costado();

  /// Lo que va debajo de las filas
  void pie() {}

  /// Cada cuántas columnas va un número en la regla, y cuál
  int get cada;
  String numero(int s);
  bool fuerte(int s);

  /// Los carteles de inicio y fin de lo que se está moviendo
  (String, String) extremos(Nota n);

  @override
  void paint(Canvas lienzo, Size medida) {
    l = lienzo;
    t = medida;
    notas = r.notas..sort((a, b) => (tomada(a) ? 1 : 0) - (tomada(b) ? 1 : 0));
    l.save();
    l.clipRect(Rect.fromLTRB(w0, h0, t.width, piso));
    l.drawColor(negro, BlendMode.src);
    filas();
    final marco = r.acto?.recuadro;
    if (marco != null) _punteado(marco.translate(w0 - r.x, h0 - r.y));
    l.restore();
    pie();
    l.save();
    l.clipRect(Rect.fromLTRB(0, h0, w0, piso));
    costado();
    l.restore();
    _regla();
  }

  void _regla() {
    caja(0, 0, t.width, h0, Tono.panel);
    l.save();
    l.clipRect(Rect.fromLTRB(w0, 0, t.width, t.height));
    final g = r.guia == null ? null : notas.where((n) => Rollo.clave(n) == r.guia).firstOrNull;
    bool tapa(int s) => g != null && px(s) > px(g.paso) - 24 && px(s) < max(px(g.fin) + 4, px(g.paso) + 62);
    for (var s = s0 - s0 % cada; s <= s1; s += cada) {
      if (!tapa(s)) texto(numero(s), px(s) + 5, h0 / 2, 13, fuerte(s) ? Tono.crema : const Color(0xff8a7478));
    }
    final b = px(r.cabeza);
    caja(b, 0, 2, piso, Tono.verde);
    l.drawPath(
      Path()..addPolygon([Offset(b - 10, 0), Offset(b + 12, 0), Offset(b + 12, 8), Offset(b + 1, 19), Offset(b - 10, 8)], true),
      _p..color = Tono.verde,
    );
    if (g != null) _guias(g);
    l.restore();
  }

  void _guias(Nota g) {
    final a = px(g.paso), b = px(g.fin);
    final (desde, hasta) = extremos(g);
    caja(a - 1, 0, 2, t.height, guia);
    caja(b - 1, 0, 2, t.height, guia);
    void cartel(String s, {bool alFinal = false}) {
      final q = letra(s, 14, Tono.sobreDorado), w = q.width + 12;
      final x = (alFinal ? b - w : a).clamp(w0, max(w0, t.width - w)).toDouble();
      caja(x, 4, w, h0 - 8, guia);
      q.paint(l, Offset(x + 6, (h0 - q.height) / 2));
    }

    if (hasta == desde) {
      cartel(desde);
    } else if (b - a < 58) {
      cartel('$desde–$hasta');
    } else {
      cartel(desde);
      cartel(hasta, alFinal: true);
    }
  }

  void _punteado(Rect c) {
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
  bool shouldRepaint(Dibujante _) => true;
}

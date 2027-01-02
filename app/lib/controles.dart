import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Un número que se escribe, alineado a la derecha.
class Numero extends StatefulWidget {
  const Numero({super.key, required this.etiqueta, required this.valor, required this.alCambiar});
  final String etiqueta;
  final int valor;
  final ValueChanged<int> alCambiar;

  @override
  State<Numero> createState() => _NumeroState();
}

class _NumeroState extends State<Numero> {
  late final _texto = TextEditingController(text: '${widget.valor}');
  late final FocusNode _foco = FocusNode()
    ..addListener(() {
      if (_foco.hasFocus) {
        _texto.selection = TextSelection(baseOffset: 0, extentOffset: _texto.text.length);
      } else {
        final v = int.tryParse(_texto.text);
        if (v != null && v != widget.valor) widget.alCambiar(v);
        // Lo que quedó de verdad: puede estar fuera del rango permitido
        if (mounted) _texto.text = '${widget.valor}';
      }
    });

  @override
  void didUpdateWidget(Numero viejo) {
    super.didUpdateWidget(viejo);
    if (!_foco.hasFocus) _texto.text = '${widget.valor}';
  }

  @override
  void dispose() {
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    child: Semantics(
      label: widget.etiqueta,
      child: TextField(
        controller: _texto,
        focusNode: _foco,
        textAlign: TextAlign.right,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        onTapOutside: (_) => _foco.unfocus(),
      ),
    ),
  );
}

/// Un control deslizante con su nombre y su valor.
class Perilla extends StatelessWidget {
  const Perilla({
    super.key,
    required this.nombre,
    required this.valor,
    required this.desde,
    required this.hasta,
    required this.salto,
    required this.alMover,
    required this.alSoltar,
    this.texto,
    this.activa = true,
  });
  final String nombre;
  final num valor;
  final double desde, hasta, salto;

  /// Cómo se lee el valor
  final String Function(num)? texto;
  final ValueChanged<double> alMover;
  final VoidCallback alSoltar;
  final bool activa;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: activa ? 1 : .4,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Tono.suave, fontSize: 14),
              ),
            ),
            if (texto != null) Text(texto!(valor), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            thumbColor: Tono.acento,
            activeTrackColor: Tono.fuerte,
            inactiveTrackColor: Tono.apagado,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
            tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 0),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
          ),
          child: Semantics(
            label: nombre,
            child: Slider(
              min: desde,
              max: hasta,
              value: valor.toDouble().clamp(desde, hasta),
              divisions: ((hasta - desde) / salto).round(),
              semanticFormatterCallback: (v) => texto?.call(v) ?? '${(v * 100).round()} %',
              // Sin los decimales de más que deja la división
              onChanged: activa ? (v) => alMover((v * 100).round() / 100) : null,
              onChangeEnd: (_) => alSoltar(),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Una perilla redonda. Se agarra de toda su casilla, no solo del dibujo, y se mueve deslizando el dedo
/// hacia arriba o a la derecha para subir.
class Knob extends StatefulWidget {
  const Knob({
    super.key,
    required this.nombre,
    required this.valor,
    required this.desde,
    required this.hasta,
    required this.salto,
    required this.texto,
    required this.alMover,
    required this.alSoltar,
    this.activa = true,
    this.trabas = const [],
  });
  final String nombre;
  final num valor;
  final double desde, hasta, salto;

  /// Dónde se frena, además del cero y de las puntas
  final List<double> trabas;

  /// Cómo se lee el valor
  final String Function(num) texto;
  final ValueChanged<double> alMover;
  final VoidCallback alSoltar;
  final bool activa;

  @override
  State<Knob> createState() => _KnobState();
}

class _KnobState extends State<Knob> {
  /// Cuánto hay que deslizar para ir de una punta a la otra
  static const _recorrido = 200.0;

  /// Cuánto hay que seguir deslizando para salir de una traba
  static const _freno = 20.0;
  int? _dedo;
  bool _movio = false;

  /// Por dónde va el dedo
  double _va = 0;

  double get _valor => widget.valor.toDouble().clamp(widget.desde, widget.hasta);

  /// Al salto más cercano, sin los decimales de más que deja la cuenta
  double _justo(double v) =>
      double.parse((widget.desde + ((v - widget.desde) / widget.salto).round() * widget.salto).clamp(widget.desde, widget.hasta).toStringAsFixed(4));

  List<double> get _trabas {
    final w = widget;
    return {w.desde, if (w.desde < 0 && w.hasta > 0) 0.0, ...w.trabas, w.hasta}.toList()..sort();
  }

  /// Dónde está el dedo para un valor. En una traba, en el medio del freno
  double _lugar(double v) {
    final l = _trabas, antes = l.where((x) => x < v - widget.salto / 2).length;
    final traba = antes < l.length && (l[antes] - v).abs() <= widget.salto / 2;
    return (v - widget.desde) / (widget.hasta - widget.desde) * _recorrido + antes * _freno + (traba ? _freno / 2 : 0);
  }

  double _valorEn(double lugar) {
    var frenos = 0.0;
    double de(double x) => (x - widget.desde) / (widget.hasta - widget.desde) * _recorrido;
    for (final x in _trabas) {
      if (lugar < de(x) + frenos) break;
      if (lugar <= de(x) + frenos + _freno) return x;
      frenos += _freno;
    }
    return _justo(widget.desde + (lugar - frenos) / _recorrido * (widget.hasta - widget.desde));
  }

  void _mover(PointerMoveEvent t) {
    if (t.pointer != _dedo) return;
    _va = (_va + t.delta.dx - t.delta.dy).clamp(0, _recorrido + _trabas.length * _freno);
    final v = _valorEn(_va);
    if ((v - _valor).abs() < widget.salto / 2) return;
    _movio = true;
    if (_trabas.contains(v)) HapticFeedback.selectionClick();
    widget.alMover(v);
  }

  void _soltar(PointerEvent t) {
    if (t.pointer != _dedo) return;
    setState(() => _dedo = null);
    if (_movio) widget.alSoltar();
    _movio = false;
  }

  void _de(int pasos) {
    widget.alMover(_justo(_valor + pasos * widget.salto));
    widget.alSoltar();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, si = _dedo != null;
    String leer(int pasos) => w.texto(_justo(_valor + pasos * w.salto));
    return Semantics(
      slider: true,
      enabled: w.activa,
      label: w.nombre,
      value: w.texto(w.valor),
      increasedValue: leer(1),
      decreasedValue: leer(-1),
      onIncrease: w.activa ? () => _de(1) : null,
      onDecrease: w.activa ? () => _de(-1) : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: w.activa ? 1 : .4,
        child: RawGestureDetector(
          gestures: {
            Agarre: GestureRecognizerFactoryWithHandlers<Agarre>(() => Agarre(vale: (_) => widget.activa), (a) => a.vale = (_) => widget.activa),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (t) {
              if (!w.activa || _dedo != null || t.buttons != kPrimaryButton) return;
              _va = _lugar(_valor);
              setState(() => _dedo = t.pointer);
            },
            onPointerMove: _mover,
            onPointerUp: _soltar,
            onPointerCancel: _soltar,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Arriba, para que no lo tape el dedo
                Text(
                  w.texto(w.valor),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: si ? Tono.acento : Tono.texto),
                ),
                const SizedBox(height: 2),
                CustomPaint(
                  size: const Size(56, 52),
                  painter: _DibujoDeKnob(
                    (_valor - w.desde) / (w.hasta - w.desde),
                    // Los que tienen negativos se llenan desde el cero
                    w.desde < 0 && w.hasta > 0 ? -w.desde / (w.hasta - w.desde) : 0,
                    si,
                  ),
                ),
                Text(
                  w.nombre,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TextStyle(fontSize: 13, color: Tono.suave),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DibujoDeKnob extends CustomPainter {
  _DibujoDeKnob(this.v, this.cero, this.agarrada);
  final double v, cero;
  final bool agarrada;

  @override
  void paint(Canvas c, Size t) {
    // De las 7 a las 5, como un reloj
    const empieza = pi * .75, vuelta = pi * 1.5;
    final m = Offset(t.width / 2, 28), aro = Rect.fromCircle(center: m, radius: 23);
    Paint linea(Color x) => Paint()
      ..color = x
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    c.drawArc(aro, empieza, vuelta, false, linea(Tono.apagado));
    if ((v - cero).abs() > .001) c.drawArc(aro, empieza + vuelta * cero, vuelta * (v - cero), false, linea(Tono.fuerte));
    c.drawCircle(m, 17, Paint()..color = agarrada ? Tono.borde : Tono.panel);
    c.drawCircle(
      m,
      17,
      Paint()
        ..color = Tono.borde
        ..style = PaintingStyle.stroke,
    );
    final hacia = Offset.fromDirection(empieza + vuelta * v);
    c.drawLine(m + hacia * 6, m + hacia * 14, linea(agarrada ? Tono.texto : Tono.acento)..strokeWidth = 3.5);
  }

  @override
  bool shouldRepaint(_DibujoDeKnob v) => true;
}

/// Varias perillas repartidas a lo ancho, en los renglones que hagan falta.
class Knobs extends StatelessWidget {
  const Knobs({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      final n = children.length, entran = max(1, caja.maxWidth ~/ 66);
      // Renglones parejos: seis en tres y tres, no en cinco y una
      final columnas = (n / (n / entran).ceil()).ceil();
      final ancho = min(120.0, (caja.maxWidth / columnas).floorToDouble());
      return Wrap(
        alignment: WrapAlignment.center,
        runSpacing: 8,
        children: [for (final c in children) SizedBox(width: ancho, child: c)],
      );
    },
  );
}

/// La barra para deslizar algo a lo ancho: las del sistema no se ven en los teléfonos.
class BarraX extends StatefulWidget {
  const BarraX(this.lo, {super.key, required this.etiqueta, this.alArrastrar});
  final ScrollController lo;
  final String etiqueta;
  final VoidCallback? alArrastrar;

  @override
  State<BarraX> createState() => _BarraXState();
}

class _BarraXState extends State<BarraX> {
  @override
  void initState() {
    super.initState();
    _despues();
  }

  @override
  void didUpdateWidget(BarraX viejo) {
    super.didUpdateWidget(viejo);
    _despues();
  }

  // El largo del contenido se sabe recién al terminar el cuadro
  void _despues() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) => ListenableBuilder(
      listenable: widget.lo,
      builder: (_, _) {
        final p = widget.lo.hasClients && widget.lo.position.hasContentDimensions ? widget.lo.position : null;
        final sobra = p?.maxScrollExtent ?? 0, todo = sobra < 2;
        final ancho = todo ? caja.maxWidth : max(48.0, caja.maxWidth * p!.viewportDimension / (p.viewportDimension + sobra));
        final lugar = caja.maxWidth - ancho, x = todo ? 0.0 : (p!.pixels / sobra).clamp(0.0, 1.0) * lugar;
        void a(double px) {
          widget.alArrastrar?.call();
          widget.lo.jumpTo((px / lugar * sobra).clamp(0, sobra));
        }

        return Semantics(
          label: widget.etiqueta,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: todo
                ? null
                : (t) {
                    if (t.localPosition.dx < x || t.localPosition.dx > x + ancho) a(t.localPosition.dx - ancho / 2);
                  },
            onHorizontalDragUpdate: todo ? null : (t) => a(x + t.delta.dx),
            child: SizedBox(
              height: 34,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  margin: EdgeInsets.only(left: x),
                  width: ancho,
                  height: 8,
                  decoration: BoxDecoration(color: todo ? Tono.borde : Tono.pulgar, borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Se queda con el dedo desde que toca, si [vale] ese lugar; si no, la página se puede deslizar.
class Agarre extends OneSequenceGestureRecognizer {
  Agarre({required this.vale});
  bool Function(Offset) vale;

  @override
  bool isPointerAllowed(PointerDownEvent event) => super.isPointerAllowed(event) && vale(event.localPosition);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) => stopTrackingIfPointerNoLongerDown(event);
  @override
  void didStopTrackingLastPointer(int pointer) {}
  @override
  String get debugDescription => 'agarre';
}

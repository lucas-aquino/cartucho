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
                style: const TextStyle(color: Tono.suave, fontSize: 14),
              ),
            ),
            if (texto != null) Text(texto!(valor), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            thumbColor: Tono.dorado,
            activeTrackColor: Tono.rojo,
            inactiveTrackColor: Tono.apagado,
            overlayShape: RoundSliderOverlayShape(overlayRadius: 18),
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 9),
            tickMarkShape: RoundSliderTickMarkShape(tickMarkRadius: 0),
            padding: EdgeInsets.symmetric(horizontal: 9, vertical: 10),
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

/// Varias perillas en columnas, según el ancho que haya.
class Perillas extends StatelessWidget {
  const Perillas({super.key, required this.children, this.minimo});

  /// Cuántas columnas, como poco. Tres entran si los nombres son cortos
  final int? minimo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, caja) {
      final columnas = max(minimo ?? (children.length == 3 ? 3 : 2), min(children.length, caja.maxWidth ~/ 170)),
          ancho = (caja.maxWidth - (columnas - 1) * 14) / columnas;
      return Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [for (final c in children) SizedBox(width: ancho.floorToDouble(), child: c)],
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

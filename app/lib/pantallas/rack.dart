import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../iconos.dart';
import '../piezas.dart';
import '../tema.dart';

class Rack extends StatelessWidget {
  const Rack(this.e, this.paso, {super.key});
  final Estudio e;

  /// El paso que suena del patrón a la vista, o -1
  final ValueNotifier<int> paso;

  @override
  Widget build(BuildContext context) {
    final canales = e.proyecto['ch'] as List, p = e.patrones[e.patron];
    return Column(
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
              const Text('BPM', style: TextStyle(color: Tono.suave, fontSize: 14)),
              const SizedBox(width: 8),
              Numero(etiqueta: 'Tempo en BPM', valor: (e.proyecto['bpm'] as num).round(), alCambiar: (v) => e.editar('bpm', {'valor': v})),
            ],
          ),
        ),
        _Transporte(e),
        Expanded(
          child: Pagina(
            children: [
              Seccion(
                children: [
                  _Patrones(e),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 82,
                        child: Column(
                          children: [
                            for (var c = 0; c < canales.length; c++)
                              _Nombre(nombre: canales[c]['name'], elegido: c == e.canal, alTocar: () => e.elegirCanal(c)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, caja) {
                            // Siempre se ven 16; si el patrón es más largo, se desliza
                            final cuantos = max(16, p['len'] as int), ancho = caja.maxWidth / 16;
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Column(
                                children: [
                                  for (var c = 0; c < canales.length; c++)
                                    Semantics(
                                      container: true,
                                      label: 'Pasos de ${canales[c]['name']}',
                                      child: GestureDetector(
                                        onTapUp: (t) => e.cajita(c, (t.localPosition.dx / ancho).floor().clamp(0, cuantos - 1)),
                                        child: CustomPaint(size: Size(ancho * cuantos, 52), painter: _Pasos(p['d'][c], cuantos, p['len'], paso)),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Transporte extends StatelessWidget {
  const _Transporte(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Tono.hondo)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Row(
        children: [
          Boton(
            color: Tono.dorado,
            etiqueta: e.sonando ? 'Parar' : 'Tocar',
            alTocar: e.tocar,
            child: Dibujo(e.sonando ? Icono.parar : Icono.tocar, color: Tono.sobreDorado, lado: 28),
          ),
          const SizedBox(width: 6),
          Boton(
            color: e.cancion ? Tono.verde : Tono.dorado,
            etiqueta: e.cancion ? 'Suena la canción' : 'Suena el patrón',
            alTocar: e.cambiarModo,
            child: Text(
              e.cancion ? 'C' : 'P',
              style: const TextStyle(color: Tono.sobreDorado, fontWeight: FontWeight.w600, fontSize: 20),
            ),
          ),
          const Spacer(),
          Boton(etiqueta: 'Deshacer', alTocar: e.puedeDeshacer ? e.deshacer : null, child: const Dibujo(Icono.deshacer)),
          const SizedBox(width: 6),
          Boton(etiqueta: 'Rehacer', alTocar: e.puedeRehacer ? e.rehacer : null, child: const Dibujo(Icono.rehacer)),
        ],
      ),
    ),
  );
}

class _Patrones extends StatelessWidget {
  const _Patrones(this.e);
  final Estudio e;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: Tono.boton,
      border: Border.all(color: Tono.borde),
      borderRadius: BorderRadius.circular(10),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: e.patron,
        isExpanded: true,
        dropdownColor: Tono.boton,
        style: const TextStyle(fontFamily: 'Geist', color: Tono.crema, fontSize: 16),
        items: [
          for (final (i, p) in e.patrones.indexed)
            DropdownMenuItem(
              value: i,
              child: Text(p['name'], overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (i) => e.elegirPatron(i!),
      ),
    ),
  );
}

class _Nombre extends StatelessWidget {
  const _Nombre({required this.nombre, required this.elegido, required this.alTocar});
  final String nombre;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: elegido,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: alTocar,
      child: SizedBox(
        height: 52,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: elegido ? Tono.crema : Tono.boton,
            border: Border.all(color: Tono.borde),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            nombre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: elegido ? Tono.fondo : Tono.crema, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    ),
  );
}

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

class _Pasos extends CustomPainter {
  _Pasos(this.pasos, this.cuantos, this.largo, this.paso) : super(repaint: paso);
  final List<dynamic> pasos;
  final int cuantos, largo;
  final ValueNotifier<int> paso;

  @override
  void paint(Canvas lienzo, Size t) {
    final ancho = t.width / cuantos;
    for (var s = 0; s < cuantos; s++) {
      final r = RRect.fromLTRBR(s * ancho + 1, 3, (s + 1) * ancho - 1, t.height - 3, const Radius.circular(4));
      final base = s ~/ 4 % 2 == 0 ? Tono.apagado : Tono.apagado2;
      // Lo que queda después del final del patrón se ve más oscuro
      lienzo.drawRRect(r, Paint()..color = s < largo ? base : base.withValues(alpha: .45));
      final x = s < pasos.length ? pasos[s] : null;
      if (x != null) {
        final alto = r.height * (.3 + .7 * (x[1] as num));
        lienzo.save();
        lienzo.clipRRect(r);
        lienzo.drawRect(Rect.fromLTWH(r.left, r.bottom - alto, r.width, alto), Paint()..color = Tono.nota);
        lienzo.restore();
      }
      if (s == paso.value) {
        lienzo.drawRRect(
          r.deflate(1),
          Paint()
            ..color = Tono.dorado
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Pasos v) => v.pasos != pasos || v.cuantos != cuantos || v.largo != largo;
}

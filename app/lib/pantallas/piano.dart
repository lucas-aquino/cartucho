import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../grilla.dart';
import '../iconos.dart';
import '../notas.dart' show nombreDeNota, notasConEco;
import '../piezas.dart';
import '../rollo.dart';
import '../tema.dart';

/// El piano roll: ocupa toda la pantalla.
class Piano extends StatelessWidget {
  const Piano(this.r, {super.key});
  final Rollo r;
  Estudio get e => r.e;

  @override
  Widget build(BuildContext context) => Tablero(
    r,
    arriba: _arriba,
    zona: () => Zona(r, _Dibujante(r), etiqueta: 'Notas de ${e.proyecto['ch'][e.canal]['name']}: ${r.notas.length}'),
    herramientas: (alto) => herramientasDe(
      r,
      alto,
      que: 'notas',
      fila: 'semitono',
      propias: [
        Util('Bajar una octava', r.notas.isEmpty ? null : () => r.mover(0, -12), letra: '−8', alto: alto),
        Util('Subir una octava', r.notas.isEmpty ? null : () => r.mover(0, 12), letra: '+8', alto: alto),
      ],
    ),
  );

  Widget _arriba(double alto, bool ancha) {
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
    return Column(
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

class _Dibujante extends Dibujante {
  _Dibujante(super.r);
  static const _semi = {1, 3, 6, 8, 10};

  int get _n1 => r.alto - r.y ~/ r.fila;
  int get _n0 => max(r.bajo, r.alto - ((r.y + r.area.height) / r.fila).ceil());

  @override
  void filas() {
    final ancho = r.pasoAncho, fila = r.fila, a = r.area;
    for (var n = _n1; n >= _n0; n--) {
      caja(w0, py(n), a.width, fila - 1, _semi.contains(n % 12) ? const Color(0xff140e10) : const Color(0xff231a1d));
      if (n % 12 == 0) caja(w0, py(n) + fila - 1, a.width, 1, const Color(0xff5a4147));
    }
    for (var s = s0; s <= s1; s++) {
      final compas = s > 0 && s % 16 == 0;
      caja(px(s) - (compas ? 1 : 0), h0, compas ? 2 : 1, a.height, Color(compas ? 0xff8a6b6e : (s % 4 == 0 ? 0xff4a353a : 0xff000000)));
    }
    for (final n in notasConEco(r.patron, r.e.canal)) {
      if (n.eco) caja(px(n.paso) + 1, py(n.tono), n.largo * ancho - 2, fila - 1, Tono.dorado.withValues(alpha: .32));
    }
    // Lo que queda después del final del patrón
    caja(max(w0, px(r.largo)), h0, t.width, a.height, const Color(0x80000000));
    final suena = r.e.pulso.paso;
    if (suena >= 0) caja(px(suena), h0, ancho, a.height, Tono.dorado.withValues(alpha: .22));
    final alto = min(13.0, fila - 5);
    for (final n in notas) {
      final x = px(n.paso) + 1, w = n.largo * ancho - 2, y = py(n.tono), si = tomada(n);
      if (x > t.width || x + w < w0 || y > piso || y + fila < h0) continue;
      caja(x, y, w, fila - 1, si ? Dibujante.blanco : Tono.dorado);
      caja(x, y, w, 3, si ? Tono.nota : Dibujante.guia);
      // El borde del que se tira para alargar
      if (w > 18) caja(x + w - 5, y + 6, 2, max(0, fila - 12), const Color(0x4d000000));
      if (alto >= 9 && w > 34) texto(nombreDeNota(n.tono), x + 5, y + fila / 2 + 1, alto, Tono.sobreDorado);
    }
  }

  /// La intensidad
  @override
  void pie() {
    final alto = r.altoFuerza;
    if (alto == 0) return;
    l.save();
    l.clipRect(Rect.fromLTRB(w0, piso, t.width, t.height));
    caja(w0, piso, r.area.width, alto, Tono.panel);
    for (final n in notas) {
      final h = (alto - 6) * n.fuerza;
      caja(px(n.paso) + 2, t.height - h, max(3, r.pasoAncho - 4), h, tomada(n) ? Dibujante.blanco : Tono.nota);
    }
    l.restore();
    caja(0, piso, w0, alto, Tono.fondo);
    caja(0, piso, t.width, 1, Tono.borde);
    texto('Vol.', 8, piso + alto / 2, 13, Tono.crema);
  }

  @override
  void costado() {
    final fila = r.fila;
    caja(0, h0, w0, r.area.height, Tono.fondo);
    for (var n = _n1; n >= _n0; n--) {
      final negra = _semi.contains(n % 12), y = py(n), tocada = r.acto?.que == Que.tecla && r.acto!.tecla == n;
      caja(0, y, w0 - 3, fila - 1, tocada ? Tono.dorado : (negra ? const Color(0xff1f1518) : const Color(0xfff4efe4)));
      if (n % 12 == 0 || fila >= 17) {
        texto(nombreDeNota(n), 7, y + fila / 2, (fila - 6).clamp(9.0, 13.0), negra && !tocada ? Tono.crema : const Color(0xff8e1b2e));
      }
    }
  }

  @override
  int get cada => r.pasoAncho >= 34
      ? 1
      : r.pasoAncho * 4 >= 30
      ? 4
      : 16;
  @override
  String numero(int s) => '${s + 1}';
  @override
  bool fuerte(int s) => s % 4 == 0;
  @override
  (String, String) extremos(Nota n) => ('${n.paso + 1}', '${n.fin}');
}

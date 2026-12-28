import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../grilla.dart';
import '../iconos.dart';
import '../motor.dart';
import '../notas.dart' show alturas, notasConEco;
import '../piezas.dart';
import '../rollo.dart';
import '../tema.dart';

const _colores = [
  Color(0xfff0b429),
  Color(0xffe8405c),
  Color(0xff4fc46a),
  Color(0xff5aa9e6),
  Color(0xfff08a3c),
  Color(0xffb38cf0),
  Color(0xffff9fb0),
  Color(0xff3fc4b8),
];
Color _color(int patron) => _colores[patron % 8];
const _tinta = Color(0xff1b0a0d);

/// La canción: los patrones puestos en tracks.
class Cancion extends StatelessWidget {
  const Cancion(this.r, {super.key});
  final Rollo r;
  Estudio get e => r.e;

  @override
  Widget build(BuildContext context) {
    final int tracks = e.proyecto['tracks'];
    return Tablero(
      r,
      arriba: _arriba,
      zona: () => Zona(r, _Dibujante(r), etiqueta: 'Patrones de la canción: ${r.notas.length}, en $tracks tracks'),
      herramientas: (alto) => herramientasDe(
        r,
        alto,
        que: 'patrones',
        fila: 'track',
        propias: [
          Util('Quitar el último track', tracks > 8 ? r.quitarTrack : null, icono: Icono.menosTrack, alto: alto),
          Util('Agregar un track', tracks < 16 ? r.agregarTrack : null, icono: Icono.masTrack, alto: alto),
        ],
      ),
    );
  }

  Widget _arriba(double alto, bool ancha) {
    final paleta = _Paleta(e, alto);
    return Column(
      spacing: 5,
      children: [
        Row(
          spacing: 5,
          children: [
            Boton(
              etiqueta: e.sonando ? 'Parar' : 'Tocar',
              alto: alto,
              color: Tono.dorado,
              alTocar: () => e.tocar(r.desdeBarra),
              child: Dibujo(e.sonando ? Icono.parar : Icono.tocar, color: Tono.sobreDorado),
            ),
            SizedBox(width: 72, child: Cuenta(e, quieta: () => r.desdeBarra)),
            Expanded(child: ancha ? paleta : const SizedBox()),
            Boton(
              etiqueta: 'Deshacer',
              alto: alto,
              alTocar: e.puedeDeshacer ? () => r.viajar(e.deshacer) : null,
              child: const Dibujo(Icono.deshacer),
            ),
            Boton(etiqueta: 'Rehacer', alto: alto, alTocar: e.puedeRehacer ? () => r.viajar(e.rehacer) : null, child: const Dibujo(Icono.rehacer)),
          ],
        ),
        if (!ancha) paleta,
      ],
    );
  }
}

/// El patrón que se pone al tocar la grilla.
class _Paleta extends StatelessWidget {
  const _Paleta(this.e, this.alto);
  final Estudio e;
  final double alto;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: alto,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: e.patrones.length,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (_, i) {
        final si = i == e.patron;
        return Semantics(
          button: true,
          selected: si,
          child: GestureDetector(
            onTap: () => e.elegirPatron(i, amano: false),
            child: Opacity(
              opacity: si ? 1 : .5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 64, maxWidth: 190),
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: _color(i),
                  border: Border.all(color: si ? Dibujante.blanco : _color(i), width: 3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    e.patrones[i]['name'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _tinta, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Un patrón en miniatura: cuántas filas tiene y dónde va cada nota
typedef _Mini = ({int filas, List<({int paso, int largo, int fila})> notas});

class _Dibujante extends Dibujante {
  _Dibujante(super.r);

  /// Cada patrón llega nuevo del motor cuando cambia, así que la miniatura vale mientras sea el mismo
  static final _minis = Expando<_Mini>();

  static _Mini _mini(Json p) => _minis[p] ??= _hacer(p);
  static _Mini _hacer(Json p) {
    final int largo = p['len'];
    final con = [
      for (final (i, d) in (p['d'] as List).indexed)
        if ((d as List).any((x) => x != null)) i,
    ];
    final melodias = con.where((i) => p['m'][i] == true);
    if (melodias.isEmpty) {
      // Solo ritmo: sus golpes, una fila por instrumento
      return (
        filas: max(4, con.length),
        notas: [
          for (final (fila, i) in con.indexed)
            for (final n in notasConEco(p, i)) (paso: n.paso, largo: 1, fila: fila),
        ],
      );
    }
    final n = [for (final i in melodias) ...notasConEco(p, i)];
    final (bajo, alto) = alturas(n);
    return (filas: alto - bajo + 1, notas: [for (final x in n) (paso: x.paso, largo: min(x.largo, largo - x.paso), fila: alto - x.tono)]);
  }

  /// El nombre en el ancho que haya: primero achica la letra y después recorta el medio, porque el final es lo que distingue
  static (String, double) _nombre(String s, double ancho) {
    for (var z = 13.0; z >= 9; z--) {
      if (Dibujante.letra(s, z, _tinta).width <= ancho) return (s, z);
    }
    for (var k = s.length - 3; k > 0; k--) {
      final c = '${s.substring(0, k)}…${s.substring(s.length - 2)}';
      if (Dibujante.letra(c, 9, _tinta).width <= ancho) return (c, 9);
    }
    return (s.substring(max(0, s.length - 2)), 9);
  }

  @override
  void filas() {
    final ancho = r.pasoAncho, fila = r.fila, a = r.area;
    for (var n = 0; n <= r.alto; n++) {
      caja(w0, py(n), a.width, fila - 1, n.isOdd ? const Color(0xff140e10) : const Color(0xff231a1d));
    }
    for (var s = s0; s <= s1; s++) {
      if (s % 4 != 0 && ancho < 14 || s % 16 != 0 && ancho < 4) continue;
      caja(px(s), h0, 1, a.height, Color(s % 4 == 0 ? 0xff6b5056 : 0xff32262a));
    }
    // Lo que queda después del final de la canción
    caja(max(w0, px(r.termina)), h0, t.width, a.height, const Color(0x73000000));
    for (final n in notas) {
      final x = px(n.paso) + 1, w = n.largo * ancho - 2, y = py(n.tono), si = tomada(n);
      if (x > t.width || x + w < w0 || y > piso || y + fila < h0) continue;
      final suena = r.e.proyecto['suenaT'][n.tono] == true, c = suena ? 1.0 : .35;
      caja(x, y, w, fila - 1, (si ? Dibujante.blanco : _color(n.patron)).withValues(alpha: c));
      caja(x, y, w, si ? 6 : 3, (si ? _color(n.patron) : Dibujante.guia).withValues(alpha: c));
      if (fila > 34) _adentro(n, x, y + 20, w, fila - 25, c);
      if (w > 20) {
        final (s, z) = _nombre(r.e.patrones[n.patron]['name'], w - 6);
        // Si el bloque empieza antes de lo que se ve, el nombre queda a la vista
        final q = max(x, min(w0, x + w - Dibujante.letra(s, z, _tinta).width - 6));
        texto(s, q + 4, y + (fila > 34 ? 12 : fila / 2 + 1), z, _tinta);
      }
    }
  }

  void _adentro(Nota n, double x, double y, double w, double h, double c) {
    final Json p = r.e.patrones[n.patron];
    final int cada = p['len'], total = n.largo * 4;
    final paso = r.pasoAncho / 4;
    final (:filas, notas: mini) = _mini(p);
    if (paso < .4) return;
    final fila = h / filas, grueso = max(1.5, fila - (fila > 3 ? 1 : 0));
    for (var k = -(n.desde * 4 % cada); k < total; k += cada) {
      if (x + (k + cada) * paso < w0 || x + k * paso > t.width) continue;
      if (k > 0) caja(x + k * paso, y, 1, h, const Color(0x4d000000));
      for (final m in mini) {
        final a = max(0, k + m.paso), b = min(total, k + m.paso + m.largo);
        if (b <= a) continue;
        caja(
          x + a * paso,
          y + (m.fila + .5) * fila - grueso / 2,
          max(1, (b - a) * paso - (paso > 2 ? 1 : 0)),
          grueso,
          _tinta.withValues(alpha: .8 * c),
        );
      }
    }
  }

  @override
  void costado() {
    caja(0, h0, w0, r.area.height, Tono.fondo);
    final alto = min(34.0, r.fila - 22);
    for (var n = 0; n <= r.alto; n++) {
      final y = py(n);
      if (y > piso || y + r.fila < h0) continue;
      caja(0, y, w0 - 3, r.fila - 1, const Color(0xff1f1518));
      texto('Track ${n + 1}', 3, y + 10, 12, Tono.crema);
      for (final (letra, si, x, fondo, tinta) in [
        ('M', r.e.proyecto['tm'][n] == true, 1.0, Tono.nota, Dibujante.blanco),
        ('S', r.e.proyecto['ts'][n] == true, 29.0, Tono.dorado, _tinta),
      ]) {
        l.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y + 18, 26, alto), const Radius.circular(6)),
          Paint()..color = si ? fondo : const Color(0xff3d2a30),
        );
        final q = Dibujante.letra(letra, 13, si ? tinta : Tono.crema);
        q.paint(l, Offset(x + 13 - q.width / 2, y + 18 + (alto - q.height) / 2));
      }
    }
  }

  // La regla cuenta compases
  @override
  int get cada => r.pasoAncho * 4 >= 30
      ? 4
      : r.pasoAncho * 16 >= 30
      ? 16
      : 64;
  @override
  String numero(int s) => '${s ~/ 4 + 1}';
  @override
  bool fuerte(int s) => true;

  /// En compases, y con un punto el beat: 3.2 es el segundo beat del tercer compás
  @override
  (String, String) extremos(Nota n) =>
      ('${n.paso ~/ 4 + 1}${n.paso % 4 == 0 ? '' : '.${n.paso % 4 + 1}'}', n.fin % 4 == 0 ? '${n.fin ~/ 4}' : '${n.fin ~/ 4 + 1}.${n.fin % 4}');
}

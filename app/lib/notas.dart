import 'dart:math';

import 'motor.dart';

/// Una nota para dibujar. [eco]: es una repetición del loop
typedef Nota = ({int paso, int tono, double fuerza, int largo, bool eco});

const _nombres = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
String nombreDeNota(int n) => '${_nombres[n % 12]}${n ~/ 12 - 1}';

/// Las notas de un instrumento. Un paso guarda [tono, fuerza, largo] y, si es un acorde, un cuarto valor con las demás.
Iterable<Nota> notasDe(Json patron, int canal) sync* {
  final d = patron['d'][canal] as List;
  for (var s = 0; s < d.length; s++) {
    final x = d[s];
    if (x == null) continue;
    for (final n in [x, if (x.length > 3) ...x[3]]) {
      yield (paso: s, tono: (n[0] as num).round(), fuerza: (n[1] as num).toDouble(), largo: (n[2] as num).round(), eco: false);
    }
  }
}

/// Las mismas notas con las repeticiones de su loop.
List<Nota> notasConEco(Json patron, int canal) {
  final propias = notasDe(patron, canal).toList();
  final int cada = patron['u'][canal] ?? 0, total = patron['len'];
  return [
    ...propias,
    if (cada > 0)
      for (var k = cada; k < total; k += cada)
        for (final n in propias)
          if (n.paso + k < total) (paso: n.paso + k, tono: n.tono, fuerza: n.fuerza, largo: min(n.largo, total - n.paso - k), eco: true),
  ];
}

/// Las alturas a mostrar en una miniatura: al menos una octava.
(int, int) alturas(Iterable<Nota> notas) {
  var bajo = 127, alto = 0;
  for (final n in notas) {
    bajo = min(bajo, n.tono);
    alto = max(alto, n.tono);
  }
  while (alto - bajo < 11) {
    alto++;
    if (alto - bajo < 11) bajo--;
  }
  return (bajo, alto);
}

String decibeles(num v) => v > 0 ? '${(40 * log(v) / ln10).toStringAsFixed(1)} dB' : '−∞ dB';

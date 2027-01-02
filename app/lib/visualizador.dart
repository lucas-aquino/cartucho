import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'estudio.dart';
import 'tema.dart';

const visualizadores = ['Línea de frecuencias', 'Onda', 'Barras', 'Espejo', 'Cascada', 'Canales'];

/// Las frecuencias de lo que suena, de 0 a 1 entre −80 y −8 dB, un poco suavizadas en el tiempo.
class Espectro {
  static const n = 1024;
  static final _ventana = [for (var i = 0; i < n; i++) .42 - .5 * cos(2 * pi * i / n) + .08 * cos(4 * pi * i / n)];
  final _re = Float64List(n), _im = Float64List(n), _antes = Float64List(n ~/ 2);
  final valores = Float64List(n ~/ 2);

  void medir(List<double> onda) {
    for (var i = 0, j = 0; i < n; i++) {
      _re[j] = onda[i] * _ventana[i];
      _im[j] = 0;
      // El siguiente, con los bits al revés
      var k = n >> 1;
      while (k > 0 && j & k != 0) {
        j ^= k;
        k >>= 1;
      }
      j |= k;
    }
    for (var m = 2; m <= n; m <<= 1) {
      final c = cos(2 * pi / m), s = -sin(2 * pi / m), medio = m >> 1;
      for (var i = 0; i < n; i += m) {
        var a = 1.0, b = 0.0;
        for (var j = i; j < i + medio; j++) {
          final k = j + medio, x = _re[k] * a - _im[k] * b, y = _re[k] * b + _im[k] * a;
          _re[k] = _re[j] - x;
          _im[k] = _im[j] - y;
          _re[j] += x;
          _im[j] += y;
          final t = a * c - b * s;
          b = a * s + b * c;
          a = t;
        }
      }
    }
    for (var i = 0; i < n ~/ 2; i++) {
      _antes[i] = .55 * _antes[i] + .45 * sqrt(_re[i] * _re[i] + _im[i] * _im[i]) / n;
      valores[i] = _antes[i] < 1e-5 ? 0 : ((20 * log(_antes[i]) / ln10 + 80) / 72).clamp(0, 1);
    }
  }
}

/// Lo que suena, dibujado. Al tocarlo cambia de forma.
class Visualizador extends StatefulWidget {
  const Visualizador(this.e, {super.key, this.alto = 52});
  final Estudio e;
  final double alto;

  @override
  State<Visualizador> createState() => _VisualizadorState();
}

class _VisualizadorState extends State<Visualizador> {
  Estudio get e => widget.e;
  final _espectro = Espectro();
  final _cuadro = ValueNotifier(0);
  var _bandas = <double>[];
  final _cascada = <List<double>>[];
  Float32List? _onda;
  bool _quieto = false;
  int _hz = 48000;

  @override
  void initState() {
    super.initState();
    e.pulso.addListener(_mirar);
  }

  @override
  void dispose() {
    e.pulso.removeListener(_mirar);
    e.pulso.dibujando = false;
    _cuadro.dispose();
    super.dispose();
  }

  void _mirar() {
    if (_quieto) return;
    _onda = e.m.onda;
    final hz = e.m.estado.hz;
    if (hz > 0) _hz = hz;
    if (e.visualizador != 1 && e.visualizador != 5) _espectro.medir(_onda!);
    if (e.visualizador == 4 && _cuadro.value.isEven) _cascada.add([..._calcular(10)]);
    _cuadro.value++;
    // Hasta que se vaya lo último que sonó
    e.pulso.dibujando = _bandas.any((v) => v > 0) || _cascada.any((c) => c.any((v) => v > 0));
  }

  /// Bandas en escala logarítmica, de 45 Hz a 14 kHz: graves a la izquierda. Suben al instante y bajan suave
  List<double> _calcular(int n) {
    if (_bandas.length != n) _bandas = List.filled(n, 0);
    final v = _espectro.valores, ancho = _hz / Espectro.n;
    for (var i = 0; i < n; i++) {
      final p = 45 * pow(311, i / n) / ancho, q = 45 * pow(311, (i + 1) / n) / ancho, k = p.floor();
      var m = v[k] + (v[k + 1] - v[k]) * (p - k);
      for (var j = k + 1; j < q && j < v.length; j++) {
        m = max(m, v[j]);
      }
      _bandas[i] = max(((m - .15) / .75).clamp(0, 1), _bandas[i] - .04);
    }
    return _bandas;
  }

  void _cambiar() {
    e.visualizador = (e.visualizador + 1) % visualizadores.length;
    _bandas = [];
    _cascada.clear();
    e.decir(visualizadores[e.visualizador]);
  }

  @override
  Widget build(BuildContext context) {
    _quieto = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: 'Visualización: ${visualizadores[e.visualizador]}. Toca para cambiar',
      onTap: _cambiar,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _cambiar,
        child: Container(
          height: widget.alto,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Tono.lienzo,
            border: Border.all(color: Tono.hondo),
            borderRadius: BorderRadius.circular(10),
          ),
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _Pintor(this)),
          ),
        ),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.v) : super(repaint: v._cuadro);
  final _VisualizadorState v;
  static const _calor = [
    Color(0xff6b2035),
    Color(0xff6b2035),
    Color(0xffa82b45),
    Color(0xffe8405d),
    Color(0xfff08a3c),
    Color(0xfff0b42a),
    Color(0xffffe9a8),
  ];

  @override
  void paint(Canvas l, Size t) {
    final w = t.width, h = t.height, p = Paint();
    if (w < 4) return;
    void caja(double x, double y, double ancho, double alto, Color c) => l.drawRect(Rect.fromLTWH(x, y, ancho, alto), p..color = c);
    void curva(int n, double Function(int) y) {
      final c = Path()..moveTo(0, y(0));
      for (var i = 1; i < n; i++) {
        c.lineTo(i / (n - 1) * w, y(i));
      }
      l.drawPath(
        c,
        Paint()
          ..color = Tono.dorado
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    switch (v.e.visualizador) {
      case 0:
        final n = max(2, (w / 4).round()), b = v._calcular(n);
        curva(n, (i) => h - 4 - b[i] * (h - 8));
      case 1:
        final n = max(2, (w / 2).round()), o = v._onda;
        // Empieza siempre donde la onda sube, para que no baile
        var desde = 0;
        if (o != null) {
          while (desde < 400 && !(o[desde] < 0 && o[desde + 1] >= 0)) {
            desde++;
          }
          if (desde == 400) desde = 0;
        }
        curva(n, (i) => h / 2 - (o == null ? 0 : o[desde + i * 600 ~/ n].clamp(-.8, .8)) * h * .62);
      case 2:
        final n = max(6, w ~/ 10), b = v._calcular(n), s = w / n;
        for (var i = 0; i < n; i++) {
          for (var k = 0; k < max(1, (b[i] * 8).round()); k++) {
            caja(i * s + 1, h - (k + 1) * h / 8 + 1, s - 2, h / 8 - 1, k > 5 ? Tono.nota : Tono.dorado);
          }
        }
      case 3:
        final n = max(4, w ~/ 12), b = v._calcular(n), s = w / 2 / n;
        for (var i = 0; i < n; i++) {
          final y = max(1.0, b[i] * (h / 2 - 3)), c = i.isOdd ? Tono.nota : Tono.dorado;
          caja(w / 2 + i * s + .5, h / 2 - y, s - 1, y * 2, c);
          caja(w / 2 - (i + 1) * s + .5, h / 2 - y, s - 1, y * 2, c);
        }
      case 4:
        final n = (w / 4).ceil(), c = v._cascada;
        if (c.length > n) c.removeRange(0, c.length - n);
        for (final (i, columna) in c.indexed) {
          for (final (k, x) in columna.indexed) {
            if (x >= .06) caja(w - (c.length - i) * 4, h - (k + 1) * h / 10, 4, h / 10, _calor[min(6, (x * 7).floor())]);
          }
        }
      default:
        final n = (v.e.proyecto['ch'] as List).length, s = w / n;
        for (var i = 0; i < n; i++) {
          final y = max(2.0, (v._quieto ? 0 : v.e.pulso.niveles[i]) * (h - 4));
          caja(i * s + 1, h - y, max(1, s - 2), y, i == v.e.canal ? Tono.dorado : Tono.nota);
        }
    }
  }

  @override
  bool shouldRepaint(_Pintor v) => true;
}

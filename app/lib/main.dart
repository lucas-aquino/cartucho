import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'motor.dart';

void main() => runApp(const App());

const _fondo = Color(0xff000000), _panel = Color(0xff120b0d), _borde = Color(0xff3a2128);
const _crema = Color(0xfff7ebe0), _rojo = Color(0xffe8405c), _dorado = Color(0xfff0b429), _verde = Color(0xff4fc46a);

class App extends StatelessWidget {
  const App({super.key, this.motor});
  final Motor? motor;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Cartucho',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _rojo, brightness: Brightness.dark, surface: _fondo),
      scaffoldBackgroundColor: _fondo,
    ),
    home: Prueba(motor: motor),
  );
}

/// La pantalla de la prueba: tocar, un rack simple y el retraso del sonido.
class Prueba extends StatefulWidget {
  const Prueba({super.key, this.motor});
  final Motor? motor;

  @override
  State<Prueba> createState() => _PruebaState();
}

class _PruebaState extends State<Prueba> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Motor m = widget.motor ?? Motor();
  late final Ticker _reloj;
  final _paso = ValueNotifier(-1);
  int demo = 0, patron = 0, elegido = 4;
  bool sonando = false, cancion = false, sinAudio = false;
  final _medidas = <double>[];
  bool _midiendo = false;
  int _antes = 0, _cuadros = 0, _bloque = 0, _cortes = 0, _ultimo = 0, _quieto = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    m.orden('demo', {'cual': demo});
    sinAudio = !m.preparar();
    _reloj = createTicker(_cuadro);
    _despertar();
  }

  /// El reloj se para solo al rato de no pasar nada, para no redibujar ni gastar batería de más
  void _despertar() {
    _quieto = 0;
    if (!_reloj.isActive) _reloj.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reloj.dispose();
    _paso.dispose();
    m.cerrar();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && sonando) _tocar();
  }

  /// Una vez por cuadro: por dónde va la música y si ya sonó la nota de la medición.
  void _cuadro(Duration _) {
    final e = m.estado;
    _quieto = sonando || _midiendo || e.cuenta > 0 ? 0 : _quieto + 1;
    if (_quieto > 60) _reloj.stop();
    // Se cambió la salida, por ejemplo al enchufar auriculares: se abre la nueva y sigue
    if (sonando && e.haySalida == 0) {
      setState(() => sinAudio = !(sonando = m.tocar(cancion ? -1 : patron, max(0, _ultimo))));
      return;
    }
    if (e.cuenta > 0) _ultimo = e.paso;
    if (e.cuenta > 0 && cancion && e.que < 0) {
      _paso.value = _enCancion(e.paso);
    } else {
      _paso.value = e.cuenta > 0 && e.que == patron ? e.paso : -1;
    }
    if (e.bloque != _bloque || e.cortes != _cortes) {
      _bloque = e.bloque;
      _cortes = e.cortes;
      setState(() {});
    }
    if (_midiendo && (e.retraso != _antes || ++_cuadros > 30)) {
      _midiendo = false;
      if (e.retraso > 0) setState(() => _medidas.add(e.retraso / 1000));
    }
  }

  /// El paso del patrón a la vista, si suena en ese punto de la canción
  int _enCancion(int paso) {
    for (final b in m.proyecto['clips']) {
      final int s = b['s'] * 4, l = b['l'] * 4, o = b['o'] * 4;
      if (b['p'] == patron && paso >= s && paso < s + l) return (paso - s + o) % (m.patrones[patron]['len'] as int);
    }
    return -1;
  }

  void _tocar() => setState(() {
    if (sonando) {
      m.parar();
      sonando = false;
    } else {
      sonando = m.tocar(cancion ? -1 : patron);
      sinAudio = !sonando;
      _despertar();
    }
  });

  void _modo() => setState(() {
    cancion = !cancion;
    if (sonando) m.seguir(cancion ? -1 : patron);
  });

  void _patron(int i) => setState(() {
    patron = i;
    if (sonando && !cancion) m.seguir(i);
  });

  void _demo(int? i) => setState(() {
    if (i == null) return;
    if (sonando) _tocar();
    demo = i;
    patron = 0;
    m.orden('demo', {'cual': i});
  });

  void _bpm(int d) => setState(() => m.orden('bpm', {'valor': (m.proyecto['bpm'] as num) + d}));

  void _cajita(int canal, int paso) => setState(() {
    final d = m.patrones[patron]['d'][canal] as List;
    final habia = paso < d.length && d[paso] != null;
    m.orden('paso', {'patron': patron, 'canal': canal, 'paso': paso, 'poner': !habia});
    if (!habia && !sonando) m.probar(canal, m.proyecto['ch'][canal]['base']);
  });

  void _medir() {
    _antes = m.estado.retraso;
    _cuadros = 0;
    _midiendo = m.probar(elegido, m.proyecto['ch'][elegido]['base']);
    _despertar();
    if (sinAudio == _midiendo) setState(() => sinAudio = !_midiendo);
  }

  @override
  Widget build(BuildContext context) {
    final e = m.estado;
    final ultimas = _medidas.sublist(max(0, _medidas.length - 10));
    final ordenadas = [...ultimas]..sort();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Row(
                  children: [
                    _Boton(
                      color: _dorado,
                      etiqueta: sonando ? 'Parar' : 'Tocar',
                      alTocar: _tocar,
                      child: Icon(sonando ? Icons.stop_rounded : Icons.play_arrow_rounded, color: _fondo, size: 30),
                    ),
                    const SizedBox(width: 8),
                    _Boton(
                      color: cancion ? _verde : _dorado,
                      etiqueta: cancion ? 'Modo canción' : 'Modo patrón',
                      alTocar: _modo,
                      child: Text(
                        cancion ? 'C' : 'P',
                        style: const TextStyle(color: _fondo, fontWeight: FontWeight.w700, fontSize: 18),
                      ),
                    ),
                    const Spacer(),
                    _Boton(
                      etiqueta: 'Bajar BPM',
                      alTocar: () => _bpm(-1),
                      child: const Icon(Icons.remove, color: _crema),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${(m.proyecto['bpm'] as num).round()}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _crema, fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ),
                    _Boton(
                      etiqueta: 'Subir BPM',
                      alTocar: () => _bpm(1),
                      child: const Icon(Icons.add, color: _crema),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Lista(valor: demo, opciones: const ['Aventura', 'Mazmorra', 'Jefe final'], alElegir: _demo),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Lista(valor: patron, opciones: [for (final p in m.patrones) p['name']], alElegir: (i) => i == null ? null : _patron(i)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (var c = 0; c < (m.proyecto['ch'] as List).length; c++)
                  _Fila(
                    nombre: m.proyecto['ch'][c]['name'],
                    pasos: m.patrones[patron]['d'][c],
                    elegido: c == elegido,
                    paso: _paso,
                    alElegir: () {
                      setState(() => elegido = c);
                      if (!sonando) m.probar(c, m.proyecto['ch'][c]['base']);
                    },
                    alTocar: (s) => _cajita(c, s),
                  ),
                const SizedBox(height: 16),
                Semantics(
                  button: true,
                  label: 'Tocar para medir el retraso',
                  child: Listener(
                    onPointerDown: (_) => _medir(),
                    child: Container(
                      height: 130,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _panel,
                        border: Border.all(color: _dorado, width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _medidas.isEmpty ? 'Toca aquí' : '${_medidas.last.toStringAsFixed(1)} ms',
                            style: const TextStyle(color: _dorado, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            ordenadas.isEmpty
                                ? 'Mide cuánto tarda en sonar'
                                : 'Mediana de ${ordenadas.length}: ${ordenadas[ordenadas.length ~/ 2].toStringAsFixed(1)} ms',
                            style: const TextStyle(color: _crema, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  sinAudio ? 'No se pudo abrir la salida de audio. ${m.error}' : '${e.hz} Hz · bloques de ${e.bloque} · ${e.cortes} cortes',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: sinAudio ? _rojo : _crema.withValues(alpha: .75), fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Boton extends StatelessWidget {
  const _Boton({required this.etiqueta, required this.alTocar, required this.child, this.color = _panel});
  final String etiqueta;
  final VoidCallback alTocar;
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: etiqueta,
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _borde),
      ),
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 52, height: 52, child: Center(child: child)),
      ),
    ),
  );
}

class _Lista extends StatelessWidget {
  const _Lista({required this.valor, required this.opciones, required this.alElegir});
  final int valor;
  final List<dynamic> opciones;
  final ValueChanged<int?> alElegir;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: _panel,
      border: Border.all(color: _borde),
      borderRadius: BorderRadius.circular(12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: valor,
        isExpanded: true,
        dropdownColor: _panel,
        style: const TextStyle(color: _crema, fontSize: 16),
        items: [
          for (var i = 0; i < opciones.length; i++)
            DropdownMenuItem(
              value: i,
              child: Text('${opciones[i]}', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: alElegir,
      ),
    ),
  );
}

/// Un instrumento y sus primeras 16 cajitas.
class _Fila extends StatelessWidget {
  const _Fila({required this.nombre, required this.pasos, required this.elegido, required this.paso, required this.alElegir, required this.alTocar});
  final String nombre;
  final List<dynamic> pasos;
  final bool elegido;
  final ValueNotifier<int> paso;
  final VoidCallback alElegir;
  final ValueChanged<int> alTocar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: SizedBox(
      height: 46,
      child: Row(
        children: [
          Semantics(
            button: true,
            selected: elegido,
            child: Listener(
              onPointerDown: (_) => alElegir(),
              child: Container(
                width: 88,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: elegido ? _crema : _panel,
                  border: Border.all(color: _borde),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: elegido ? _fondo : _crema, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: LayoutBuilder(
              builder: (_, caja) => Semantics(
                container: true,
                label: 'Pasos de $nombre',
                child: GestureDetector(
                  onTapUp: (t) => alTocar((t.localPosition.dx / caja.maxWidth * 16).floor().clamp(0, 15)),
                  child: CustomPaint(size: Size.infinite, painter: _Pasos(pasos, paso)),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Pasos extends CustomPainter {
  _Pasos(this.pasos, this.paso) : super(repaint: paso);
  final List<dynamic> pasos;
  final ValueNotifier<int> paso;

  @override
  void paint(Canvas lienzo, Size t) {
    final ancho = t.width / 16;
    for (var s = 0; s < 16; s++) {
      final r = RRect.fromLTRBR(s * ancho + 1, 0, (s + 1) * ancho - 1, t.height, const Radius.circular(4));
      lienzo.drawRRect(r, Paint()..color = s ~/ 4 % 2 == 0 ? const Color(0xff241b1e) : const Color(0xff3d1a24));
      final x = s < pasos.length ? pasos[s] : null;
      if (x != null) {
        final alto = t.height * (.3 + .7 * (x[1] as num));
        lienzo.save();
        lienzo.clipRRect(r);
        lienzo.drawRect(Rect.fromLTWH(r.left, t.height - alto, r.width, alto), Paint()..color = _rojo);
        lienzo.restore();
      }
      if (s == paso.value) {
        lienzo.drawRRect(
          r.deflate(1),
          Paint()
            ..color = _dorado
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Pasos v) => v.pasos != pasos;
}

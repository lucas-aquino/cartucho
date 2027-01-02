import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../estudio.dart';
import '../motor.dart';
import '../notas.dart';
import '../piezas.dart';
import '../tema.dart';

/// El volumen general fijo a la izquierda y los instrumentos al lado, que se deslizan.
class Mixer extends StatefulWidget {
  const Mixer(this.e, {super.key});
  final Estudio e;

  @override
  State<Mixer> createState() => _MixerState();
}

class _MixerState extends State<Mixer> {
  Estudio get e => widget.e;
  final _x = ScrollController();

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canales = e.proyecto['ch'] as List;
    return Seccion(
      titulo: 'Mixer',
      children: [
        Row(
          children: [
            _tira(
              fondo: Degradado.tira(true),
              arriba: const SizedBox(
                height: 44,
                child: Center(
                  child: Text('Master', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                ),
              ),
              paneo: const SizedBox(height: 34),
              etiqueta: 'Volumen general',
              valor: e.proyecto['master'],
              medidor: 16,
              alMover: (v) => e.editar('master', {'valor': v, 'vivo': true}),
              abajo: const SizedBox(height: 44),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: SingleChildScrollView(
                controller: _x,
                scrollDirection: Axis.horizontal,
                child: Row(spacing: 6, children: [for (final (i, c) in canales.indexed) _canal(i, c)]),
              ),
            ),
          ],
        ),
        BarraX(_x, etiqueta: 'Desplazar el mixer'),
      ],
    );
  }

  Widget _canal(int i, Json c) {
    final String nombre = c['name'];
    Widget boton(String letra, String que, bool puesto, Color color, String orden) => Expanded(
      child: Semantics(
        button: true,
        toggled: puesto,
        label: '$que $nombre',
        excludeSemantics: true,
        onTap: () => e.editar(orden, {'canal': i}),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => e.editar(orden, {'canal': i}),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: puesto ? color : Tono.boton,
              border: Border.all(color: puesto ? color : Tono.borde),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              letra,
              style: TextStyle(fontWeight: FontWeight.w600, color: puesto && color == Tono.acento ? Tono.sobreAcento : Tono.texto),
            ),
          ),
        ),
      ),
    );
    return Opacity(
      opacity: e.proyecto['suena'][i] ? 1 : .5,
      child: _tira(
        fondo: Degradado.tira(false),
        arriba: Semantics(
          button: true,
          selected: i == e.canal,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => e.elegirCanal(i),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(gradient: Degradado.nombre(i == e.canal), borderRadius: BorderRadius.circular(8)),
              child: Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: i == e.canal ? Tono.fondo : Tono.texto),
              ),
            ),
          ),
        ),
        paneo: _Paneo(
          nombre: nombre,
          valor: (c['pan'] as num).toDouble(),
          alMover: (v) => e.editar('paneo', {'canal': i, 'valor': v, 'vivo': true}),
          alSoltar: e.confirmar,
        ),
        etiqueta: 'Volumen $nombre',
        valor: c['vol'],
        medidor: i,
        alMover: (v) => e.editar('volumen', {'canal': i, 'valor': v, 'vivo': true}),
        abajo: Row(
          spacing: 4,
          children: [boton('M', 'Silenciar', c['mute'], Tono.fuerte, 'silencio'), boton('S', 'Solo', c['solo'], Tono.acento, 'solo')],
        ),
      ),
    );
  }

  Widget _tira({
    required Gradient fondo,
    required Widget arriba,
    required Widget paneo,
    required String etiqueta,
    required num valor,
    required int medidor,
    required ValueChanged<double> alMover,
    required Widget abajo,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: ColoredBox(
      color: fondo.colors.last,
      child: Stack(
        children: [
          // Solo arriba: en una pieza tan alta, algunos equipos cortan el degradado
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 180,
            child: DecoratedBox(decoration: BoxDecoration(gradient: fondo)),
          ),
          Container(
            width: 92,
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                arriba,
                paneo,
                _Fader(etiqueta: etiqueta, valor: valor.toDouble(), canal: medidor, pulso: e.pulso, alMover: alMover, alSoltar: e.confirmar),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(decibeles(valor), textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(fontSize: 13)),
                ),
                abajo,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// El volumen y, al lado, su medidor. Se arrastra desde cualquier parte sin que salte.
class _Fader extends StatefulWidget {
  const _Fader({
    required this.etiqueta,
    required this.valor,
    required this.canal,
    required this.pulso,
    required this.alMover,
    required this.alSoltar,
  });
  final String etiqueta;
  final double valor;
  final int canal;
  final Pulso pulso;
  final ValueChanged<double> alMover;
  final VoidCallback alSoltar;

  @override
  State<_Fader> createState() => _FaderState();
}

class _FaderState extends State<_Fader> {
  static const _alto = 150.0, _perilla = 26.0;
  double _v = 0;

  void _saltar(double d) {
    widget.alMover((widget.valor + d).clamp(0, 1));
    widget.alSoltar();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: widget.etiqueta,
    value: decibeles(widget.valor),
    increasedValue: decibeles((widget.valor + .05).clamp(0, 1)),
    decreasedValue: decibeles((widget.valor - .05).clamp(0, 1)),
    onIncrease: () => _saltar(.05),
    onDecrease: () => _saltar(-.05),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _v = widget.valor,
      onVerticalDragUpdate: (t) {
        _v -= t.delta.dy / (_alto - _perilla);
        widget.alMover((_v.clamp(0.0, 1.0) * 100).round() / 100);
      },
      onVerticalDragEnd: (_) => widget.alSoltar(),
      onVerticalDragCancel: widget.alSoltar,
      child: CustomPaint(size: const Size(double.infinity, _alto), painter: _DibujoFader(widget.valor, widget.canal, widget.pulso)),
    ),
  );
}

class _DibujoFader extends CustomPainter {
  _DibujoFader(this.valor, this.canal, this.pulso) : super(repaint: pulso);
  final double valor;
  final int canal;
  final Pulso pulso;

  @override
  void paint(Canvas lienzo, Size t) {
    const g = _FaderState._perilla;
    final x = t.width * .38, y = g / 2 + (1 - valor) * (t.height - g);
    RRect caja(double a, double b, double c, double d, double r) => RRect.fromLTRBR(a, b, c, d, Radius.circular(r));
    lienzo.drawRRect(caja(x - 3, g / 2, x + 3, t.height - g / 2, 3), Paint()..color = const Color(0xff000000));
    lienzo.drawRRect(
      caja(x - 3, y, x + 3, t.height - g / 2, 3),
      Paint()..shader = Degradado.nota.createShader(Rect.fromLTRB(0, g / 2, t.width, t.height - g / 2)),
    );
    lienzo.drawRRect(caja(x - 18, y - g / 2, x + 18, y + g / 2, 6), Paint()..color = Tono.texto);
    lienzo.drawRect(Rect.fromLTRB(x - 12, y - 1, x + 12, y + 1), Paint()..color = Tono.fuerte);
    final m = caja(t.width - 20, 4, t.width - 10, t.height - 4, 5), nivel = pulso.niveles[canal];
    lienzo.drawRRect(m, Paint()..color = const Color(0xff000000));
    if (nivel <= 0) return;
    lienzo.save();
    lienzo.clipRRect(m);
    lienzo.drawRect(
      Rect.fromLTRB(m.left, m.bottom - m.height * nivel, m.right, m.bottom),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: Tono.paleta.medidor,
          stops: [.4, .75, 1],
        ).createShader(m.outerRect),
    );
    lienzo.restore();
  }

  @override
  bool shouldRepaint(_DibujoFader v) => v.valor != valor || v.canal != canal;
}

/// De izquierda a derecha. Con dos toques vuelve al centro.
class _Paneo extends StatefulWidget {
  const _Paneo({required this.nombre, required this.valor, required this.alMover, required this.alSoltar});
  final String nombre;
  final double valor;
  final ValueChanged<double> alMover;
  final VoidCallback alSoltar;

  @override
  State<_Paneo> createState() => _PaneoState();
}

class _PaneoState extends State<_Paneo> {
  double _v = 0;

  static String _leer(double v) {
    final p = (v.clamp(-1.0, 1.0) * 100).round();
    return p == 0 ? 'Centro' : '${p.abs()} % ${p < 0 ? 'izquierda' : 'derecha'}';
  }

  void _poner(double v) {
    widget.alMover((v.clamp(-1.0, 1.0) * 10).round() / 10);
    widget.alSoltar();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, caja) => Semantics(
        slider: true,
        label: 'Paneo ${widget.nombre}',
        value: _leer(widget.valor),
        increasedValue: _leer(widget.valor + .1),
        decreasedValue: _leer(widget.valor - .1),
        onIncrease: () => _poner(widget.valor + .1),
        onDecrease: () => _poner(widget.valor - .1),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: () => _poner(0),
          onHorizontalDragStart: (_) => _v = widget.valor,
          onHorizontalDragUpdate: (t) {
            _v += t.delta.dx / (caja.maxWidth - 24) * 2;
            widget.alMover((_v.clamp(-1.0, 1.0) * 10).round() / 10);
          },
          onHorizontalDragEnd: (_) => widget.alSoltar(),
          onHorizontalDragCancel: widget.alSoltar,
          child: CustomPaint(size: const Size(double.infinity, 34), painter: _DibujoPaneo(widget.valor)),
        ),
      ),
    );
  }
}

class _DibujoPaneo extends CustomPainter {
  _DibujoPaneo(this.valor);
  final double valor;

  @override
  void paint(Canvas lienzo, Size t) {
    final y = t.height / 2, medio = t.width / 2, x = medio + valor * (medio - 12);
    lienzo.drawRRect(RRect.fromLTRBR(8, y - 2, t.width - 8, y + 2, const Radius.circular(2)), Paint()..color = const Color(0xff000000));
    lienzo.drawRect(Rect.fromLTRB(medio < x ? medio : x, y - 2, medio < x ? x : medio, y + 2), Paint()..color = Tono.fuerte);
    lienzo.drawRect(Rect.fromLTRB(medio - 1, y - 6, medio + 1, y + 6), Paint()..color = Tono.borde);
    lienzo.drawCircle(Offset(x, y), 7, Paint()..color = Tono.acento);
  }

  @override
  bool shouldRepaint(_DibujoPaneo v) => v.valor != valor;
}

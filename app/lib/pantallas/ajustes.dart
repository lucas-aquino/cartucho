import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../piezas.dart';
import '../tema.dart';
import 'exportar.dart';

class Ajustes extends StatefulWidget {
  const Ajustes(this.e, {super.key});
  final Estudio e;

  @override
  State<Ajustes> createState() => _AjustesState();
}

class _AjustesState extends State<Ajustes> {
  Estudio get e => widget.e;
  late final _nombre = TextEditingController(text: e.nombre);
  final _medidas = <double>[];

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _nombrar() {
    if (_nombre.text.trim() != e.nombre) e.editar('nombrar', {'nombre': _nombre.text});
    _nombre.text = e.nombre;
  }

  Future<void> _medir() async {
    final m = e.m;
    m.preparar();
    final antes = m.estado.retraso;
    if (!m.probar(e.canal, e.proyecto['ch'][e.canal]['base'])) return e.decir('No se pudo abrir la salida de audio. ${m.error}');
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (!mounted) return;
      if (m.estado.retraso != antes) break;
    }
    final r = m.estado.retraso;
    if (r > 0) setState(() => _medidas.add(r / 1000));
  }

  @override
  Widget build(BuildContext context) {
    final s = e.m.estado;
    final ultimas = _medidas.reversed.take(10).toList()..sort();
    return Pagina(
      children: [
        const Titulo('Configuración'),
        Seccion(
          titulo: 'Proyecto',
          children: [
            TextField(
              controller: _nombre,
              maxLength: 40,
              decoration: const InputDecoration(counterText: '', labelText: 'Nombre'),
              onSubmitted: (_) => _nombrar(),
              onTapOutside: (_) {
                FocusManager.instance.primaryFocus?.unfocus();
                _nombrar();
              },
            ),
          ],
        ),
        Seccion(
          titulo: 'Rack',
          children: [
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: e.seguir,
                onChanged: (v) => e.seguir = v,
                contentPadding: EdgeInsets.zero,
                title: const Text('Seguir la música', style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
        Seccion(
          titulo: 'Retraso del sonido',
          children: [
            Semantics(
              button: true,
              label: 'Tocar para medir el retraso',
              child: Listener(
                onPointerDown: (_) => _medir(),
                child: Container(
                  height: 110,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Tono.boton,
                    border: Border.all(color: Tono.dorado, width: 2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ultimas.isEmpty ? 'Toca aquí' : '${_medidas.last.toStringAsFixed(1)} ms',
                        style: const TextStyle(color: Tono.dorado, fontSize: 30, fontWeight: FontWeight.w600),
                      ),
                      if (ultimas.isNotEmpty)
                        Text(
                          'Mediana de ${ultimas.length}: ${ultimas[ultimas.length ~/ 2].toStringAsFixed(1)} ms',
                          style: const TextStyle(fontSize: 15),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (s.haySalida != 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${s.hz} Hz · bloques de ${s.bloque} · ${s.cortes} cortes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Tono.suave, fontSize: 14),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controles.dart';
import '../estudio.dart';
import '../iconos.dart';
import '../piezas.dart';
import '../tema.dart';
import '../visualizador.dart';
import 'exportar.dart';

class Ajustes extends StatefulWidget {
  const Ajustes(this.e, {super.key, required this.alVolver});
  final Estudio e;
  final VoidCallback alVolver;

  @override
  State<Ajustes> createState() => _AjustesState();
}

class _AjustesState extends State<Ajustes> {
  Estudio get e => widget.e;
  late final _nombre = TextEditingController(text: e.nombre);
  late final _usuario = TextEditingController(text: e.usuario);
  final _texto = TextEditingController();
  final _medidas = <double>[];

  @override
  void dispose() {
    _nombre.dispose();
    _usuario.dispose();
    _texto.dispose();
    super.dispose();
  }

  void _nombrar() {
    if (_nombre.text.trim() != e.nombre) e.editar('nombrar', {'nombre': _nombre.text});
    _nombre.text = e.nombre;
  }

  void _pegar() {
    if (!e.importar(_texto.text, 'Proyecto')) return e.decir('Ese texto no es un proyecto de Cartucho.');
    _texto.clear();
    _nombre.text = e.nombre;
    e.decir('Proyecto abierto');
  }

  Future<void> _copia(Future<void> Function() que) async {
    try {
      await que();
    } catch (_) {
      if (mounted) e.decir('No se pudo abrir esa carpeta.');
    }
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
        Titulo('Configuración', alVolver: widget.alVolver),
        Seccion(
          titulo: 'Usuario',
          children: [
            TextField(
              controller: _usuario,
              maxLength: 40,
              decoration: const InputDecoration(counterText: '', labelText: 'Tu nombre', helperText: 'Va como artista en el MP3'),
              onChanged: (v) => e.usuario = v,
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            ),
            Eleccion(titulo: 'Tema', valor: e.granate, opciones: const {false: 'Negro', true: 'Granate'}, alElegir: (v) => e.granate = v),
            const SizedBox(height: 14),
            const Text('Visualizador', style: TextStyle(color: Tono.suave, fontSize: 14)),
            const SizedBox(height: 6),
            Desplegable(etiqueta: 'Visualizador', valor: e.visualizador, opciones: visualizadores.asMap(), alElegir: (i) => e.visualizador = i),
            const SizedBox(height: 6),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: e.seguir,
                onChanged: (v) => e.seguir = v,
                contentPadding: EdgeInsets.zero,
                title: const Text('Seguir la música en el rack', style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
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
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('BPM', style: TextStyle(fontSize: 16))),
                Numero(etiqueta: 'Tempo en BPM', valor: (e.proyecto['bpm'] as num).round(), alCambiar: (v) => e.editar('bpm', {'valor': v})),
              ],
            ),
            const SizedBox(height: 10),
            Renglon(
              icono: Icono.copiar,
              texto: 'Copiar como texto',
              alTocar: () {
                Clipboard.setData(ClipboardData(text: e.m.texto));
                e.decir('Proyecto copiado como texto');
              },
            ),
            Plegable(
              titulo: 'Abrir desde texto',
              children: [
                TextField(
                  controller: _texto,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Texto del proyecto'),
                  onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                ),
                const SizedBox(height: 8),
                Renglon(icono: Icono.cargar, texto: 'Abrir', alTocar: _pegar),
              ],
            ),
          ],
        ),
        ListenableBuilder(
          listenable: e.copia,
          builder: (_, _) => Seccion(
            children: [
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  value: e.copia.activa,
                  onChanged: (v) => _copia(() => e.copia.encender(v)),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Copia automática', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    e.copia.fallo ? 'No se pudo copiar. Prueba con otra carpeta.' : 'Guarda tus proyectos también en una carpeta tuya.',
                    style: TextStyle(color: e.copia.fallo ? Tono.dorado : Tono.suave, fontSize: 14),
                  ),
                ),
              ),
              if (e.copia.activa)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Renglon(icono: Icono.cargar, texto: e.copia.carpeta ?? '', detalle: 'Cambiar', alTocar: () => _copia(e.copia.elegir)),
                ),
            ],
          ),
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
        Seccion(
          children: [
            Plegable(
              titulo: 'Ayuda',
              children: [
                for (final (que, como) in _ayuda)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$que: ',
                            style: const TextStyle(color: Tono.crema, fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: como),
                        ],
                      ),
                      style: const TextStyle(color: Tono.suave, fontSize: 15, height: 1.4),
                    ),
                  ),
              ],
            ),
            Renglon(
              texto: 'Licencias',
              alTocar: () => showLicensePage(context: context, applicationName: 'Cartucho'),
            ),
          ],
        ),
      ],
    );
  }
}

const _ayuda = [
  (
    'Proyectos',
    'los cambios se guardan solos, dentro de la app. Si la desinstalas se pueden perder: enciende la copia automática '
        'en Configuración. Guarda un archivo por proyecto en la carpeta que elijas, y no borra ninguno. Se abren con Cargar proyecto, '
        'también en otro equipo.',
  ),
  ('Loop', 'repite el instrumento elegido hasta completar el patrón. Se repite 1 beat, 2 beats o compases enteros, según dónde esté su última nota.'),
  ('Rack', 'toca un instrumento para elegirlo, y otra vez para escucharlo solo. Con el mouse, el botón derecho borra un paso.'),
  (
    'Piano roll',
    'con el lápiz, un toque pone o quita una nota; arrástrala para moverla, o del borde derecho para alargarla. El patrón se ajusta solo a '
        'las notas. La manito crea notas de 4 pasos y elige las que tocas; si arrastras desde un lugar vacío, seleccionas varias. Dos dedos '
        'desplazan y hacen zoom. La barra verde se arrastra desde los números: ahí empieza a sonar, se pega y se dividen las notas.',
  ),
  (
    'Canción',
    'elige un patrón por su color y tócalo en un track: cae justo en ese beat. M silencia el track y S lo deja solo. Al alargar un bloque, '
        'el patrón se repite.',
  ),
  ('Voces', 'suma copias del oscilador apenas desafinadas, para un sonido más ancho. Apertura es cuánto se desafinan.'),
  (
    'LFO',
    'un movimiento que se repite, con la forma que le dibujes: haces media onda y la otra mitad sale igual, dada vuelta. Un toque '
        'agrega un punto. Mueve el tono, el volumen o el ancho del pulso. Entrada es cuánto tarda en aparecer.',
  ),
  (
    'EQ',
    'arrastra cada banda a lo ancho para elegir la frecuencia y a lo alto para subirla o bajarla. En los cortes, lo alto es la resonancia. Cada oscilador tiene el suyo, y la pestaña EQ es para todo el instrumento.',
  ),
  ('Legato', 'las notas pegadas se unen sin volver a atacar. Deslizar es cuánto tarda en llegar de una nota a la otra.'),
  (
    'Envelope',
    'arrastra los puntos o usa las perillas, y mueve los círculos del medio para curvar cada tramo. Con Sustain en 0 suena un golpe. El de la '
        'pestaña ENV mueve varias cosas a la vez en los osciladores que elijas; en negativo van al revés.',
  ),
  ('Teclado', 'espacio toca o para; Z a M y Q a U tocan el instrumento elegido.'),
];

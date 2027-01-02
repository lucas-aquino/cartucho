import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../motor.dart';
import '../piezas.dart';
import '../tema.dart';

/// Clave, título, opciones y con qué formato aparece
const _opciones = <(String, String, Map<Object, String>, String?)>[
  ('que', 'Qué exportar', {'cancion': 'Canción', 'patron': ''}, null),
  ('formato', 'Formato', {'mp3': 'MP3', 'wav': 'WAV', 'json': 'Proyecto'}, null),
  ('kbps', 'Calidad (kbps)', {128: '128', 192: '192', 256: '256', 320: '320'}, 'mp3'),
  ('bits', 'Calidad', {16: '16 bits', 24: '24 bits'}, 'wav'),
  ('hz', 'Frecuencia', {44100: '44,1 kHz', 48000: '48 kHz'}, null),
  ('mono', 'Canales', {false: 'Estéreo', true: 'Mono'}, null),
];

class Exportar extends StatefulWidget {
  const Exportar(this.e, {super.key});
  final Estudio e;

  @override
  State<Exportar> createState() => _ExportarState();
}

class _ExportarState extends State<Exportar> {
  Estudio get e => widget.e;
  late final _nombre = TextEditingController(text: e.nombre);
  late final Json _x = {'que': 'cancion', 'formato': 'mp3', 'kbps': 192, 'bits': 16, 'hz': 44100, 'mono': false};

  /// Cuánto lleva, mientras se arma
  double? _avance;

  @override
  void initState() {
    super.initState();
    final Object? antes = e.almacen.ajuste('exportar');
    if (antes is! Map) return;
    for (final (k, _, v, _) in _opciones) {
      if (v.containsKey(antes[k])) _x[k] = antes[k];
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  bool get _patron => _x['que'] == 'patron';

  String get _resumen {
    if (_x['formato'] == 'json') return 'Guarda todo para seguir editándolo en otro equipo o en la web.';
    final int pasos = _patron ? e.patrones[e.patron]['len'] : e.proyecto['total'];
    final seg = (pasos * 15 / (e.proyecto['bpm'] as num)).ceil();
    final int bytes = _x['formato'] == 'mp3'
        ? seg * 125 * (_x['kbps'] as int)
        : seg * (_x['hz'] as int) * (_x['mono'] ? 1 : 2) * (_x['bits'] as int) ~/ 8;
    final mide = bytes < 1e6 ? '${(bytes / 1e3).ceil()} KB' : '${(bytes / 1e6).toStringAsFixed(1).replaceFirst('.', ',')} MB';
    return '${seg ~/ 60}:${(seg % 60).toString().padLeft(2, '0')} · $mide aprox.';
  }

  Future<void> _exportar() async {
    final escrito = _nombre.text.trim();
    final String formato = _x['formato'];
    final archivo = '${(escrito.isEmpty ? e.nombre : escrito).replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')}.$formato';
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _avance = 0);
    try {
      final bytes = formato == 'json'
          ? utf8.encode(e.m.texto)
          : await e.m.exportar({..._x, 'que': _patron ? e.patron : -1, 'artista': e.usuario}, (v) {
              if (mounted) setState(() => _avance = v);
            });
      if (!mounted) return;
      if (bytes == null) return e.decir('No se pudo generar el archivo. Prueba con una canción más corta o en MP3.');
      final donde = await FilePicker.saveFile(
        fileName: archivo,
        bytes: bytes,
        mimeType: {'mp3': 'audio/mpeg', 'wav': 'audio/wav', 'json': 'application/json'}[formato]!,
      );
      if (donde != null) e.decir('$archivo guardado');
    } catch (_) {
      e.decir('El archivo no se guardó.');
    } finally {
      if (mounted) setState(() => _avance = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _avance;
    return Pagina(
      children: [
        const Titulo('Exportar'),
        Seccion(
          children: [
            TextField(
              controller: _nombre,
              maxLength: 60,
              decoration: const InputDecoration(counterText: '', labelText: 'Nombre'),
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            ),
            for (final (k, titulo, opciones, solo) in _opciones)
              if (_x['formato'] == 'json' ? k == 'formato' : solo == null || solo == _x['formato'])
                Eleccion(
                  titulo: titulo,
                  valor: _x[k] as Object,
                  opciones: k == 'que' ? {'cancion': 'Canción', 'patron': e.patrones[e.patron]['name']} : opciones,
                  alElegir: v != null
                      ? null
                      : (x) {
                          setState(() => _x[k] = x);
                          e.almacen.ajustar('exportar', _x);
                        },
                ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(_resumen, style: const TextStyle(color: Tono.suave, fontSize: 15)),
            ),
            Boton(
              etiqueta: 'Exportar archivo',
              globo: false,
              ancho: double.infinity,
              alto: 58,
              color: Tono.dorado,
              alTocar: v == null ? _exportar : null,
              child: Text(
                v == null ? 'Exportar' : '${(v * 100).round()} %',
                style: const TextStyle(color: Tono.sobreDorado, fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Unas pocas opciones a la vista, para elegir una.
class Eleccion<T extends Object> extends StatelessWidget {
  const Eleccion({super.key, required this.titulo, required this.valor, required this.opciones, required this.alElegir});
  final String titulo;
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T>? alElegir;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(titulo, style: const TextStyle(color: Tono.suave, fontSize: 14)),
        Row(
          spacing: 6,
          children: [
            for (final MapEntry(key: k, value: n) in opciones.entries)
              Expanded(
                child: Boton(
                  etiqueta: '$titulo: $n',
                  globo: false,
                  ancho: double.infinity,
                  marcado: k == valor,
                  color: k == valor ? Tono.rojo : null,
                  alTocar: alElegir == null ? null : () => alElegir!(k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class Titulo extends StatelessWidget {
  const Titulo(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
    child: Semantics(
      header: true,
      child: Text(texto, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -1)),
    ),
  );
}

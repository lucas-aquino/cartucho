import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../estudio.dart';
import '../iconos.dart';
import '../piezas.dart';
import '../tema.dart';

class Exportar extends StatelessWidget {
  const Exportar(this.e, {super.key});
  final Estudio e;

  Future<void> _guardar() async {
    final archivo = '${e.nombre.replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')}.json';
    try {
      final donde = await FilePicker.saveFile(fileName: archivo, bytes: utf8.encode(e.m.texto), mimeType: 'application/json');
      if (donde != null) e.decir('$archivo guardado');
    } catch (_) {
      e.decir('El archivo no se guardó.');
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    children: [
      const Titulo('Exportar'),
      Seccion(
        titulo: e.nombre,
        children: [
          const Text('Guarda el proyecto en un archivo para abrirlo en otro equipo o en la web.', style: TextStyle(color: Tono.suave, fontSize: 15)),
          const SizedBox(height: 12),
          Renglon(icono: Icono.exportar, texto: 'Guardar archivo', alTocar: _guardar),
        ],
      ),
    ],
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

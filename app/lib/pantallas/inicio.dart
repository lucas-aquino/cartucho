import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../almacen.dart';
import '../estudio.dart';
import '../iconos.dart';
import '../piezas.dart';
import '../tema.dart';

class Inicio extends StatefulWidget {
  const Inicio(this.e, {super.key, required this.alAbrir, required this.alExportar, required this.alAjustes});
  final Estudio e;

  /// Se abrió un proyecto: toca ir al rack
  final VoidCallback alAbrir;
  final VoidCallback alExportar, alAjustes;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  Estudio get e => widget.e;

  /// El proyecto al que se le pidió eliminar y falta confirmar
  String? _seguro;
  TextEditingController? _nombre;

  @override
  void dispose() {
    _nombre?.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    try {
      final texto = utf8.decode(await f.readAsBytes());
      if (e.importar(texto, f.name.replaceFirst(RegExp(r'\.[^.]*$'), ''))) return widget.alAbrir();
    } catch (_) {}
    e.decir('Ese archivo no es un proyecto de Cartucho.');
  }

  void _guardarComo() {
    final n = _nombre!.text.trim();
    if (n.isEmpty) return;
    e.guardarComo(n);
    setState(_cerrarNombre);
  }

  void _cerrarNombre() {
    final c = _nombre;
    _nombre = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => c?.dispose());
  }

  void _pedirNombre() => setState(() {
    if (_nombre != null) return _cerrarNombre();
    final n = e.almacen.libre(e.nombre);
    _nombre = TextEditingController(text: n)..selection = TextSelection(baseOffset: 0, extentOffset: n.length);
  });

  void _abrir(Ficha f) {
    _seguro = null;
    if (f.id != e.abierto && !e.abrir(f.id)) return e.decir('Ese proyecto está dañado y no se puede abrir.');
    widget.alAbrir();
  }

  static const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  static String cuando(DateTime t, [DateTime? ahora]) {
    final n = ahora ?? DateTime.now();
    final dias = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
    if (dias < 1) return 'Hoy, ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (dias == 1) return 'Ayer';
    return '${t.day} ${_meses[t.month - 1]}${t.year == n.year ? '' : ' ${t.year}'}';
  }

  @override
  Widget build(BuildContext context) {
    final recientes = e.almacen.recientes;
    return Pagina(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 0, 12),
          child: Row(
            children: [
              const Logo(lado: 48),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Cartucho', maxLines: 1, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: -1.2)),
              ),
              Boton(etiqueta: 'Configuración', alTocar: widget.alAjustes, child: const Dibujo(Icono.usuario)),
            ],
          ),
        ),
        Seccion(
          children: [
            Renglon(
              icono: Icono.nuevo,
              texto: 'Proyecto nuevo',
              alTocar: () {
                e.nuevo();
                widget.alAbrir();
              },
            ),
            const SizedBox(height: 6),
            Renglon(icono: Icono.cargar, texto: 'Cargar proyecto', alTocar: _cargar),
            const SizedBox(height: 6),
            Renglon(icono: Icono.guardar, texto: 'Guardar como', alTocar: _pedirNombre),
            if (_nombre != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nombre,
                        autofocus: true,
                        maxLength: 40,
                        decoration: const InputDecoration(counterText: '', hintText: 'Nombre del proyecto'),
                        onSubmitted: (_) => _guardarComo(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Boton(
                      etiqueta: 'Guardar con ese nombre',
                      color: Tono.dorado,
                      alTocar: _guardarComo,
                      child: const Dibujo(Icono.guardar, color: Tono.sobreDorado),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Renglon(icono: Icono.exportar, texto: 'Exportar', alTocar: widget.alExportar),
          ],
        ),
        Seccion(
          titulo: 'Recientes',
          children: [
            if (recientes.isEmpty) const Text('Tus proyectos van a aparecer aquí.', style: TextStyle(color: Tono.suave)),
            for (final f in recientes)
              Padding(
                key: ValueKey(f.id),
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Renglon(
                        texto: f.nombre,
                        detalle: f.id == e.abierto ? 'Abierto' : cuando(f.cuando),
                        marcado: f.id == e.abierto,
                        alTocar: () => _abrir(f),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _seguro == f.id
                        ? Boton(
                            etiqueta: 'Eliminar ${f.nombre} para siempre',
                            color: Tono.rojo,
                            ancho: 92,
                            alTocar: () {
                              _seguro = null;
                              e.eliminar(f.id);
                            },
                            child: const Text('Eliminar', style: TextStyle(fontWeight: FontWeight.w600)),
                          )
                        : Boton(etiqueta: 'Eliminar ${f.nombre}', alTocar: () => setState(() => _seguro = f.id), child: const Dibujo(Icono.borrar)),
                  ],
                ),
              ),
          ],
        ),
        Seccion(
          titulo: 'Demos',
          children: [
            Row(
              children: [
                for (final (i, n) in Estudio.demos.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Boton(
                      etiqueta: 'Abrir la demo $n',
                      ancho: double.infinity,
                      alTocar: () {
                        e.demo(i);
                        widget.alAbrir();
                      },
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(n, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

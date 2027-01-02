import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Un proyecto de la lista
typedef Ficha = ({String id, String nombre, DateTime cuando});

/// Los proyectos guardados en el equipo: un archivo por proyecto, igual al que exporta la web, y una lista
/// aparte para no tener que leerlos todos.
class Almacen {
  Almacen(this.carpeta) {
    carpeta.createSync(recursive: true);
    _leerLista();
  }

  final Directory carpeta;

  /// Se guardó un proyecto
  void Function()? alGuardar;
  final _fichas = <String, Ficha>{};
  Map<String, dynamic> _ajustes = {};

  File _archivo(String id) => File('${carpeta.path}/$id.cartucho.json');
  File get _lista => File('${carpeta.path}/lista.json');

  /// Los últimos cambiados, primero
  List<Ficha> get recientes => _fichas.values.toList()..sort((a, b) => b.cuando.compareTo(a.cuando));

  dynamic ajuste(String clave) => _ajustes[clave];
  void ajustar(String clave, Object? valor) {
    _ajustes[clave] = valor;
    _guardarLista();
  }

  static String nuevoId() => DateTime.now().millisecondsSinceEpoch.toRadixString(36) + Random().nextInt(1 << 20).toRadixString(36);

  String leer(String id) => _archivo(id).readAsStringSync();

  void guardar(String id, String nombre, String texto) {
    _escribir(_archivo(id), texto);
    _fichas[id] = (id: id, nombre: nombre, cuando: DateTime.now());
    _guardarLista();
    alGuardar?.call();
  }

  void borrar(String id) {
    final a = _archivo(id);
    if (a.existsSync()) a.deleteSync();
    _fichas.remove(id);
    _guardarLista();
  }

  /// Un nombre que no esté en la lista: Proyecto 2, Proyecto 3…
  String libre(String nombre) {
    final hay = {for (final f in _fichas.values) f.nombre};
    if (!hay.contains(nombre)) return nombre;
    var base = nombre.replaceFirst(RegExp(r' \d+$'), '');
    if (base.length > 36) base = base.substring(0, 36);
    var i = 2;
    while (hay.contains('$base $i')) {
      i++;
    }
    return '$base $i';
  }

  void _guardarLista() => _escribir(
    _lista,
    jsonEncode({
      'proyectos': [
        for (final f in recientes) {'id': f.id, 'nombre': f.nombre, 'cuando': f.cuando.millisecondsSinceEpoch},
      ],
      'ajustes': _ajustes,
    }),
  );

  void _leerLista() {
    try {
      final v = jsonDecode(_lista.readAsStringSync());
      _ajustes = {...v['ajustes']};
      for (final p in v['proyectos']) {
        final f = (id: p['id'] as String, nombre: p['nombre'] as String, cuando: DateTime.fromMillisecondsSinceEpoch(p['cuando']));
        if (_archivo(f.id).existsSync()) _fichas[f.id] = f;
      }
    } catch (_) {
      // Sin lista, o dañada: se arma de nuevo con los archivos
    }
    for (final a in carpeta.listSync().whereType<File>()) {
      final id = RegExp(r'([^/\\]+)\.cartucho\.json$').firstMatch(a.path)?[1];
      if (id == null || _fichas.containsKey(id)) continue;
      var nombre = 'Proyecto';
      try {
        nombre = jsonDecode(a.readAsStringSync())['name'];
      } catch (_) {}
      _fichas[id] = (id: id, nombre: nombre, cuando: a.lastModifiedSync());
    }
  }

  /// Primero en otro archivo: si el equipo se apaga a la mitad, queda el anterior
  void _escribir(File a, String texto) {
    final t = File('${a.path}.tmp')..writeAsStringSync(texto, flush: true);
    t.renameSync(a.path);
  }
}

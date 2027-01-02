import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'almacen.dart';

/// Una copia de cada proyecto en una carpeta a la vista, que sigue ahí aunque se desinstale la app.
/// Los archivos son iguales a los que se exportan. Nunca borra ninguno, ni pisa los que no hizo.
class Copia extends ChangeNotifier {
  Copia(this.almacen, {required this.alFallar}) {
    almacen.alGuardar = pronto;
    // Lo que quedó sin copiar la última vez
    pronto();
  }

  static const _android = MethodChannel('cartucho/copia');
  final Almacen almacen;
  final ValueChanged<String> alFallar;
  Timer? _reloj;
  Future<void>? _copiando;
  bool _cerrada = false;

  /// La última vez no se pudo
  bool fallo = false;

  /// `activa`, `lugar`, `nombre` y, por proyecto, `archivos`: dónde está su copia, con qué nombre y de cuándo
  Map<String, dynamic> get _x => almacen.ajuste('copia') ?? const {};
  bool get activa => _x['activa'] == true;
  String? get carpeta => _x['nombre'];

  void _anotar(Map<String, dynamic> cambios) {
    almacen.ajustar('copia', {..._x, ...cambios});
    if (!_cerrada) notifyListeners();
  }

  /// Pide una carpeta. Devuelve si se eligió
  Future<bool> elegir() async {
    final String? lugar;
    String? nombre;
    if (Platform.isAndroid) {
      final r = await _android.invokeMapMethod<String, String?>('elegir');
      lugar = r?['lugar'];
      nombre = r?['nombre'];
    } else {
      lugar = (await FilePicker.pickDirectory())?.toFilePath();
    }
    if (lugar == null) return false;
    await usar(lugar, nombre ?? lugar.split(RegExp(r'[/\\]')).lastWhere((x) => x.isNotEmpty, orElse: () => lugar!));
    return true;
  }

  Future<void> usar(String lugar, String nombre) {
    _anotar({'activa': true, 'lugar': lugar, 'nombre': nombre, if (lugar != _x['lugar']) 'archivos': const {}});
    return ya();
  }

  Future<void> encender(bool si) async {
    if (!si) {
      _reloj?.cancel();
      fallo = false;
      return _anotar({'activa': false});
    }
    if (_x['lugar'] == null) {
      await elegir();
      return;
    }
    _anotar({'activa': true});
    await ya();
  }

  /// Un rato después del último cambio, para no escribir a cada toque
  void pronto() {
    if (!activa || _cerrada) return;
    _reloj?.cancel();
    _reloj = Timer(const Duration(seconds: 3), ya);
  }

  /// Copia todo lo que cambió. Se llama también al salir de la app
  Future<void> ya() {
    _reloj?.cancel();
    return _copiando ??= _copiar().whenComplete(() => _copiando = null);
  }

  Future<void> _copiar() async {
    final saltear = <String>{};
    while (activa) {
      final lugar = _x['lugar'] as String;
      final Map archivos = _x['archivos'] ?? const {};
      final f = almacen.recientes.where((f) => !saltear.contains(f.id) && archivos[f.id]?['cuando'] != f.cuando.millisecondsSinceEpoch).firstOrNull;
      if (f == null) break;
      final Uint8List bytes;
      try {
        bytes = utf8.encode(almacen.leer(f.id));
      } catch (_) {
        // Uno dañado no frena a los demás
        saltear.add(f.id);
        continue;
      }
      final limpio = f.nombre.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), '-').replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
      final nombre = '${limpio.isEmpty ? 'Proyecto' : limpio}.json';
      // Con otro nombre va a otro archivo: el anterior queda
      final antes = archivos[f.id]?['nombre'] == nombre ? archivos[f.id]['archivo'] as String? : null;
      try {
        final donde = Platform.isAndroid
            ? (await _android.invokeMethod<String>('escribir', {'lugar': lugar, 'archivo': antes, 'nombre': nombre, 'bytes': bytes}))!
            : _escribir(lugar, antes, nombre, bytes);
        // Mientras tanto pudo cambiar la carpeta
        if (_x['lugar'] != lugar) continue;
        fallo = false;
        _anotar({
          'archivos': {
            for (final x in almacen.recientes)
              if (archivos[x.id] != null) x.id: archivos[x.id],
            f.id: {'archivo': donde, 'nombre': nombre, 'cuando': f.cuando.millisecondsSinceEpoch},
          },
        });
      } catch (_) {
        if (_x['lugar'] != lugar) continue;
        // Se avisa una vez; con el próximo cambio se intenta de nuevo
        if (!fallo) alFallar('No se pudo hacer la copia en ${carpeta ?? 'la carpeta'}. Tus proyectos siguen guardados en la app.');
        fallo = true;
        if (!_cerrada) notifyListeners();
        return;
      }
    }
  }

  static String _escribir(String lugar, String? antes, String nombre, List<int> bytes) {
    if (!Directory(lugar).existsSync()) throw FileSystemException('No está', lugar);
    var a = File(antes ?? '$lugar${Platform.pathSeparator}$nombre');
    for (var i = 1; antes == null && a.existsSync(); i++) {
      a = File('$lugar${Platform.pathSeparator}${nombre.replaceFirst(RegExp(r'\.json$'), ' ($i).json')}');
    }
    (File('${a.path}.tmp')..writeAsBytesSync(bytes, flush: true)).renameSync(a.path);
    return a.path;
  }

  @override
  void dispose() {
    _cerrada = true;
    _reloj?.cancel();
    super.dispose();
  }
}

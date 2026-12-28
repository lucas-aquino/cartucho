import 'dart:async';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'motor.dart';

/// Lo que comparten las pantallas: el motor, el proyecto abierto, lo que suena y el guardado solo.
class Estudio extends ChangeNotifier {
  Estudio(this.m, this.almacen) {
    final String? id = almacen.ajuste('abierto');
    if (id == null || !abrir(id)) demo(0);
  }

  static const demos = ['Aventura', 'Mazmorra', 'Jefe final'];

  final Motor m;
  final Almacen almacen;

  /// El proyecto de la lista que está abierto. Una demo sin tocar no tiene: entra en la lista con el primer cambio
  String? abierto;
  int patron = 0, canal = 0;
  bool sonando = false, cancion = false, puedeDeshacer = false, puedeRehacer = false;

  /// Para mostrar abajo de la pantalla
  final aviso = ValueNotifier<String?>(null);
  Timer? _guardar;

  Json get proyecto => m.proyecto;
  List<Json> get patrones => m.patrones;
  String get nombre => proyecto['name'];
  int get _que => cancion ? -1 : patron;

  void decir(String t) {
    aviso.value = null;
    aviso.value = t;
  }

  Json editar(String orden, [Json datos = const {}]) {
    final r = _tomar(m.orden(orden, datos));
    if (r['guardar'] == true) {
      abierto ??= Almacen.nuevoId();
      _guardar?.cancel();
      _guardar = Timer(const Duration(milliseconds: 400), guardarYa);
    }
    notifyListeners();
    return r;
  }

  Json _tomar(Json r) {
    puedeDeshacer = r['deshacer'];
    puedeRehacer = r['rehacer'];
    canal = canal.clamp(0, (proyecto['ch'] as List).length - 1);
    patron = patron.clamp(0, patrones.length - 1);
    cancion = proyecto['mode'] == 'song';
    return r;
  }

  /// Escribe lo pendiente. Se llama también al salir de la app
  void guardarYa() {
    if (_guardar == null) return;
    _guardar!.cancel();
    _guardar = null;
    _escribir();
  }

  void _escribir() {
    try {
      if (abierto != null) almacen.guardar(abierto!, nombre, m.texto);
      almacen.ajustar('abierto', abierto);
    } catch (_) {
      decir('No se pudo guardar en este equipo. Exporta el proyecto para no perderlo.');
    }
  }

  /// Abre algo con una orden. Si no se puede, queda lo que estaba
  bool _cargar(String? id, String orden, Json datos) {
    guardarYa();
    final r = m.orden(orden, datos);
    if (r['error'] != null) {
      _tomar(r);
      return false;
    }
    parar();
    abierto = id;
    _tomar(r);
    patron = 0;
    var antes = double.infinity;
    for (final b in proyecto['clips']) {
      if (b['s'] < antes) {
        antes = (b['s'] as num).toDouble();
        patron = b['p'];
      }
    }
    canal = 4.clamp(0, (proyecto['ch'] as List).length - 1);
    _escribir();
    notifyListeners();
    return true;
  }

  bool abrir(String id) {
    try {
      return _cargar(id, 'abrir', {'texto': almacen.leer(id)});
    } catch (_) {
      return false;
    }
  }

  void demo(int cual) => _cargar(null, 'demo', {'cual': cual});
  void nuevo() => _cargar(Almacen.nuevoId(), 'nuevo', {'nombre': almacen.libre('Proyecto 1')});

  /// Abre el texto de un archivo como un proyecto más. [archivo] le da nombre si no trae.
  bool importar(String texto, String archivo) {
    final r = m.orden('mirar', {'texto': texto, 'si_falta': archivo});
    if (r['error'] != null) return false;
    return _cargar(Almacen.nuevoId(), 'abrir', {'texto': texto, 'nombre': almacen.libre(r['nombre'])});
  }

  void guardarComo(String n) {
    _cargar(Almacen.nuevoId(), 'abrir', {'texto': m.texto, 'nombre': almacen.libre(n)});
    decir('Guardado como $nombre');
  }

  void eliminar(String id) {
    if (id == abierto) {
      _guardar?.cancel();
      _guardar = null;
      almacen.borrar(id);
      abierto = null;
      final otros = almacen.recientes;
      if (otros.isEmpty || !abrir(otros.first.id)) demo(0);
    } else {
      almacen.borrar(id);
    }
    decir('Proyecto eliminado');
    notifyListeners();
  }

  void tocar() {
    if (sonando) return parar();
    sonando = m.tocar(_que);
    if (!sonando) decir('No se pudo abrir la salida de audio. ${m.error}');
    notifyListeners();
  }

  void parar() {
    if (!sonando) return;
    m.parar();
    sonando = false;
    notifyListeners();
  }

  /// Se cambió la salida, por ejemplo al enchufar auriculares: se abre la nueva y sigue
  void retomar(int paso) {
    sonando = m.tocar(_que, paso);
    if (!sonando) decir('Se perdió la salida de audio. ${m.error}');
    notifyListeners();
  }

  void cambiarModo() {
    editar('modo', {'cancion': !cancion});
    if (sonando) m.seguir(_que);
  }

  void elegirPatron(int i) {
    patron = i;
    if (sonando && !cancion) m.seguir(i);
    notifyListeners();
  }

  void deshacer() => _viajar('deshacer');
  void rehacer() => _viajar('rehacer');
  void _viajar(String orden) {
    final antes = cancion;
    editar(orden);
    if (sonando && cancion != antes) m.seguir(_que);
  }

  /// Hace sonar un instrumento. Mientras se reproduce no, para no ensuciar lo que suena
  void probar(int c) {
    if (!sonando && !m.probar(c, proyecto['ch'][c]['base'])) decir('No se pudo abrir la salida de audio. ${m.error}');
  }

  void elegirCanal(int c) {
    canal = c;
    notifyListeners();
    probar(c);
  }

  void cajita(int c, int paso) {
    final d = patrones[patron]['d'][c] as List;
    final habia = paso < d.length && d[paso] != null;
    editar('paso', {'patron': patron, 'canal': c, 'paso': paso, 'poner': !habia});
    if (!habia) probar(c);
  }

  @override
  void dispose() {
    guardarYa();
    m.cerrar();
    aviso.dispose();
    super.dispose();
  }
}

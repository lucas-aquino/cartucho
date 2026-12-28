import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Cómo va el sonido. Los campos son los de `Estado` en motor/nativo/src/lib.rs.
final class Estado extends Struct {
  @Uint32()
  external int cuenta;
  @Int32()
  external int paso;
  @Int32()
  external int que;
  @Uint32()
  external int hz;
  @Uint32()
  external int bloque;
  @Uint32()
  external int retraso;
  @Uint32()
  external int cortes;
  @Uint32()
  external int haySalida;
}

typedef Json = Map<String, dynamic>;

/// El motor en Rust. Los cambios se piden con [orden]; [proyecto] es una copia para dibujar.
class Motor {
  Motor([String? ruta]) : this._(DynamicLibrary.open(ruta ?? _nombre));

  Motor._(DynamicLibrary l)
    : _orden = l.lookupFunction<_OrdenC, _OrdenD>('cartucho_orden'),
      _tocar = l.lookupFunction<_TocarC, _TocarD>('cartucho_tocar'),
      _seguir = l.lookupFunction<_SeguirC, _SeguirD>('cartucho_seguir'),
      _probar = l.lookupFunction<_ProbarC, _ProbarD>('cartucho_probar'),
      _parar = l.lookupFunction<_SoloC, _SoloD>('cartucho_parar'),
      _cerrar = l.lookupFunction<_SoloC, _SoloD>('cartucho_cerrar'),
      _metronomo = l.lookupFunction<_MetC, _MetD>('cartucho_metronomo'),
      _solo = l.lookupFunction<_SeguirC, _SeguirD>('cartucho_solo'),
      _niveles = l.lookupFunction<_NivC, _NivD>('cartucho_niveles', isLeaf: true),
      _preparar = l.lookupFunction<_PrepararC, _PrepararD>('cartucho_preparar'),
      _error = l.lookupFunction<_TextoC, _TextoC>('cartucho_error'),
      _texto = l.lookupFunction<_TextoC, _TextoC>('cartucho_texto'),
      _leer = l.lookupFunction<_EstadoC, _EstadoD>('cartucho_estado', isLeaf: true),
      _c = l.lookupFunction<_NuevoC, _NuevoC>('cartucho_nuevo')();

  static final _nombre = Platform.isWindows ? 'cartucho.dll' : 'libcartucho.so';

  final _OrdenD _orden;
  final _TocarD _tocar;
  final _SeguirD _seguir, _solo;
  final _ProbarD _probar;
  final _SoloD _parar, _cerrar;
  final _MetD _metronomo;
  final _NivD _niveles;
  final _PrepararD _preparar;
  final _TextoC _error, _texto;
  final _EstadoD _leer;
  final Pointer<Void> _c;
  final _estado = calloc<Estado>();
  final _largo = calloc<Size>();
  final _picos = calloc<Float>(17);

  final Json proyecto = {};
  final List<Json> patrones = [];

  /// Cumple una orden (ver motor/nucleo/src/editor.rs) y actualiza la copia con lo que cambió.
  Json orden(String cual, [Json datos = const {}]) {
    final b = utf8.encode(jsonEncode({'orden': cual, ...datos}));
    final p = malloc<Uint8>(b.length);
    p.asTypedList(b.length).setAll(0, b);
    final r = _orden(_c, p, b.length, _largo);
    malloc.free(p);
    final Json respuesta = jsonDecode(utf8.decode(r.asTypedList(_largo.value)));
    final Json cambios = {...?respuesta['cambios']};
    final Json? pats = cambios.remove('pats');
    proyecto.addAll(cambios);
    if (pats != null) {
      final int cuantos = pats['cuantos'];
      if (patrones.length > cuantos) patrones.length = cuantos;
      while (patrones.length < cuantos) {
        patrones.add({});
      }
      (pats['nuevos'] as Json).forEach((i, x) => patrones[int.parse(i)] = x);
    }
    return respuesta;
  }

  /// El proyecto como se guarda.
  String get texto {
    final p = _texto(_c, _largo);
    return utf8.decode(p.asTypedList(_largo.value));
  }

  /// Abre la salida de audio. Devuelve si se pudo.
  bool preparar() => _preparar(_c) != 0;

  /// Por qué no se pudo abrir el audio, o nada.
  String get error {
    final p = _error(_c, _largo);
    return utf8.decode(p.asTypedList(_largo.value));
  }

  /// Un patrón, o la canción si [que] es negativo.
  bool tocar(int que, [int desde = 0]) => _tocar(_c, que, desde) != 0;
  void seguir(int que) => _seguir(_c, que);
  void parar() => _parar(_c);
  bool probar(int canal, int tono, {double largo = .24, double fuerza = 1}) => _probar(_c, canal, tono, fuerza, largo) != 0;

  /// Se oye solo ese instrumento, sin cambiar el proyecto. Con un número negativo, todos
  void solo(int canal) => _solo(_c, canal);
  set metronomo(bool si) => _metronomo(_c, si ? 1 : 0);

  /// Los picos de los 16 canales y, al final, el de la salida, desde la última lectura.
  Float32List get niveles {
    _niveles(_c, _picos);
    return _picos.asTypedList(17);
  }

  Estado get estado {
    _leer(_c, _estado);
    return _estado.ref;
  }

  void cerrar() {
    _cerrar(_c);
    calloc.free(_estado);
    calloc.free(_largo);
    calloc.free(_picos);
  }
}

typedef _P = Pointer<Void>;
typedef _NuevoC = _P Function();
typedef _OrdenC = Pointer<Uint8> Function(_P, Pointer<Uint8>, Size, Pointer<Size>);
typedef _OrdenD = Pointer<Uint8> Function(_P, Pointer<Uint8>, int, Pointer<Size>);
typedef _TocarC = Uint32 Function(_P, Int32, Size);
typedef _TocarD = int Function(_P, int, int);
typedef _SeguirC = Void Function(_P, Int32);
typedef _SeguirD = void Function(_P, int);
typedef _ProbarC = Uint32 Function(_P, Size, Uint8, Double, Double);
typedef _ProbarD = int Function(_P, int, int, double, double);
typedef _SoloC = Void Function(_P);
typedef _SoloD = void Function(_P);
typedef _MetC = Void Function(_P, Uint32);
typedef _MetD = void Function(_P, int);
typedef _NivC = Void Function(_P, Pointer<Float>);
typedef _NivD = void Function(_P, Pointer<Float>);
typedef _PrepararC = Uint32 Function(_P);
typedef _PrepararD = int Function(_P);
typedef _TextoC = Pointer<Uint8> Function(_P, Pointer<Size>);
typedef _EstadoC = Void Function(_P, Pointer<Estado>);
typedef _EstadoD = void Function(_P, Pointer<Estado>);

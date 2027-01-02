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
      _tecla = l.lookupFunction<_TeclaC, _TeclaD>('cartucho_tecla'),
      _suelta = l.lookupFunction<_SueltaC, _SueltaD>('cartucho_tecla_suelta'),
      _parar = l.lookupFunction<_SoloC, _SoloD>('cartucho_parar'),
      _cerrar = l.lookupFunction<_SoloC, _SoloD>('cartucho_cerrar'),
      _metronomo = l.lookupFunction<_MetC, _MetD>('cartucho_metronomo'),
      _solo = l.lookupFunction<_SeguirC, _SeguirD>('cartucho_solo'),
      _niveles = l.lookupFunction<_NivC, _NivD>('cartucho_niveles', isLeaf: true),
      _onda = l.lookupFunction<_NivC, _NivD>('cartucho_onda', isLeaf: true),
      _exportar = l.lookupFunction<_ExpC, _ExpD>('cartucho_exportar'),
      _avance = l.lookupFunction<_AvC, _AvD>('cartucho_avance'),
      _archivo = l.lookupFunction<_TextoC, _TextoC>('cartucho_archivo'),
      _soltar = l.lookupFunction<_SoloC, _SoloD>('cartucho_soltar'),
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
  final _TeclaD _tecla;
  final _SueltaD _suelta;
  final _SoloD _parar, _cerrar, _soltar;
  final _ExpD _exportar;
  final _AvD _avance;
  final _MetD _metronomo;
  final _NivD _niveles, _onda;
  final _PrepararD _preparar;
  final _TextoC _error, _texto, _archivo;
  final _EstadoD _leer;
  final Pointer<Void> _c;
  final _estado = calloc<Estado>();
  final _largo = calloc<Size>();
  final _picos = calloc<Float>(17), _muestras = calloc<Float>(1024);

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

  /// Aprieta una tecla: suena hasta [soltar]. Devuelve si hay salida de audio.
  bool apretar(int canal, int tono, [double fuerza = 1]) => _tecla(_c, canal, tono, fuerza) != 0;
  void soltar(int tono) => _suelta(_c, tono);

  /// Se oye solo ese instrumento, sin cambiar el proyecto. Con un número negativo, todos
  void solo(int canal) => _solo(_c, canal);
  set metronomo(bool si) => _metronomo(_c, si ? 1 : 0);

  /// Los picos de los 16 canales y, al final, el de la salida, desde la última lectura.
  Float32List get niveles {
    _niveles(_c, _picos);
    return _picos.asTypedList(17);
  }

  /// Las últimas 1024 muestras que salieron.
  Float32List get onda {
    _onda(_c, _muestras);
    return _muestras.asTypedList(1024);
  }

  /// Arma un archivo de audio en otro hilo (ver `Pedido` en motor/nativo/src/exportar.rs) y va diciendo cuánto
  /// lleva. Devuelve nada si no se pudo.
  Future<Uint8List?> exportar(Json pedido, void Function(double) alAvanzar) async {
    final b = utf8.encode(jsonEncode(pedido)), p = malloc<Uint8>(b.length);
    p.asTypedList(b.length).setAll(0, b);
    final si = _exportar(_c, p, b.length);
    malloc.free(p);
    if (si == 0) return null;
    while (!_cerrado) {
      final v = _avance(_c);
      if (v < 0) break;
      if (v >= 1) {
        final a = _archivo(_c, _largo), bytes = Uint8List.fromList(a.asTypedList(_largo.value));
        _soltar(_c);
        return bytes;
      }
      alAvanzar(v);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return null;
  }

  bool _cerrado = false;

  Estado get estado {
    _leer(_c, _estado);
    return _estado.ref;
  }

  void cerrar() {
    _cerrado = true;
    _cerrar(_c);
    calloc.free(_estado);
    calloc.free(_largo);
    calloc.free(_picos);
    calloc.free(_muestras);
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
typedef _TeclaC = Uint32 Function(_P, Size, Uint8, Double);
typedef _TeclaD = int Function(_P, int, int, double);
typedef _SueltaC = Void Function(_P, Uint8);
typedef _SueltaD = void Function(_P, int);
typedef _ExpC = Uint32 Function(_P, Pointer<Uint8>, Size);
typedef _ExpD = int Function(_P, Pointer<Uint8>, int);
typedef _AvC = Float Function(_P);
typedef _AvD = double Function(_P);
typedef _PrepararC = Uint32 Function(_P);
typedef _PrepararD = int Function(_P);
typedef _TextoC = Pointer<Uint8> Function(_P, Pointer<Size>);
typedef _EstadoC = Void Function(_P, Pointer<Estado>);
typedef _EstadoD = void Function(_P, Pointer<Estado>);

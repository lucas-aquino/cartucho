import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'copia.dart';
import 'motor.dart';
import 'tema.dart';

/// Lo que comparten las pantallas: el motor, el proyecto abierto, lo que suena y el guardado solo.
class Estudio extends ChangeNotifier {
  Estudio(this.m, this.almacen) {
    copia;
    final String? id = almacen.ajuste('abierto');
    if (id == null || !abrir(id)) demo(0);
  }

  static const demos = ['Aventura', 'Mazmorra', 'Jefe final'];

  final Motor m;
  final Almacen almacen;
  late final copia = Copia(almacen, alFallar: (t) => _cerrado ? null : decir(t));

  /// El proyecto de la lista que está abierto. Una demo sin tocar no tiene: entra en la lista con el primer cambio
  String? abierto;
  int patron = 0, canal = 0;

  /// La pestaña del instrumento: los tres osciladores, el envelope 2, el LFO y el ecualizador
  int osc = 0;

  /// Lo que se oye ahora
  final pulso = Pulso();

  /// El rack se deslizó a mano, o se eligió otro patrón: deja de seguir a la música hasta parar
  bool deslizado = false, quieto = false;
  bool metronomo = false, puedePegarPatron = false, puedePegarNotas = false, puedePegarBloques = false;
  bool sonando = false, cancion = false, puedeDeshacer = false, puedeRehacer = false;

  /// Para mostrar abajo de la pantalla
  final aviso = ValueNotifier<String?>(null);
  Timer? _guardar;

  Json get proyecto => m.proyecto;
  List<Json> get patrones => m.patrones;
  String get nombre => proyecto['name'];
  int get _que => suenaCancion ? -1 : patron;

  /// En el piano roll siempre suena el patrón que se edita, y en Canción, la canción
  bool get suenaCancion => _forzado ?? cancion;
  bool? _forzado;
  bool _soloUno = false;
  int _vuelta = 0;

  /// Al entrar a una pantalla que decide qué suena, y al salir, la música sigue por donde iba
  void forzar({bool? cancion}) {
    if (cancion == _forzado) return;
    final antes = suenaCancion, donde = max(0, pulso.posicion);
    _forzado = cancion;
    if (cancion != false) _soloUno = false;
    m.solo(soloUno ? canal : -1);
    if (sonando && antes != suenaCancion) {
      if (antes) _vuelta = donde;
      m.tocar(_que, antes ? donde % (patrones[patron]['len'] as int) : _vuelta);
    }
  }

  /// En el piano roll: escuchar solo el instrumento que se edita
  bool get soloUno => _soloUno;
  void alternarSoloUno() {
    _soloUno = !_soloUno;
    m.solo(soloUno ? canal : -1);
    notifyListeners();
  }

  /// Lleva lo que suena a otro paso
  void saltar(int paso) {
    if (sonando) m.tocar(_que, paso);
  }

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
    puedePegarPatron = r['puede_pegar_patron'];
    puedePegarNotas = r['puede_pegar'][0];
    puedePegarBloques = r['puede_pegar'][1];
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

  void tocar([int desde = 0]) {
    if (sonando) return parar();
    deslizado = quieto = false;
    _vuelta = 0;
    sonando = m.tocar(_que, desde);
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

  /// [amano]: lo pidió quien usa la app, no la canción al avanzar
  void elegirPatron(int i, {bool amano = true}) {
    if (amano && sonando && cancion) quieto = true;
    if (i != patron) deslizado = false;
    patron = i;
    if (sonando && !suenaCancion) m.seguir(i);
    notifyListeners();
  }

  void agregarPatron() => elegirPatron(editar('agregar_patron')['elegir'] ?? patron);

  /// Una orden sobre el patrón a la vista
  void alPatron(String orden, [Json datos = const {}]) => editar(orden, {'patron': patron, ...datos});

  void alternarMetronomo() {
    m.metronomo = metronomo = !metronomo;
    notifyListeners();
  }

  /// Va como artista en el MP3
  String get usuario => almacen.ajuste('usuario') ?? '';
  set usuario(String n) => almacen.ajustar('usuario', n.trim());

  /// Antes se guardaba en `tema`, sin el violeta
  late final tema = ValueNotifier(Tema.values.asNameMap()[almacen.ajuste('paleta')] ?? Tema.violeta);
  void elegirTema(Tema t) {
    almacen.ajustar('paleta', t.name);
    tema.value = t;
  }

  int get visualizador => ((almacen.ajuste('visualizador') ?? 0) as int).clamp(0, 5);
  set visualizador(int i) {
    almacen.ajustar('visualizador', i);
    notifyListeners();
  }

  bool get seguir => almacen.ajuste('seguir') ?? true;
  set seguir(bool si) {
    almacen.ajustar('seguir', si);
    notifyListeners();
  }

  /// Pasos de lo que suena: la canción o el patrón
  int get total => suenaCancion ? proyecto['total'] : patrones[patron]['len'];

  void deshacer() => _viajar('deshacer');
  void rehacer() => _viajar('rehacer');
  void _viajar(String orden) {
    final antes = suenaCancion;
    editar(orden);
    if (soloUno) m.solo(canal);
    if (sonando && suenaCancion != antes) m.seguir(_que);
  }

  /// Desde qué nota está el pianito: la octava de las notas del instrumento, o la que se eligió
  int get octava {
    if (_octava case (final c, final o) when c == canal) return o;
    var bajo = 127;
    for (final x in patrones[patron]['d'][canal]) {
      if (x != null) bajo = min(bajo, (x[0] as num).round());
    }
    if (bajo == 127) bajo = (proyecto['ch'][canal]['base'] as num).round();
    return (bajo ~/ 12 * 12).clamp(24, 84);
  }

  (int, int)? _octava;
  void moverOctava(int cuantas) {
    _octava = (canal, (octava + cuantas * 12).clamp(24, 84));
    notifyListeners();
  }

  /// Las teclas apretadas, en orden. Suenan hasta soltarlas
  final teclas = ValueNotifier(const <int>[]);

  void apretar(int tono) {
    if (teclas.value.contains(tono)) return;
    teclas.value = [...teclas.value, tono];
    if (!m.apretar(canal, tono)) decir('No se pudo abrir la salida de audio. ${m.error}');
    pulso.despertar();
  }

  void soltar(int tono) {
    if (_cerrado) return;
    final l = teclas.value;
    if (!l.contains(tono)) return;
    teclas.value = [
      for (final t in l)
        if (t != tono) t,
    ];
    // Con legato, al levantar la última vuelve a la que seguía apretada
    if (l.length > 1 && l.last == tono && proyecto['ch'][canal]['legato']) m.apretar(canal, teclas.value.last);
    m.soltar(tono);
  }

  bool _cerrado = false;

  void soltarTodas() {
    teclas.value.forEach(m.soltar);
    teclas.value = const [];
  }

  /// Hace sonar un instrumento. Mientras se reproduce no, para no ensuciar lo que suena
  void probar(int c, [double largo = .24]) {
    if (!sonando) sonar(proyecto['ch'][c]['base'], canal: c, largo: largo);
  }

  void sonar(int tono, {int? canal, double largo = .24, double fuerza = 1}) {
    if (!m.probar(canal ?? this.canal, tono, largo: largo, fuerza: fuerza)) decir('No se pudo abrir la salida de audio. ${m.error}');
    pulso.despertar();
  }

  /// Para escuchar un cambio en el sonido: lo que dure hasta llegar al sostenido
  void probarSonido([double minimo = 0]) {
    num total(Json o) => o['delay'] + o['attack'] + o['hold'] + o['decay'];
    final prendidos = [
      for (final o in proyecto['ch'][canal]['osc'])
        if (o['on']) o,
    ];
    final tonal = prendidos.any((o) => o['sus'] > 0);
    probar(
      canal,
      tonal
          ? max(
              minimo,
              ([
                        for (final o in prendidos)
                          if (o['sus'] > 0) total(o),
                      ].reduce(max) +
                      .15)
                  .clamp(.25, 3)
                  .toDouble(),
            )
          : .12,
    );
  }

  /// Tocar el nombre en el rack: el que ya estaba elegido queda solo; otra vez, suenan todos
  void tocarCanal(int c) {
    editar('tocar_canal', {'canal': c, 'elegido': canal});
    elegirCanal(c);
  }

  void elegirCanal(int c) {
    canal = c;
    if (soloUno) m.solo(c);
    notifyListeners();
    probar(c);
  }

  /// Agrega, duplica o elimina, y elige el que corresponda
  void cambiarCanales(String orden, [Json datos = const {}]) {
    canal = editar(orden, datos)['elegir'] ?? canal;
    notifyListeners();
  }

  /// Si se ve el ecualizador de los osciladores
  bool eqAbierto = false;
  void abrirEq() {
    eqAbierto = !eqAbierto;
    notifyListeners();
  }

  void elegirOsc(int i) {
    osc = i;
    notifyListeners();
  }

  void oscilador(String campo, Object valor, {bool vivo = true}) {
    editar('oscilador', {'canal': canal, 'osc': osc, 'campo': campo, 'valor': valor, 'vivo': vivo});
    if (!vivo) probarSonido();
  }

  /// Lo que es de todo el instrumento: LFO, ecualizador y legato
  void sonido(String campo, Object valor, {bool vivo = true}) => editar('sonido', {'canal': canal, 'campo': campo, 'valor': valor, 'vivo': vivo});

  /// Al soltar un control: anota en el historial lo que se fue cambiando
  void confirmar() => editar('confirmar');

  bool hay(int c, int paso) {
    final d = patrones[patron]['d'][c] as List;
    return paso < d.length && d[paso] != null;
  }

  /// Pone o saca un paso. Devuelve si lo puso. [vivo]: es parte de un trazo que se confirma al final
  bool cajita(int c, int paso, {bool vivo = false}) {
    final poner = !hay(c, paso);
    canal = c;
    pintar(c, paso, poner, vivo: vivo);
    if (poner) probar(c);
    return poner;
  }

  void pintar(int c, int paso, bool poner, {bool vivo = true}) =>
      editar('paso', {'patron': patron, 'canal': c, 'paso': paso, 'poner': poner, 'vivo': vivo});

  @override
  void dispose() {
    guardarYa();
    copia.ya();
    _cerrado = true;
    copia.dispose();
    m.cerrar();
    aviso.dispose();
    teclas.dispose();
    tema.dispose();
    pulso.dispose();
    super.dispose();
  }
}

/// Lo que se oye, cuadro a cuadro. Va aparte para redibujar solo lo que se mueve.
class Pulso extends ChangeNotifier {
  /// El paso que suena del patrón a la vista, o -1
  int paso = -1;

  /// Por dónde va la canción o el patrón, o -1
  int posicion = -1;

  /// El visualizador todavía muestra algo de lo que sonó
  bool dibujando = false;

  /// Los medidores de los 16 canales y de la salida, de 0 a 1
  final niveles = List.filled(17, 0.0);

  /// Lo pone quien lleva el reloj
  void Function()? alDespertar;
  void despertar() => alDespertar?.call();

  /// Suben al instante y bajan suave. Devuelve si algo se mueve
  bool medir(List<double> picos) {
    var vivos = false;
    for (var i = 0; i < 17; i++) {
      final v = max(min(1.0, sqrt(picos[i]) * 1.1), niveles[i] - .03);
      niveles[i] = v < .1 && picos[i] < .016 ? 0 : v;
      vivos = vivos || niveles[i] > 0;
    }
    return vivos;
  }

  void mover(int posicion, int paso) {
    this.posicion = posicion;
    this.paso = paso;
    notifyListeners();
  }
}

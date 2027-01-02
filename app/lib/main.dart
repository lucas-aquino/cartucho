import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'almacen.dart';
import 'estudio.dart';
import 'iconos.dart';
import 'motor.dart';
import 'pantallas/ajustes.dart';
import 'pantallas/cancion.dart';
import 'pantallas/exportar.dart';
import 'pantallas/inicio.dart';
import 'pantallas/piano.dart';
import 'pantallas/rack.dart';
import 'rollo.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Geist'], await rootBundle.loadString('fuentes/OFL.txt'));
    yield LicenseEntryWithLineBreaks(['Motor de Cartucho'], await rootBundle.loadString('recursos/licencias/motor.txt'));
    yield LicenseEntryWithLineBreaks(['LAME'], await rootBundle.loadString('recursos/licencias/lame.txt'));
  });
  final carpeta = await getApplicationSupportDirectory();
  runApp(App(Estudio(Motor(), Almacen(Directory('${carpeta.path}/proyectos')))));
}

class App extends StatelessWidget {
  const App(this.e, {super.key});
  final Estudio e;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: e.tema,
    builder: (_, elegido, _) {
      Tono.paleta = elegido.paleta;
      return MaterialApp(title: 'Cartucho', debugShowCheckedModeBanner: false, theme: tema(), home: Marco(e));
    },
  );
}

enum Pantalla {
  inicio(Icono.inicio, 'Inicio'),
  rack(Icono.rack, 'Channel rack'),
  piano(Icono.piano, 'Piano roll'),
  cancion(Icono.cancion, 'Canción'),

  // A estas se entra desde Inicio
  exportar(Icono.exportar, 'Exportar', enBarra: false),
  ajustes(Icono.usuario, 'Configuración', enBarra: false);

  const Pantalla(this.icono, this.nombre, {this.enBarra = true});
  final Icono icono;
  final String nombre;
  final bool enBarra;
}

/// Lo que rodea a las pantallas: la barra flotante, los avisos y el paso que va sonando.
class Marco extends StatefulWidget {
  const Marco(this.e, {super.key});
  final Estudio e;

  @override
  State<Marco> createState() => _MarcoState();
}

class _MarcoState extends State<Marco> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Estudio get e => widget.e;
  late final _rollos = {Pantalla.piano: Rollo(e), Pantalla.cancion: Rollo(e, cancion: true)};
  late final Ticker _reloj = createTicker(_cuadro);
  Timer? _borrarAviso;
  int _ultimo = 0, _callado = 0;
  Pantalla _ahora = Pantalla.inicio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_teclado);
    e.pulso.alDespertar = _despertar;
    e.addListener(_cambio);
    e.aviso.addListener(_avisar);
    // Así la primera nota no espera
    e.m.preparar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_teclado);
    e.removeListener(_cambio);
    e.aviso.removeListener(_avisar);
    _reloj.dispose();
    _borrarAviso?.cancel();
    for (final r in _rollos.values) {
      r.dispose();
    }
    e.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) return;
    e.guardarYa();
    e.copia.ya();
    e.soltarTodas();
    _tocadas.clear();
    if (s == AppLifecycleState.paused) e.parar();
  }

  void _cambio() {
    if (e.sonando) _despertar();
  }

  /// Las dos filas de letras son dos octavas, como en la web
  static const _piano = ['zsxdcvgbhnjm', 'q2w3er5t6y7u'];

  /// Qué nota suena con cada tecla apretada
  final _tocadas = <LogicalKeyboardKey, int>{};

  bool _teclado(KeyEvent t) {
    if (t is KeyUpEvent) {
      final tono = _tocadas.remove(t.logicalKey);
      if (tono != null) e.soltar(tono);
      return false;
    }
    final h = HardwareKeyboard.instance, foco = FocusManager.instance.primaryFocus;
    if (t is! KeyDownEvent || _ahora == Pantalla.inicio || h.isControlPressed || h.isMetaPressed || h.isAltPressed) return false;
    if (foco?.context?.findAncestorStateOfType<EditableTextState>() != null) return false;
    if (t.logicalKey == LogicalKeyboardKey.space) {
      // Las grillas tienen la suya, y con un botón elegido la barra lo aprieta
      if (_rollos.containsKey(_ahora) || foco is! FocusScopeNode) return false;
      e.tocar();
      return true;
    }
    final letra = t.character?.toLowerCase() ?? '';
    if (letra.length != 1) return false;
    for (final (octava, fila) in _piano.indexed) {
      final i = fila.indexOf(letra);
      if (i >= 0) {
        final tono = e.octava + octava * 12 + i;
        _tocadas[t.logicalKey] = tono;
        e.apretar(tono);
        return true;
      }
    }
    return false;
  }

  /// El reloj corre solo mientras algo suena, para no gastar batería
  void _despertar() {
    _callado = 0;
    if (_reloj.isActive) return;
    _ultimo = 0;
    _reloj.start();
  }

  void _avisar() {
    final t = e.aviso.value;
    if (t == null) return;
    _borrarAviso?.cancel();
    _borrarAviso = Timer(Duration(milliseconds: 1500 + t.length * 60), () => e.aviso.value = null);
  }

  void _cuadro(Duration _) {
    final s = e.m.estado;
    if (e.sonando && s.haySalida == 0) return e.retomar(_ultimo);
    final seMueve = e.pulso.medir(e.m.niveles);
    if (!e.sonando || s.cuenta == 0) {
      e.pulso.mover(-1, -1);
      _callado = seMueve || e.sonando || e.pulso.dibujando ? 0 : _callado + 1;
      if (_callado > 30) _reloj.stop();
      return;
    }
    _ultimo = s.paso;
    if (s.que >= 0) return e.pulso.mover(s.paso, s.que == e.patron ? s.paso : -1);
    var paso = _enCancion(s.paso, e.patron);
    if (paso < 0 && _ahora == Pantalla.rack && e.seguir && !e.quieto) {
      // El rack muestra el patrón que va sonando
      for (var p = 0; p < e.patrones.length && paso < 0; p++) {
        paso = _enCancion(s.paso, p);
        if (paso >= 0) e.elegirPatron(p, amano: false);
      }
    }
    e.pulso.mover(s.paso, paso);
  }

  /// El paso de un patrón, si suena en ese punto de la canción
  int _enCancion(int paso, int patron) {
    for (final b in e.proyecto['clips']) {
      final s = ((b['s'] as num) * 4).round(), l = ((b['l'] as num) * 4).round(), o = ((b['o'] as num? ?? 0) * 4).round();
      if (b['p'] == patron && e.proyecto['suenaT'][b['t']] == true && paso >= s && paso < s + l) {
        return (paso - s + o) % max(1, e.patrones[patron]['len'] as int);
      }
    }
    return -1;
  }

  void _ir(Pantalla p) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (p == Pantalla.inicio) e.parar();
    if (p != _ahora) {
      _rollos[_ahora]?.cerrar();
      _rollos[p]?.abrir();
    }
    setState(() => _ahora = p);
  }

  @override
  Widget build(BuildContext context) {
    // En un teléfono acostado falta alto: la barra va a un costado
    final medida = MediaQuery.sizeOf(context), costado = medida.height < 500 && medida.width > medida.height;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      // El botón de atrás vuelve a Inicio antes de salir
      child: PopScope(
        canPop: _ahora == Pantalla.inicio,
        onPopInvokedWithResult: (salio, _) => salio ? null : _ir(Pantalla.inicio),
        child: Scaffold(
          body: Stack(
            children: [
              SafeArea(
                bottom: false,
                minimum: EdgeInsets.only(left: costado ? 72 : 0),
                child: ListenableBuilder(
                  listenable: e,
                  builder: (_, _) => KeyedSubtree(
                    // Al cambiar de tema se dibuja todo de nuevo
                    key: ValueKey(e.tema.value),
                    child: switch (_ahora) {
                      Pantalla.inicio => Inicio(
                        e,
                        alAbrir: () => _ir(Pantalla.rack),
                        alExportar: () => _ir(Pantalla.exportar),
                        alAjustes: () => _ir(Pantalla.ajustes),
                      ),
                      Pantalla.rack => Rack(e, alPiano: () => _ir(Pantalla.piano)),
                      Pantalla.piano => Piano(_rollos[Pantalla.piano]!),
                      Pantalla.cancion => Cancion(_rollos[Pantalla.cancion]!),
                      Pantalla.exportar => Exportar(e, alVolver: () => _ir(Pantalla.inicio)),
                      Pantalla.ajustes => Ajustes(e, alVolver: () => _ir(Pantalla.inicio)),
                    },
                  ),
                ),
              ),
              // Los avisos no tapan nada que se pueda tocar: el toque pasa de largo
              Positioned(
                left: 16,
                right: 16,
                // En las grillas, arriba de las herramientas
                bottom: MediaQuery.paddingOf(context).bottom + (costado ? 16 : 84) + (_rollos.containsKey(_ahora) ? (costado ? 90 : 150) : 0),
                child: IgnorePointer(
                  child: ValueListenableBuilder(
                    valueListenable: e.aviso,
                    builder: (_, t, _) => t == null ? const SizedBox() : Center(child: _Aviso(t)),
                  ),
                ),
              ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                if (costado)
                  Positioned(left: 8, top: 8, bottom: 8, child: Center(child: _Barra(_ahora, _ir, parada: true)))
                else
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: MediaQuery.paddingOf(context).bottom + 10,
                    child: Center(child: _Barra(_ahora, _ir)),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: Tono.texto, borderRadius: BorderRadius.circular(10)),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: TextStyle(color: Tono.fondo, fontSize: 15),
      ),
    ),
  );
}

/// La barra flotante para cambiar de pantalla.
class _Barra extends StatelessWidget {
  const _Barra(this.ahora, this.alIr, {this.parada = false});
  final bool parada;
  final Pantalla ahora;
  final ValueChanged<Pantalla> alIr;

  /// Exportar y Configuración son parte de Inicio
  Pantalla get _marcada => ahora.enBarra ? ahora : Pantalla.inicio;

  @override
  Widget build(BuildContext context) => Container(
    height: parada ? null : 64,
    width: parada ? 58 : null,
    constraints: parada ? const BoxConstraints(maxHeight: 240) : const BoxConstraints(maxWidth: 420),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(32),
      // Solo por fuera: adentro taparía lo que se ve desenfocado
      boxShadow: const [BoxShadow(color: Color(0xaa000000), blurRadius: 24, blurStyle: BlurStyle.outer)],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: EdgeInsets.all(parada ? 5 : 7),
          decoration: BoxDecoration(
            color: Tono.barra.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: const Color(0x1fffffff)),
          ),
          child: Flex(
            direction: parada ? Axis.vertical : Axis.horizontal,
            children: [
              for (final p in Pantalla.values.where((p) => p.enBarra))
                Expanded(
                  child: Tooltip(
                    message: p.nombre,
                    child: Semantics(
                      button: true,
                      selected: p == _marcada,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => alIr(p),
                        child: Container(
                          height: 50,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: p == _marcada ? const Color(0x1fffffff) : null, borderRadius: BorderRadius.circular(25)),
                          child: Dibujo(p.icono, color: p == _marcada ? Tono.acento : Tono.texto, lado: 25),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

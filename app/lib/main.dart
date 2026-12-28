import 'dart:io';
import 'dart:math';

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
import 'pantallas/exportar.dart';
import 'pantallas/inicio.dart';
import 'pantallas/rack.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Geist'], await rootBundle.loadString('fuentes/OFL.txt'));
  });
  final carpeta = await getApplicationSupportDirectory();
  runApp(App(Estudio(Motor(), Almacen(Directory('${carpeta.path}/proyectos')))));
}

class App extends StatelessWidget {
  const App(this.e, {super.key});
  final Estudio e;

  @override
  Widget build(BuildContext context) => MaterialApp(title: 'Cartucho', debugShowCheckedModeBanner: false, theme: tema(), home: Marco(e));
}

enum Pantalla {
  inicio(Icono.inicio, 'Inicio'),
  rack(Icono.rack, 'Channel rack'),
  exportar(Icono.exportar, 'Exportar'),
  ajustes(Icono.ajustes, 'Configuración');

  const Pantalla(this.icono, this.nombre);
  final Icono icono;
  final String nombre;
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
  late final Ticker _reloj = createTicker(_cuadro);
  final _paso = ValueNotifier(-1);
  int _ultimo = 0;
  Pantalla _ahora = Pantalla.inicio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    e.addListener(_cambio);
    e.aviso.addListener(_avisar);
    // Así la primera nota no espera
    e.m.preparar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    e.removeListener(_cambio);
    e.aviso.removeListener(_avisar);
    _reloj.dispose();
    _paso.dispose();
    e.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) return;
    e.guardarYa();
    if (s == AppLifecycleState.paused) e.parar();
  }

  void _cambio() {
    // El reloj corre solo mientras suena, para no gastar batería
    if (e.sonando && !_reloj.isActive) {
      _ultimo = 0;
      _reloj.start();
    } else if (!e.sonando && _reloj.isActive) {
      _reloj.stop();
      _paso.value = -1;
    }
  }

  void _avisar() {
    final t = e.aviso.value;
    if (t == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(t, textAlign: TextAlign.center),
            duration: Duration(milliseconds: 1500 + t.length * 60),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 84),
          ),
        );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _cuadro(Duration _) {
    final s = e.m.estado;
    if (s.haySalida == 0) return e.retomar(_ultimo);
    if (s.cuenta == 0) return;
    _ultimo = s.paso;
    _paso.value = s.que < 0
        ? _enCancion(s.paso)
        : s.que == e.patron
        ? s.paso
        : -1;
  }

  /// El paso del patrón a la vista, si suena en ese punto de la canción
  int _enCancion(int paso) {
    for (final b in e.proyecto['clips']) {
      final s = ((b['s'] as num) * 4).round(), l = ((b['l'] as num) * 4).round(), o = ((b['o'] as num? ?? 0) * 4).round();
      if (b['p'] == e.patron && paso >= s && paso < s + l) return (paso - s + o) % max(1, e.patrones[e.patron]['len'] as int);
    }
    return -1;
  }

  void _ir(Pantalla p) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (p == Pantalla.inicio) e.parar();
    setState(() => _ahora = p);
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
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
              child: ListenableBuilder(
                listenable: e,
                builder: (_, _) => switch (_ahora) {
                  Pantalla.inicio => Inicio(e, alAbrir: () => _ir(Pantalla.rack)),
                  Pantalla.rack => Rack(e, _paso),
                  Pantalla.exportar => Exportar(e),
                  Pantalla.ajustes => Ajustes(e),
                },
              ),
            ),
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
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

/// La barra flotante para cambiar de pantalla.
class _Barra extends StatelessWidget {
  const _Barra(this.ahora, this.alIr);
  final Pantalla ahora;
  final ValueChanged<Pantalla> alIr;

  @override
  Widget build(BuildContext context) => Container(
    height: 64,
    constraints: const BoxConstraints(maxWidth: 400),
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      color: const Color(0xf51b1517),
      borderRadius: BorderRadius.circular(32),
      border: Border.all(color: const Color(0x12ffffff)),
      boxShadow: const [BoxShadow(color: Color(0xaa000000), blurRadius: 24, offset: Offset(0, 6))],
    ),
    child: Row(
      children: [
        for (final p in Pantalla.values)
          Expanded(
            child: Tooltip(
              message: p.nombre,
              child: Semantics(
                button: true,
                selected: p == ahora,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => alIr(p),
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p == ahora ? const Color(0x1fffffff) : null, borderRadius: BorderRadius.circular(25)),
                    child: Dibujo(p.icono, color: p == ahora ? Tono.dorado : Tono.crema, lado: 25),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

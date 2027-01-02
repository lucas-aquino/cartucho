import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:cartucho/almacen.dart';
import 'package:cartucho/controles.dart';
import 'package:cartucho/estudio.dart';
import 'package:cartucho/main.dart';
import 'package:cartucho/motor.dart';
import 'package:cartucho/pantallas/cancion.dart';
import 'package:cartucho/pantallas/piano.dart';
import 'package:cartucho/piezas.dart';
import 'package:cartucho/rollo.dart';
import 'package:cartucho/tema.dart';
import 'package:cartucho/visualizador.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Con el motor de verdad: antes hay que correr `cargo build --release -p cartucho-nativo` en motor/
Motor motor() => Motor('${Directory.current.path}/../motor/target/release/libcartucho.so');

void main() {
  // Con la letra de la app: la de las pruebas es mucho más ancha
  setUpAll(() async {
    final l = FontLoader('Geist');
    for (final a in ['Regular', 'SemiBold']) {
      l.addFont(rootBundle.load('fuentes/Geist-$a.ttf'));
    }
    await l.load();
  });
  late Directory carpeta;
  setUp(() => carpeta = Directory.systemTemp.createTempSync('cartucho'));
  tearDown(() => carpeta.deleteSync(recursive: true));
  Estudio estudio() => Estudio(motor(), Almacen(carpeta));

  test('las órdenes actualizan la copia del proyecto', () {
    final m = motor();
    m.orden('demo', {'cual': 1});
    expect(m.proyecto['name'], 'Mazmorra');
    expect(m.patrones.length, 3);
    m.orden('paso', {'patron': 1, 'canal': 7, 'paso': 20, 'poner': true});
    expect(m.patrones[1]['len'], 24);
    m.orden('deshacer');
    expect(m.patrones[1]['len'], 16);
    expect(m.orden('quitar_track')['error'], 'ultimo');
    m.cerrar();
  });

  test('lo que se cambia sigue ahí al volver a abrir', () {
    var e = estudio();
    expect(e.almacen.recientes, isEmpty, reason: 'una demo sin tocar no entra en la lista');
    e.editar('bpm', {'valor': 151});
    e.nuevo();
    e.nuevo();
    expect(e.nombre, 'Proyecto 2');
    expect(e.almacen.recientes.map((f) => f.nombre), ['Proyecto 2', 'Proyecto 1', 'Aventura']);
    e.editar('nombrar', {'nombre': 'Mi tema ñ'});
    e.dispose();

    e = estudio();
    expect(e.nombre, 'Mi tema ñ');
    final aventura = e.almacen.recientes.firstWhere((f) => f.nombre == 'Aventura');
    expect(e.abrir(aventura.id), true);
    expect(e.proyecto['bpm'], 151);
    e.eliminar(aventura.id);
    expect(e.nombre, 'Mi tema ñ', reason: 'queda abierto el más reciente');
    for (final f in e.almacen.recientes) {
      e.eliminar(f.id);
    }
    expect((e.nombre, e.abierto), ('Aventura', null));
    e.dispose();
  });

  test('un archivo dañado o una lista perdida no pierden los proyectos', () {
    var e = estudio();
    e.nuevo();
    final bueno = e.abierto!;
    e.guardarComo('Otro');
    final malo = e.abierto!;
    e.dispose();
    File('${carpeta.path}/lista.json').writeAsStringSync('{roto');
    File('${carpeta.path}/$malo.cartucho.json').writeAsStringSync('{"name":"Otro"');
    e = estudio();
    expect(e.almacen.recientes.length, 2);
    expect(e.abrir(malo), false);
    expect(e.nombre, 'Aventura', reason: 'queda lo que estaba');
    expect(e.abrir(bueno), true);
    expect(e.nombre, 'Proyecto 1');
    e.dispose();
  });

  test('la copia automática sigue los cambios y no pisa ni borra archivos', () async {
    final afuera = Directory('${carpeta.path}/afuera')..createSync();
    List<String> hay() => [for (final f in afuera.listSync()) f.uri.pathSegments.last]..sort();
    String leer(String n) => File('${afuera.path}/$n').readAsStringSync();
    File('${afuera.path}/Otro.json').writeAsStringSync('ajeno');
    var e = estudio();
    e.nuevo();
    e.guardarComo('Otro');
    await e.copia.usar(afuera.path, 'afuera');
    expect(hay(), ['Otro (1).json', 'Otro.json', 'Proyecto 1.json']);
    expect(leer('Otro.json'), 'ajeno');

    // Un cambio va al mismo archivo; con otro nombre, a uno nuevo
    e.editar('bpm', {'valor': 99});
    e.guardarYa();
    await e.copia.ya();
    expect(jsonDecode(leer('Otro (1).json'))['bpm'], 99);
    e.editar('nombrar', {'nombre': 'Jefe: 2/3'});
    e.guardarYa();
    await e.copia.ya();
    expect(hay(), ['Jefe- 2-3.json', 'Otro (1).json', 'Otro.json', 'Proyecto 1.json']);
    e.eliminar(e.abierto!);
    await e.copia.ya();
    expect(hay().length, 4, reason: 'eliminar en la app no borra la copia');

    // Sin la carpeta avisa, y al volver copia lo que faltaba, también si se cerró la app
    afuera.renameSync('${carpeta.path}/lejos');
    e.editar('bpm', {'valor': 77});
    e.guardarYa();
    await e.copia.ya();
    expect(e.copia.fallo, true);
    expect(e.aviso.value, contains('No se pudo hacer la copia'));
    e.dispose();
    Directory('${carpeta.path}/lejos').renameSync(afuera.path);
    e = estudio();
    await e.copia.ya();
    expect(jsonDecode(leer('Proyecto 1.json'))['bpm'], 77);
    expect(e.importar(leer('Proyecto 1.json'), 'x'), true);

    await e.copia.encender(false);
    final antes = hay();
    e.nuevo();
    await e.copia.ya();
    expect(hay(), antes);
    e.dispose();
  });

  test('importa lo que exporta, y rechaza lo que no es un proyecto', () {
    final e = estudio();
    e.demo(2);
    final texto = e.m.texto;
    expect(e.importar(texto, 'x'), true);
    expect(e.importar(texto, 'x'), true);
    expect(e.nombre, 'Jefe final 2');
    final sinNombre = {...jsonDecode(texto) as Map}..remove('name');
    expect(e.importar(jsonEncode(sinNombre), 'mi archivo'), true);
    expect(e.nombre, 'mi archivo');
    for (final malo in ['', 'hola', '[]', '{}', '\u0000']) {
      expect(e.importar(malo, 'x'), false, reason: malo);
    }
    expect(e.nombre, 'mi archivo');
    e.dispose();
  });

  Future<Estudio> abrirApp(WidgetTester t, [Size medida = const Size(360, 740)]) async {
    t.view.physicalSize = medida;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final e = estudio();
    await t.pumpWidget(App(e));
    await t.pump();
    return e;
  }

  for (final medida in const [Size(320, 560), Size(360, 740), Size(740, 360), Size(1280, 720)]) {
    testWidgets('todas las pantallas entran en ${medida.width.round()} de ancho', (t) async {
      await abrirApp(t, medida);
      for (final p in Pantalla.values) {
        if (!p.enBarra) {
          await t.tap(find.byTooltip('Inicio'));
          await t.pump(const Duration(milliseconds: 300));
        }
        final entrada = p == Pantalla.exportar ? find.text('Exportar') : find.byTooltip(p.nombre);
        await t.ensureVisible(entrada);
        await t.pump();
        await t.tap(entrada);
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), null, reason: p.nombre);
        if (!p.enBarra) {
          // Para los lectores de pantalla, el botón y el título son dos cosas
          expect(t.getSemantics(find.byTooltip('Volver')), isSemantics(tooltip: 'Volver', label: '', isButton: true, isHeader: false));
        }
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('crear, editar, deshacer y eliminar', (t) async {
    final e = await abrirApp(t);
    await t.tap(find.text('Proyecto nuevo'));
    await t.pump();
    expect(find.text('Proyecto 1'), findsOneWidget);
    await t.tapAt(t.getTopLeft(find.bySemanticsLabel('Pasos de Caja')) + const Offset(5, 20));
    await t.pump();
    expect(e.patrones[0]['d'][1][0], isNotNull);
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect(e.patrones[0]['d'][1][0], null);

    await t.enterText(find.byType(TextField).first, '999');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    expect(e.proyecto['bpm'], 260);
    expect(find.text('260'), findsOneWidget);

    // El botón de atrás del teléfono vuelve a Inicio
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('Abierto'), findsOneWidget);
    await t.tap(find.byTooltip('Eliminar Proyecto 1'));
    await t.pump();
    await t.tap(find.text('Eliminar'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(e.almacen.recientes, isEmpty);
    expect(find.text('Proyecto eliminado'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el rack: patrones, solo, loop, canales y pintar con el mouse', (t) async {
    final e = await abrirApp(t);
    e.nuevo();
    await t.tap(find.byTooltip('Channel rack'));
    await t.pump();
    final caja = t.getTopLeft(find.bySemanticsLabel('Pasos de Bombo')) + const Offset(3, 20);

    // Con el mouse se pinta arrastrando y es un solo paso del historial
    final raton = await t.startGesture(caja, kind: PointerDeviceKind.mouse);
    for (var i = 1; i < 5; i++) {
      await raton.moveBy(Offset(t.view.physicalSize.width / 22, 0));
    }
    await raton.up();
    await t.pump();
    expect((e.patrones[0]['d'][0] as List).where((x) => x != null).length, greaterThan(2));
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect((e.patrones[0]['d'][0] as List).where((x) => x != null), isEmpty);

    // Con el dedo, un toque pone y otro saca
    await t.tapAt(caja);
    await t.pump();
    expect((e.hay(0, 0), e.canal), (true, 0));
    await t.tap(find.byTooltip(RegExp('Loop: repetir Bombo')));
    await t.pump();
    expect((e.patrones[0]['lp'][0], e.patrones[0]['u'][0]), (true, 4));
    expect(find.bySemanticsLabel('Bombo, en loop'), findsOneWidget);

    // El instrumento ya elegido queda solo; otra vez, vuelven todos
    await t.tap(find.bySemanticsLabel('Bombo, en loop'));
    await t.pump();
    expect(e.proyecto['suena'].where((x) => x == true).length, 1);
    await t.tap(find.bySemanticsLabel('Bombo, solo, en loop'));
    await t.pump();
    expect(e.proyecto['suena'].contains(false), false);

    await t.tap(find.byTooltip('Copiar patrón'));
    await t.tap(find.byTooltip('Agregar patrón'));
    await t.pump();
    expect(e.patron, 1);
    await t.tap(find.byTooltip('Pegar patrón'));
    await t.pump();
    expect(e.hay(0, 0), true);
    await t.tap(find.byTooltip('Cambiar el nombre del patrón'));
    await t.pump();
    await t.enterText(find.byType(TextField).at(1), 'Estribillo');
    await t.tap(find.byTooltip('Cambiar el nombre del patrón'));
    await t.pump();
    expect(e.patrones[1]['name'], 'Estribillo');
    expect(find.text('Estribillo'), findsOneWidget);
    await t.tap(find.byTooltip('Vaciar patrón'));
    await t.pump();
    expect(e.hay(0, 0), false);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el mixer y el editor de instrumento', (t) async {
    final e = await abrirApp(t, const Size(400, 2000));
    e.nuevo();
    await t.tap(find.byTooltip('Channel rack'));
    await t.pump();
    final num antes = e.proyecto['ch'][0]['vol'];
    await t.drag(find.bySemanticsLabel('Volumen Bombo'), const Offset(0, 60));
    await t.pump();
    expect(e.proyecto['ch'][0]['vol'], lessThan(antes - .2));
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect(e.proyecto['ch'][0]['vol'], antes, reason: 'un arrastre es un solo cambio');
    await t.drag(find.bySemanticsLabel('Paneo Bombo'), const Offset(-60, 0));
    await t.pump();
    expect(e.proyecto['ch'][0]['pan'], lessThan(0));
    final paneo = find.bySemanticsLabel('Paneo Bombo');
    await t.tap(paneo);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(paneo);
    await t.pump(const Duration(milliseconds: 400));
    expect(e.proyecto['ch'][0]['pan'], 0);
    await t.tap(find.bySemanticsLabel('Silenciar Bombo'));
    await t.pump();
    expect(e.proyecto['suena'][0], false);

    // Cada oscilador tiene lo suyo
    final canal = e.canal;
    await t.tap(find.bySemanticsLabel(RegExp('Oscilador 3, ')));
    await t.pump();
    await t.tap(find.byTooltip('Oscilador 3 encendido'));
    await t.pump();
    await t.tap(find.byType(DropdownButton<String>).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Sierra').last);
    await t.pumpAndSettle();
    await t.pump();
    expect((e.proyecto['ch'][canal]['osc'][2]['on'], e.proyecto['ch'][canal]['osc'][2]['wave']), (true, 'saw'));
    expect(e.proyecto['ch'][canal]['osc'][0]['wave'], isNot('saw'));

    // El punto del ataque se arrastra desde el gráfico
    final grafico = t.getRect(find.bySemanticsLabel(RegExp('Envelope del oscilador')));
    final num ataque = e.proyecto['ch'][canal]['osc'][2]['attack'];
    await t.dragFrom(grafico.topLeft + const Offset(14, 16), Offset((grafico.width - 28) * .6, 0));
    await t.pump();
    expect(e.proyecto['ch'][canal]['osc'][2]['attack'], greaterThan(ataque + .1));

    await t.tap(find.byTooltip('Duplicar instrumento'));
    await t.pump();
    expect(((e.proyecto['ch'] as List).length, e.canal), (9, 8));
    await t.tap(find.byTooltip('Eliminar instrumento'));
    await t.pump();
    expect((e.proyecto['ch'] as List).length, 8);
    expect(t.takeException(), null);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('LFO, ecualizador, voces, legato y pianito', (t) async {
    final e = await abrirApp(t, const Size(400, 2800));
    e.nuevo();
    e.canal = 4;
    await t.tap(find.byTooltip('Channel rack'));
    await t.pump();
    dynamic c() => e.proyecto['ch'][4];
    Finder perilla(String n) => find.widgetWithText(Knob, n);

    await t.drag(perilla('Voces'), const Offset(60, 0));
    await t.pump();
    expect(c()['osc'][0]['uni'], greaterThan(1));
    expect(c()['osc'][1]['uni'], 1, reason: 'cada oscilador tiene lo suyo');

    // La perilla se traba en el cero, y hay que seguir para salir
    expect(c()['osc'][0]['fine'], 0);
    await t.drag(perilla('Fino'), const Offset(0, -30), touchSlopY: 0);
    await t.pump();
    final num fino = c()['osc'][0]['fine'];
    expect(fino, closeTo(10, 1));
    await t.drag(perilla('Fino'), const Offset(0, 32), touchSlopY: 0);
    await t.pump();
    expect(c()['osc'][0]['fine'], 0, reason: 'se pasa unos puntos y sigue en el cero');

    // El ecualizador del oscilador no es el del instrumento
    await t.tap(find.bySemanticsLabel('Ecualizador del oscilador 1, apagado'));
    await t.pump();
    await t.drag(perilla('Ganancia'), const Offset(0, -60));
    await t.pump();
    expect(c()['osc'][0]['eq'][0]['db'], greaterThan(0));
    expect((c()['osc'][1]['eq'][0]['db'], c()['eq'][0]['db']), (0, 0));
    await t.tap(find.bySemanticsLabel('Ecualizador del oscilador 1, encendido'));
    await t.pump();

    await t.tap(find.bySemanticsLabel('LFO, apagado'));
    await t.pump();
    expect(c()['lfo']['on'], false);
    await t.tap(find.byTooltip('LFO encendido'));
    await t.pump();
    // Se dibuja media onda: el pico de la senoidal, a la mitad de la altura
    final forma = t.getRect(find.bySemanticsLabel(RegExp('Media onda del LFO')));
    double pasos(num v) => forma.left + 14 + (forma.width - 28) * v;
    await t.dragFrom(Offset(pasos(.5), forma.top + 16), Offset(0, (forma.height - 32) / 2));
    await t.pump();
    expect(c()['lfo']['on'], true);
    expect(c()['lfo']['half']['p'][1][1], closeTo(.5, .06));
    // Un toque agrega un punto, y la media vuelta sigue midiendo lo mismo
    await t.tapAt(Offset(pasos(.8), forma.top + 20));
    await t.pump();
    final puntos = c()['lfo']['half']['p'] as List;
    expect(puntos.length, 4);
    expect(puntos.fold<num>(0, (s, p) => s + p[0]), closeTo(1, 1e-9));
    await t.tap(find.byTooltip('Eliminar punto'));
    await t.pump();
    expect(c()['lfo']['half']['p'].length, 3);
    // Solo se eligen los osciladores encendidos
    expect([for (final o in c()['osc']) o['on']], [true, true, false]);
    await t.tap(find.bySemanticsLabel('Mueve el oscilador 2'));
    await t.tap(find.bySemanticsLabel('Mueve el oscilador 3'));
    await t.pump();
    expect(c()['lfo']['osc'], [true, false, true]);
    await t.tap(find.text('Pulso'));
    await t.pump();
    expect(c()['lfo']['dest'], 'duty');
    final num antes = c()['lfo']['rate'];
    await t.drag(perilla('Velocidad'), const Offset(40, 0));
    await t.pump();
    expect(c()['lfo']['rate'], greaterThan(antes));
    expect(find.bySemanticsLabel('LFO, encendido'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Ecualizador, apagado'));
    await t.pump();
    final curva = find.bySemanticsLabel(RegExp('Curva del ecualizador'));
    final caja = t.getRect(curva);
    double deHz(num f) => caja.left + 12 + (caja.width - 24) * log(f / 40) / log(400);
    await t.dragFrom(Offset(deHz(250), caja.center.dy), Offset(deHz(500) - deHz(250), -caja.height / 4));
    await t.pump();
    expect(c()['eq'][0]['db'], greaterThan(4));
    expect(c()['eq'][0]['hz'], closeTo(500, 30));
    expect(c()['eq'][1]['db'], 0);
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect((c()['eq'][0]['db'], c()['eq'][0]['hz']), (0, 250), reason: 'un arrastre es un solo cambio');
    await t.tap(find.text('3'));
    await t.pump();
    await t.tap(find.byTooltip('Corte de agudos'));
    await t.pump();
    expect(c()['eq'][2]['type'], 'lp');
    expect(find.text('Resonancia'), findsOneWidget);

    // El segundo envelope mueve varias cosas a la vez
    await t.tap(find.bySemanticsLabel('Envelope 2, apagado'));
    await t.pump();
    await t.tap(find.byTooltip('Envelope 2 encendido'));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Mueve el oscilador 1'));
    await t.pump();
    expect(c()['mod']['osc'], [false, true, true]);
    await t.tap(find.bySemanticsLabel('Mueve el oscilador 1'));
    await t.pump();
    expect(c()['mod']['osc'], [true, true, true]);
    await t.drag(perilla('Hold'), const Offset(0, -60));
    await t.pump();
    expect(c()['mod']['hold'], greaterThan(.1));
    // El círculo del medio comba el tramo
    final env = t.getRect(find.bySemanticsLabel(RegExp('^Envelope 2\\. ')));
    expect(c()['mod']['cd'], .3);
    final num hold = c()['mod']['hold'];
    await t.pumpAndSettle();
    final ventana = max(.25, (hold + .2) * 1.25);
    await t.dragFrom(
      Offset(env.left + 14 + (env.width - 28) * (hold + .1) / ventana, env.top + 16 + (env.height - 42) * (1 - 1 / (1 + exp(1.2)))),
      const Offset(0, -40),
    );
    await t.pump();
    expect(c()['mod']['cd'], lessThan(.1));
    await t.drag(perilla('Volumen'), const Offset(50, 0));
    await t.drag(perilla('Tono'), const Offset(-110, 0));
    await t.pump();
    expect(c()['mod']['on'], true);
    expect(c()['mod']['vol'], greaterThan(0));
    expect(c()['mod']['pitch'], lessThan(0));

    await t.tap(find.text('Legato'));
    await t.pump();
    expect(c()['legato'], true);

    // Dos dedos a la vez, y deslizar de una tecla a otra
    final base = e.octava;
    Offset en(String n) => t.getRect(find.bySemanticsLabel('Tecla $n')).bottomCenter - const Offset(0, 12);
    final o = base ~/ 12 - 1;
    final uno = await t.startGesture(en('C$o'), pointer: 5);
    final dos = await t.startGesture(en('E$o'), pointer: 6);
    expect(e.teclas.value, [base, base + 4]);
    await dos.moveTo(en('F$o'));
    expect(e.teclas.value, [base, base + 5]);
    await uno.up();
    await dos.up();
    expect(e.teclas.value, isEmpty);
    await t.tap(find.byTooltip('Una octava más grave'));
    await t.pump();
    expect(e.octava, base - 12);

    // Las letras suenan mientras estén apretadas
    await t.sendKeyDownEvent(LogicalKeyboardKey.keyX);
    expect(e.teclas.value, [base - 10]);
    await t.sendKeyUpEvent(LogicalKeyboardKey.keyX);
    expect(e.teclas.value, isEmpty);

    // Lo nuevo se guarda y vuelve a abrir
    final otro = motor();
    otro.orden('abrir', {'texto': e.m.texto});
    expect(otro.proyecto['ch'][4], c());
    expect(otro.proyecto['ch'][4]['legato'], true);
    expect(otro.proyecto['ch'][4]['osc'][0]['uni'], c()['osc'][0]['uni']);
    otro.cerrar();
    expect(t.takeException(), null);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el piano roll con el dedo', (t) async {
    final e = await abrirApp(t);
    e.nuevo();
    e.canal = 3;
    await t.tap(find.byTooltip('Piano roll'));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), null);
    final zona = find.bySemanticsLabel(RegExp('Notas de Bajo'));
    final esquina = t.getTopLeft(zona);
    final Rollo r = t.widget<Piano>(find.byType(Piano)).r;
    Offset en(double paso, int tono) => esquina + Offset(r.teclas + paso * r.pasoAncho - r.x, Rollo.regla + (r.alto - tono + .5) * r.fila - r.y);
    List<(int, int, int)> notas() => [for (final n in r.notas) (n.paso, n.tono, n.largo)];
    Future<void> toca(double paso, int tono) async {
      await t.tapAt(en(paso, tono));
      await t.pump();
    }

    Future<void> arrastra(Offset a, Offset b) async {
      final g = await t.startGesture(a);
      await t.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset.lerp(a, b, i / 8)!);
        await t.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await t.pump();
    }

    final m = r.alto - ((r.y + r.area.height / 2) / r.fila).floor();

    // Lápiz: un toque pone, otro saca; se arrastra y se alarga
    await toca(.4, m);
    await toca(2.4, m + 1);
    expect(notas(), [(0, m, 1), (2, m + 1, 1)]);
    await toca(2.4, m + 1);
    expect(notas(), [(0, m, 1)]);
    await arrastra(en(.3, m), en(1.3, m + 2));
    expect(notas(), [(1, m + 2, 1)]);
    await arrastra(en(1.9, m + 2), en(3.9, m + 2));
    expect(notas(), [(1, m + 2, 3)]);
    expect(r.guia, isNotNull, reason: 'quedan un momento las líneas de inicio y fin');
    await t.pump(const Duration(seconds: 1));
    expect(r.guia, null);
    await t.tap(find.byTooltip('Deshacer'));
    await t.pump();
    expect(notas(), [(1, m + 2, 1)], reason: 'cada arrastre es un solo paso del historial');

    // Manito: crea de 4 pasos, y arrastrar en el vacío selecciona
    await t.tap(find.byTooltip('Crear y mover notas'));
    await t.pump();
    await toca(3.4, m - 1);
    expect(notas(), [(1, m + 2, 1), (3, m - 1, 4)]);
    expect(r.tomadas.length, 1);
    await arrastra(en(.2, m + 3), en(5, m - 2));
    expect(r.tomadas.length, 2);
    await t.tap(find.byTooltip('Copiar notas'));
    await t.pump();
    expect(r.barra, 8);
    await t.tap(find.byTooltip('Pegar en la barra de tiempo'));
    await t.pump();
    expect(notas().skip(2), [(8, m + 2, 1), (10, m - 1, 4)]);
    await t.tap(find.byTooltip('Subir una octava'));
    await t.pump();
    expect(notas().skip(2), [(8, m + 14, 1), (10, m + 11, 4)]);
    await t.tap(find.byTooltip('Borrar notas'));
    await t.pump();
    expect(notas().length, 2);

    // La barra de tiempo divide lo que atraviesa
    await arrastra(esquina + const Offset(100, 10), Offset(en(5, m).dx, esquina.dy + 10));
    expect(r.barra, 5);
    await t.tap(find.byTooltip('Dividir notas en la barra de tiempo'));
    await t.pump();
    expect(notas(), [(1, m + 2, 1), (3, m - 1, 2), (5, m - 1, 2)]);

    // La intensidad
    await arrastra(Offset(en(3.5, m).dx, t.getBottomLeft(zona).dy - 8), Offset(en(3.5, m).dx, t.getBottomLeft(zona).dy - 20));
    expect(r.notas[1].fuerza, lessThan(.5));

    // Dos dedos acercan, y lo que hizo el primero no cuenta
    final antes = (notas(), r.pasoAncho);
    final a = await t.startGesture(en(1, m), pointer: 20), b = await t.startGesture(en(3, m), pointer: 21);
    await b.moveBy(const Offset(80, 0));
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 200));
    expect(notas(), antes.$1);
    expect(r.pasoAncho, greaterThan(antes.$2 * 1.3));

    // Teclado
    await t.tap(find.byTooltip('Seleccionar todas'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(notas().first, (2, m + 2, 1));
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump();
    expect(notas(), isEmpty);

    // Poner una nota en la zona apagada alarga el patrón
    await t.tap(find.byTooltip('Ver todo'));
    await t.pump();
    await t.tap(find.byTooltip('Dibujar notas'));
    await t.pump();
    r.deslizar(r.maxX, r.y);
    await t.pump();
    await toca(17.5, r.alto - ((r.y + r.area.height / 2) / r.fila).floor());
    expect(e.patrones[0]['len'], 24);

    await t.tap(find.byTooltip('Escuchar solo este instrumento'));
    await t.pump();
    expect(e.soloUno, true);
    await t.tap(find.byTooltip('Channel rack'));
    await t.pump();
    expect((e.soloUno, r.elegidas.length), (false, 0));
    expect(e.proyecto['ch'].any((c) => c['solo'] == true), false);
    // La miniatura de la melodía lleva al piano roll
    await t.tapAt(t.getTopLeft(find.bySemanticsLabel('Melodía de Bajo')) + const Offset(9, 20));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(Piano), findsOneWidget);
    expect(t.takeException(), null);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('la canción con el dedo', (t) async {
    final e = await abrirApp(t);
    e.nuevo();
    e.agregarPatron();
    e.editar('nombrar_patron', {'patron': 1, 'nombre': 'Estribillo'});
    // El segundo patrón dura 6 beats
    e.editar('paso', {'patron': 1, 'canal': 0, 'paso': 20, 'poner': true});
    expect(e.patrones[1]['len'], 24);
    await t.tap(find.byTooltip('Canción'));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), null);
    final r = t.widget<Cancion>(find.byType(Cancion)).r;
    final zona = find.bySemanticsLabel(RegExp('Patrones de la canción'));
    final esquina = t.getTopLeft(zona);
    Offset en(double beat, int track) => esquina + Offset(r.teclas + beat * r.pasoAncho - r.x, Rollo.regla + (track + .6) * r.fila - r.y);
    // beat, track, beats, patrón
    List<(int, int, int, int)> bloques() =>
        [for (final n in r.notas) (n.paso, n.tono, n.largo, n.patron)]..sort((a, b) => a.$1 * 100 + a.$2 - b.$1 * 100 - b.$2);
    Future<void> arrastra(Offset a, Offset b) async {
      final g = await t.startGesture(a);
      await t.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset.lerp(a, b, i / 8)!);
        await t.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await t.pump();
    }

    Future<void> boton(String nombre) async {
      await t.tap(find.byTooltip(nombre));
      await t.pump();
    }

    // Se vacía lo que trae y se pone el patrón elegido, justo en el beat tocado
    await boton('Seleccionar todas');
    await boton('Borrar patrones');
    expect(bloques(), isEmpty);
    await boton('Poner patrones');
    await t.tap(find.text('Estribillo'));
    await t.pump();
    await t.tapAt(en(3.5, 2));
    await t.pump();
    expect(bloques(), [(3, 2, 6, 1)]);

    // Se mueve de a un beat y de a un track, y se alarga
    await arrastra(en(4.5, 2), en(5.5, 3));
    expect(bloques(), [(4, 3, 6, 1)]);
    await arrastra(en(9.8, 3), en(12.8, 3));
    expect(bloques(), [(4, 3, 9, 1)]);

    // Dividir en la barra: la segunda mitad sigue por donde iba el patrón
    await arrastra(esquina + const Offset(200, 10), Offset(en(6, 0).dx, esquina.dy + 10));
    expect(r.barra, 6);
    await boton('Dividir patrones en la barra de tiempo');
    expect(bloques(), [(4, 3, 2, 1), (6, 3, 7, 1)]);
    expect(r.notas.firstWhere((n) => n.paso == 6).desde, 2);
    await boton('Deshacer');
    expect(bloques(), [(4, 3, 9, 1)]);

    // Copiar y pegar, y las flechas: subir es un track más arriba
    await boton('Seleccionar todas');
    await boton('Copiar patrones');
    await boton('Pegar en la barra de tiempo');
    expect(bloques().length, 2);
    final (antes, _, _, _) = bloques().last;
    await boton('Subir un track');
    await boton('Mover a la derecha');
    expect(bloques().last, (antes + 1, 2, 9, 1));

    // M y S debajo del nombre
    final fila2 = esquina + Offset(0, Rollo.regla + r.fila + 30 - r.y);
    await t.tapAt(fila2 + const Offset(12, 0));
    await t.pump(const Duration(milliseconds: 100));
    expect((e.proyecto['tm'][1], e.proyecto['suenaT'][1]), (true, false));
    await t.tapAt(fila2 + const Offset(42, 0));
    await t.pump(const Duration(milliseconds: 100));
    expect(e.proyecto['ts'][1], true);

    // De 8 a 16 tracks
    expect(t.widget<Boton>(find.ancestor(of: find.byTooltip('Quitar el último track'), matching: find.byType(Boton))).alTocar, null);
    for (var i = 8; i < 16; i++) {
      await boton('Agregar un track');
    }
    expect(e.proyecto['tracks'], 16);
    expect(t.widget<Boton>(find.ancestor(of: find.byTooltip('Agregar un track'), matching: find.byType(Boton))).alTocar, null);
    await boton('Quitar el último track');
    expect(e.proyecto['tracks'], 15);
    await boton('Ver todo');
    expect(t.takeException(), null);

    // En Canción suena la canción y en el piano roll el patrón, sin cambiar el modo del rack
    expect((e.cancion, e.suenaCancion), (e.cancion, true));
    await boton('Piano roll');
    expect(e.suenaCancion, false);
    await boton('Channel rack');
    expect(e.suenaCancion, e.cancion);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('guardar como', (t) async {
    final e = await abrirApp(t);
    await t.tap(find.text('Guardar como'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'Copia');
    await t.tap(find.byTooltip('Guardar con ese nombre'));
    await t.pump();
    expect(e.nombre, 'Copia');
    expect(find.byType(TextField), findsNothing);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  test('exporta MP3 y WAV sin frenar la app', () async {
    final m = motor();
    m.orden('demo', {'cual': 0});
    m.orden('nombrar', {'nombre': 'Ñandú'});
    final avances = <double>[];
    final base = {'que': 0, 'hz': 44100, 'mono': false};
    final mp3 = await m.exportar({...base, 'formato': 'mp3', 'kbps': 192, 'artista': 'Lu'}, avances.add);
    expect(String.fromCharCodes(mp3!.take(3)), 'ID3');
    expect(avances, isNotEmpty);
    expect(avances.every((v) => v >= 0 && v < 1), true);
    final wav = await m.exportar({...base, 'mono': true, 'formato': 'wav', 'bits': 16}, (_) {});
    expect(String.fromCharCodes(wav!.take(4)), 'RIFF');
    expect(ByteData.sublistView(wav).getUint32(40, Endian.little), wav.length - 44);
    expect(await m.exportar({...base, 'que': 99, 'formato': 'wav', 'bits': 16}, (_) {}), null);
    m.cerrar();
  });

  test('el espectro encuentra la frecuencia', () {
    final s = Espectro();
    for (var i = 0; i < 20; i++) {
      s.medir([for (var k = 0; k < Espectro.n; k++) .5 * sin(2 * pi * 100 * k / Espectro.n)]);
    }
    expect(s.valores.reduce(max), s.valores[100]);
    // −13,5 dB: la mitad de la amplitud, repartida, con la ventana de Blackman
    expect(s.valores[100], closeTo((80 + 20 * log(.25 * .42) / ln10) / 72, .01));
    expect(s.valores[300], 0);
  });

  testWidgets('configuración, tema, visualizador y opciones de exportar', (t) async {
    t.view.physicalSize = const Size(412, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => Tono.paleta = Paleta.violeta);
    final e = estudio();
    await t.pumpWidget(App(e));
    await t.tap(find.text('Proyecto nuevo'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Visualizador));
    await t.pump();
    expect(e.visualizador, 1);

    // Con el teclado: la barra toca, las letras son notas
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.pump();

    await t.tap(find.byTooltip('Inicio'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Configuración'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Tu nombre'), ' Lu ');
    expect(e.usuario, 'Lu');
    expect(Tono.fondo, const Color(0xff0b0720));
    await t.tap(find.text('Granate'));
    await t.pumpAndSettle();
    expect(Tono.fondo, Paleta.granate.fondo);
    expect(find.text('Lu').evaluate().length + find.text(' Lu ').evaluate().length, 1);
    // El trabajo con archivos necesita tiempo de verdad
    final afuera = Directory('${carpeta.path}/Mis copias')..createSync();
    await t.runAsync(() => e.copia.usar(afuera.path, 'Mis copias'));
    await t.pumpAndSettle();
    expect(find.text('Mis copias'), findsOneWidget);
    expect(afuera.listSync().length, 1);
    await t.tap(find.text('Copia automática'));
    await t.pumpAndSettle();
    expect(e.copia.activa, false);
    expect(find.text('Mis copias'), findsNothing);
    await t.tap(find.text('Abrir desde texto'));
    await t.pumpAndSettle();
    final otro = motor()..orden('demo', {'cual': 1});
    await t.enterText(find.widgetWithText(TextField, 'Texto del proyecto'), 'cualquier cosa');
    await t.tap(find.text('Abrir'));
    await t.pump();
    expect(e.nombre, 'Proyecto 1');
    await t.enterText(find.widgetWithText(TextField, 'Texto del proyecto'), otro.texto);
    otro.cerrar();
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    expect(e.nombre, 'Mazmorra');
    await t.tap(find.text('Ayuda'));
    await t.pumpAndSettle();
    expect(find.textContaining('Canción: '), findsOneWidget);

    await t.ensureVisible(find.byTooltip('Volver', skipOffstage: false));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Exportar'));
    await t.pumpAndSettle();
    expect(find.text('320'), findsOneWidget);
    expect(find.bySemanticsLabel('Exportar archivo'), findsOneWidget);
    expect(find.bySemanticsLabel('Formato: MP3'), findsOneWidget);
    await t.tap(find.text('WAV'));
    await t.pumpAndSettle();
    await t.tap(find.text('24 bits'));
    await t.pumpAndSettle();
    expect(find.text('320'), findsNothing);
    expect(find.textContaining('MB aprox.'), findsOneWidget);
    await t.tap(find.text('Proyecto'));
    await t.pumpAndSettle();
    expect(find.text('Estéreo'), findsNothing);
    expect(t.takeException(), null);
    // Lo elegido queda para la próxima
    final otra = Almacen(carpeta);
    expect(otra.ajuste('exportar')['bits'], 24);
    expect(otra.ajuste('paleta'), 'granate');
    expect(otra.ajuste('usuario'), 'Lu');
    // Al cerrarse, la app también cierra el motor
    await t.pumpWidget(const SizedBox());
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:cartucho/almacen.dart';
import 'package:cartucho/estudio.dart';
import 'package:cartucho/main.dart';
import 'package:cartucho/motor.dart';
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
        await t.tap(find.byTooltip(p.nombre));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), null, reason: p.nombre);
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
    await t.tap(find.byTooltip('Sierra'));
    await t.pump();
    expect((e.proyecto['ch'][canal]['osc'][2]['on'], e.proyecto['ch'][canal]['osc'][2]['wave']), (true, 'saw'));
    expect(e.proyecto['ch'][canal]['osc'][0]['wave'], isNot('saw'));

    // El punto del ataque se arrastra desde el gráfico
    final grafico = find.bySemanticsLabel(RegExp('Gráfico ADSR'));
    final num ataque = e.proyecto['ch'][canal]['osc'][2]['attack'];
    final ancho = t.getSize(grafico).width - 28;
    await t.dragFrom(t.getTopLeft(grafico) + Offset(14 + ancho * .24 * sqrt(ataque), 16), Offset(ancho * .15, 0));
    await t.pump();
    expect(e.proyecto['ch'][canal]['osc'][2]['attack'], greaterThan(ataque + .2));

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
}

import 'dart:io';

import 'package:cartucho/main.dart';
import 'package:cartucho/motor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Con el motor de verdad: antes hay que correr `cargo build --release -p cartucho-nativo` en motor/
Motor motor() => Motor('${Directory.current.path}/../motor/target/release/libcartucho.so');

void main() {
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

  testWidgets('la pantalla entra en un teléfono y cambia el proyecto', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = motor();
    await t.pumpWidget(App(motor: m));
    expect(find.text('138'), findsOneWidget);
    await t.tap(find.byTooltip('Subir BPM'));
    await t.pump();
    expect(find.text('139'), findsOneWidget);
    expect(m.patrones[0]['d'][7][0], null);
    await t.tapAt(t.getTopLeft(find.bySemanticsLabel('Pasos de Moneda')) + const Offset(5, 20));
    await t.pump();
    expect(m.patrones[0]['d'][7][0], isNotNull);
    expect(t.takeException(), null);
  });
}

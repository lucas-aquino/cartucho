import 'package:material_ui/material_ui.dart';

/// Lo que cambia de un tema a otro.
class Paleta {
  const Paleta({
    required this.fondo,
    required this.panel,
    required this.boton,
    required this.borde,
    required this.hondo,
    required this.apagado,
    required this.apagado2,
    required this.tira,
    required this.tiraMaster,
    required this.lienzo,
    required this.filaClara,
    required this.filaOscura,
    required this.lineaPaso,
    required this.lineaBeat,
    required this.lineaCompas,
    required this.teclaNegra,
    required this.interruptor,
  });
  final Color fondo,
      panel,
      boton,
      borde,
      hondo,
      apagado,
      apagado2,
      tira,
      tiraMaster,
      lienzo,
      filaClara,
      filaOscura,
      lineaPaso,
      lineaBeat,
      lineaCompas,
      teclaNegra,
      interruptor;

  static const negro = Paleta(
    fondo: Color(0xff000000),
    panel: Color(0xff0c0809),
    boton: Color(0xff191113),
    borde: Color(0xff38262b),
    hondo: Color(0xff26181c),
    apagado: Color(0xff241b1e),
    apagado2: Color(0xff3d1d25),
    tira: Color(0xff140d0f),
    tiraMaster: Color(0xff45111d),
    lienzo: Color(0xff000000),
    filaClara: Color(0xff231a1d),
    filaOscura: Color(0xff140e10),
    lineaPaso: Color(0xff000000),
    lineaBeat: Color(0xff4a353a),
    lineaCompas: Color(0xff8a6b6e),
    teclaNegra: Color(0xff1f1518),
    interruptor: Color(0xff3d2a30),
  );
  static const granate = Paleta(
    fondo: Color(0xff160a0d),
    panel: Color(0xff27141a),
    boton: Color(0xff3a2128),
    borde: Color(0xff614048),
    hondo: Color(0xff0b0406),
    apagado: Color(0xff4b363b),
    apagado2: Color(0xff6b303c),
    tira: Color(0xff341d23),
    tiraMaster: Color(0xff5d1423),
    lienzo: Color(0xff1d090d),
    filaClara: Color(0xff4b262d),
    filaOscura: Color(0xff3a1b21),
    lineaPaso: Color(0xff2b1216),
    lineaBeat: Color(0xff7a4a51),
    lineaCompas: Color(0xffad8785),
    teclaNegra: Color(0xff1b0a0d),
    interruptor: Color(0xff4b262d),
  );
}

/// Los colores de la web.
abstract final class Tono {
  static Paleta paleta = Paleta.negro;
  static Color get fondo => paleta.fondo;
  static Color get panel => paleta.panel;
  static Color get boton => paleta.boton;
  static Color get borde => paleta.borde;
  static Color get hondo => paleta.hondo;
  static Color get apagado => paleta.apagado;
  static Color get apagado2 => paleta.apagado2;
  static Color get tira => paleta.tira;
  static Color get tiraMaster => paleta.tiraMaster;
  static Color get lienzo => paleta.lienzo;
  static Color get filaClara => paleta.filaClara;
  static Color get filaOscura => paleta.filaOscura;
  static Color get lineaPaso => paleta.lineaPaso;
  static Color get lineaBeat => paleta.lineaBeat;
  static Color get lineaCompas => paleta.lineaCompas;
  static Color get teclaNegra => paleta.teclaNegra;
  static Color get interruptor => paleta.interruptor;
  static const crema = Color(0xfff7ebe0), suave = Color(0xffc9b8b2);
  static const rojo = Color(0xffc42f49), nota = Color(0xffe8405c), dorado = Color(0xfff0b429), verde = Color(0xff4fc46a);
  static const sobreDorado = Color(0xff2b1216), pulgar = Color(0xffff8597);
}

ThemeData tema() {
  final lados = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: Tono.borde),
  );
  return ThemeData(
    fontFamily: 'Geist',
    colorScheme: ColorScheme.fromSeed(
      seedColor: Tono.rojo,
      brightness: Brightness.dark,
      primary: Tono.dorado,
      onPrimary: Tono.sobreDorado,
      surface: Tono.fondo,
      onSurface: Tono.crema,
    ),
    scaffoldBackgroundColor: Tono.fondo,
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: Tono.boton,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: lados,
      enabledBorder: lados,
      focusedBorder: lados.copyWith(borderSide: const BorderSide(color: Tono.dorado, width: 2)),
    ),
  );
}

import 'package:material_ui/material_ui.dart';

/// Los colores de la web, en su tema negro.
abstract final class Tono {
  static const fondo = Color(0xff000000), panel = Color(0xff0c0809), boton = Color(0xff191113);
  static const borde = Color(0xff38262b), hondo = Color(0xff26181c);
  static const apagado = Color(0xff241b1e), apagado2 = Color(0xff3d1d25);
  static const crema = Color(0xfff7ebe0), suave = Color(0xffc9b8b2);
  static const rojo = Color(0xffc42f49), nota = Color(0xffe8405c), dorado = Color(0xfff0b429), verde = Color(0xff4fc46a);
  static const sobreDorado = Color(0xff2b1216);
}

ThemeData tema() {
  final lados = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Tono.borde),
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
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Tono.crema,
      contentTextStyle: const TextStyle(fontFamily: 'Geist', color: Tono.fondo, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

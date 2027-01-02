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
    required this.texto,
    required this.suave,
    required this.fuerte,
    required this.nota,
    required this.acento,
    required this.cancion,
    required this.sobreAcento,
    required this.tinta,
    required this.pulgar,
    required this.barra,
    required this.teclaBlanca,
    required this.enTecla,
    required this.numero,
    required this.guia,
    required this.elegida,
    required this.espectro,
    required this.medidor,
    required this.patrones,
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
      interruptor,
      texto,
      suave,
      fuerte,
      nota,
      acento,
      cancion,
      sobreAcento,
      tinta,
      pulgar,
      barra,
      teclaBlanca,
      enTecla,
      numero,
      guia,
      elegida;

  /// Del más bajo al más fuerte
  final List<Color> espectro, medidor;

  /// Para distinguir los bloques de la canción
  final List<Color> patrones;

  static const _fuego = [
    Color(0xff6b2035),
    Color(0xff6b2035),
    Color(0xffa82b45),
    Color(0xffe8405d),
    Color(0xfff08a3c),
    Color(0xfff0b42a),
    Color(0xffffe9a8),
  ];
  static const _surtidos = [
    Color(0xfff0b429),
    Color(0xffe8405c),
    Color(0xff4fc46a),
    Color(0xff5aa9e6),
    Color(0xfff08a3c),
    Color(0xffb38cf0),
    Color(0xffff9fb0),
    Color(0xff3fc4b8),
  ];

  /// Violeta sobre azul casi negro. Lo claro es lila, nunca blanco
  static const violeta = Paleta(
    fondo: Color(0xff0b0720),
    panel: Color(0xff120c2e),
    boton: Color(0xff1c1340),
    borde: Color(0xff3a2770),
    hondo: Color(0xff070416),
    apagado: Color(0xff241849),
    apagado2: Color(0xff3a1f78),
    tira: Color(0xff160f38),
    tiraMaster: Color(0xff2f1865),
    lienzo: Color(0xff070416),
    filaClara: Color(0xff1d1443),
    filaOscura: Color(0xff130c30),
    lineaPaso: Color(0xff0b0720),
    lineaBeat: Color(0xff402b7a),
    lineaCompas: Color(0xff7a5fbe),
    teclaNegra: Color(0xff160d36),
    interruptor: Color(0xff25134d),
    texto: Color(0xffe2d5f8),
    suave: Color(0xffa99bcb),
    fuerte: Color(0xff6a2fc8),
    nota: Color(0xffd1b8ff),
    acento: Color(0xff9d71e8),
    cancion: Color(0xffd1b8ff),
    sobreAcento: Color(0xff0b0720),
    tinta: Color(0xff0b0720),
    pulgar: Color(0xff9d71e8),
    barra: Color(0xf5150e35),
    teclaBlanca: Color(0xffd8cbf0),
    enTecla: Color(0xff4c2099),
    numero: Color(0xff8674b3),
    guia: Color(0xfff2e9ff),
    elegida: Color(0xfff2e9ff),
    medidor: [Color(0xff6a2fc8), Color(0xff9d71e8), Color(0xfff2e9ff)],
    espectro: [Color(0xff25134d), Color(0xff3a1f78), Color(0xff52269f), Color(0xff6a2fc8), Color(0xff9d71e8), Color(0xffb795f4), Color(0xffd1b8ff)],
    patrones: [
      Color(0xff9d71e8),
      Color(0xffd1b8ff),
      Color(0xff7c8cf5),
      Color(0xffe39bea),
      Color(0xff6fb4f0),
      Color(0xffc26fd8),
      Color(0xffa3c9ff),
      Color(0xfff2b8d8),
    ],
  );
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
    texto: Color(0xfff7ebe0),
    suave: Color(0xffc9b8b2),
    fuerte: Color(0xffc42f49),
    nota: Color(0xffe8405c),
    acento: Color(0xfff0b429),
    cancion: Color(0xff4fc46a),
    sobreAcento: Color(0xff2b1216),
    tinta: Color(0xff1b0a0d),
    pulgar: Color(0xffff8597),
    barra: Color(0xf51b1517),
    teclaBlanca: Color(0xfff4efe4),
    enTecla: Color(0xff8e1b2e),
    numero: Color(0xff8a7478),
    guia: Color(0xfffff3cf),
    elegida: Color(0xffffffff),
    espectro: _fuego,
    medidor: [Color(0xff4fc46a), Color(0xfff0b429), Color(0xffe8405c)],
    patrones: _surtidos,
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
    texto: Color(0xfff7ebe0),
    suave: Color(0xffc9b8b2),
    fuerte: Color(0xffc42f49),
    nota: Color(0xffe8405c),
    acento: Color(0xfff0b429),
    cancion: Color(0xff4fc46a),
    sobreAcento: Color(0xff2b1216),
    tinta: Color(0xff1b0a0d),
    pulgar: Color(0xffff8597),
    barra: Color(0xf51b1517),
    teclaBlanca: Color(0xfff4efe4),
    enTecla: Color(0xff8e1b2e),
    numero: Color(0xff8a7478),
    guia: Color(0xfffff3cf),
    elegida: Color(0xffffffff),
    espectro: _fuego,
    medidor: [Color(0xff4fc46a), Color(0xfff0b429), Color(0xffe8405c)],
    patrones: _surtidos,
  );
}

enum Tema {
  violeta('Violeta', Paleta.violeta),
  negro('Negro', Paleta.negro),
  granate('Granate', Paleta.granate);

  const Tema(this.nombre, this.paleta);
  final String nombre;
  final Paleta paleta;
}

/// Los colores del tema elegido.
abstract final class Tono {
  static Paleta paleta = Paleta.violeta;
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
  static Color get texto => paleta.texto;
  static Color get suave => paleta.suave;
  static Color get fuerte => paleta.fuerte;
  static Color get nota => paleta.nota;
  static Color get acento => paleta.acento;
  static Color get cancion => paleta.cancion;
  static Color get sobreAcento => paleta.sobreAcento;
  static Color get tinta => paleta.tinta;
  static Color get pulgar => paleta.pulgar;
  static Color get barra => paleta.barra;
  static Color get teclaBlanca => paleta.teclaBlanca;
  static Color get enTecla => paleta.enTecla;
  static Color get numero => paleta.numero;
  static Color get guia => paleta.guia;
  static Color get elegida => paleta.elegida;
}

/// Los degradados de los instrumentos: la luz viene de arriba.
abstract final class Degradado {
  static LinearGradient _de(Color arriba, Color abajo) =>
      LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [arriba, abajo]);
  static Color _entre(Color a, Color b, double cuanto) => Color.lerp(a, b, cuanto)!;

  /// El botón con el nombre, en el rack y en el mixer
  static LinearGradient nombre(bool elegido) =>
      elegido ? _de(Tono.texto, _entre(Tono.texto, Tono.acento, .55)) : _de(_entre(Tono.tiraMaster, Tono.fuerte, .22), Tono.boton);

  /// Su tira del mixer
  static LinearGradient tira(bool master) =>
      master ? _de(_entre(Tono.tiraMaster, Tono.fuerte, .5), Tono.tiraMaster) : _de(_entre(Tono.tira, Tono.tiraMaster, .75), Tono.tira);

  /// Lo que toca: pasos, melodías y volumen
  static LinearGradient get nota => _de(Tono.nota, _entre(Tono.nota, Tono.fuerte, .6));

  /// Los pasos vacíos
  static LinearGradient paso(bool claro) {
    final c = claro ? Tono.apagado2 : Tono.apagado;
    return _de(_entre(c, Tono.fuerte, .18), _entre(c, Tono.fondo, .3));
  }
}

ThemeData tema() {
  final lados = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: Tono.borde),
  );
  return ThemeData(
    fontFamily: 'Geist',
    colorScheme: ColorScheme.fromSeed(
      seedColor: Tono.fuerte,
      brightness: Brightness.dark,
      primary: Tono.acento,
      onPrimary: Tono.sobreAcento,
      surface: Tono.fondo,
      onSurface: Tono.texto,
      onSurfaceVariant: Tono.suave,
      outline: Tono.suave,
      surfaceContainerHighest: Tono.interruptor,
    ),
    scaffoldBackgroundColor: Tono.fondo,
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: Tono.boton,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: lados,
      enabledBorder: lados,
      focusedBorder: lados.copyWith(borderSide: BorderSide(color: Tono.acento, width: 2)),
    ),
  );
}

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'estudio.dart';
import 'iconos.dart';
import 'tema.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, required this.lado});
  final double lado;

  @override
  Widget build(BuildContext context) => SvgPicture(
    SvgAssetLoader('recursos/logo.svg', colorMapper: Tono.paleta == Paleta.violeta ? const _LogoVioleta() : null),
    width: lado,
    height: lado,
    excludeFromSemantics: true,
  );
}

/// El logo es rojo: con el tema violeta cambia de color.
class _LogoVioleta extends ColorMapper {
  const _LogoVioleta();
  static const _por = {
    0xff7d1a2d: Color(0xff3a1f78),
    0xfff0b429: Color(0xffd1b8ff),
    0xffc42f49: Color(0xff6a2fc8),
    0xffe8566d: Color(0xff9d71e8),
    0xfff7ebe0: Color(0xffe2d5f8),
    0xff1b0a0d: Color(0xff0b0720),
  };

  @override
  Color substitute(String? id, String elemento, String atributo, Color color) => _por[color.toARGB32()] ?? color;
}

/// Un botón cuadrado, con icono o texto.
class Boton extends StatelessWidget {
  const Boton({
    super.key,
    required this.etiqueta,
    required this.alTocar,
    required this.child,
    this.color,
    this.ancho = 52,
    this.alto = 52,
    this.marcado,
    this.globo = true,
  });

  /// Sin globo cuando el texto del botón ya lo dice todo
  final bool globo;

  /// Si se enciende y se apaga, cómo está
  final bool? marcado;
  final String etiqueta;
  final VoidCallback? alTocar;
  final Widget child;
  final Color? color;
  final double ancho, alto;

  @override
  Widget build(BuildContext context) => Semantics(
    // Que no se junte con el texto de al lado
    container: true,
    child: TooltipVisibility(
      visible: globo,
      child: Tooltip(
        message: etiqueta,
        child: Semantics(
          button: true,
          enabled: alTocar != null,
          toggled: marcado,
          // El globo ya lo dice en voz alta; sin él, se dice acá
          label: globo ? null : etiqueta,
          onTap: globo ? null : alTocar,
          excludeSemantics: !globo,
          child: Opacity(
            opacity: alTocar == null ? .4 : 1,
            child: Material(
              color: color ?? Tono.boton,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: marcado == true ? Tono.acento : color ?? Tono.borde),
              ),
              child: InkWell(
                onTap: alTocar,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: ancho,
                  height: alto,
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Un renglón que se toca entero: icono a la izquierda, texto, y un detalle a la derecha.
class Renglon extends StatelessWidget {
  const Renglon({super.key, required this.texto, required this.alTocar, this.icono, this.detalle, this.marcado = false});
  final String texto;
  final String? detalle;
  final Icono? icono;
  final bool marcado;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: marcado,
    child: Material(
      color: Tono.boton,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: marcado ? Tono.acento : Tono.borde),
      ),
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                if (icono != null) ...[Dibujo(icono!), const SizedBox(width: 14)],
                Expanded(
                  child: Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                if (detalle != null) ...[const SizedBox(width: 10), Text(detalle!, style: TextStyle(fontSize: 13, color: Tono.suave))],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Una lista para elegir una cosa.
class Desplegable<T> extends StatelessWidget {
  const Desplegable({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.opciones,
    required this.alElegir,
    this.alto = 52,
    this.dibujo,
  });

  /// Lo que va al lado del nombre de cada opción
  final Widget Function(T)? dibujo;
  final double alto;
  final String etiqueta;
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) => Semantics(
    label: etiqueta,
    child: Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Tono.boton,
        border: Border.all(color: Tono.borde),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: valor,
          isExpanded: true,
          dropdownColor: Tono.boton,
          style: TextStyle(fontFamily: 'Geist', color: Tono.texto, fontSize: 16),
          items: [
            for (final MapEntry(key: k, value: n) in opciones.entries)
              DropdownMenuItem(
                value: k,
                child: Row(
                  spacing: 12,
                  children: [
                    ?dibujo?.call(k),
                    Expanded(child: Text(n, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
          ],
          onChanged: (v) => alElegir(v as T),
        ),
      ),
    ),
  );
}

/// Un recuadro con título
class Seccion extends StatelessWidget {
  const Seccion({super.key, this.titulo, required this.children});
  final String? titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Tono.panel,
      border: Border.all(color: Tono.hondo),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titulo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              header: true,
              child: Text(titulo!, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600, letterSpacing: -.6)),
            ),
          ),
        ...children,
      ],
    ),
  );
}

/// Una pantalla que se desliza, con el ancho justo para leer y lugar abajo para la barra flotante.
class Pagina extends StatelessWidget {
  const Pagina({super.key, required this.children, this.ancho = 760});
  final double ancho;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: ancho),
      child: ListView(padding: EdgeInsets.fromLTRB(10, 10, 10, MediaQuery.paddingOf(context).bottom + 96), children: children),
    ),
  );
}

/// El beat que suena, cuántos hay y el tiempo.
class Cuenta extends StatelessWidget {
  const Cuenta(this.e, {super.key, this.quieta});
  final Estudio e;

  /// Dónde está la barra de tiempo cuando no suena
  final int Function()? quieta;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: e.pulso,
    builder: (_, _) {
      final p = e.pulso.posicion, seg = (p < 0 ? quieta?.call() ?? 0 : p) * 15 ~/ (e.proyecto['bpm'] as num);
      final numeros = TextStyle(
        color: e.metronomo ? Tono.acento : Tono.texto,
        fontWeight: FontWeight.w600,
        fontSize: 16,
        height: 1.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(child: Text('${p < 0 ? 0 : p ~/ 4 + 1}/${(e.total + 3) ~/ 4}', style: numeros)),
          Text(
            '${seg ~/ 60}:${(seg % 60).toString().padLeft(2, '0')}',
            style: numeros.copyWith(color: Tono.suave, fontSize: 12, fontWeight: FontWeight.w400),
          ),
        ],
      );
    },
  );
}

/// Algo que se abre y se cierra.
class Plegable extends StatelessWidget {
  const Plegable({super.key, required this.titulo, required this.children});
  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: ExpansionTile(
      title: Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      childrenPadding: const EdgeInsets.symmetric(vertical: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      iconColor: Tono.acento,
      textColor: Tono.texto,
      children: children,
    ),
  );
}

/// Unas pocas opciones a la vista, para elegir una.
class Eleccion<T extends Object> extends StatelessWidget {
  const Eleccion({super.key, required this.titulo, required this.valor, required this.opciones, required this.alElegir, this.fondo});
  final String titulo;
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T>? alElegir;

  /// El color de las que no están elegidas
  final Color? fondo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(titulo, style: TextStyle(color: Tono.suave, fontSize: 14)),
        Row(
          spacing: 6,
          children: [
            for (final MapEntry(key: k, value: n) in opciones.entries)
              Expanded(
                child: Boton(
                  etiqueta: '$titulo: $n',
                  globo: false,
                  ancho: double.infinity,
                  marcado: k == valor,
                  color: k == valor ? Tono.fuerte : fondo,
                  alTocar: alElegir == null ? null : () => alElegir!(k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

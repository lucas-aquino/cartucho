import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'iconos.dart';
import 'tema.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, required this.lado});
  final double lado;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('recursos/logo.svg', width: lado, height: lado, excludeFromSemantics: true);
}

/// Un botón cuadrado, con icono o texto.
class Boton extends StatelessWidget {
  const Boton({super.key, required this.etiqueta, required this.alTocar, required this.child, this.color = Tono.boton, this.ancho = 52});
  final String etiqueta;
  final VoidCallback? alTocar;
  final Widget child;
  final Color color;
  final double ancho;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: etiqueta,
    child: Semantics(
      button: true,
      enabled: alTocar != null,
      child: Opacity(
        opacity: alTocar == null ? .4 : 1,
        child: Material(
          color: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: color == Tono.boton ? Tono.borde : color),
          ),
          child: InkWell(
            onTap: alTocar,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: ancho,
              height: 52,
              child: Center(child: child),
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
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: marcado,
    child: Material(
      color: Tono.boton,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: marcado ? Tono.dorado : Tono.borde),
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
                if (detalle != null) ...[const SizedBox(width: 10), Text(detalle!, style: const TextStyle(fontSize: 13, color: Tono.suave))],
              ],
            ),
          ),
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
  const Pagina({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: ListView(padding: EdgeInsets.fromLTRB(10, 10, 10, MediaQuery.paddingOf(context).bottom + 96), children: children),
    ),
  );
}

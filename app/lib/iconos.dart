import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Los iconos de la web, dibujados con líneas en un cuadro de 24.
enum Icono {
  inicio('<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1z"/>'),
  rack(
    '<rect x="3" y="4" width="5" height="4.5" rx="1"/><rect x="3" y="15.5" width="5" height="4.5" rx="1"/>'
    '<path d="M12 6.2h.01M16 6.2h.01M20 6.2h.01M12 17.8h.01M16 17.8h.01M20 17.8h.01M12 12h.01M16 12h.01M20 12h.01M5.5 12h.01" stroke-width="3"/>',
  ),
  exportar('<path d="M12 15V3.5M7.5 8L12 3.5 16.5 8M4 14v5a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-5"/>'),
  ajustes('<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="2.6"/><circle cx="8" cy="17" r="2.6"/>'),
  nuevo('<path d="M13 3H6a1 1 0 0 0-1 1v16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9zM13 3v6h6M12 12v6M9 15h6"/>'),
  cargar('<path d="M3 7a1 1 0 0 1 1-1h5l2 2h8a1 1 0 0 1 1 1v2M3 7v11a1 1 0 0 0 1 1h14l3-8H7l-3 8"/>'),
  guardar('<path d="M5 3h11l4 4v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM8 3v5h7V3M8 21v-7h8v7"/>'),
  borrar('<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5"/>'),
  deshacer('<path d="M9 5L5 9l4 4M5 9h9.5a5 5 0 0 1 0 10H9"/>'),
  rehacer('<path d="M15 5l4 4-4 4M19 9H9.5a5 5 0 0 0 0 10H15"/>'),
  tocar('<path fill="#fff" d="M7 5l12 7-12 7z"/>'),
  parar('<path fill="#fff" d="M7 7h10v10H7z"/>');

  const Icono(this.dibujo);
  final String dibujo;
}

class Dibujo extends StatelessWidget {
  const Dibujo(this.icono, {super.key, this.color = Tono.crema, this.lado = 24});
  final Icono icono;
  final Color color;
  final double lado;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8" '
    'stroke-linecap="round" stroke-linejoin="round">${icono.dibujo}</svg>',
    width: lado,
    height: lado,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

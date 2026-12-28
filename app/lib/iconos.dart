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
  piano('<rect x="3" y="4" width="18" height="16" rx="1.5"/><path d="M9 13v7M15 13v7M7.5 4v9h3V4M13.5 4v9h3V4"/>'),
  cancion(
    '<rect x="3" y="4" width="9" height="4" rx="1"/><rect x="9" y="10" width="12" height="4" rx="1"/><rect x="5" y="16" width="8" height="4" rx="1"/>',
  ),
  exportar('<path d="M12 15V3.5M7.5 8L12 3.5 16.5 8M4 14v5a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-5"/>'),
  ajustes('<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="2.6"/><circle cx="8" cy="17" r="2.6"/>'),
  nuevo('<path d="M13 3H6a1 1 0 0 0-1 1v16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9zM13 3v6h6M12 12v6M9 15h6"/>'),
  cargar('<path d="M3 7a1 1 0 0 1 1-1h5l2 2h8a1 1 0 0 1 1 1v2M3 7v11a1 1 0 0 0 1 1h14l3-8H7l-3 8"/>'),
  guardar('<path d="M5 3h11l4 4v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM8 3v5h7V3M8 21v-7h8v7"/>'),
  borrar('<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5"/>'),
  deshacer('<path d="M9 5L5 9l4 4M5 9h9.5a5 5 0 0 1 0 10H9"/>'),
  rehacer('<path d="M15 5l4 4-4 4M19 9H9.5a5 5 0 0 0 0 10H15"/>'),
  lapiz('<path d="M4 20l1-4.5L16 4.5l3.5 3.5L8.5 19zM14 6.5l3.5 3.5"/>'),
  mas('<path d="M12 5v14M5 12h14"/>'),
  copiar('<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M4 16V6a2 2 0 0 1 2-2h10"/>'),
  pegar(
    '<path d="M9 5H7a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-2"/><rect x="9" y="3" width="6" height="4" rx="1"/>'
    '<path d="M12 10v7M9 14l3 3 3-3"/>',
  ),
  azar(
    '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8.5 8.5h.01M15.5 8.5h.01M12 12h.01M8.5 15.5h.01M15.5 15.5h.01" stroke-width="2.6"/>',
  ),
  repetir('<path d="M17 3l3.5 3.5L17 10M3.5 11.5v-1a4 4 0 0 1 4-4h13M7 21l-3.5-3.5L7 14M20.5 12.5v1a4 4 0 0 1-4 4h-13"/>'),
  vaciar(
    '<path d="M8.5 20L3.7 15.2a1.5 1.5 0 0 1 0-2.1l9.4-9.4a1.5 1.5 0 0 1 2.1 0l5.1 5.1a1.5 1.5 0 0 1 0 2.1L11.2 20zM21 20H8.5M8.6 8.2l7.2 7.2"/>',
  ),
  probar('<path d="M11 5L6.5 9H3v6h3.5L11 19zM15 9a4.2 4.2 0 0 1 0 6M18 6a8.5 8.5 0 0 1 0 12"/>'),
  duplicar('<rect x="8" y="8" width="13" height="13" rx="2"/><path d="M4 16V6a2 2 0 0 1 2-2h10M14.5 11.5v6M11.5 14.5h6"/>'),
  mano(
    '<path d="M18 11v-1a2 2 0 0 0-4 0M14 10V9a2 2 0 0 0-4 0v1M10 9.5V4a2 2 0 0 0-4 0v10M18 11a2 2 0 1 1 4 0v3a8 8 0 0 1-8 8h-2'
    'c-2.8 0-4.5-.86-6-2.34l-3.6-3.6a2 2 0 0 1 2.83-2.82L7 15"/>',
  ),
  elegir('<rect x="4" y="4" width="16" height="16" rx="1" stroke-dasharray="3.2 2.6"/>'),
  todas('<rect x="4" y="4" width="16" height="16" rx="1" stroke-dasharray="3.2 2.6"/><path d="M8 12l3 3 5-6"/>'),
  cortar('<circle cx="6" cy="18" r="2.6"/><circle cx="18" cy="18" r="2.6"/><path d="M7.5 15.8L17 4M16.5 15.8L7 4"/>'),
  dividir('<path d="M12 3v18M8 8H3v8h5M16 8h5v8h-5"/>'),
  izquierda('<path d="M19 12H5M11 6l-6 6 6 6"/>'),
  derecha('<path d="M5 12h14M13 6l6 6-6 6"/>'),
  subir('<path d="M12 19V5M6 11l6-6 6 6"/>'),
  bajar('<path d="M12 5v14M6 13l6 6 6-6"/>'),
  masTrack('<path d="M4 6h16M4 12h16M4 18h6M17 15v6M14 18h6"/>'),
  menosTrack('<path d="M4 6h16M4 12h16M4 18h6M14.5 15.5l5 5M19.5 15.5l-5 5"/>'),
  verTodo('<path d="M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5"/>'),
  auriculares('<path d="M4 14v-2a8 8 0 0 1 16 0v2M4 14h3v6H5a1 1 0 0 1-1-1zM20 14h-3v6h2a1 1 0 0 0 1-1z"/>'),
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

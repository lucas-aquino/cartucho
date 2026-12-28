import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'estudio.dart';
import 'motor.dart';
import 'notas.dart';

enum Herramienta { lapiz, mano, varias }

/// Qué hace el dedo desde que toca hasta que suelta
enum Que { regla, tecla, fuerza, espera, recuadro, nueva, mover, estirar }

class Acto {
  Acto(this.que, this.inicio, this.q, this.antes);
  Que que;

  /// Dónde tocó, en la pantalla y en la grilla
  final Offset inicio;
  final Lugar q;

  /// Lo que estaba elegido, por si se cancela
  final Set<int> antes;
  Set<int> claves = {};
  Nota? nota;
  int tecla = -1, pasos = 0, tonos = 0, largo0 = 1;
  int? largo, subio;

  /// gesto: el motor lo está siguiendo. al costado: tocó cerca de la nota, no encima
  bool gesto = false, movido = false, fijo = false, creada = false, costado = false;
  Rect? recuadro;
}

/// Un punto de la grilla: paso, tono, y su posición en píxeles sin contar el desplazamiento
typedef Lugar = ({int paso, int tono, double x, double y});

/// La grilla de notas: qué se ve, qué está elegido y qué hacen los dedos. No dibuja ni sabe de botones.
class Rollo extends ChangeNotifier {
  Rollo(this.e);
  final Estudio e;

  /// Alto de la regla y ancho del teclado
  static const regla = 38.0, teclas = 46.0, bajo = 24, alto = 107;

  Size medida = Size.zero;

  /// Ancho de un paso, alto de un tono y desplazamiento
  double pasoAncho = 40, fila = 30, x = 0, y = 0;
  Herramienta herramienta = Herramienta.lapiz;
  Set<int> elegidas = {};

  /// Dónde está la barra de tiempo
  int barra = 0;
  Acto? acto;

  /// El último largo dibujado: el lápiz lo repite
  int _ultimo = 1;

  /// La nota que se crea o se alarga: muestra líneas donde empieza y termina
  int? guia;
  Timer? _borrarGuia;
  bool _dedo = false, _centrar = false;

  static int clave(Nota n) => n.paso * 128 + n.tono;
  static List<List<int>> _pares(Iterable<int> claves) => [
    for (final k in claves) [k ~/ 128, k % 128],
  ];
  static Set<int> _claves(List<dynamic> pares) => {for (final p in pares) (p[0] as int) * 128 + (p[1] as int)};

  Json get patron => e.patrones[e.patron];
  int get largo => patron['len'];

  /// Las cajitas a la vista: las del patrón y 16 apagadas
  int get cuantos => min(1024, largo + 16);
  List<int> get _lugar => [e.patron, e.canal];

  List<Nota> get notas {
    // Mientras se arrastra, las notas pueden ocupar la zona apagada
    final fin = acto == null ? largo : cuantos;
    return [
      for (final n in notasDe(patron, e.canal))
        if (n.paso < fin) (paso: n.paso, tono: n.tono, fuerza: n.fuerza, largo: min(n.largo, fin - n.paso), eco: false),
    ];
  }

  List<Nota> get tomadas => [
    for (final n in notas)
      if (elegidas.contains(clave(n))) n,
  ];

  /// Mientras suena, la barra acompaña; al parar vuelve a donde estaba
  int get cabeza => e.sonando && e.pulso.paso >= 0 && acto?.que != Que.regla ? e.pulso.paso : barra;

  double get altoFuerza => medida.height > 280 ? 52 : 0;
  Size get area => Size(max(1, medida.width - teclas), max(1, medida.height - regla - altoFuerza));

  // ---------- Entrar, salir y la vista ----------

  void abrir() {
    e.enPiano = true;
    elegidas = {};
    barra = 0;
    _centrar = true;
  }

  void cerrar() {
    cancelar();
    guiar(null);
    elegidas = {};
    e.enPiano = false;
  }

  /// La pantalla avisa cuánto lugar hay
  void medir(Size t) {
    medida = t;
    if (_centrar) {
      _centrar = false;
      centrar();
    }
    ajustar();
  }

  void centrar() {
    final t = notas.map((n) => n.tono), medio = t.isEmpty ? (e.proyecto['ch'][e.canal]['base'] as num) : (t.reduce(max) + t.reduce(min)) / 2;
    ajustar();
    y = (alto - medio + .5) * fila - area.height / 2;
    x = 0;
    ajustar();
  }

  double get maxX => max(0, cuantos * pasoAncho - area.width);
  double get maxY => max(0, (alto - bajo + 1) * fila - area.height);

  void ajustar() {
    final a = area, entero = a.width / cuantos;
    pasoAncho = pasoAncho.clamp(max(8, entero), max(140, entero));
    fila = fila.clamp(max(8, a.height / (alto - bajo + 1)), 60);
    x = x.clamp(0, maxX);
    y = y.clamp(0, maxY);
  }

  void deslizar(double nx, double ny) {
    x = nx;
    y = ny;
    ajustar();
    notifyListeners();
  }

  /// Zoom dejando quieto el punto [p]
  void acercar(Offset p, double aLoAncho, double aLoAlto) {
    final u = (x + p.dx - teclas) / pasoAncho, v = (y + p.dy - regla) / fila;
    pasoAncho *= aLoAncho;
    fila *= aLoAlto;
    ajustar();
    deslizar(u * pasoAncho - p.dx + teclas, v * fila - p.dy + regla);
  }

  void verTodo() {
    final t = notas.map((n) => n.tono), a = area;
    pasoAncho = a.width / max(16, largo);
    if (t.isNotEmpty) {
      final arriba = t.reduce(max) + 2, abajo = t.reduce(min) - 2;
      fila = (a.height / (arriba - abajo + 1)).clamp(14, 36);
      ajustar();
      y = (alto - (arriba + abajo) / 2 + .5) * fila - a.height / 2;
    }
    deslizar(0, y);
  }

  // Dos dedos: separarlos a lo ancho cambia el ancho; a lo alto, el alto
  ({double dx, double dy, double mx, double my, double ancho, double fila, double x, double y})? _pellizco;

  static ({double dx, double dy, double mx, double my}) _entre(Offset a, Offset b) =>
      (dx: (a.dx - b.dx).abs(), dy: (a.dy - b.dy).abs(), mx: (a.dx + b.dx) / 2 - teclas, my: (a.dy + b.dy) / 2 - regla);

  void empezarPellizco(Offset a, Offset b) {
    cancelar();
    final d = _entre(a, b);
    _pellizco = (dx: d.dx, dy: d.dy, mx: d.mx, my: d.my, ancho: pasoAncho, fila: fila, x: x, y: y);
  }

  void pellizcar(Offset a, Offset b) {
    final z = _pellizco;
    if (z == null) return;
    final d = _entre(a, b);
    pasoAncho = z.dx > 44 ? z.ancho * max(.1, d.dx / z.dx) : z.ancho;
    fila = z.dy > 44 ? z.fila * max(.1, d.dy / z.dy) : z.fila;
    ajustar();
    deslizar((z.x + z.mx) / z.ancho * pasoAncho - d.mx, (z.y + z.my) / z.fila * fila - d.my);
  }

  // ---------- Tocar y arrastrar ----------

  void guiar(int? k) {
    _borrarGuia?.cancel();
    guia = k;
  }

  Lugar _en(Offset p) {
    final px = p.dx - teclas + x, py = p.dy - regla + y;
    return (paso: (px / pasoAncho).floor().clamp(0, cuantos - 1), tono: (alto - (py / fila).floor()).clamp(bajo, alto), x: px, y: py);
  }

  /// La nota bajo el dedo. La zona que responde es más grande que la nota: un poco arriba, abajo y a los lados
  ({Nota nota, bool costado})? _cerca(Lugar q) {
    final k = _dedo ? 1.0 : .35, varias = herramienta == Herramienta.varias;
    final margen = min(max(0, (48 - fila) / 2), fila * .45) * k, derecha = varias ? 0 : 24 * k, izquierda = varias ? 0 : 14 * k;
    ({Nota nota, bool costado})? mejor;
    var menos = double.infinity;
    for (final n in notas) {
      final x0 = n.paso * pasoAncho, x1 = (n.paso + n.largo) * pasoAncho, y0 = (alto - n.tono) * fila;
      final l = x0 - q.x, r = q.x - x1, dy = max(0, max(y0 - q.y, q.y - y0 - fila));
      if (l > izquierda || r > derecha || dy > margen) continue;
      final dx = max(0, max(l, r));
      if (dx + dy < menos) {
        menos = (dx + dy).toDouble();
        mejor = (nota: n, costado: dx > 0);
      }
    }
    return mejor;
  }

  /// Pasos o tonos recorridos: hay que mover el dedo a propósito para que cuente
  int _recorrido(double d, double unidad, {bool libre = false}) => !libre && d.abs() < max(unidad * .5, _dedo ? 14 : 0) ? 0 : (d / unidad).round();

  /// Al editar se escucha la nota, salvo que la música esté sonando
  void _oir(int tono, [double fuerza = 1]) {
    if (!e.sonando) e.sonar(tono, fuerza: fuerza);
  }

  /// Una orden del arrastre. Si algo más lo dio por terminado, se suelta
  Json? _gesto(String orden, Json datos) {
    final r = e.editar(orden, datos);
    if (r['error'] == null) return r;
    acto = null;
    return null;
  }

  void apoyar(Offset p, {required bool dedo}) {
    _dedo = dedo;
    guiar(null);
    final q = _en(p), a = acto = Acto(Que.recuadro, p, q, {...elegidas});
    if (p.dy < regla || dedo && p.dy < regla + 14 && (q.x - cabeza * pasoAncho).abs() < 24) {
      a.que = Que.regla;
      return arrastrar(p);
    }
    final enFuerza = altoFuerza > 0 && p.dy >= regla + area.height;
    if (p.dx < teclas && !enFuerza) {
      a.que = Que.tecla;
      a.tecla = q.tono;
      // Las teclas suenan siempre
      e.sonar(q.tono);
      return notifyListeners();
    }
    a.gesto = true;
    if (_gesto('empezar_gesto', {'lugar': _lugar}) == null) return;
    if (enFuerza) {
      a.que = Que.fuerza;
      return arrastrar(p);
    }
    final c = _cerca(q);
    if (c != null) {
      final n = c.nota, k = clave(n), ancho = n.largo * pasoAncho, falta = (n.paso + n.largo) * pasoAncho - q.x;
      a.nota = n;
      a.costado = c.costado;
      if (herramienta == Herramienta.mano && !elegidas.contains(k)) elegidas = {k};
      a.claves = elegidas.contains(k) ? {for (final n in tomadas) clave(n)} : {k};
      a.que = herramienta != Herramienta.varias && falta < min(26, ancho * .42) ? Que.estirar : Que.mover;
      if (a.que == Que.estirar) guiar(k);
      if (!c.costado) _oir(n.tono, n.fuerza);
    } else if (herramienta == Herramienta.lapiz) {
      _crear();
    } else if (herramienta == Herramienta.mano) {
      // Un toque crea; arrastrar abre el recuadro
      a.que = Que.espera;
    }
    notifyListeners();
  }

  /// La manito crea notas de 4 pasos y las deja elegidas; el lápiz repite el último largo
  void _crear() {
    final a = acto!, lapiz = herramienta == Herramienta.lapiz;
    a.costado = false;
    a.nota = null;
    a.largo0 = lapiz ? _ultimo : 4;
    if (!_formar(a.q.tono, fijar: !lapiz)) return;
    a.creada = true;
    elegidas = {};
    if (lapiz) {
      a.que = Que.nueva;
    } else {
      a.que = Que.mover;
      a.pasos = a.tonos = 0;
      elegidas = {clave(a.nota!)};
      a.claves = {...elegidas};
    }
    _oir(a.nota!.tono);
  }

  /// Pone la nota que se está creando. [fijar]: desde ahí se mueve como cualquier otra
  bool _formar(int tono, {bool fijar = false}) {
    final a = acto!;
    final r = _gesto('gesto_crear', {
      'paso': a.nota?.paso ?? a.q.paso,
      'fila': tono,
      'largo': a.largo ?? a.largo0,
      'patron': 0,
      'estirando': a.largo != null,
      'fijar': fijar,
    });
    if (r == null) return false;
    final f = r['ficha'];
    a.nota = (paso: f['paso'], tono: f['fila'], fuerza: 1, largo: f['largo'], eco: false);
    guiar(clave(a.nota!));
    return true;
  }

  void arrastrar(Offset p) {
    final a = acto;
    if (a == null) return;
    final lejos = (p - a.inicio).distance, q = _en(p);
    if (a.que == Que.espera) {
      if (lejos < (_dedo ? 12 : 5)) return;
      a.que = Que.recuadro;
      elegidas = {};
    }
    if (lejos > (_dedo ? 10 : 4)) a.movido = true;
    switch (a.que) {
      case Que.regla:
        final s = (q.x / pasoAncho).round().clamp(0, cuantos - 1);
        if (s != barra || !a.fijo) {
          a.fijo = true;
          barra = s;
          e.saltar(s);
        }
      case Que.tecla:
        if (q.tono == a.tecla) return;
        a.tecla = q.tono;
        e.sonar(q.tono);
      case Que.fuerza:
        _fuerza(p, q);
      case Que.recuadro when a.movido:
        final r = a.recuadro = Rect.fromPoints(Offset(a.q.x, a.q.y), Offset(q.x, q.y));
        elegidas = {
          for (final n in notas)
            if (n.paso * pasoAncho < r.right &&
                (n.paso + n.largo) * pasoAncho > r.left &&
                (alto - n.tono) * fila < r.bottom &&
                (alto - n.tono + 1) * fila > r.top)
              clave(n),
        };
      case Que.estirar when a.movido:
        final d = _recorrido(q.x - a.q.x, pasoAncho, libre: a.fijo), n = a.nota!;
        if (d == a.pasos) return;
        a.fijo = true;
        a.pasos = d;
        if (_gesto('gesto_estirar', {'claves': _pares(a.claves), 'cuanto': d}) != null) {
          _ultimo = (n.largo + d).clamp(1, cuantos - n.paso);
        }
      case Que.nueva when a.movido:
        final n = a.nota!, tono = (a.q.tono - _recorrido(q.y - a.q.y, fila)).clamp(bajo, alto);
        if (a.largo != null || _recorrido(q.x - a.q.x, pasoAncho) != 0) a.largo = max(1, q.paso - n.paso + 1);
        if (tono == n.tono && a.largo == n.largo || !_formar(tono)) break;
        if (a.largo != null) _ultimo = a.nota!.largo;
        if (tono != n.tono) _oir(tono);
      case Que.mover when a.movido:
        final pasos = _recorrido(q.x - a.q.x, pasoAncho, libre: a.fijo), tonos = -_recorrido(q.y - a.q.y, fila);
        if (pasos != 0) a.fijo = true;
        if (pasos == a.pasos && tonos == a.tonos) return;
        final r = _gesto('gesto_mover', {'claves': _pares(a.claves), 'pasos': pasos, 'filas': tonos});
        if (r == null) break;
        final int subio = r['movido'][1];
        if (subio != (a.subio ?? 0) || pasos != a.pasos) _oir(a.nota!.tono + subio);
        a
          ..pasos = pasos
          ..tonos = tonos
          ..subio = subio;
        final k = _claves(r['claves']);
        if (elegidas.isNotEmpty || herramienta == Herramienta.varias) elegidas = k;
        if (a.creada) guiar(k.first);
      default:
        return;
    }
    notifyListeners();
  }

  /// La intensidad de las notas que empiezan cerca del dedo; si hay elegidas ahí, solo de ellas
  void _fuerza(Offset p, Lugar q) {
    double lejos(int s) => ((s + .5) * pasoAncho - q.x).abs();
    final n = notas;
    if (n.isEmpty) return;
    final s = n.map((n) => n.paso).reduce((a, b) => lejos(b) < lejos(a) ? b : a);
    if (lejos(s) > max(pasoAncho * .5, _dedo ? 30 : 0)) return;
    final ahi = [
      for (final n in n)
        if (n.paso == s) clave(n),
    ];
    final mias = ahi.where(elegidas.contains);
    final v = (1 - (p.dy - regla - area.height - 6) / (altoFuerza - 6)).clamp(.05, 1.0);
    _gesto('gesto_fuerza', {'claves': _pares(mias.isEmpty ? ahi : mias), 'valor': v});
  }

  void soltar() {
    if (acto == null) return;
    // Un toque al costado de una nota vale el lugar exacto
    if (acto!.que == Que.espera || acto!.costado && !acto!.movido) _crear();
    final a = acto;
    if (a == null) return notifyListeners();
    final borrar = <int>[];
    if (!a.movido && !a.creada && (a.que == Que.mover || a.que == Que.estirar) && herramienta != Herramienta.mano) {
      final k = clave(a.nota!);
      if (herramienta == Herramienta.lapiz) {
        borrar.add(k);
        elegidas.remove(k);
      } else if (!elegidas.remove(k)) {
        elegidas.add(k);
      }
    }
    if (!a.movido && a.que == Que.recuadro) elegidas = {};
    acto = null;
    if (a.gesto) {
      _crecio(e.editar('terminar_gesto', {'borrar': _pares(borrar), 'estirada': a.que == Que.estirar && a.movido || a.largo != null}));
    }
    if (guia != null) {
      _borrarGuia = Timer(const Duration(milliseconds: 900), () {
        guia = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void cancelar() {
    final a = acto;
    if (a == null) return;
    guiar(null);
    acto = null;
    if (a.gesto) e.editar('cancelar_gesto');
    elegidas = a.antes;
    notifyListeners();
  }

  void _crecio(Json r) {
    if (r['largo'] != null) e.decir('Patrón de ${r['largo']} pasos');
  }

  // ---------- Botones ----------

  void elegirHerramienta(Herramienta h) {
    herramienta = h;
    if (h == Herramienta.lapiz) elegidas = {};
    notifyListeners();
  }

  void todas() {
    if (herramienta == Herramienta.lapiz) herramienta = Herramienta.varias;
    final n = notas;
    elegidas = tomadas.length == n.length ? {} : {for (final x in n) clave(x)};
    notifyListeners();
  }

  void soltarTodas() {
    elegidas = {};
    notifyListeners();
  }

  Json _alLugar(String orden, [Json datos = const {}]) => e.editar(orden, {
    'lugar': _lugar,
    'claves': _pares([for (final n in tomadas) clave(n)]),
    ...datos,
  });

  void cortar() {
    final r = _alLugar('cortar');
    if (r['error'] != null) return;
    barra = r['barra'];
    soltarTodas();
  }

  void copiar() {
    final r = _alLugar('copiar');
    if (r['error'] != null) return;
    barra = r['barra'];
    e.decir('Copiado');
    notifyListeners();
  }

  void pegar() {
    final r = e.editar('pegar', {'lugar': _lugar, 'en': barra});
    if (r['error'] != null) return;
    _crecio(r);
    elegidas = _claves(r['claves']);
    if (herramienta == Herramienta.lapiz) herramienta = Herramienta.varias;
    if (r['no_entro_todo'] == true) e.decir('No entró todo');
    if (r['ficha'] != null) _oir(r['ficha']['fila']);
    barra = r['barra'] ?? barra;
    notifyListeners();
  }

  void borrar() {
    if (tomadas.isEmpty) return;
    _alLugar('borrar');
    soltarTodas();
  }

  /// En dos, en la barra de tiempo: las elegidas o todas las que la barra atraviesa
  void dividir() {
    final r = _alLugar('dividir', {'en': cabeza});
    if (r['error'] != null) return e.decir('No hay notas bajo la barra');
    if (elegidas.isNotEmpty) elegidas = _claves(r['claves']);
    notifyListeners();
  }

  /// Mueve las elegidas o, si no hay, todas
  void mover(int pasos, int tonos) {
    final g = tomadas.isEmpty ? notas : tomadas;
    if (g.isEmpty) return;
    final r = _alLugar('mover', {'pasos': pasos, 'filas': tonos});
    if (r['claves'] == null) return;
    if (elegidas.isNotEmpty) elegidas = _claves(r['claves']);
    _oir(g.first.tono + (r['movido'][1] as int));
    _crecio(r);
    notifyListeners();
  }

  /// Otro instrumento u otro patrón
  void cambiar(VoidCallback f) {
    cancelar();
    guiar(null);
    elegidas = {};
    f();
    barra = min(barra, cuantos - 1);
    centrar();
    notifyListeners();
  }

  void viajar(VoidCallback f) {
    cancelar();
    f();
    barra = min(barra, cuantos - 1);
    ajustar();
    notifyListeners();
  }

  @override
  void dispose() {
    _borrarGuia?.cancel();
    super.dispose();
  }
}

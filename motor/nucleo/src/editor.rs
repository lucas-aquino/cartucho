//! Todo lo que cambia un proyecto pasa por aquí: un front manda una [`Orden`] y recibe una
//! [`Respuesta`] con lo que cambió. Las reglas viven en este archivo, así todos los fronts se
//! comportan igual.
//!
//! Las órdenes con `vivo` son para mientras se mueve una perilla: cambian el proyecto sin anotarlo
//! en el historial. [`Orden::Confirmar`] lo anota al soltar.

use crate::curva::{Curva, Envolvente};
use crate::demos;
use crate::proyecto::{
    nombre_de_patron, Arpegio, Bloque, Canal, Destino, Lfo, Modulacion, Nota, Onda, Oscilador, Patron, Proyecto, Tipo, BANDAS,
};
use crate::proyecto::{Bandas, HZ_BANDA, MAX_DB, MAX_TONO, MAX_VOCES, Q_BANDA};
use crate::proyecto::{MAX_BEATS, MAX_CANALES, MAX_PASOS, MAX_PATRONES, MAX_TRACKS, NOTA_MAX, NOTA_MIN};
use crate::secuenciador::{canal_suena, es_melodia, largo, track_suena, vuelta, Que};
use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};
use std::sync::Arc;

const HISTORIAL: usize = 100;
/// Pasos apagados después del final de un patrón: poner una nota ahí lo alarga
const MARGEN: usize = 16;

/// Dónde se edita: las notas de `(patrón, canal)`, o la canción
pub type Lugar = Option<(usize, usize)>;
/// Una nota o un bloque se identifica por dónde está: `(inicio, fila)`. La fila es el tono, o el track
pub type Clave = (usize, usize);

#[derive(Clone, Debug, Deserialize)]
#[serde(tag = "orden", rename_all = "snake_case")]
pub enum Orden {
    // Proyecto
    /// `nombre` reemplaza al que traiga; `si_falta` se usa solo si no trae
    Abrir {
        texto: String,
        nombre: Option<String>,
        si_falta: Option<String>,
    },
    /// Dice cómo se llama un proyecto sin abrirlo
    Mirar {
        texto: String,
        si_falta: Option<String>,
    },
    Demo {
        cual: usize,
    },
    Nuevo {
        nombre: String,
    },
    Nombrar {
        nombre: String,
    },
    Bpm {
        valor: f64,
    },
    Swing {
        valor: f64,
        #[serde(default)]
        vivo: bool,
    },
    Master {
        valor: f64,
        #[serde(default)]
        vivo: bool,
    },
    Modo {
        cancion: bool,
    },
    Deshacer,
    Rehacer,
    Confirmar,

    // Instrumentos
    AgregarCanal,
    DuplicarCanal {
        canal: usize,
    },
    EliminarCanal {
        canal: usize,
    },
    NombrarCanal {
        canal: usize,
        nombre: String,
        #[serde(default)]
        vivo: bool,
    },
    Volumen {
        canal: usize,
        valor: f64,
        #[serde(default)]
        vivo: bool,
    },
    Paneo {
        canal: usize,
        valor: f64,
        #[serde(default)]
        vivo: bool,
    },
    Silencio {
        canal: usize,
    },
    Solo {
        canal: usize,
    },
    /// Tocar el nombre de un instrumento: el ya elegido queda solo, u otra vez todos
    TocarCanal {
        canal: usize,
        elegido: usize,
    },
    /// `campo` es el nombre que tiene en el archivo
    Oscilador {
        canal: usize,
        osc: usize,
        campo: String,
        valor: Value,
        #[serde(default)]
        vivo: bool,
    },

    /// Lo que es de todo el instrumento: el LFO, el ecualizador y el legato
    Sonido {
        canal: usize,
        campo: String,
        valor: Value,
        #[serde(default)]
        vivo: bool,
    },

    // Patrones
    AgregarPatron,
    NombrarPatron {
        patron: usize,
        nombre: String,
    },
    CopiarPatron {
        patron: usize,
    },
    PegarPatron {
        patron: usize,
    },
    VaciarPatron {
        patron: usize,
    },
    Loop {
        patron: usize,
        canal: usize,
    },
    Azar {
        patron: usize,
        canal: usize,
        semilla: u32,
    },
    Paso {
        patron: usize,
        canal: usize,
        paso: usize,
        poner: bool,
        #[serde(default)]
        vivo: bool,
    },
    SubirPaso {
        patron: usize,
        canal: usize,
        paso: usize,
        cuanto: i32,
    },

    // Tracks
    AgregarTrack,
    QuitarTrack,
    SilencioTrack {
        track: usize,
    },
    SoloTrack {
        track: usize,
    },

    // Notas o bloques, según el lugar. Sin claves, valen todas las que se ven
    Poner {
        lugar: Lugar,
        fichas: Vec<Ficha>,
    },
    Mover {
        lugar: Lugar,
        claves: Vec<Clave>,
        pasos: i64,
        filas: i64,
    },
    Copiar {
        lugar: Lugar,
        claves: Vec<Clave>,
    },
    Cortar {
        lugar: Lugar,
        claves: Vec<Clave>,
    },
    Pegar {
        lugar: Lugar,
        en: usize,
    },
    Borrar {
        lugar: Lugar,
        claves: Vec<Clave>,
    },
    Dividir {
        lugar: Lugar,
        claves: Vec<Clave>,
        en: usize,
    },

    // Un arrastre: empieza, cambia cuanto haga falta y termina o se cancela
    EmpezarGesto {
        lugar: Lugar,
    },
    /// Siempre desde donde empezó, no desde el último cambio
    GestoMover {
        claves: Vec<Clave>,
        pasos: i64,
        filas: i64,
    },
    GestoEstirar {
        claves: Vec<Clave>,
        cuanto: i64,
    },
    /// `estirando`: el largo lo está marcando el dedo. `fijar`: lo que sigue la mueve como a cualquier otra
    GestoCrear {
        paso: usize,
        fila: usize,
        largo: usize,
        #[serde(default)]
        patron: usize,
        #[serde(default)]
        estirando: bool,
        #[serde(default)]
        fijar: bool,
    },
    GestoFuerza {
        claves: Vec<Clave>,
        valor: f64,
    },
    TerminarGesto {
        #[serde(default)]
        borrar: Vec<Clave>,
        #[serde(default)]
        estirada: bool,
    },
    CancelarGesto,
}

impl Orden {
    fn es_de_gesto(&self) -> bool {
        use Orden::*;
        matches!(
            self,
            GestoMover { .. } | GestoEstirar { .. } | GestoCrear { .. } | GestoFuerza { .. } | TerminarGesto { .. } | CancelarGesto
        )
    }
}

/// Una nota o un bloque, con los mismos nombres para los dos
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ficha {
    pub paso: usize,
    pub fila: usize,
    pub largo: usize,
    #[serde(default = "uno")]
    pub fuerza: f64,
    #[serde(default)]
    pub patron: usize,
    #[serde(default)]
    pub desde: usize,
}
fn uno() -> f64 {
    1.
}
impl Ficha {
    fn clave(&self) -> Clave {
        (self.paso, self.fila)
    }
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Respuesta {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<&'static str>,
    /// Lo que cambió del proyecto desde la última respuesta, con los nombres del archivo
    #[serde(skip_serializing_if = "Map::is_empty")]
    pub cambios: Map<String, Value>,
    /// Hay un paso nuevo en el historial: es momento de guardar
    pub guardar: bool,
    pub deshacer: bool,
    pub rehacer: bool,
    pub puede_pegar_patron: bool,
    /// Si hay algo copiado: notas y bloques van por separado
    pub puede_pegar: [bool; 2],
    #[serde(skip_serializing_if = "Option::is_none")]
    pub claves: Option<Vec<Clave>>,
    /// Lo que se movió de verdad, sin salirse de los bordes
    #[serde(skip_serializing_if = "Option::is_none")]
    pub movido: Option<(i64, i64)>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ficha: Option<Ficha>,
    /// Dónde conviene dejar la barra de tiempo
    #[serde(skip_serializing_if = "Option::is_none")]
    pub barra: Option<usize>,
    /// El patrón se alargó para que entre lo nuevo
    #[serde(skip_serializing_if = "Option::is_none")]
    pub largo: Option<usize>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub elegir: Option<usize>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub nombre: Option<String>,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub no_entro_todo: bool,
}

struct Gesto {
    lugar: Lugar,
    /// Para cancelar
    antes: Proyecto,
    base: Vec<Ficha>,
}

pub struct Editor {
    p: Proyecto,
    historia: Vec<Proyecto>,
    pos: usize,
    /// Lo último que vio el front
    visto: Option<Proyecto>,
    copiado: [Vec<Ficha>; 2],
    patron_copiado: Option<Arc<Patron>>,
    gesto: Option<Gesto>,
}

type R<T = ()> = Result<T, &'static str>;
const NO_EXISTE: &str = "no_existe";

/// Redondea hacia arriba al múltiplo
fn hasta(x: usize, m: usize) -> usize {
    x.div_ceil(m) * m
}
fn mismo(a: &Arc<Patron>, b: &Arc<Patron>) -> bool {
    Arc::ptr_eq(a, b) || a == b
}
fn iguales(a: &Proyecto, b: &Proyecto) -> bool {
    a.patrones.len() == b.patrones.len() && a.patrones.iter().zip(&b.patrones).all(|(x, y)| mismo(x, y)) && generales_iguales(a, b)
}
fn generales_iguales(a: &Proyecto, b: &Proyecto) -> bool {
    (&a.nombre, a.tracks, a.silencio, a.solo, &a.bloques, &a.canales) == (&b.nombre, b.tracks, b.silencio, b.solo, &b.bloques, &b.canales)
        && (a.bpm, a.swing, a.master, a.modo_cancion) == (b.bpm, b.swing, b.master, b.modo_cancion)
}
/// Hasta dónde llegan las notas: su inicio, o su final sin pasar del patrón
fn alcance(p: &Patron, finales: bool) -> usize {
    let n = p.bucle.len();
    (0..n).flat_map(|c| p.notas(c)).map(|x| if finales { p.largo.min(x.paso + x.largo) } else { x.paso + 1 }).max().unwrap_or(0)
}
fn recortar_texto(s: &str, max: usize) -> String {
    s.trim().chars().take(max).collect()
}

/// Mueve algunas fichas; si caen sobre otra igual, la reemplazan
fn correr(
    l: &[Ficha],
    claves: &[Clave],
    pasos: i64,
    filas: i64,
    ancho: usize,
    (min, max): (usize, usize),
) -> (Vec<Ficha>, Vec<Clave>, (i64, i64)) {
    let (van, mut quedan): (Vec<Ficha>, Vec<Ficha>) = l.iter().partition(|f| claves.contains(&f.clave()));
    let entre = |v: i64, a: i64, b: i64| v.min(b).max(a);
    let extremo = |f: fn(&Ficha) -> usize| (van.iter().map(f).min().unwrap_or(0) as i64, van.iter().map(f).max().unwrap_or(0) as i64);
    let ((p0, p1), (f0, f1)) = (extremo(|f| f.paso), extremo(|f| f.fila));
    let (pasos, filas) = (entre(pasos, -p0, ancho as i64 - 1 - p1), entre(filas, min as i64 - f0, max as i64 - f1));
    let movidas = van.iter().map(|f| Ficha { paso: (f.paso as i64 + pasos) as usize, fila: (f.fila as i64 + filas) as usize, ..*f });
    let claves = movidas.clone().map(|f| f.clave()).collect();
    quedan.extend(movidas);
    (quedan, claves, (pasos, filas))
}

impl Editor {
    pub fn nuevo(p: Proyecto) -> Editor {
        Editor { historia: vec![p.clone()], p, pos: 0, visto: None, copiado: Default::default(), patron_copiado: None, gesto: None }
    }

    pub fn proyecto(&self) -> &Proyecto {
        &self.p
    }

    /// Cumple una orden. Si no se puede, el proyecto queda como estaba y la respuesta trae el motivo
    pub fn cumplir(&mut self, o: Orden) -> Respuesta {
        let mut r = Respuesta::default();
        // Cualquier otra orden da por terminado el arrastre
        if self.gesto.is_some() && !o.es_de_gesto() {
            self.gesto = None;
            self.confirmar(&mut r);
        }
        if let Err(e) = self.hacer(o, &mut r) {
            r.error = Some(e);
        }
        r.cambios = self.cambios();
        r.deshacer = self.pos > 0;
        r.rehacer = self.pos + 1 < self.historia.len();
        r.puede_pegar_patron = self.patron_copiado.is_some();
        r.puede_pegar = [!self.copiado[0].is_empty(), !self.copiado[1].is_empty()];
        r
    }

    /// Hace que la próxima respuesta traiga el proyecto entero
    pub fn olvidar(&mut self) {
        self.visto = None;
    }

    fn cambios(&mut self) -> Map<String, Value> {
        let (p, visto) = (&self.p, self.visto.take());
        let mut m = Map::new();
        let canales = visto.as_ref().is_some_and(|v| v.canales == p.canales);
        if !visto.as_ref().is_some_and(|v| generales_iguales(v, p)) {
            m = p.generales();
            if canales {
                m.remove("ch");
            }
            // Calculado, para que el front no repita las reglas
            m.insert("total".into(), json!(largo(p, Que::Cancion)));
            m.insert("suena".into(), (0..p.canales.len()).map(|c| canal_suena(p, c)).collect());
            m.insert("suenaT".into(), (0..p.tracks).map(|t| track_suena(p, t)).collect());
        }
        let antes = visto.as_ref().map_or(&[][..], |v| &v.patrones);
        let mut pats = Map::new();
        for (i, pt) in p.patrones.iter().enumerate() {
            if !antes.get(i).is_some_and(|v| mismo(v, pt)) {
                let mut x = pt.a_mapa();
                x.insert("u".into(), (0..p.canales.len()).map(|c| vuelta(pt, c)).collect());
                x.insert("m".into(), (0..p.canales.len()).map(|c| es_melodia(pt, c)).collect());
                pats.insert(i.to_string(), Value::Object(x));
            }
        }
        if !pats.is_empty() || antes.len() != p.patrones.len() {
            m.insert("pats".into(), json!({"cuantos": p.patrones.len(), "nuevos": pats}));
        }
        self.visto = Some(p.clone());
        m
    }

    // ---------- Historial ----------

    fn cargar(&mut self, p: Proyecto, r: &mut Respuesta) {
        *self = Editor {
            copiado: std::mem::take(&mut self.copiado),
            patron_copiado: self.patron_copiado.take(),
            visto: self.visto.take(),
            ..Editor::nuevo(p)
        };
        r.guardar = true;
    }

    /// El largo de un patrón lo marcan sus notas, de 8 en 8: una más allá del final lo alarga, y
    /// borrar las últimas lo acorta. Si las últimas siguen donde estaban no se toca, así un silencio
    /// al final no se pierde.
    fn ajustar_largos(&mut self) {
        let antes = self.historia[self.pos].clone();
        for i in 0..self.p.patrones.len() {
            let pt = &self.p.patrones[i];
            let viejo = antes.patrones.get(i);
            if viejo.is_some_and(|v| Arc::ptr_eq(v, pt)) {
                continue;
            }
            let llega = alcance(pt, false);
            if llega > pt.largo {
                self.alargar(i, llega);
            } else if let Some(v) = viejo.filter(|_| antes.canales.len() == self.p.canales.len()) {
                let fin = alcance(pt, true);
                if fin < alcance(v, true) {
                    let n = pt.largo.min(fin);
                    self.alargar(i, n);
                }
            }
        }
    }

    fn confirmar(&mut self, r: &mut Respuesta) {
        self.ajustar_largos();
        self.anotar(r);
    }

    fn anotar(&mut self, r: &mut Respuesta) {
        // Igual que al abrir un proyecto: un patrón vacío mide lo mínimo
        for i in 0..self.p.patrones.len() {
            if self.p.patrones[i].vacio() {
                self.alargar(i, 8);
            }
        }
        if iguales(&self.p, &self.historia[self.pos]) {
            return;
        }
        self.historia.truncate(self.pos + 1);
        self.historia.push(self.p.clone());
        if self.historia.len() > HISTORIAL {
            self.historia.remove(0);
        }
        self.pos = self.historia.len() - 1;
        r.guardar = true;
    }

    fn confirmar_salvo(&mut self, vivo: bool, r: &mut Respuesta) -> R {
        if !vivo {
            self.confirmar(r);
        }
        Ok(())
    }

    fn ir(&mut self, a: Option<usize>, r: &mut Respuesta) {
        if let Some(p) = a.and_then(|a| self.historia.get(a)) {
            self.p = p.clone();
            self.pos = a.unwrap();
            self.gesto = None;
            r.guardar = true;
        }
    }

    // ---------- Acceso ----------

    fn patron(&mut self, i: usize) -> R<&mut Patron> {
        self.p.patrones.get_mut(i).map(Arc::make_mut).ok_or(NO_EXISTE)
    }
    fn canal(&mut self, i: usize) -> R<&mut Canal> {
        self.p.canales.get_mut(i).ok_or(NO_EXISTE)
    }
    fn existe(&self, lugar: Lugar) -> R {
        match lugar {
            Some((p, c)) if p >= self.p.patrones.len() || c >= self.p.canales.len() => Err(NO_EXISTE),
            _ => Ok(()),
        }
    }

    /// Cambia el largo de un patrón. Los bloques de la canción que lo mostraban entero lo acompañan, si tienen lugar
    fn alargar(&mut self, i: usize, n: usize) {
        let n = hasta(n, 8).clamp(8, MAX_PASOS);
        let antes = self.p.patrones[i].largo;
        if n == antes {
            return;
        }
        Arc::make_mut(&mut self.p.patrones[i]).largo = n;
        for k in 0..self.p.bloques.len() {
            let b = self.p.bloques[k];
            if b.patron == i && b.desde == 0 && b.largo == antes / 4 {
                let lugar = self.p.bloques.iter().filter(|z| z.track == b.track && z.inicio > b.inicio).map(|z| z.inicio - b.inicio).min();
                self.p.bloques[k].largo = (n / 4).min(lugar.unwrap_or(usize::MAX));
            }
        }
    }

    // ---------- Fichas ----------

    /// Cuánto se puede editar a lo ancho: un poco más allá del final
    fn ancho(&self, lugar: Lugar) -> usize {
        match lugar {
            Some((p, _)) => (self.p.patrones[p].largo + MARGEN).min(MAX_PASOS),
            None => (hasta(self.p.bloques.iter().map(|b| b.inicio + b.largo).max().unwrap_or(0), 16) + 64).min(MAX_BEATS),
        }
    }
    fn filas(&self, lugar: Lugar) -> (usize, usize) {
        if lugar.is_some() {
            (NOTA_MIN as usize, NOTA_MAX as usize)
        } else {
            (0, self.p.tracks - 1)
        }
    }
    fn fichas(&self, lugar: Lugar) -> Vec<Ficha> {
        match lugar {
            Some((p, c)) => {
                // En medio de un arrastre las notas pueden ocupar la zona apagada
                let fin = if self.gesto.is_some() { self.ancho(lugar) } else { self.p.patrones[p].largo };
                let ficha = |n: &Nota| Ficha {
                    paso: n.paso,
                    fila: n.tono as usize,
                    largo: n.largo.min(fin.saturating_sub(n.paso)).max(1),
                    fuerza: n.fuerza,
                    patron: 0,
                    desde: 0,
                };
                self.p.patrones[p].notas(c).iter().map(ficha).collect()
            }
            None => self
                .p
                .bloques
                .iter()
                .map(|b| Ficha { paso: b.inicio, fila: b.track, largo: b.largo, fuerza: 1., patron: b.patron, desde: b.desde })
                .collect(),
        }
    }
    fn guardar_fichas(&mut self, lugar: Lugar, l: Vec<Ficha>) {
        match lugar {
            Some((p, c)) => {
                let notas = l.iter().map(|f| Nota { paso: f.paso, tono: f.fila as u8, fuerza: f.fuerza, largo: f.largo }).collect();
                Arc::make_mut(&mut self.p.patrones[p]).poner(c, notas);
            }
            None => {
                // Un bloque no se pisa con el que sigue en su track, y si dos empiezan juntos queda el último
                let mut z: Vec<Bloque> = vec![];
                for f in l {
                    z.retain(|b| (b.inicio, b.track) != f.clave());
                    z.push(Bloque { track: f.fila, inicio: f.paso, largo: f.largo, patron: f.patron, desde: f.desde });
                }
                z.sort_by_key(|b| (b.inicio, usize::MAX - b.track));
                for i in 0..z.len() {
                    if let Some(s) = z[i + 1..].iter().find(|s| s.track == z[i].track).map(|s| s.inicio) {
                        z[i].largo = z[i].largo.min(s - z[i].inicio);
                    }
                }
                self.p.bloques = z;
            }
        }
    }
    /// Las que nombran las claves o, sin claves, todas las que se ven
    fn elegidas(&self, lugar: Lugar, claves: &[Clave]) -> Vec<Ficha> {
        let ancho = self.ancho(lugar);
        self.fichas(lugar).into_iter().filter(|f| if claves.is_empty() { f.paso < ancho } else { claves.contains(&f.clave()) }).collect()
    }
    /// El beat donde terminan, para dejar ahí la barra
    fn despues(&self, lugar: Lugar, l: &[Ficha]) -> Option<usize> {
        let ancho = self.ancho(lugar);
        l.iter().map(|f| (f.paso + f.largo).min(ancho)).max().map(|e| hasta(e, 4)).filter(|e| *e < ancho)
    }
    /// Alarga el patrón si las notas pasan de su final
    fn crecer(&mut self, lugar: Lugar, finales: bool, r: &mut Respuesta) {
        if let Some((p, c)) = lugar {
            let pt = &self.p.patrones[p];
            let llega = pt.notas(c).iter().map(|n| if finales { n.paso + n.largo } else { n.paso + 1 }).max().unwrap_or(0);
            if llega > pt.largo {
                self.alargar(p, llega);
                r.largo = Some(self.p.patrones[p].largo);
            }
        }
    }
    fn copiar(&mut self, lugar: Lugar, claves: &[Clave], r: &mut Respuesta) -> R<usize> {
        let l = self.elegidas(lugar, claves);
        let inicio = l.iter().map(|f| f.paso).min().filter(|_| !claves.is_empty()).ok_or("nada_elegido")?;
        r.barra = Some(self.despues(lugar, &l).unwrap_or(inicio));
        self.copiado[lugar.is_none() as usize] = l.into_iter().map(|f| Ficha { paso: f.paso - inicio, ..f }).collect();
        Ok(inicio)
    }
    fn quitar(&mut self, lugar: Lugar, claves: &[Clave]) {
        let l = self.fichas(lugar).into_iter().filter(|f| !claves.contains(&f.clave())).collect();
        self.guardar_fichas(lugar, l);
    }

    fn hacer(&mut self, o: Orden, r: &mut Respuesta) -> R {
        let unidad = |v: f64, min: f64, max: f64| if v.is_finite() { Ok(v.clamp(min, max)) } else { Err("valor") };
        match o {
            Orden::Abrir { texto, nombre, si_falta } => {
                let mut p = leer(&texto, si_falta)?;
                if let Some(n) = nombre.map(|n| recortar_texto(&n, 40)).filter(|n| !n.is_empty()) {
                    p.nombre = n;
                }
                self.cargar(p, r);
            }
            Orden::Mirar { texto, si_falta } => r.nombre = Some(leer(&texto, si_falta)?.nombre),
            Orden::Demo { cual } => self.cargar(demos::demo(cual), r),
            Orden::Nuevo { nombre } => {
                let p = Proyecto { nombre: recortar_texto(&nombre, 40), ..demos::vacio() };
                self.cargar(p, r);
            }
            Orden::Nombrar { nombre } => {
                let n = recortar_texto(&nombre, 40);
                if !n.is_empty() {
                    self.p.nombre = n;
                }
                self.confirmar(r);
            }
            Orden::Bpm { valor } => {
                self.p.bpm = unidad(valor, 40., 260.)?;
                self.confirmar(r);
            }
            Orden::Swing { valor, vivo } => {
                self.p.swing = unidad(valor, 0., 1.)?;
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::Master { valor, vivo } => {
                self.p.master = unidad(valor, 0., 1.)?;
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::Modo { cancion } => {
                self.p.modo_cancion = cancion;
                self.confirmar(r);
            }
            Orden::Deshacer => self.ir(self.pos.checked_sub(1), r),
            Orden::Rehacer => self.ir(Some(self.pos + 1), r),
            Orden::Confirmar => self.confirmar(r),

            Orden::AgregarCanal => {
                let n = self.p.canales.len();
                if n >= MAX_CANALES {
                    return Err("lleno");
                }
                self.p.canales.push(canal_nuevo(n + 1));
                self.p.patrones.iter_mut().for_each(|p| Arc::make_mut(p).agregar_canal(vec![], false));
                r.elegir = Some(n);
                self.confirmar(r);
            }
            Orden::DuplicarCanal { canal } => {
                let n = self.p.canales.len();
                if n >= MAX_CANALES {
                    return Err("lleno");
                }
                let mut c = self.canal(canal)?.clone();
                c.nombre = c.nombre.chars().take(12).collect::<String>() + " 2";
                self.p.canales.push(c);
                for p in self.p.patrones.iter_mut().map(Arc::make_mut) {
                    p.agregar_canal(p.notas(canal).to_vec(), p.bucle[canal]);
                }
                r.elegir = Some(n);
                self.confirmar(r);
            }
            Orden::EliminarCanal { canal } => {
                self.canal(canal)?;
                if self.p.canales.len() < 2 {
                    return Err("ultimo");
                }
                self.p.canales.remove(canal);
                self.p.patrones.iter_mut().for_each(|p| Arc::make_mut(p).quitar_canal(canal));
                self.patron_copiado = None;
                r.elegir = Some(canal.min(self.p.canales.len() - 1));
                self.confirmar(r);
            }
            Orden::NombrarCanal { canal, nombre, vivo } => {
                let n: String = nombre.chars().take(14).collect();
                self.canal(canal)?.nombre = if n.is_empty() { "Canal".into() } else { n };
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::Volumen { canal, valor, vivo } => {
                self.canal(canal)?.volumen = unidad(valor, 0., 1.)?;
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::Paneo { canal, valor, vivo } => {
                self.canal(canal)?.paneo = unidad(valor, -1., 1.)?;
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::Silencio { canal } => {
                let c = self.canal(canal)?;
                c.silencio = !c.silencio;
                self.confirmar(r);
            }
            Orden::Solo { canal } => {
                let c = self.canal(canal)?;
                c.solo = !c.solo;
                self.confirmar(r);
            }
            Orden::TocarCanal { canal, elegido } => {
                self.canal(canal)?;
                let solo_elegido = self.p.canales.iter().enumerate().all(|(k, c)| c.solo == (k == elegido));
                for (k, c) in self.p.canales.iter_mut().enumerate() {
                    if canal == elegido {
                        c.solo = !solo_elegido && k == canal;
                    } else if solo_elegido {
                        // Si había uno solo, el solo pasa al nuevo
                        c.solo = k == canal;
                    }
                }
                self.confirmar(r);
            }
            Orden::Oscilador { canal, osc, campo, valor, vivo } => {
                let c = self.canal(canal)?;
                let otros = c.osciladores.iter().enumerate().any(|(i, o)| i != osc && o.encendido);
                ajustar(c.osciladores.get_mut(osc).ok_or(NO_EXISTE)?, &campo, &valor, otros)?;
                self.confirmar_salvo(vivo, r)?;
            }

            Orden::Sonido { canal, campo, valor, vivo } => {
                ajustar_canal(self.canal(canal)?, &campo, &valor)?;
                self.confirmar_salvo(vivo, r)?;
            }

            Orden::AgregarPatron => {
                let mut n = self.p.patrones.len();
                if n >= MAX_PATRONES {
                    return Err("lleno");
                }
                r.elegir = Some(n);
                while self.p.patrones.iter().any(|p| p.nombre == nombre_de_patron(n)) {
                    n += 1;
                }
                self.p.patrones.push(Arc::new(Patron::nuevo(nombre_de_patron(n), self.p.canales.len())));
                self.confirmar(r);
            }
            Orden::NombrarPatron { patron, nombre } => {
                let n = recortar_texto(&nombre, 16);
                let p = self.patron(patron)?;
                if !n.is_empty() {
                    p.nombre = n;
                }
                self.confirmar(r);
            }
            Orden::CopiarPatron { patron } => self.patron_copiado = Some(self.p.patrones.get(patron).ok_or(NO_EXISTE)?.clone()),
            Orden::PegarPatron { patron } => {
                let copia = self.patron_copiado.clone().ok_or("nada_copiado")?;
                let nombre = self.patron(patron)?.nombre.clone();
                self.p.patrones[patron] = copia;
                let n = self.p.canales.len();
                let p = self.patron(patron)?;
                p.nombre = nombre;
                while p.bucle.len() < n {
                    p.agregar_canal(vec![], false);
                }
                while p.bucle.len() > n {
                    p.quitar_canal(n);
                }
                // Queda del largo que tenía el original, aunque termine en silencio
                self.anotar(r);
            }
            Orden::VaciarPatron { patron } => {
                let p = self.patron(patron)?;
                (0..p.bucle.len()).for_each(|c| p.poner(c, vec![]));
                self.confirmar(r);
            }
            Orden::Loop { patron, canal } => {
                self.existe(Some((patron, canal)))?;
                let b = &mut self.patron(patron)?.bucle[canal];
                *b = !*b;
                self.confirmar(r);
            }
            Orden::Azar { patron, canal, semilla } => {
                self.existe(Some((patron, canal)))?;
                let c = &self.p.canales[canal];
                let pt = &self.p.patrones[patron];
                let notas = azar(c, if pt.vacio() { 16 } else { pt.largo }, semilla);
                self.patron(patron)?.poner(canal, notas);
                self.confirmar(r);
            }
            Orden::Paso { patron, canal, paso, poner, vivo } => {
                self.existe(Some((patron, canal)))?;
                if paso >= self.ancho(Some((patron, canal))) {
                    return Err(NO_EXISTE);
                }
                let tono = self.p.canales[canal].base;
                let p = self.patron(patron)?;
                let mut n: Vec<Nota> = p.notas(canal).iter().filter(|n| n.paso != paso).copied().collect();
                if poner {
                    n.push(Nota { paso, tono, fuerza: 1., largo: 1 });
                }
                p.poner(canal, n);
                self.confirmar_salvo(vivo, r)?;
            }
            Orden::SubirPaso { patron, canal, paso, cuanto } => {
                self.existe(Some((patron, canal)))?;
                let p = self.patron(patron)?;
                let sube = |t: u8| t as i32 + cuanto;
                if p.en(canal, paso).iter().all(|n| (NOTA_MIN as i32..=NOTA_MAX as i32).contains(&sube(n.tono))) {
                    let n = p
                        .notas(canal)
                        .iter()
                        .map(|n| Nota { tono: if n.paso == paso { sube(n.tono) as u8 } else { n.tono }, ..*n })
                        .collect();
                    p.poner(canal, n);
                }
                self.confirmar(r);
            }

            Orden::AgregarTrack => {
                if self.p.tracks >= MAX_TRACKS {
                    return Err("lleno");
                }
                self.p.tracks += 1;
                self.confirmar(r);
            }
            Orden::QuitarTrack => {
                let t = self.p.tracks - 1;
                if t < 8 {
                    return Err("ultimo");
                }
                if self.p.bloques.iter().any(|b| b.track == t) {
                    return Err("ocupado");
                }
                self.p.tracks = t;
                (self.p.silencio[t], self.p.solo[t]) = (false, false);
                self.confirmar(r);
            }
            Orden::SilencioTrack { track } | Orden::SoloTrack { track } if track >= self.p.tracks => return Err(NO_EXISTE),
            Orden::SilencioTrack { track } => {
                self.p.silencio[track] ^= true;
                self.confirmar(r);
            }
            Orden::SoloTrack { track } => {
                self.p.solo[track] ^= true;
                self.confirmar(r);
            }

            Orden::Poner { lugar, fichas } => {
                self.existe(lugar)?;
                let ((min, max), patrones) = (self.filas(lugar), self.p.patrones.len());
                let l = fichas.into_iter().filter(|f| {
                    f.paso < if lugar.is_some() { MAX_PASOS } else { MAX_BEATS } && (min..=max).contains(&f.fila) && f.patron < patrones
                });
                self.guardar_fichas(
                    lugar,
                    l.map(|f| Ficha { largo: f.largo.clamp(1, MAX_PASOS), fuerza: f.fuerza.clamp(0.05, 1.), ..f }).collect(),
                );
                self.confirmar(r);
            }
            Orden::Mover { lugar, claves, pasos, filas } => {
                self.existe(lugar)?;
                let van: Vec<Clave> = self.elegidas(lugar, &claves).iter().map(|f| f.clave()).collect();
                if van.is_empty() {
                    return Ok(());
                }
                let (l, k, movido) = correr(&self.fichas(lugar), &van, pasos, filas, self.ancho(lugar), self.filas(lugar));
                self.guardar_fichas(lugar, l);
                r.claves = Some(k);
                r.movido = Some(movido);
                self.crecer(lugar, false, r);
                self.confirmar(r);
            }
            Orden::Copiar { lugar, claves } => {
                self.existe(lugar)?;
                self.copiar(lugar, &claves, r)?;
            }
            Orden::Cortar { lugar, claves } => {
                self.existe(lugar)?;
                r.barra = Some(self.copiar(lugar, &claves, r)?);
                self.quitar(lugar, &claves);
                self.confirmar(r);
            }
            Orden::Pegar { lugar, en } => {
                self.existe(lugar)?;
                let copia = &self.copiado[lugar.is_none() as usize];
                let (max, patrones, tracks) = (self.filas(lugar).1, self.p.patrones.len(), copia.len());
                let entra = |f: &&Ficha| en + f.paso + f.largo <= MAX_PASOS && f.patron < patrones && f.fila <= max;
                let nuevas: Vec<Ficha> = copia.iter().filter(entra).map(|f| Ficha { paso: f.paso + en, ..*f }).collect();
                r.no_entro_todo = nuevas.len() < tracks;
                r.claves = Some(nuevas.iter().map(|f| f.clave()).collect());
                let mut l = self.fichas(lugar);
                l.extend(&nuevas);
                self.guardar_fichas(lugar, l);
                // El patrón se alarga lo que haga falta para que entre todo, también el final de las notas
                let fin = nuevas.iter().map(|f| f.paso + f.largo).max().unwrap_or(0);
                if let Some((p, _)) = lugar.filter(|l| fin > self.p.patrones[l.0].largo) {
                    self.alargar(p, fin);
                    r.largo = Some(self.p.patrones[p].largo);
                }
                r.ficha = nuevas.first().copied();
                r.barra = self.despues(lugar, &nuevas);
                self.confirmar(r);
            }
            Orden::Borrar { lugar, claves } => {
                self.existe(lugar)?;
                self.quitar(lugar, &claves);
                self.confirmar(r);
            }
            Orden::Dividir { lugar, claves, en } => {
                self.existe(lugar)?;
                let ancho = self.ancho(lugar);
                let fin = |f: &Ficha| (f.paso + f.largo).min(ancho);
                let van: Vec<Ficha> = self.elegidas(lugar, &claves).into_iter().filter(|f| f.paso < en && fin(f) > en).collect();
                if van.is_empty() {
                    return Err("nada_bajo_la_barra");
                }
                let cortadas: Vec<Clave> = van.iter().map(|f| f.clave()).collect();
                let mut l: Vec<Ficha> = self.fichas(lugar).into_iter().filter(|f| !cortadas.contains(&f.clave())).collect();
                for f in &van {
                    // En la canción, la segunda mitad sigue por donde iba el patrón
                    let desde = if lugar.is_none() { (f.desde + en - f.paso) % (self.p.patrones[f.patron].largo / 4) } else { 0 };
                    l.push(Ficha { largo: en - f.paso, ..*f });
                    l.push(Ficha { paso: en, largo: fin(f) - en, desde, ..*f });
                }
                r.claves = Some(claves.iter().copied().chain(van.iter().filter(|_| !claves.is_empty()).map(|f| (en, f.fila))).collect());
                self.guardar_fichas(lugar, l);
                self.confirmar(r);
            }

            Orden::EmpezarGesto { lugar } => {
                self.existe(lugar)?;
                if lugar.is_some() {
                    self.guardar_fichas(lugar, self.fichas(lugar));
                }
                self.gesto = Some(Gesto { lugar, antes: self.p.clone(), base: self.fichas(lugar) });
            }
            Orden::GestoMover { claves, pasos, filas } => {
                let g = self.gesto.as_ref().ok_or("sin_gesto")?;
                let lugar = g.lugar;
                let (l, k, movido) = correr(&g.base, &claves, pasos, filas, self.ancho(lugar), self.filas(lugar));
                self.guardar_fichas(lugar, l);
                r.claves = Some(k);
                r.movido = Some(movido);
            }
            Orden::GestoEstirar { claves, cuanto } => {
                let g = self.gesto.as_ref().ok_or("sin_gesto")?;
                let (lugar, ancho) = (g.lugar, self.ancho(g.lugar));
                let estira = |f: &Ficha| ((f.largo.min(ancho - f.paso) as i64 + cuanto).max(1) as usize).min(ancho - f.paso);
                let l = g.base.iter().map(|f| if claves.contains(&f.clave()) { Ficha { largo: estira(f), ..*f } } else { *f }).collect();
                self.guardar_fichas(lugar, l);
            }
            Orden::GestoCrear { paso, fila, largo, patron, estirando, fijar } => {
                let g = self.gesto.as_ref().ok_or("sin_gesto")?;
                let (lugar, ancho, (min, max)) = (g.lugar, self.ancho(g.lugar), self.filas(g.lugar));
                let paso = paso.min(ancho - 1);
                let queda = ancho - paso;
                let largo = match lugar {
                    // Una nota nueva no se sale del patrón, salvo que se ponga en la zona apagada o se la estire
                    Some((p, _)) => {
                        let fin = self.p.patrones[p].largo;
                        if !estirando && paso < fin {
                            largo.min(fin - paso)
                        } else {
                            largo
                        }
                    }
                    None => {
                        let entero = self.p.patrones.get(patron).ok_or(NO_EXISTE)?.largo / 4;
                        if estirando {
                            largo.max(entero)
                        } else {
                            entero
                        }
                    }
                };
                let f = Ficha {
                    paso,
                    fila: fila.clamp(min, max),
                    largo: largo.clamp(1, queda),
                    fuerza: 1.,
                    patron: if lugar.is_none() { patron } else { 0 },
                    desde: 0,
                };
                let l: Vec<Ficha> = g.base.iter().copied().chain([f]).collect();
                self.guardar_fichas(lugar, l);
                if let Some((_, c)) = lugar {
                    // Los golpes que se pongan en el rack usan el último tono dibujado
                    self.p.canales[c].base = f.fila as u8;
                }
                if fijar {
                    let base = self.fichas(lugar);
                    self.gesto.as_mut().unwrap().base = base;
                }
                r.ficha = Some(f);
            }
            Orden::GestoFuerza { claves, valor } => {
                let lugar = self.gesto.as_ref().ok_or("sin_gesto")?.lugar;
                let v = unidad(valor, 0.05, 1.)?;
                let l = self
                    .fichas(lugar)
                    .into_iter()
                    .map(|f| if claves.contains(&f.clave()) { Ficha { fuerza: v, ..f } } else { f })
                    .collect();
                self.guardar_fichas(lugar, l);
            }
            Orden::TerminarGesto { borrar, estirada } => {
                let lugar = self.gesto.as_ref().ok_or("sin_gesto")?.lugar;
                if !borrar.is_empty() {
                    self.quitar(lugar, &borrar);
                }
                self.gesto = None;
                self.crecer(lugar, estirada, r);
                self.confirmar(r);
            }
            Orden::CancelarGesto => {
                if let Some(g) = self.gesto.take() {
                    self.p = g.antes;
                }
            }
        }
        Ok(())
    }
}

fn leer(texto: &str, si_falta: Option<String>) -> R<Proyecto> {
    let mut v: Value = serde_json::from_str(texto).map_err(|_| "no_es_un_proyecto")?;
    if let (Some(o), Some(n)) = (v.as_object_mut(), si_falta) {
        if !o.get("name").and_then(Value::as_str).is_some_and(|s| !s.is_empty()) {
            o.insert("name".into(), json!(n));
        }
    }
    Proyecto::de_valor(&v).map_err(|_| "no_es_un_proyecto")
}

fn canal_nuevo(numero: usize) -> Canal {
    let osc = |encendido, onda, volumen| Oscilador {
        encendido,
        onda,
        volumen,
        semitonos: 0.,
        fino: 0.,
        envolvente: Envolvente::VACIA,
        bandas: BANDAS,
        barrido: 0.,
        vibrato: 0.,
        arpegio: Arpegio::Ninguno,
        voces: 1,
        apertura: 12.,
    };
    Canal {
        nombre: format!("Canal {numero}"),
        osciladores: [osc(true, Onda::Cuadrada, 1.), osc(false, Onda::Cuadrada, 0.6), osc(false, Onda::Triangular, 0.6)],
        lfo: Lfo::default(),
        modulacion: Modulacion::default(),
        bandas: BANDAS,
        legato: false,
        deslizar: 0.,
        base: 60,
        paneo: 0.,
        volumen: 0.5,
        silencio: false,
        solo: false,
    }
}

fn ajustar(o: &mut Oscilador, campo: &str, valor: &Value, otros: bool) -> R {
    let n = |min: f64, max: f64| valor.as_f64().map(|v| v.clamp(min, max)).ok_or("valor");
    match campo {
        // Siempre queda al menos uno encendido
        "on" => o.encendido = valor.as_bool().ok_or("valor")? || !otros,
        "wave" => {
            o.onda = valor.as_str().and_then(Onda::de).ok_or("valor")?;
            o.encendido = true;
        }
        "arp" => o.arpegio = valor.as_str().and_then(Arpegio::de).ok_or("valor")?,
        "vol" => o.volumen = n(0., 1.)?,
        "semi" => o.semitonos = n(-24., 24.)?.round(),
        "fine" => o.fino = n(-50., 50.)?.round(),
        "slide" => o.barrido = n(-36., 36.)?,
        "vib" => o.vibrato = n(0., 1.)?,
        "uni" => o.voces = n(1., MAX_VOCES as f64)?.round() as usize,
        "det" => o.apertura = n(0., 100.)?.round(),
        _ if Envolvente::CAMPOS.contains(&campo) => {
            o.envolvente.poner(campo, n(f64::MIN, f64::MAX)?, false);
        }
        _ => return ajustar_banda(&mut o.bandas, campo, valor),
    }
    Ok(())
}

/// Una banda de un ecualizador: "eq.1.hz"
fn ajustar_banda(bandas: &mut Bandas, campo: &str, valor: &Value) -> R {
    let n = |min: f64, max: f64| valor.as_f64().map(|v| v.clamp(min, max)).ok_or("valor");
    let (i, que) = campo.strip_prefix("eq.").and_then(|x| x.split_once('.')).ok_or("campo")?;
    let b = i.parse::<usize>().ok().and_then(|i| bandas.get_mut(i)).ok_or("campo")?;
    match que {
        "type" => b.tipo = valor.as_str().and_then(Tipo::de).ok_or("valor")?,
        "hz" => b.hz = n(HZ_BANDA.0, HZ_BANDA.1)?,
        "db" => b.db = n(-MAX_DB, MAX_DB)?,
        "q" => b.q = n(Q_BANDA.0, Q_BANDA.1)?,
        _ => return Err("campo"),
    }
    Ok(())
}

fn ajustar_canal(c: &mut Canal, campo: &str, valor: &Value) -> R {
    let n = |min: f64, max: f64| valor.as_f64().map(|v| v.clamp(min, max)).ok_or("valor");
    let (si, clave) = (valor.as_bool().ok_or("valor"), valor.as_str());
    match campo {
        "lfo.on" => c.lfo.encendido = si?,
        "lfo.half" => c.lfo.forma = Curva::media_de_valor(valor).ok_or("valor")?,
        "lfo.dest" => c.lfo.destino = clave.and_then(Destino::de).ok_or("valor")?,
        "lfo.rate" => c.lfo.velocidad = n(0.1, 20.)?,
        "lfo.depth" => c.lfo.cantidad = n(0., 1.)?,
        "lfo.delay" => c.lfo.entrada = n(0., 2.)?,
        "mod.on" => c.modulacion.encendida = si?,
        "mod.pitch" => c.modulacion.tono = n(-MAX_TONO, MAX_TONO)?,
        "mod.vol" => c.modulacion.volumen = n(-1., 1.)?,
        "mod.duty" => c.modulacion.pulso = n(-1., 1.)?,
        "mod.det" => c.modulacion.apertura = n(-1., 1.)?,
        "mod.lfo" => c.modulacion.lfo = n(-1., 1.)?,
        "legato" => c.legato = si?,
        "glide" => c.deslizar = n(0., 1.)?,
        _ if campo.strip_prefix("mod.").is_some_and(|k| Envolvente::CAMPOS.contains(&k)) => {
            c.modulacion.envolvente.poner(&campo[4..], n(f64::MIN, f64::MAX)?, true);
        }
        _ if campo.starts_with("lfo.osc.") || campo.starts_with("mod.osc.") => {
            let cuales = if campo.starts_with('l') { &mut c.lfo.osciladores } else { &mut c.modulacion.osciladores };
            *campo[8..].parse::<usize>().ok().and_then(|i| cuales.get_mut(i)).ok_or("campo")? = si?;
        }
        _ => return ajustar_banda(&mut c.bandas, campo, valor),
    }
    Ok(())
}

/// Una idea al azar: golpes si el instrumento es de percusión, o una melodía en escala menor de blues
fn azar(c: &Canal, largo: usize, semilla: u32) -> Vec<Nota> {
    let mut x = semilla.wrapping_mul(2654435769) | 1;
    let mut dado = |n: u32| {
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        x % n
    };
    let golpe = !c.osciladores.iter().any(|o| o.encendido && o.envolvente.sostiene());
    let raiz = c.base as i32 / 12 * 12 + 9 - if c.base % 12 < 9 { 12 } else { 0 };
    let mut l: Vec<Nota> = vec![];
    for paso in 0..largo {
        let fuerte = paso % 4 == 0;
        if dado(100) >= if fuerte { 75 } else { 30 } {
            continue;
        }
        if let Some(u) = l.last_mut().filter(|u| u.paso + 1 == paso) {
            u.largo = 1;
        }
        let tono =
            if golpe { c.base } else { (raiz + [0, 3, 5, 7, 10, 12][dado(6) as usize]).clamp(NOTA_MIN as i32, NOTA_MAX as i32) as u8 };
        l.push(Nota { paso, tono, fuerza: if fuerte { 1. } else { 0.7 }, largo: if golpe { 1 } else { 1 + dado(2) as usize } });
    }
    l
}

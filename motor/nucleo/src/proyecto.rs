//! Datos de un proyecto. El formato es el mismo JSON que guarda la versión web, y leerlo
//! corrige lo que venga mal en lugar de fallar: acepta archivos de versiones anteriores.

use crate::curva::{Curva, Envolvente};
use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};
use std::sync::Arc;

pub const MAX_CANALES: usize = 16;
pub const MAX_PATRONES: usize = 64;
/// 64 compases
/// Hasta dónde llega la canción
pub const MAX_BEATS: usize = 1024;
pub const MAX_PASOS: usize = 1024;
pub const MAX_TRACKS: usize = 16;
pub const NOTA_MIN: f64 = 24.;
pub const NOTA_MAX: f64 = 107.;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Onda {
    Pulso12,
    Pulso25,
    Cuadrada,
    Triangular,
    Sierra,
    Ruido,
    Metal,
    Senoidal,
}

impl Onda {
    const CLAVES: [(&'static str, Onda); 8] = [
        ("p12", Onda::Pulso12),
        ("p25", Onda::Pulso25),
        ("p50", Onda::Cuadrada),
        ("tri", Onda::Triangular),
        ("saw", Onda::Sierra),
        ("noise", Onda::Ruido),
        ("metal", Onda::Metal),
        ("sine", Onda::Senoidal),
    ];
    pub fn de(s: &str) -> Option<Onda> {
        Self::CLAVES.iter().find(|x| x.0 == s).map(|x| x.1)
    }
    pub fn clave(self) -> &'static str {
        Self::CLAVES.iter().find(|x| x.1 == self).unwrap().0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Arpegio {
    Ninguno,
    Octava,
    Mayor,
    Menor,
    Suspendido,
    Septima,
}

impl Arpegio {
    const TODOS: [(&'static str, Arpegio, &'static [f64]); 6] = [
        ("none", Arpegio::Ninguno, &[0.]),
        ("oct", Arpegio::Octava, &[0., 12.]),
        ("maj", Arpegio::Mayor, &[0., 4., 7.]),
        ("min", Arpegio::Menor, &[0., 3., 7.]),
        ("sus", Arpegio::Suspendido, &[0., 5., 7.]),
        ("sept", Arpegio::Septima, &[0., 4., 7., 10.]),
    ];
    pub fn de(s: &str) -> Option<Arpegio> {
        Self::TODOS.iter().find(|x| x.0 == s).map(|x| x.1)
    }
    pub fn clave(self) -> &'static str {
        Self::TODOS.iter().find(|x| x.1 == self).unwrap().0
    }
    /// Semitonos que recorre, en orden
    pub fn semitonos(self) -> &'static [f64] {
        Self::TODOS.iter().find(|x| x.1 == self).unwrap().2
    }
}

/// Para sumar voces a un oscilador
pub const MAX_VOCES: usize = 8;

/// Qué mueve el LFO
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Destino {
    Tono,
    Volumen,
    /// El ancho de las ondas de pulso; las demás siguen igual
    Pulso,
}

impl Destino {
    const CLAVES: [(&'static str, Destino); 3] = [("pitch", Destino::Tono), ("vol", Destino::Volumen), ("duty", Destino::Pulso)];
    pub fn de(s: &str) -> Option<Destino> {
        Self::CLAVES.iter().find(|x| x.0 == s).map(|x| x.1)
    }
    pub fn clave(self) -> &'static str {
        Self::CLAVES.iter().find(|x| x.1 == self).unwrap().0
    }
}

/// Un movimiento lento que se repite, para todo el instrumento. Arranca con cada nota.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Lfo {
    pub encendido: bool,
    /// La primera mitad de la vuelta: 0 no mueve nada
    pub forma: Curva,
    /// A cuáles mueve
    pub osciladores: [bool; 3],
    pub destino: Destino,
    /// Vueltas por segundo
    pub velocidad: f64,
    pub cantidad: f64,
    /// Segundos que tarda en llegar a toda su cantidad
    pub entrada: f64,
}

impl Default for Lfo {
    fn default() -> Lfo {
        Lfo {
            encendido: false,
            forma: Curva::media("sin").unwrap(),
            osciladores: [true; 3],
            destino: Destino::Tono,
            velocidad: 5.,
            cantidad: 0.2,
            entrada: 0.,
        }
    }
}

/// La segunda envolvente, para todo el instrumento: mueve varias cosas a la vez. En las cantidades,
/// negativo es al revés.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Modulacion {
    pub encendida: bool,
    pub envolvente: Envolvente,
    /// A cuáles mueve
    pub osciladores: [bool; 3],
    /// Semitonos
    pub tono: f64,
    /// De -1 a 1, igual que las que siguen. El volumen y el LFO quedan enteros con la curva arriba
    pub volumen: f64,
    pub pulso: f64,
    /// 1 son 100 centésimas de semitono
    pub apertura: f64,
    pub lfo: f64,
}

impl Default for Modulacion {
    fn default() -> Modulacion {
        let envolvente = Envolvente { caida: 0.2, sostenido: 0., combas: [0., 0.3, 0.], ..Envolvente::VACIA };
        Modulacion { encendida: false, envolvente, osciladores: [true; 3], tono: 12., volumen: 0., pulso: 0., apertura: 0., lfo: 0. }
    }
}
pub const MAX_TONO: f64 = 36.;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Tipo {
    /// Saca todo lo que está por debajo
    CorteGraves,
    Graves,
    Campana,
    Agudos,
    CorteAgudos,
    /// Saca solo esa frecuencia
    Muesca,
}

impl Tipo {
    const CLAVES: [(&'static str, Tipo); 6] = [
        ("hp", Tipo::CorteGraves),
        ("ls", Tipo::Graves),
        ("bell", Tipo::Campana),
        ("hs", Tipo::Agudos),
        ("lp", Tipo::CorteAgudos),
        ("notch", Tipo::Muesca),
    ];
    pub fn de(s: &str) -> Option<Tipo> {
        Self::CLAVES.iter().find(|x| x.0 == s).map(|x| x.1)
    }
    pub fn clave(self) -> &'static str {
        Self::CLAVES.iter().find(|x| x.1 == self).unwrap().0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Banda {
    pub tipo: Tipo,
    pub hz: f64,
    /// Solo para graves, campana y agudos: los cortes no lo usan
    pub db: f64,
    /// Más alto, más angosta. En los cortes es la resonancia
    pub q: f64,
}

pub type Bandas = [Banda; 3];
pub const MAX_DB: f64 = 12.;
pub const HZ_BANDA: (f64, f64) = (40., 16000.);
pub const Q_BANDA: (f64, f64) = (0.25, 8.);
/// Sin tocar el sonido
pub const BANDAS: Bandas = [
    Banda { tipo: Tipo::Graves, hz: 250., db: 0., q: 0.7 },
    Banda { tipo: Tipo::Campana, hz: 1000., db: 0., q: 0.7 },
    Banda { tipo: Tipo::Agudos, hz: 4000., db: 0., q: 0.7 },
];

/// Los tiempos van en segundos y los tonos en semitonos (`fino`, en centésimas de semitono).
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Oscilador {
    pub encendido: bool,
    pub onda: Onda,
    pub volumen: f64,
    pub semitonos: f64,
    pub fino: f64,
    /// Cómo cambia el volumen durante la nota
    pub envolvente: Envolvente,
    /// Su ecualizador. Después viene el de todo el instrumento
    pub bandas: Bandas,
    pub barrido: f64,
    pub vibrato: f64,
    pub arpegio: Arpegio,
    /// De 1 a `MAX_VOCES`
    pub voces: usize,
    /// Cuánto se abren las voces hacia cada lado, en centésimas de semitono
    pub apertura: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Canal {
    pub nombre: String,
    pub osciladores: [Oscilador; 3],
    pub lfo: Lfo,
    pub modulacion: Modulacion,
    pub bandas: Bandas,
    /// Las notas pegadas se ligan: la segunda sigue a la primera sin volver a atacar
    pub legato: bool,
    /// Segundos que tarda en llegar de un tono al otro al ligar
    pub deslizar: f64,
    pub base: u8,
    pub paneo: f64,
    pub volumen: f64,
    pub silencio: bool,
    pub solo: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Nota {
    pub paso: usize,
    pub tono: u8,
    pub fuerza: f64,
    pub largo: usize,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Patron {
    pub nombre: String,
    pub largo: usize,
    /// Por canal: si se repite hasta completar el patrón
    pub bucle: Vec<bool>,
    /// Por canal, ordenadas por paso y por tono
    notas: Vec<Vec<Nota>>,
}

impl Patron {
    pub fn notas(&self, canal: usize) -> &[Nota] {
        self.notas.get(canal).map_or(&[], |v| v)
    }
    /// Las notas que empiezan justo en un paso
    pub fn en(&self, canal: usize, paso: usize) -> &[Nota] {
        let n = self.notas(canal);
        let a = n.partition_point(|x| x.paso < paso);
        let b = a + n[a..].partition_point(|x| x.paso == paso);
        &n[a..b]
    }
    /// Reemplaza las notas de un canal. Un mismo tono no se pisa consigo mismo
    pub fn poner(&mut self, canal: usize, notas: Vec<Nota>) {
        self.notas[canal] = ordenar(notas);
    }
    pub fn nuevo(nombre: String, canales: usize) -> Patron {
        Patron { nombre, largo: 8, bucle: vec![false; canales], notas: vec![vec![]; canales] }
    }
    pub fn agregar_canal(&mut self, notas: Vec<Nota>, bucle: bool) {
        self.notas.push(notas);
        self.bucle.push(bucle);
    }
    pub fn quitar_canal(&mut self, canal: usize) {
        self.notas.remove(canal);
        self.bucle.remove(canal);
    }
    pub fn vacio(&self) -> bool {
        self.notas.iter().all(|n| n.is_empty())
    }
}

/// Un patrón puesto en la canción. Todo en beats.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Bloque {
    pub track: usize,
    pub inicio: usize,
    pub largo: usize,
    pub patron: usize,
    /// Desde qué beat del patrón arranca
    pub desde: usize,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Proyecto {
    pub nombre: String,
    pub tracks: usize,
    pub silencio: [bool; MAX_TRACKS],
    pub solo: [bool; MAX_TRACKS],
    pub bloques: Vec<Bloque>,
    pub bpm: f64,
    pub swing: f64,
    pub master: f64,
    pub modo_cancion: bool,
    pub canales: Vec<Canal>,
    /// Compartidos: copiar un proyecto no copia sus notas, así que guardar el historial es barato
    pub patrones: Vec<Arc<Patron>>,
}

#[derive(Debug)]
pub struct NoEsUnProyecto;

impl std::fmt::Display for NoEsUnProyecto {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("El archivo no es un proyecto de Cartucho")
    }
}
impl std::error::Error for NoEsUnProyecto {}

fn ordenar(mut z: Vec<Nota>) -> Vec<Nota> {
    z.sort_by_key(|n| (n.paso, n.tono));
    // Si dos coinciden en paso y tono queda la última
    z.dedup_by(|n, antes| {
        let igual = (n.paso, n.tono) == (antes.paso, antes.tono);
        if igual {
            *antes = *n;
        }
        igual
    });
    let mut siguiente = [usize::MAX; 256];
    for n in z.iter_mut().rev() {
        let s = &mut siguiente[n.tono as usize];
        n.largo = n.largo.min(s.saturating_sub(n.paso));
        *s = n.paso;
    }
    z
}

// ---------- Lectura ----------

static NADA: Value = Value::Null;

pub(crate) fn campo<'a>(o: &'a Value, k: &str) -> &'a Value {
    o.get(k).unwrap_or(&NADA)
}
pub(crate) fn numero(v: &Value, min: f64, max: f64, si_falta: f64) -> f64 {
    match v.as_f64() {
        Some(x) if x.is_finite() => x.clamp(min, max),
        _ => si_falta,
    }
}
/// Redondeo con los medios hacia arriba, como en la versión web
pub(crate) fn redondear(x: f64) -> f64 {
    (x + 0.5).floor()
}
fn si(v: &Value) -> bool {
    match v {
        Value::Null => false,
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_f64() != Some(0.),
        Value::String(s) => !s.is_empty(),
        _ => true,
    }
}
fn indice(v: &Value) -> Option<usize> {
    v.as_f64().filter(|x| x.fract() == 0. && *x >= 0.).map(|x| x as usize)
}
fn lista(v: &Value) -> &[Value] {
    v.as_array().map_or(&[], |a| a)
}
fn texto(v: &Value, max: usize) -> String {
    let s = match v {
        Value::String(s) => s.clone(),
        Value::Number(_) if si(v) => v.to_string(),
        Value::Bool(true) => "true".into(),
        _ => String::new(),
    };
    s.chars().take(max).collect()
}
fn nombre_o(v: &Value, max: usize, si_falta: impl FnOnce() -> String) -> String {
    let s: String = texto(v, usize::MAX).trim().chars().take(max).collect();
    if s.is_empty() {
        si_falta()
    } else {
        s
    }
}
pub fn nombre_de_patron(i: usize) -> String {
    format!("Patron_{i:02}")
}

/// Los proyectos antiguos traen la onda y la envolvente en el canal: cada oscilador las hereda
fn leer_osciladores(c: &Value) -> [Oscilador; 3] {
    let viejo = [json!({"on": true, "wave": campo(c, "wave"), "vol": 1})];
    let a: &[Value] = campo(c, "osc").as_array().map_or(&viejo, |a| a);
    let mut l = [0, 1, 2].map(|i| {
        let x = a.get(i).unwrap_or(&NADA);
        let o = |k: &str| if campo(x, k).is_null() { campo(c, k) } else { campo(x, k) };
        let n = |k: &str, min, max, d| numero(o(k), min, max, d);
        let envolvente = leer_envolvente(o, false);
        Oscilador {
            encendido: si(campo(x, "on")),
            onda: campo(x, "wave").as_str().and_then(Onda::de).unwrap_or(if i == 2 { Onda::Triangular } else { Onda::Cuadrada }),
            volumen: numero(campo(x, "vol"), 0., 1., 0.6),
            semitonos: redondear(numero(campo(x, "semi"), -24., 24., 0.)),
            fino: redondear(numero(campo(x, "fine"), -50., 50., 0.)),
            envolvente,
            bandas: leer_bandas(campo(x, "eq")),
            barrido: n("slide", -36., 36., 0.),
            vibrato: n("vib", 0., 1., 0.),
            arpegio: o("arp").as_str().and_then(Arpegio::de).unwrap_or(Arpegio::Ninguno),
            voces: redondear(numero(campo(x, "uni"), 1., MAX_VOCES as f64, 1.)) as usize,
            apertura: redondear(numero(campo(x, "det"), 0., 100., 12.)),
        }
    });
    if !l.iter().any(|x| x.encendido) {
        l[0].encendido = true;
    }
    l
}

fn leer_envolvente<'a>(leer: impl Fn(&str) -> &'a Value, larga: bool) -> Envolvente {
    let mut e = Envolvente::VACIA;
    for k in Envolvente::CAMPOS {
        if let Some(v) = leer(k).as_f64().filter(|v| v.is_finite()) {
            e.poner(k, v, larga);
        }
    }
    e
}
fn leer_cuales(x: &Value) -> [bool; 3] {
    std::array::from_fn(|i| lista(x).get(i).is_none_or(si))
}

fn leer_lfo(x: &Value) -> Lfo {
    let d = Lfo::default();
    Lfo {
        encendido: si(campo(x, "on")),
        // "shape" y "wave" son de las primeras versiones de prueba
        forma: Curva::media_de_valor(campo(x, "half"))
            .or_else(|| Curva::media_de_entera(campo(x, "shape")))
            .or_else(|| campo(x, "wave").as_str().and_then(Curva::media))
            .unwrap_or(d.forma),
        osciladores: leer_cuales(campo(x, "osc")),
        destino: campo(x, "dest").as_str().and_then(Destino::de).unwrap_or(d.destino),
        velocidad: numero(campo(x, "rate"), 0.1, 20., d.velocidad),
        cantidad: numero(campo(x, "depth"), 0., 1., d.cantidad),
        entrada: numero(campo(x, "delay"), 0., 2., d.entrada),
    }
}

fn leer_modulacion(x: &Value) -> Modulacion {
    let d = Modulacion::default();
    let n = |k: &str, max: f64, si_falta| numero(campo(x, k), -max, max, si_falta);
    Modulacion {
        encendida: si(campo(x, "on")),
        envolvente: if campo(x, "attack").is_null() {
            Envolvente::de_puntos(campo(x, "env"), true).unwrap_or(d.envolvente)
        } else {
            leer_envolvente(|k| campo(x, k), true)
        },
        osciladores: leer_cuales(campo(x, "osc")),
        tono: n("pitch", MAX_TONO, d.tono),
        volumen: n("vol", 1., 0.),
        pulso: n("duty", 1., 0.),
        apertura: n("det", 1., 0.),
        lfo: n("lfo", 1., 0.),
    }
}

fn escribir_bandas(l: &Bandas) -> Value {
    let n = numero_json;
    l.iter().map(|b| json!({"type": b.tipo.clave(), "hz": n(b.hz), "db": n(b.db), "q": n(b.q)})).collect()
}
fn leer_bandas(x: &Value) -> Bandas {
    std::array::from_fn(|i| {
        let (d, x) = (BANDAS[i], lista(x).get(i).unwrap_or(&NADA));
        if x.is_number() {
            return Banda { db: numero(x, -MAX_DB, MAX_DB, 0.), ..d };
        }
        Banda {
            tipo: campo(x, "type").as_str().and_then(Tipo::de).unwrap_or(d.tipo),
            hz: numero(campo(x, "hz"), HZ_BANDA.0, HZ_BANDA.1, d.hz),
            db: numero(campo(x, "db"), -MAX_DB, MAX_DB, 0.),
            q: numero(campo(x, "q"), Q_BANDA.0, Q_BANDA.1, d.q),
        }
    })
}

fn leer_notas(a: &[Value], largo: usize, version: f64) -> Vec<Nota> {
    let mut l = vec![];
    for (paso, z) in a.iter().take(MAX_PASOS).enumerate() {
        let Some(z) = z.as_array() else { continue };
        let nota = |y: &[Value]| {
            let g = |i| y.get(i).unwrap_or(&NADA);
            Nota {
                paso,
                tono: redondear(numero(g(0), NOTA_MIN, NOTA_MAX, 60.)) as u8,
                fuerza: numero(g(1), 0.05, 1., 1.),
                largo: redondear(numero(g(2), 1., MAX_PASOS as f64, 1.)) as usize,
            }
        };
        l.push(nota(z));
        // Las demás notas del acorde
        l.extend(z.get(3).map_or(&[][..], lista).iter().take(15).filter_map(|y| y.as_array()).map(|y| nota(y)));
    }
    if version < 2. {
        // Antes de los acordes, cada nota cortaba a la anterior
        for i in 0..l.len() {
            if let Some(w) = l[i + 1..].iter().find(|w| w.paso > l[i].paso).map(|w| w.paso) {
                l[i].largo = l[i].largo.min(w - l[i].paso);
            }
        }
    }
    l.retain(|n| n.paso < largo);
    ordenar(l)
}

impl Proyecto {
    pub fn de_json(s: &str) -> Result<Proyecto, NoEsUnProyecto> {
        Self::de_valor(&serde_json::from_str(s).map_err(|_| NoEsUnProyecto)?)
    }

    pub fn de_valor(o: &Value) -> Result<Proyecto, NoEsUnProyecto> {
        let (Some(ch), Some(pt)) = (campo(o, "ch").as_array(), campo(o, "pats").as_array()) else {
            return Err(NoEsUnProyecto);
        };
        if ch.is_empty() {
            return Err(NoEsUnProyecto);
        }
        let version = numero(campo(o, "v"), 0., 1e9, 0.);
        let canales: Vec<Canal> = ch
            .iter()
            .take(MAX_CANALES)
            .map(|c| Canal {
                nombre: Some(texto(campo(c, "name"), 14)).filter(|s| !s.is_empty()).unwrap_or("Canal".into()),
                osciladores: leer_osciladores(c),
                lfo: leer_lfo(campo(c, "lfo")),
                modulacion: leer_modulacion(campo(c, "mod")),
                bandas: leer_bandas(campo(c, "eq")),
                legato: si(campo(c, "legato")),
                deslizar: numero(campo(c, "glide"), 0., 1., 0.),
                base: redondear(numero(campo(c, "base"), NOTA_MIN, NOTA_MAX, 60.)) as u8,
                paneo: numero(campo(c, "pan"), -1., 1., 0.),
                volumen: numero(campo(c, "vol"), 0., 1., 0.6),
                silencio: si(campo(c, "mute")),
                solo: si(campo(c, "solo")),
            })
            .collect();

        // Antes había siempre 8 patrones, sin nombre
        let con_nombre = version >= 4.;
        let cuantos = if con_nombre { pt.len().clamp(1, MAX_PATRONES) } else { 8 };
        let mut patrones: Vec<Patron> = (0..cuantos)
            .map(|p| {
                let q = pt.get(p).unwrap_or(&NADA);
                let largo = (numero(campo(q, "len"), 8., MAX_PASOS as f64, 16.) / 8.).ceil() as usize * 8;
                let (lp, d) = (lista(campo(q, "lp")), lista(campo(q, "d")));
                Patron {
                    nombre: nombre_o(campo(q, "name"), 16, || nombre_de_patron(p)),
                    largo,
                    bucle: (0..canales.len()).map(|k| lp.get(k).is_some_and(si)).collect(),
                    notas: (0..canales.len()).map(|k| leer_notas(d.get(k).map_or(&[], lista), largo, version)).collect(),
                }
            })
            .collect();

        let entero = |v: &Value, min, max, d| redondear(numero(v, min, max, d)) as usize;
        let bloques: Vec<Bloque> = match campo(o, "clips").as_array() {
            Some(a) => a
                .iter()
                .take(MAX_TRACKS * MAX_BEATS)
                .filter_map(|c| {
                    let patron = indice(campo(c, "p")).filter(|p| *p < cuantos)?;
                    Some(Bloque {
                        track: entero(campo(c, "t"), 0., 15., 0.),
                        inicio: entero(campo(c, "s"), 0., (MAX_BEATS - 1) as f64, 0.),
                        largo: entero(campo(c, "l"), 1., MAX_BEATS as f64, 4.),
                        patron,
                        desde: entero(campo(c, "o"), 0., (MAX_PASOS / 4 - 1) as f64, 0.),
                    })
                })
                .collect(),
            // Antes la canción era una cadena de patrones: cada uno pasa a su track, en el mismo orden
            None => {
                let mut cadena: Vec<usize> = lista(campo(o, "song")).iter().filter_map(indice).filter(|p| *p < 8).take(64).collect();
                if cadena.is_empty() {
                    cadena.push(0);
                }
                let mut inicio = 0;
                cadena
                    .into_iter()
                    .map(|p| {
                        let largo = patrones[p].largo / 4;
                        inicio += largo;
                        Bloque { track: p, inicio: inicio - largo, largo, patron: p, desde: 0 }
                    })
                    .collect()
            }
        };
        for p in patrones.iter_mut().filter(|p| p.vacio()) {
            p.largo = 8;
        }
        // Los vacíos del final que no se usan se van
        while !con_nombre
            && patrones.len() > 1
            && patrones[patrones.len() - 1].vacio()
            && !bloques.iter().any(|c| c.patron == patrones.len() - 1)
        {
            patrones.pop();
        }
        let tracks = bloques.iter().map(|c| c.track + 1).fold(entero(campo(o, "tracks"), 8., MAX_TRACKS as f64, 8.), usize::max);
        let marcas = |k: &str| {
            let a = lista(campo(o, k));
            std::array::from_fn(|i| i < tracks && a.get(i).is_some_and(si))
        };
        Ok(Proyecto {
            nombre: nombre_o(campo(o, "name"), 40, || "Mi proyecto".into()),
            tracks,
            silencio: marcas("tm"),
            solo: marcas("ts"),
            bloques,
            bpm: numero(campo(o, "bpm"), 40., 260., 120.),
            swing: numero(campo(o, "swing"), 0., 1., 0.),
            master: numero(campo(o, "master"), 0., 1., 0.7),
            modo_cancion: campo(o, "mode").as_str() == Some("song"),
            canales,
            patrones: patrones.into_iter().map(Arc::new).collect(),
        })
    }

    // ---------- Escritura ----------

    pub fn a_valor(&self) -> Value {
        let mut o = self.generales();
        o.insert("pats".into(), self.patrones.iter().map(|p| Value::Object(p.a_mapa())).collect());
        Value::Object(o)
    }

    pub fn a_json(&self) -> String {
        self.a_valor().to_string()
    }

    /// Todo menos los patrones
    pub(crate) fn generales(&self) -> Map<String, Value> {
        let mut o = Map::new();
        o.insert("v".into(), json!(4));
        o.insert("name".into(), json!(self.nombre));
        o.insert("tracks".into(), json!(self.tracks));
        o.insert("tm".into(), json!(self.silencio));
        o.insert("ts".into(), json!(self.solo));
        o.insert(
            "clips".into(),
            self.bloques.iter().map(|c| json!({"t": c.track, "s": c.inicio, "l": c.largo, "p": c.patron, "o": c.desde})).collect(),
        );
        o.insert("bpm".into(), numero_json(self.bpm));
        o.insert("swing".into(), numero_json(self.swing));
        o.insert("master".into(), numero_json(self.master));
        o.insert("mode".into(), json!(if self.modo_cancion { "song" } else { "pat" }));
        o.insert("ch".into(), self.canales.iter().map(Canal::a_valor).collect());
        o
    }
}

/// Los enteros van sin decimales, como los escribe la versión web
pub(crate) fn numero_json(x: f64) -> Value {
    if x.fract() == 0. {
        json!(x as i64)
    } else {
        json!(x)
    }
}

impl Canal {
    fn a_valor(&self) -> Value {
        let n = numero_json;
        let junta = |v: &mut Value, e: Envolvente| v.as_object_mut().unwrap().extend(e.a_valores().map(|(k, x)| (k.into(), x)));
        let osc: Vec<Value> = self
            .osciladores
            .iter()
            .map(|o| {
                let mut v = json!({"on": o.encendido, "wave": o.onda.clave(), "vol": n(o.volumen), "semi": n(o.semitonos), "fine": n(o.fino),
                    "slide": n(o.barrido), "vib": n(o.vibrato), "arp": o.arpegio.clave(),
                    "uni": o.voces, "det": n(o.apertura)});
                junta(&mut v, o.envolvente);
                v["eq"] = escribir_bandas(&o.bandas);
                v
            })
            .collect();
        let l = &self.lfo;
        let lfo = json!({"on": l.encendido, "half": l.forma.a_valor(), "osc": l.osciladores, "dest": l.destino.clave(), "rate": n(l.velocidad), "depth": n(l.cantidad), "delay": n(l.entrada)});
        let m = &self.modulacion;
        let mut modulacion = json!({"on": m.encendida, "osc": m.osciladores, "pitch": n(m.tono), "vol": n(m.volumen), "duty": n(m.pulso), "det": n(m.apertura), "lfo": n(m.lfo)});
        junta(&mut modulacion, m.envolvente);
        json!({"lfo": lfo, "mod": modulacion, "eq": escribir_bandas(&self.bandas), "legato": self.legato, "glide": n(self.deslizar),
            "name": self.nombre, "osc": osc, "base": self.base, "pan": n(self.paneo), "vol": n(self.volumen), "mute": self.silencio, "solo": self.solo})
    }
}

impl Patron {
    pub(crate) fn a_mapa(&self) -> Map<String, Value> {
        let pasos = |notas: &Vec<Nota>| {
            let mut d = vec![Value::Null; notas.last().map_or(0, |x| x.paso + 1).max(8)];
            for x in notas {
                let v = json!([x.tono, numero_json(x.fuerza), x.largo]);
                match &mut d[x.paso] {
                    Value::Array(a) if a.len() == 3 => a.push(json!([v])),
                    Value::Array(a) => a[3].as_array_mut().unwrap().push(v),
                    vacio => *vacio = v,
                }
            }
            d
        };
        let mut o = Map::new();
        o.insert("name".into(), json!(self.nombre));
        o.insert("len".into(), json!(self.largo));
        o.insert("lp".into(), json!(self.bucle));
        o.insert("d".into(), self.notas.iter().map(pasos).collect());
        o
    }
}

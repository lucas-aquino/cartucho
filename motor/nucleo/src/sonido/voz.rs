//! Una nota sonando, con sus tres osciladores.

use super::ondas::{leer_bits, leer_ciclo, Tablas, MUESTRAS_POR_BIT};
use crate::curva::{Curva, Envolvente};
use crate::proyecto::{redondear, Canal, Destino, Lfo, Modulacion, Onda, Oscilador, MAX_VOCES};

/// La envolvente, el arpegio y el vibrato avanzan a 60 cuadros por segundo, como en las consolas
const CUADROS: f64 = 60.;

pub fn hz(tono: f64) -> f64 {
    440. * 2f64.powf((tono - 69.) / 12.)
}

/// De dónde viene una nota. Las de un origen no cortan a las de otro
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Origen {
    Musica,
    /// Para escuchar al editar: cada una corta a la anterior
    Prueba,
    /// Suena mientras la tecla esté apretada
    Tecla,
}

/// Lo necesario para hacer sonar una nota. Los tiempos van en segundos desde que arrancó el motor.
#[derive(Clone, Copy)]
pub struct Pedido<'a> {
    pub sonido: &'a Canal,
    /// Canal del mixer por el que sale
    pub canal: usize,
    pub origen: Origen,
    pub tono: u8,
    pub fuerza: f64,
    pub inicio: f64,
    /// Inicio sin el swing: con él se decide qué notas ya terminaron
    pub en_grilla: f64,
    /// Lo que ocupa en la grilla
    pub largo: f64,
    /// Cuánto después del inicio se suelta
    pub suelta: f64,
}

#[derive(Clone, Copy)]
struct Osc {
    o: Oscilador,
    /// Cuál de los tres es
    cual: usize,
    dura: f64,
    cuadro: usize,
    /// Muestra en la que termina el cuadro actual
    hasta: u64,
    /// La onda que toca este cuadro: el LFO la puede cambiar
    onda: Onda,
    /// Por voz
    fase: [f64; MAX_VOCES],
    avance: [f64; MAX_VOCES],
    nivel: f32,
    listo: bool,
}

#[derive(Clone, Copy)]
pub struct Voz {
    pub viva: bool,
    pub canal: usize,
    origen: Origen,
    n: Nota,
    /// Cuándo arrancó la última nota en la grilla, y cuándo termina
    en_grilla: f64,
    fin: f64,
    osc: [Option<Osc>; 3],
}

/// Lo que comparten los osciladores de una voz
#[derive(Clone, Copy)]
struct Nota {
    tono: u8,
    fuerza: f64,
    inicio: f64,
    /// Cuánto después del inicio se suelta
    suelta: f64,
    lfo: Lfo,
    modulacion: Modulacion,
    /// Al ligar: de qué tono viene, cuánto después del inicio cambió y cuánto tarda en llegar
    viene: f64,
    cambio: f64,
    deslizar: f64,
}

impl Nota {
    fn tono_en(&self, s: f64) -> f64 {
        let va = s.max(self.cambio) - self.cambio;
        if va < self.deslizar {
            self.viene + (self.tono as f64 - self.viene) * va / self.deslizar
        } else {
            self.tono as f64
        }
    }

    /// De -1 a 1, ya con su cantidad
    fn lfo_en(&self, s: f64) -> f64 {
        let l = &self.lfo;
        let v = l.forma.vuelta((s * l.velocidad).fract());
        v * if s < l.entrada { s / l.entrada } else { 1. }
    }
}

impl Voz {
    pub const LIBRE: Voz = Voz {
        viva: false,
        canal: 0,
        origen: Origen::Musica,
        n: Nota {
            tono: 0,
            fuerza: 0.,
            inicio: 0.,
            suelta: 0.,
            lfo: Lfo {
                encendido: false,
                forma: Curva::VACIA,
                osciladores: [false; 3],
                destino: Destino::Tono,
                velocidad: 1.,
                cantidad: 0.,
                entrada: 0.,
            },
            modulacion: Modulacion {
                encendida: false,
                envolvente: Envolvente::VACIA,
                osciladores: [false; 3],
                tono: 0.,
                volumen: 0.,
                pulso: 0.,
                apertura: 0.,
                lfo: 0.,
            },
            viene: 0.,
            cambio: 0.,
            deslizar: 0.,
        },
        en_grilla: 0.,
        fin: 0.,
        osc: [None; 3],
    };

    pub fn nueva(p: &Pedido, hz_muestreo: f64) -> Voz {
        let mut cual = 0;
        let osc = p.sonido.osciladores.map(|o| {
            cual += 1;
            suena(&o).then(|| Osc {
                o,
                cual: cual - 1,
                dura: o.envolvente.dura(p.suelta),
                cuadro: 0,
                hasta: 0,
                onda: o.onda,
                fase: [0.; MAX_VOCES],
                avance: [0.; MAX_VOCES],
                nivel: 0.,
                listo: false,
            })
        });
        let mut v = Voz {
            viva: osc.iter().any(|o| o.is_some()),
            canal: p.canal,
            origen: p.origen,
            n: Nota {
                tono: p.tono,
                fuerza: p.fuerza,
                inicio: p.inicio,
                suelta: p.suelta,
                lfo: p.sonido.lfo,
                modulacion: p.sonido.modulacion,
                viene: p.tono as f64,
                cambio: 0.,
                deslizar: 0.,
            },
            en_grilla: p.en_grilla,
            fin: p.en_grilla + p.largo,
            osc,
        };
        // La nota casi nunca cae justo en una muestra: se arranca un poco adentro del ciclo
        let primera = (p.inicio * hz_muestreo).ceil();
        for o in v.osc.iter_mut().flatten() {
            o.cargar(0, &v.n, hz_muestreo);
            let vuelta = if es_ruido(o.onda) { VUELTA_RUIDO } else { 1. };
            for (i, f) in o.fase.iter_mut().enumerate() {
                // Las voces de más arrancan repartidas: juntas darían un golpe al empezar
                *f = o.avance[i] * (primera - p.inicio * hz_muestreo) + (i as f64 * 0.618_034).fract() * vuelta;
            }
        }
        v
    }

    pub fn tono(&self) -> u8 {
        self.n.tono
    }

    /// Si una nota nueva puede seguir en esta voz: la anterior llega justo hasta ella, o la pisa. Las que
    /// arrancan juntas son un acorde, y a los golpes, que se apagan solos, no hay nada que ligarles.
    pub fn se_liga_con(&self, p: &Pedido) -> bool {
        p.sonido.legato
            && p.origen != Origen::Prueba
            && self.viva
            && self.origen == p.origen
            && self.canal == p.canal
            && self.en_grilla < p.en_grilla - 0.001
            && self.fin >= p.en_grilla - 0.001
            && self.osc.iter().flatten().any(|o| o.o.envolvente.sostiene())
            && self.osc.iter().zip(&p.sonido.osciladores).all(|(a, b)| a.is_some() == suena(b))
    }

    /// Pasa a otra nota sin volver a empezar
    pub fn ligar(&mut self, p: &Pedido, hz_muestreo: f64) {
        let cambio = p.inicio - self.n.inicio;
        self.n = Nota {
            tono: p.tono,
            fuerza: p.fuerza,
            suelta: cambio + p.suelta,
            lfo: p.sonido.lfo,
            modulacion: p.sonido.modulacion,
            viene: self.n.tono_en(cambio),
            cambio,
            deslizar: p.sonido.deslizar,
            ..self.n
        };
        (self.en_grilla, self.fin) = (p.en_grilla, p.en_grilla + p.largo);
        // Con los ajustes de ahora: una melodía toda ligada no vuelve a empezar nunca
        for (o, nuevo) in self.osc.iter_mut().zip(p.sonido.osciladores) {
            if let Some(o) = o.as_mut().filter(|o| !o.listo) {
                if es_ruido(o.o.onda) != es_ruido(nuevo.onda) {
                    o.fase = [0.; MAX_VOCES];
                }
                o.o = nuevo;
                o.dura = nuevo.envolvente.dura(self.n.suelta);
                o.cargar(o.cuadro, &self.n, hz_muestreo);
            }
        }
    }

    /// Se levantó la tecla de ese tono
    pub fn soltar(&mut self, tono: u8, ahora: f64) {
        if self.viva && self.origen == Origen::Tecla && self.n.tono == tono && self.fin > ahora {
            self.n.suelta = ahora - self.n.inicio;
            self.fin = ahora - 1.;
            for o in self.osc.iter_mut().flatten() {
                o.dura = o.o.envolvente.dura(self.n.suelta);
            }
        }
    }

    /// Una nota nueva del mismo canal corta a las que ya terminaron (su cola) y a la del mismo tono
    pub fn cede_ante(&self, p: &Pedido) -> bool {
        self.viva
            && self.origen == p.origen
            && match p.origen {
                Origen::Prueba => true,
                // Se pueden tocar varias teclas: cada una corta solo a la suya
                Origen::Tecla => self.n.tono == p.tono,
                Origen::Musica => self.canal == p.canal && (self.n.tono == p.tono || self.fin <= p.en_grilla + 0.001),
            }
    }

    pub fn antiguedad(&self) -> f64 {
        self.n.inicio
    }

    /// Suma su audio a `junto`, que empieza en la muestra `desde`. Los osciladores con su propio
    /// ecualizador van a `aparte`.
    pub fn sumar(&mut self, t: &Tablas, desde: u64, junto: &mut [f32], aparte: &mut [Option<&mut [f32]>; 3], hz_muestreo: f64) {
        self.viva = false;
        for o in self.osc.iter_mut().flatten() {
            let sal: &mut [f32] = match &mut aparte[o.cual] {
                Some(a) => a,
                None => junto,
            };
            let mut i = 0;
            while i < sal.len() && !o.listo {
                let ahora = desde + i as u64;
                if ahora >= o.hasta {
                    o.cargar(o.cuadro + 1, &self.n, hz_muestreo);
                    continue;
                }
                let n = ((o.hasta - ahora) as usize).min(sal.len() - i);
                let tramo = &mut sal[i..i + n];
                for (fase, avance) in o.fase.iter_mut().zip(o.avance).take(o.o.voces) {
                    if es_ruido(o.onda) {
                        let bits = t.bits(o.onda);
                        let vuelta = bits.len() as f64 * MUESTRAS_POR_BIT;
                        *fase %= vuelta;
                        for s in tramo.iter_mut() {
                            *s += leer_bits(bits, *fase) * o.nivel;
                            *fase += avance;
                            if *fase >= vuelta {
                                *fase -= vuelta;
                            }
                        }
                    } else {
                        let ciclo = t.ciclo(o.onda, avance);
                        for s in tramo.iter_mut() {
                            *s += leer_ciclo(ciclo, *fase) * o.nivel;
                            *fase += avance;
                            if *fase >= 1. {
                                *fase -= 1.;
                            }
                        }
                    }
                }
                i += n;
            }
            self.viva |= !o.listo;
        }
    }
}

/// Lo que mide la tabla del ruido, en muestras
const VUELTA_RUIDO: f64 = 32767. * MUESTRAS_POR_BIT;

fn es_ruido(o: Onda) -> bool {
    matches!(o, Onda::Ruido | Onda::Metal)
}
fn suena(o: &Oscilador) -> bool {
    o.encendido && o.volumen > 0.
}
/// Angosta los pulsos: de a uno, como las consolas
fn angostar(o: Onda, cuanto: f64) -> Onda {
    const P: [Onda; 3] = [Onda::Cuadrada, Onda::Pulso25, Onda::Pulso12];
    P.iter().position(|x| *x == o).map_or(o, |i| P[(i + (cuanto * 3.).min(2.) as usize) % 3])
}

impl Osc {
    /// Tono y volumen de un cuadro
    fn cargar(&mut self, cuadro: usize, n: &Nota, hz_muestreo: f64) {
        let s = cuadro as f64 / CUADROS;
        if s >= self.dura {
            self.listo = true;
            return;
        }
        let o = &self.o;
        let arp = o.arpegio.semitonos();
        let vibrato = if s > 0.15 { o.vibrato * 0.6 * ((s - 0.15) * 38.).sin() } else { 0. };
        let mut p = n.tono_en(s) + o.semitonos + o.fino / 100. + arp[(cuadro / 2) % arp.len()] + o.barrido * (-s / 0.035).exp() + vibrato;
        let m = Some(&n.modulacion).filter(|m| m.encendida && m.osciladores[self.cual]);
        let curva = m.map_or(0., |m| m.envolvente.con_nota(s, n.suelta));
        // Con cantidad 1 sigue a la curva y con -1 va al revés; en el medio, se nota menos
        let sigue = |cuanto: f64| if cuanto < 0. { 1. + cuanto * curva } else { 1. - cuanto * (1. - curva) };
        let con_lfo = n.lfo.encendido && n.lfo.osciladores[self.cual];
        let (lfo, cantidad) = (if con_lfo { n.lfo_en(s) } else { 0. }, n.lfo.cantidad * m.map_or(1., |m| sigue(m.lfo)));
        // Cuánto baja, de 0 a 1
        let baja = if con_lfo { cantidad * (1. - lfo) / 2. } else { 0. };
        let mut nivel = 1.;
        let mut pulso = 0.;
        let mut apertura = o.apertura;
        if let Some(m) = m {
            p += m.tono * curva;
            nivel = sigue(m.volumen);
            pulso = if m.pulso < 0. { -m.pulso * (1. - curva) } else { m.pulso * curva };
            apertura = (apertura + m.apertura * 100. * curva).clamp(0., 200.);
        }
        match n.lfo.destino {
            // Hasta una octava, con más detalle al principio
            Destino::Tono => p += 12. * cantidad * cantidad * lfo,
            Destino::Volumen => nivel *= 1. - baja,
            Destino::Pulso => pulso += baja,
        }
        self.onda = angostar(o.onda, pulso);
        for (i, a) in self.avance.iter_mut().enumerate().take(o.voces) {
            // Repartidas de un extremo al otro
            let p = if o.voces > 1 { p + apertura / 100. * (2. * i as f64 / (o.voces - 1) as f64 - 1.) } else { p };
            *a = match o.onda {
                Onda::Metal => (hz(p) * 24. * MUESTRAS_POR_BIT / hz_muestreo).min(64.),
                Onda::Ruido => (11025. * 2f64.powf((p - 60.) / 12.) * MUESTRAS_POR_BIT / hz_muestreo).min(64.),
                _ => hz(p).min(18000.) / hz_muestreo,
            };
        }
        // 4 bits: 15 niveles más el silencio
        let nivel = redondear(o.envolvente.con_cuadro(s, 1. / CUADROS, n.suelta) * n.fuerza * nivel * 15.) / 15. * 0.5 * o.volumen;
        // Más voces, igual de fuerte
        self.nivel = (nivel / (o.voces as f64).sqrt()) as f32;
        self.cuadro = cuadro;
        self.hasta = ((n.inicio + ((cuadro + 1) as f64 / CUADROS).min(self.dura)) * hz_muestreo).ceil() as u64;
    }
}

//! Una nota sonando, con sus tres osciladores.

use super::ondas::{leer_bits, leer_ciclo, Tablas, MUESTRAS_POR_BIT};
use crate::proyecto::{redondear, Onda, Oscilador};

/// La envolvente, el arpegio y el vibrato avanzan a 60 cuadros por segundo, como en las consolas
const CUADROS: f64 = 60.;

pub fn hz(tono: f64) -> f64 {
    440. * 2f64.powf((tono - 69.) / 12.)
}

/// Lo necesario para hacer sonar una nota. Los tiempos van en segundos desde que arrancó el motor.
#[derive(Clone, Copy)]
pub struct Pedido<'a> {
    pub osciladores: &'a [Oscilador; 3],
    /// Canal del mixer por el que sale
    pub canal: usize,
    /// Las notas de prueba no se mezclan con las de la música: cada una corta a la anterior
    pub prueba: bool,
    pub tono: u8,
    pub fuerza: f64,
    pub inicio: f64,
    /// Inicio sin el swing: con él se decide qué notas ya terminaron
    pub en_grilla: f64,
    pub largo: f64,
}

#[derive(Clone, Copy)]
struct Osc {
    o: Oscilador,
    dura: f64,
    cuadro: usize,
    /// Muestra en la que termina el cuadro actual
    hasta: u64,
    fase: f64,
    avance: f64,
    nivel: f32,
    listo: bool,
}

#[derive(Clone, Copy)]
pub struct Voz {
    pub viva: bool,
    pub canal: usize,
    prueba: bool,
    tono: u8,
    fuerza: f64,
    inicio: f64,
    /// Cuándo se suelta la nota
    suelta: f64,
    /// Cuándo termina la nota en la grilla
    fin: f64,
    osc: [Option<Osc>; 3],
}

impl Voz {
    pub const LIBRE: Voz =
        Voz { viva: false, canal: 0, prueba: false, tono: 0, fuerza: 0., inicio: 0., suelta: 0., fin: 0., osc: [None; 3] };

    pub fn nueva(p: &Pedido, hz_muestreo: f64) -> Voz {
        let suelta = p.largo * 0.95;
        let osc = p.osciladores.map(|o| {
            (o.encendido && o.volumen > 0.).then(|| {
                let dura = if o.sostenido > 0. { suelta + o.liberacion } else { o.ataque + o.caida };
                Osc { o, dura, cuadro: 0, hasta: 0, fase: 0., avance: 0., nivel: 0., listo: false }
            })
        });
        let mut v = Voz {
            viva: osc.iter().any(|o| o.is_some()),
            canal: p.canal,
            prueba: p.prueba,
            tono: p.tono,
            fuerza: p.fuerza,
            inicio: p.inicio,
            suelta,
            fin: p.en_grilla + p.largo,
            osc,
        };
        // La nota casi nunca cae justo en una muestra: se arranca un poco adentro del ciclo
        let primera = (p.inicio * hz_muestreo).ceil();
        for o in v.osc.iter_mut().flatten() {
            o.cargar(0, v.tono, v.fuerza, v.suelta, v.inicio, hz_muestreo);
            o.fase = o.avance * (primera - p.inicio * hz_muestreo);
        }
        v
    }

    /// Una nota nueva del mismo canal corta a las que ya terminaron (su cola) y a la del mismo tono
    pub fn cede_ante(&self, p: &Pedido) -> bool {
        self.viva
            && self.prueba == p.prueba
            && (p.prueba || self.canal == p.canal && (self.tono == p.tono || self.fin <= p.en_grilla + 0.001))
    }

    pub fn antiguedad(&self) -> f64 {
        self.inicio
    }

    /// Suma su audio a `sal`, que empieza en la muestra `desde`
    pub fn sumar(&mut self, t: &Tablas, desde: u64, sal: &mut [f32], hz_muestreo: f64) {
        self.viva = false;
        for o in self.osc.iter_mut().flatten() {
            let ruido = matches!(o.o.onda, Onda::Ruido | Onda::Metal);
            let mut i = 0;
            while i < sal.len() && !o.listo {
                let ahora = desde + i as u64;
                if ahora >= o.hasta {
                    o.cargar(o.cuadro + 1, self.tono, self.fuerza, self.suelta, self.inicio, hz_muestreo);
                    continue;
                }
                let n = ((o.hasta - ahora) as usize).min(sal.len() - i);
                let tramo = &mut sal[i..i + n];
                if ruido {
                    let bits = t.bits(o.o.onda);
                    let vuelta = bits.len() as f64 * MUESTRAS_POR_BIT;
                    for s in tramo {
                        *s += leer_bits(bits, o.fase) * o.nivel;
                        o.fase += o.avance;
                        if o.fase >= vuelta {
                            o.fase -= vuelta;
                        }
                    }
                } else {
                    let ciclo = t.ciclo(o.o.onda, o.avance);
                    for s in tramo {
                        *s += leer_ciclo(ciclo, o.fase) * o.nivel;
                        o.fase += o.avance;
                        if o.fase >= 1. {
                            o.fase -= 1.;
                        }
                    }
                }
                i += n;
            }
            self.viva |= !o.listo;
        }
    }
}

fn sostenida(o: &Oscilador, s: f64) -> f64 {
    if s < o.ataque {
        s / o.ataque
    } else {
        o.sostenido + (1. - o.sostenido) * (1. - (s - o.ataque) / o.caida).max(0.)
    }
}

fn envolvente(o: &Oscilador, s: f64, suelta: f64) -> f64 {
    if o.sostenido > 0. && s > suelta {
        sostenida(o, suelta) * (1. - (s - suelta) / o.liberacion).max(0.)
    } else {
        sostenida(o, s)
    }
}

impl Osc {
    /// Tono y volumen de un cuadro
    fn cargar(&mut self, cuadro: usize, tono: u8, fuerza: f64, suelta: f64, inicio: f64, hz_muestreo: f64) {
        let s = cuadro as f64 / CUADROS;
        if s >= self.dura {
            self.listo = true;
            return;
        }
        let o = &self.o;
        let arp = o.arpegio.semitonos();
        let vibrato = if s > 0.15 { o.vibrato * 0.6 * ((s - 0.15) * 38.).sin() } else { 0. };
        let p = tono as f64 + o.semitonos + o.fino / 100. + arp[(cuadro / 2) % arp.len()] + o.barrido * (-s / 0.035).exp() + vibrato;
        self.avance = match o.onda {
            Onda::Metal => (hz(p) * 24. * MUESTRAS_POR_BIT / hz_muestreo).min(64.),
            Onda::Ruido => (11025. * 2f64.powf((p - 60.) / 12.) * MUESTRAS_POR_BIT / hz_muestreo).min(64.),
            _ => hz(p).min(18000.) / hz_muestreo,
        };
        // En el ataque se toma el final del cuadro: si no, el primero sería mudo
        let en = if s < o.ataque { o.ataque.min(s + 1. / CUADROS) } else { s };
        // 4 bits: 15 niveles más el silencio
        self.nivel = (redondear(envolvente(o, en, suelta) * fuerza * 15.) / 15. * 0.5 * o.volumen) as f32;
        self.cuadro = cuadro;
        self.hasta = ((inicio + ((cuadro + 1) as f64 / CUADROS).min(self.dura)) * hz_muestreo).ceil() as u64;
    }
}

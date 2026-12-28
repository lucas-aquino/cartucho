//! El compresor de la salida. Es el mismo algoritmo que usan los navegadores en su
//! DynamicsCompressorNode, para que la mezcla suene igual que en la versión web.
//!
//! Adaptado de DynamicsCompressorKernel, de Chromium.
//! Copyright (C) 2011 Google Inc. Licencia BSD de 3 cláusulas: ver motor/LICENCIAS.txt.

use std::f64::consts::FRAC_PI_2;

const DIVISION: usize = 32;
const DEMORA_MAX: usize = 2048;

fn a_db(x: f64) -> f64 {
    20. * x.log10()
}
fn de_db(x: f64) -> f64 {
    10f64.powf(x / 20.)
}

/// Relación entre lo que entra y lo que sale: lineal, codo suave y recta
struct Curva {
    umbral: f64,
    codo: f64,
    codo_db: f64,
    salida_codo_db: f64,
    pendiente: f64,
    k: f64,
}

impl Curva {
    fn nueva(umbral_db: f64, codo_db: f64, relacion: f64) -> Curva {
        let mut c = Curva {
            umbral: de_db(umbral_db),
            codo: de_db(umbral_db + codo_db),
            codo_db: umbral_db + codo_db,
            salida_codo_db: 0.,
            pendiente: 1. / relacion,
            k: 5.,
        };
        // Busca la curvatura con la que el codo empalma con la recta
        let (mut min, mut max) = (0.1, 10000.);
        for _ in 0..15 {
            if c.pendiente_en(c.codo) < c.pendiente {
                max = c.k
            } else {
                min = c.k
            }
            c.k = f64::sqrt(min * max);
        }
        c.salida_codo_db = a_db(c.en_codo(c.codo));
        c
    }
    fn en_codo(&self, x: f64) -> f64 {
        if x < self.umbral {
            x
        } else {
            self.umbral + (1. - (-self.k * (x - self.umbral)).exp()) / self.k
        }
    }
    fn pendiente_en(&self, x: f64) -> f64 {
        if x < self.umbral {
            return 1.;
        }
        let x2 = x * 1.001;
        (a_db(self.en_codo(x2)) - a_db(self.en_codo(x))) / (a_db(x2) - a_db(x))
    }
    fn aplicar(&self, x: f64) -> f64 {
        if x < self.codo {
            self.en_codo(x)
        } else {
            de_db(self.salida_codo_db + self.pendiente * (a_db(x) - self.codo_db))
        }
    }
}

pub struct Limitador {
    curva: Curva,
    refuerzo: f64,
    cuadros_ataque: f64,
    cuadros_saturado: f64,
    /// Polinomio que alarga la recuperación cuanto más se comprimió
    recupera: [f64; 5],
    detector: f64,
    ganancia: f64,
    mayor_ataque: f64,
    deseada: f64,
    ritmo: f64,
    cuenta: usize,
    demora: Vec<[f32; 2]>,
    escribe: usize,
    atraso: usize,
}

impl Limitador {
    pub fn nuevo(hz: f64) -> Limitador {
        let curva = Curva::nueva(-8., 30., 12.);
        let r = 0.1 * hz;
        let (y1, y2, y3, y4) = (r * 0.09, r * 0.16, r * 0.42, r * 0.98);
        Limitador {
            refuerzo: (1. / curva.aplicar(1.)).powf(0.6),
            curva,
            cuadros_ataque: 0.002 * hz,
            cuadros_saturado: 0.0025 * hz,
            recupera: [
                0.9999999999999998 * y1 + 1.8432219684323923e-16 * y2 - 1.9373394351676423e-16 * y3 + 8.824516011816245e-18 * y4,
                -1.5788320352845888 * y1 + 2.3305837032074286 * y2 - 0.9141194204840429 * y3 + 0.1623677525612032 * y4,
                0.5334142869106424 * y1 - 1.272736789213631 * y2 + 0.9258856042207512 * y3 - 0.18656310191776226 * y4,
                0.08783463138207234 * y1 - 0.1694162967925622 * y2 + 0.08588057951595272 * y3 - 0.00429891410546283 * y4,
                -0.042416883008123074 * y1 + 0.1115693827987602 * y2 - 0.09764676325265872 * y3 + 0.028494263462021576 * y4,
            ],
            detector: 0.,
            ganancia: 1.,
            mayor_ataque: -1.,
            deseada: 0.,
            ritmo: 0.,
            cuenta: 0,
            demora: vec![[0.; 2]; DEMORA_MAX],
            escribe: 0,
            atraso: ((0.006 * hz) as usize).min(DEMORA_MAX - 1),
        }
    }

    /// Cada 32 muestras decide hacia dónde va la ganancia y a qué ritmo
    fn decidir(&mut self) {
        self.deseada = self.detector.asin() / FRAC_PI_2;
        let suelta = self.deseada > self.ganancia;
        let dif = if self.deseada == 0. {
            if suelta {
                -1.
            } else {
                1.
            }
        } else {
            a_db(self.ganancia / self.deseada)
        };
        if suelta {
            self.mayor_ataque = -1.;
            let x = 0.25 * (dif.clamp(-12., 0.) + 12.);
            let cuadros = self.recupera.iter().rev().fold(0., |a, c| a * x + c);
            self.ritmo = de_db(5. / cuadros);
        } else {
            if self.mayor_ataque == -1. || self.mayor_ataque < dif {
                self.mayor_ataque = dif;
            }
            self.ritmo = 1. - (0.25 / self.mayor_ataque.max(0.5)).powf(1. / self.cuadros_ataque);
        }
    }

    pub fn procesar(&mut self, izq: &mut [f32], der: &mut [f32]) {
        for (l, r) in izq.iter_mut().zip(der) {
            if self.cuenta == 0 {
                self.decidir();
                self.cuenta = DIVISION;
            }
            self.cuenta -= 1;
            let entra = l.abs().max(r.abs()) as f64;
            let atenua = if entra <= 0.0001 { 1. } else { self.curva.aplicar(entra) / entra };
            let ritmo = if atenua > self.detector { de_db((-a_db(atenua)).max(2.) / self.cuadros_saturado) - 1. } else { 1. };
            self.detector = (self.detector + (atenua - self.detector) * ritmo).min(1.);
            if self.ritmo < 1. {
                self.ganancia += (self.deseada - self.ganancia) * self.ritmo;
            } else {
                self.ganancia = (self.ganancia * self.ritmo).min(1.);
            }
            let g = (self.refuerzo * (FRAC_PI_2 * self.ganancia).sin()) as f32;
            self.demora[self.escribe] = [*l, *r];
            // Mira 6 ms hacia adelante para llegar a tiempo a los golpes
            let [a, b] = self.demora[(self.escribe + DEMORA_MAX - self.atraso) % DEMORA_MAX];
            self.escribe = (self.escribe + 1) % DEMORA_MAX;
            (*l, *r) = (a * g, b * g);
        }
    }
}

//! El mixer: junta las voces por canal, aplica volumen y paneo, y pasa todo por el limitador.

use super::{Ecualizador, Limitador, Pedido, Tablas, Voz};
use crate::proyecto::{Canal, MAX_CANALES};
use std::f64::consts::FRAC_PI_4;

/// Muestras que se calculan de una vez, como mucho
pub const BLOQUE: usize = 64;
const VOCES: usize = 256;

#[derive(Clone, Copy, Default)]
struct Salida {
    izq: f32,
    der: f32,
}

pub struct Mezcla {
    hz: f64,
    tablas: Tablas,
    voces: Vec<Voz>,
    limitador: Limitador,
    ecualizadores: [Ecualizador; MAX_CANALES],
    /// Los de cada oscilador
    de_osc: [[Ecualizador; 3]; MAX_CANALES],
    ahora: [Salida; MAX_CANALES],
    meta: [Salida; MAX_CANALES],
    master: f32,
    meta_master: f32,
    suaviza: f32,
    picos: [f32; MAX_CANALES],
    reloj: Option<(f64, f64)>,
}

impl Mezcla {
    pub fn nueva(hz: f64) -> Mezcla {
        Mezcla {
            hz,
            tablas: Tablas::default(),
            voces: vec![Voz::LIBRE; VOCES],
            limitador: Limitador::nuevo(hz),
            ecualizadores: Default::default(),
            de_osc: Default::default(),
            ahora: Default::default(),
            meta: Default::default(),
            master: 0.,
            meta_master: 0.,
            suaviza: (1. - (-1. / (0.004 * hz)).exp()) as f32,
            picos: [0.; MAX_CANALES],
            reloj: None,
        }
    }

    /// Volúmenes y paneos. `de_golpe`: sin la transición suave, para antes de empezar a sonar
    pub fn ajustar(&mut self, canales: &[Canal], master: f64, de_golpe: bool) {
        for (m, c) in self.meta.iter_mut().zip(canales) {
            let (a, v) = ((c.paneo + 1.) * FRAC_PI_4, c.volumen * c.volumen);
            *m = Salida { izq: (a.cos() * v) as f32, der: (a.sin() * v) as f32 };
        }
        for (e, c) in self.ecualizadores.iter_mut().zip(canales) {
            e.ajustar(&c.bandas, self.hz);
        }
        for (l, c) in self.de_osc.iter_mut().zip(canales) {
            for (e, o) in l.iter_mut().zip(&c.osciladores) {
                e.ajustar(&o.bandas, self.hz);
            }
        }
        self.meta_master = (master * 1.2) as f32;
        if de_golpe {
            self.ahora = self.meta;
            self.master = self.meta_master;
        }
    }

    pub fn sonar(&mut self, p: &Pedido) {
        // Con legato, la nota que sigue toma la voz de la que está sonando: la de tono más cercano
        let distancia = |v: &Voz| v.tono().abs_diff(p.tono);
        let sigue = (0..VOCES).filter(|i| self.voces[*i].se_liga_con(p)).min_by_key(|i| distancia(&self.voces[*i]));
        for (i, v) in self.voces.iter_mut().enumerate() {
            if sigue != Some(i) && v.cede_ante(p) {
                v.viva = false;
            }
        }
        if let Some(i) = sigue {
            self.voces[i].ligar(p, self.hz);
            return;
        }
        // Si no queda ninguna libre, cede la más antigua
        let i = self
            .voces
            .iter()
            .position(|v| !v.viva)
            .unwrap_or_else(|| (0..VOCES).min_by(|a, b| self.voces[*a].antiguedad().total_cmp(&self.voces[*b].antiguedad())).unwrap());
        self.voces[i] = Voz::nueva(p, self.hz);
    }

    /// Se levantó una tecla
    pub fn soltar(&mut self, tono: u8, ahora: f64) {
        self.voces.iter_mut().for_each(|v| v.soltar(tono, ahora));
    }

    /// Golpe del metrónomo, que va aparte de los canales
    pub fn golpe(&mut self, inicio: f64, fuerte: bool) {
        self.reloj = Some((inicio, if fuerte { 2093. } else { 1397. }));
    }

    pub fn callar(&mut self) {
        self.voces.iter_mut().for_each(|v| v.viva = false);
        self.ecualizadores.iter_mut().chain(self.de_osc.iter_mut().flatten()).for_each(Ecualizador::callar);
        self.reloj = None;
    }

    pub fn en_silencio(&self) -> bool {
        !self.voces.iter().any(|v| v.viva)
    }

    /// El mayor nivel de cada canal desde la última consulta
    pub fn picos(&mut self) -> [f32; MAX_CANALES] {
        std::mem::take(&mut self.picos)
    }

    /// Calcula hasta `BLOQUE` muestras, a partir de la muestra `desde`
    pub fn llenar(&mut self, desde: u64, izq: &mut [f32], der: &mut [f32]) {
        let n = izq.len();
        izq.fill(0.);
        der.fill(0.);
        for c in 0..MAX_CANALES {
            let mut mono = [0f32; BLOQUE];
            let mut hay = false;
            let mut propios = [[0f32; BLOQUE]; 3];
            let mut aparte = [None, None, None];
            for ((a, p), e) in aparte.iter_mut().zip(&mut propios).zip(&self.de_osc[c]) {
                if e.actua() {
                    *a = Some(&mut p[..n]);
                    hay |= e.resuena();
                }
            }
            for v in self.voces.iter_mut().filter(|v| v.viva && v.canal == c) {
                v.sumar(&self.tablas, desde, &mut mono[..n], &mut aparte, self.hz);
                hay = true;
            }
            if hay {
                for (a, e) in aparte.iter_mut().zip(&mut self.de_osc[c]) {
                    if let Some(a) = a {
                        e.procesar(a);
                        mono.iter_mut().zip(a.iter()).for_each(|(m, x)| *m += x);
                    }
                }
            }
            let (s, m) = (&mut self.ahora[c], self.meta[c]);
            if hay || self.ecualizadores[c].resuena() {
                self.ecualizadores[c].procesar(&mut mono[..n]);
            } else {
                *s = m;
                continue;
            }
            for i in 0..n {
                s.izq += (m.izq - s.izq) * self.suaviza;
                s.der += (m.der - s.der) * self.suaviza;
                izq[i] += mono[i] * s.izq;
                der[i] += mono[i] * s.der;
            }
            let pico = mono[..n].iter().fold(0f32, |a, x| a.max(x.abs())) * m.izq.hypot(m.der);
            self.picos[c] = self.picos[c].max(pico);
        }
        if let Some((inicio, hz)) = self.reloj {
            for i in 0..n {
                let s = (desde + i as u64) as f64 / self.hz - inicio;
                if s >= 0.06 {
                    self.reloj = None;
                    break;
                }
                let g = 0.16 * (0.001f64 / 0.16).powf((s / 0.05).clamp(0., 1.));
                let x = if (s.max(0.) * hz).fract() < 0.5 { g } else { -g } as f32;
                izq[i] += x;
                der[i] += x;
            }
        }
        for i in 0..n {
            self.master += (self.meta_master - self.master) * self.suaviza;
            izq[i] *= self.master;
            der[i] *= self.master;
        }
        self.limitador.procesar(izq, der);
    }
}

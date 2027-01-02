//! Las formas de onda, calculadas una sola vez al crear el motor.

use crate::proyecto::Onda;
use std::f64::consts::PI;

const TAM: usize = 2048;
const ARMONICOS: usize = 63;
/// Cada bit de ruido dura 4 muestras, y entre uno y otro se interpola
pub const MUESTRAS_POR_BIT: f64 = 4.;

pub struct Tablas {
    /// Por onda y cantidad de armónicos: así ninguna pasa de la mitad de la frecuencia de
    /// muestreo, que es lo que haría chillar a las notas agudas.
    ciclos: Vec<Vec<f32>>,
    ruido: Vec<f32>,
    metal: Vec<f32>,
}

/// Un ciclo en 32 escalones, como los generadores de las consolas
fn escalon(onda: usize, i: usize) -> f64 {
    let pulso = |n| if i < n { 1. } else { -1. };
    match onda {
        0 => pulso(4),
        1 => pulso(8),
        2 => pulso(16),
        3 => (if i < 16 { i } else { 31 - i }) as f64 / 7.5 - 1.,
        _ => (i / 4) as f64 / 3.5 - 1.,
    }
}

/// Registro de desplazamiento de 15 bits
fn lfsr(toma: u32, n: usize) -> Vec<f32> {
    let mut r = 1u32;
    (0..n)
        .map(|_| {
            let f = (r ^ (r >> toma)) & 1;
            r = (r >> 1) | (f << 14);
            if r & 1 == 1 {
                0.8
            } else {
                -0.8
            }
        })
        .collect()
}

impl Default for Tablas {
    fn default() -> Self {
        let mut ciclos = Vec::with_capacity(5 * ARMONICOS + 1);
        for onda in 0..5 {
            let mut suma = vec![0f64; TAM];
            for k in 1..=ARMONICOS {
                let (mut re, mut im) = (0., 0.);
                for i in 0..32 {
                    let a = 2. * PI * k as f64 * (i as f64 + 0.5) / 32.;
                    re += escalon(onda, i) * a.cos() / 16.;
                    im += escalon(onda, i) * a.sin() / 16.;
                }
                let x = PI * k as f64 / 32.;
                let sinc = x.sin() / x;
                for (j, v) in suma.iter_mut().enumerate() {
                    let a = 2. * PI * ((k * j) % TAM) as f64 / TAM as f64;
                    *v += sinc * (re * a.cos() + im * a.sin());
                }
                // Una muestra más, igual a la primera, para interpolar sin preguntar por el final
                ciclos.push(suma.iter().chain(&suma[..1]).map(|v| *v as f32).collect());
            }
        }
        // La senoidal es lisa: con 32 escalones chillaría. No tiene armónicos que sacar
        ciclos.push((0..=TAM).map(|i| (2. * PI * (i % TAM) as f64 / TAM as f64).sin() as f32).collect());
        Tablas { ciclos, ruido: lfsr(1, 32767), metal: lfsr(6, 93) }
    }
}

impl Tablas {
    /// La tabla de una onda con tono. `paso` es qué parte del ciclo avanza por muestra.
    pub(super) fn ciclo(&self, onda: Onda, paso: f64) -> &[f32] {
        if onda == Onda::Senoidal {
            return &self.ciclos[5 * ARMONICOS];
        }
        let k = ((0.5 / paso) as usize).clamp(1, ARMONICOS);
        &self.ciclos[onda as usize * ARMONICOS + k - 1]
    }
    pub(super) fn bits(&self, onda: Onda) -> &[f32] {
        if onda == Onda::Metal {
            &self.metal
        } else {
            &self.ruido
        }
    }
}

#[inline]
pub(super) fn leer_ciclo(t: &[f32], fase: f64) -> f32 {
    let x = fase * TAM as f64;
    let i = x as usize;
    let f = (x - i as f64) as f32;
    t[i] + (t[i + 1] - t[i]) * f
}

/// `pos` en muestras de la tabla, con cada bit repetido
#[inline]
pub(super) fn leer_bits(t: &[f32], pos: f64) -> f32 {
    let i = pos as usize;
    let bit = |i: usize| t[(i / MUESTRAS_POR_BIT as usize) % t.len()];
    let (a, b) = (bit(i), bit(i + 1));
    a + (b - a) * (pos - i as f64) as f32
}

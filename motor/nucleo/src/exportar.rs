//! Del proyecto a un archivo. Usa el mismo motor que se escucha.

use crate::{secuenciador::largo, Motor, Proyecto, Que};
use std::sync::Arc;

/// Calcula el audio de a partes, para que quien exporta pueda mostrar el avance
pub struct Mezclado {
    motor: Motor,
    audio: [Vec<f32>; 2],
    hechas: usize,
}

impl Mezclado {
    /// Una vuelta completa, con lugar para que se apague la última nota
    pub fn nuevo(p: Arc<Proyecto>, que: Que, hz: u32) -> Mezclado {
        let n = ((largo(&p, que) as f64 * 15. / p.bpm + 3.2) * hz as f64).ceil() as usize;
        let mut motor = Motor::nuevo(hz, p);
        motor.tocar(que, 0, false);
        Mezclado { motor, audio: [vec![0.; n], vec![0.; n]], hechas: 0 }
    }
    /// Calcula hasta `n` muestras más. Devuelve qué parte del total lleva, de 0 a 1
    pub fn avanzar(&mut self, n: usize) -> f64 {
        let (a, total) = (self.hechas, self.audio[0].len());
        let b = (a + n).min(total);
        let [izq, der] = &mut self.audio;
        self.motor.llenar(&mut izq[a..b], &mut der[a..b]);
        self.hechas = b;
        b as f64 / total as f64
    }
    pub fn terminar(mut self) -> [Vec<f32>; 2] {
        self.avanzar(usize::MAX - self.hechas);
        self.audio
    }
}

pub fn mezclar(p: &Arc<Proyecto>, que: Que, hz: u32) -> [Vec<f32>; 2] {
    Mezclado::nuevo(p.clone(), que, hz).terminar()
}

/// Saca el silencio del final, dejando que termine de sonar la última nota
pub fn recortar(a: &mut [Vec<f32>; 2]) {
    let fin = a.iter().filter_map(|x| x.iter().rposition(|v| v.abs() >= 2e-4)).max().map_or(1, |i| i + 1);
    let fin = (fin + 4410).min(a[0].len());
    a.iter_mut().for_each(|x| x.truncate(fin));
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Bits {
    B16,
    B24,
}

pub fn wav(canales: &[Vec<f32>], hz: u32, bits: Bits) -> Vec<u8> {
    let b = if bits == Bits::B16 { 2 } else { 3 };
    let (n, largo) = (canales.len(), canales[0].len());
    let tam = (largo * n * b) as u32;
    let mut o = Vec::with_capacity(44 + tam as usize);
    o.extend(b"RIFF");
    o.extend((36 + tam).to_le_bytes());
    o.extend(b"WAVEfmt ");
    o.extend(16u32.to_le_bytes());
    o.extend(1u16.to_le_bytes());
    o.extend((n as u16).to_le_bytes());
    o.extend(hz.to_le_bytes());
    o.extend((hz * (n * b) as u32).to_le_bytes());
    o.extend(((n * b) as u16).to_le_bytes());
    o.extend((b as u16 * 8).to_le_bytes());
    o.extend(b"data");
    o.extend(tam.to_le_bytes());
    for i in 0..largo {
        for c in canales {
            let v = c[i].clamp(-1., 1.) as f64;
            match bits {
                Bits::B16 => o.extend(((v * 32767.) as i16).to_le_bytes()),
                Bits::B24 => o.extend(&((v * 8388607.).round() as i32).to_le_bytes()[..3]),
            }
        }
    }
    o
}

pub fn a_mono([izq, der]: &[Vec<f32>; 2]) -> Vec<f32> {
    izq.iter().zip(der).map(|(a, b)| (a + b) / 2.).collect()
}

//! Ecualizador de tres bandas: graves y agudos en escalón, medios en campana (las fórmulas de
//! Robert Bristow-Johnson).

use crate::proyecto::Bandas;
use std::f64::consts::{FRAC_1_SQRT_2, PI};

/// Dónde actúa cada banda, en Hz. El gráfico de la app usa estas mismas
pub const GRAVES: f64 = 250.;
pub const MEDIOS: f64 = 1000.;
pub const AGUDOS: f64 = 4000.;
/// Qué tan angosta es la campana de los medios
pub const ANCHO: f64 = 0.7;

#[derive(Clone, Copy, Default)]
struct Filtro {
    b: [f64; 3],
    a: [f64; 2],
    z: [f64; 2],
}

impl Filtro {
    fn ajustar(&mut self, banda: usize, db: f64, hz: f64) {
        let g = 10f64.powf(db / 40.);
        let w = 2. * PI * [GRAVES, MEDIOS, AGUDOS][banda] / hz;
        let (s, c) = w.sin_cos();
        let (b, a) = if banda == 1 {
            let al = s / (2. * ANCHO);
            ([1. + al * g, -2. * c, 1. - al * g], [1. + al / g, -2. * c, 1. - al / g])
        } else {
            // Los agudos son los graves dados vuelta
            let (c, v) = if banda == 0 { (c, 1.) } else { (-c, -1.) };
            let r = 2. * g.sqrt() * s * FRAC_1_SQRT_2;
            let (mas, menos) = (g + 1., g - 1.);
            (
                [g * (mas - menos * c + r), v * 2. * g * (menos - mas * c), g * (mas - menos * c - r)],
                [mas + menos * c + r, v * -2. * (menos + mas * c), mas + menos * c - r],
            )
        };
        self.b = b.map(|x| x / a[0]);
        self.a = [a[1] / a[0], a[2] / a[0]];
    }

    #[inline]
    fn pasar(&mut self, x: f64) -> f64 {
        let y = self.b[0] * x + self.z[0];
        self.z = [self.b[1] * x - self.a[0] * y + self.z[1], self.b[2] * x - self.a[1] * y];
        y
    }
}

#[derive(Clone, Copy, Default)]
pub struct Ecualizador {
    db: Bandas,
    filtros: [Filtro; 3],
}

impl Ecualizador {
    pub fn ajustar(&mut self, db: &Bandas, hz: f64) {
        for (i, f) in self.filtros.iter_mut().enumerate() {
            if db[i] != self.db[i] {
                f.ajustar(i, db[i], hz);
                if db[i] == 0. {
                    f.z = [0.; 2];
                }
            }
        }
        self.db = *db;
    }

    /// Las bandas en 0 no tocan el sonido
    pub fn procesar(&mut self, a: &mut [f32]) {
        for (f, _) in self.filtros.iter_mut().zip(self.db).filter(|x| x.1 != 0.) {
            a.iter_mut().for_each(|x| *x = f.pasar(*x as f64) as f32);
        }
    }

    /// Si todavía queda algo por salir después de la última nota
    pub fn resuena(&self) -> bool {
        self.filtros.iter().zip(self.db).any(|(f, db)| db != 0. && f.z.iter().any(|z| z.abs() > 1e-5))
    }

    pub fn callar(&mut self) {
        self.filtros.iter_mut().for_each(|f| f.z = [0.; 2]);
    }
}

#[cfg(test)]
mod pruebas {
    use super::*;

    /// Cuánto sube un tono puro, en decibeles
    fn mide(db: Bandas, hz: f64) -> f64 {
        let mut e = Ecualizador::default();
        e.ajustar(&db, 48000.);
        let x: Vec<f32> = (0..48000).map(|i| (2. * PI * hz * i as f64 / 48000.).sin() as f32).collect();
        let mut y = x.clone();
        e.procesar(&mut y);
        let n = |a: &[f32]| a[24000..].iter().map(|v| (*v as f64).powi(2)).sum::<f64>();
        10. * (n(&y) / n(&x)).log10()
    }

    #[test]
    fn cada_banda_mueve_lo_suyo() {
        let cerca = |a: f64, b: f64| assert!((a - b).abs() < 0.6, "{a} {b}");
        for db in [12., -12., 5.] {
            cerca(mide([db, 0., 0.], 40.), db);
            cerca(mide([db, 0., 0.], 4000.), 0.);
            cerca(mide([0., db, 0.], MEDIOS), db);
            cerca(mide([0., db, 0.], 40.), 0.);
            cerca(mide([0., 0., db], 15000.), db);
            cerca(mide([0., 0., db], 250.), 0.);
        }
        assert_eq!(mide([0.; 3], 700.), 0.);
    }
}

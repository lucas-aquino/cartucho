//! Ecualizador de tres bandas, cada una con su tipo y su frecuencia (las fórmulas de Robert
//! Bristow-Johnson). El gráfico de la app usa estas mismas.

use crate::proyecto::{Banda, Bandas, Tipo, BANDAS};
use std::f64::consts::PI;

#[derive(Clone, Copy, Default)]
struct Filtro {
    b: [f64; 3],
    a: [f64; 2],
    z: [f64; 2],
}

impl Filtro {
    fn ajustar(&mut self, x: &Banda, hz: f64) {
        let g = 10f64.powf(x.db / 40.);
        let (s, c) = (2. * PI * x.hz.min(hz * 0.45) / hz).sin_cos();
        let al = s / (2. * x.q);
        let (b, a) = match x.tipo {
            Tipo::Campana => ([1. + al * g, -2. * c, 1. - al * g], [1. + al / g, -2. * c, 1. - al / g]),
            Tipo::Muesca => ([1., -2. * c, 1.], [1. + al, -2. * c, 1. - al]),
            // De cada par, uno es el otro dado vuelta
            Tipo::CorteGraves | Tipo::CorteAgudos => {
                let v = if x.tipo == Tipo::CorteGraves { 1. } else { -1. };
                let k = 1. + c * v;
                ([k / 2., -v * k, k / 2.], [1. + al, -2. * c, 1. - al])
            }
            Tipo::Graves | Tipo::Agudos => {
                let v = if x.tipo == Tipo::Graves { 1. } else { -1. };
                let (c, r) = (c * v, 2. * g.sqrt() * al);
                let (mas, menos) = (g + 1., g - 1.);
                (
                    [g * (mas - menos * c + r), v * 2. * g * (menos - mas * c), g * (mas - menos * c - r)],
                    [mas + menos * c + r, v * -2. * (menos + mas * c), mas + menos * c - r],
                )
            }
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

/// Las que en 0 dB no tocan el sonido ni se calculan
fn actua(b: &Banda) -> bool {
    b.db != 0. || !matches!(b.tipo, Tipo::Graves | Tipo::Campana | Tipo::Agudos)
}

#[derive(Clone, Copy)]
pub struct Ecualizador {
    bandas: Bandas,
    filtros: [Filtro; 3],
}

impl Default for Ecualizador {
    fn default() -> Ecualizador {
        Ecualizador { bandas: BANDAS, filtros: Default::default() }
    }
}

impl Ecualizador {
    pub fn ajustar(&mut self, bandas: &Bandas, hz: f64) {
        for ((f, antes), b) in self.filtros.iter_mut().zip(&self.bandas).zip(bandas) {
            if b != antes {
                f.ajustar(b, hz);
                if !actua(b) {
                    f.z = [0.; 2];
                }
            }
        }
        self.bandas = *bandas;
    }

    pub fn actua(&self) -> bool {
        self.bandas.iter().any(actua)
    }

    pub fn procesar(&mut self, a: &mut [f32]) {
        for (f, _) in self.filtros.iter_mut().zip(&self.bandas).filter(|x| actua(x.1)) {
            a.iter_mut().for_each(|x| *x = f.pasar(*x as f64) as f32);
        }
    }

    /// Si todavía queda algo por salir después de la última nota
    pub fn resuena(&self) -> bool {
        self.filtros.iter().zip(&self.bandas).any(|(f, b)| actua(b) && f.z.iter().any(|z| z.abs() > 1e-5))
    }

    pub fn callar(&mut self) {
        self.filtros.iter_mut().for_each(|f| f.z = [0.; 2]);
    }
}

#[cfg(test)]
mod pruebas {
    use super::*;

    /// Cuánto sube un tono puro, en decibeles
    fn mide(bandas: Bandas, hz: f64) -> f64 {
        let mut e = Ecualizador::default();
        e.ajustar(&bandas, 48000.);
        let x: Vec<f32> = (0..48000).map(|i| (2. * PI * hz * i as f64 / 48000.).sin() as f32).collect();
        let mut y = x.clone();
        e.procesar(&mut y);
        let n = |a: &[f32]| a[24000..].iter().map(|v| (*v as f64).powi(2)).sum::<f64>();
        10. * (n(&y) / n(&x)).log10()
    }
    fn cerca(a: f64, b: f64) {
        assert!((a - b).abs() < 0.6, "{a} {b}");
    }
    fn una(tipo: Tipo, hz: f64, db: f64, q: f64) -> Bandas {
        [Banda { tipo, hz, db, q }, BANDAS[1], BANDAS[2]]
    }

    #[test]
    fn cada_banda_mueve_lo_suyo() {
        for db in [12., -12., 5.] {
            for donde in [200., 1000., 3000.] {
                let b = una(Tipo::Graves, donde, db, 0.7);
                cerca(mide(b, donde / 20.), db);
                cerca(mide(b, donde), db / 2.);
                cerca(mide(b, 20000.), 0.);
                let b = una(Tipo::Campana, donde, db, 1.);
                cerca(mide(b, donde), db);
                cerca(mide(b, donde / 30.), 0.);
                let b = una(Tipo::Agudos, donde, db, 0.7);
                cerca(mide(b, 20000.), db);
                cerca(mide(b, donde / 20.), 0.);
            }
        }
        assert_eq!(mide(BANDAS, 700.), 0.);
    }

    #[test]
    fn los_cortes_sacan_su_lado() {
        let b = una(Tipo::CorteGraves, 1000., 9., 0.707);
        cerca(mide(b, 1000.), -3.);
        cerca(mide(b, 8000.), 0.);
        assert!(mide(b, 100.) < -38.);
        let b = una(Tipo::CorteAgudos, 1000., 0., 4.);
        // La resonancia levanta el borde
        cerca(mide(b, 1000.), 12.);
        cerca(mide(b, 50.), 0.);
        assert!(mide(b, 10000.) < -38.);
        let b = una(Tipo::Muesca, 1000., 0., 1.);
        assert!(mide(b, 1000.) < -40.);
        cerca(mide(b, 60.), 0.);
    }
}

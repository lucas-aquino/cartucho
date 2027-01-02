//! Una curva de puntos unidos por tramos, que se pueden combar. La usan las envolventes y el LFO.

use crate::proyecto::{campo, numero, numero_json};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

pub const MAX_PUNTOS: usize = 16;
/// Lo más que puede durar un tramo, en segundos
pub const MAX_TRAMO: f64 = 8.;
/// Cuánto se comba un tramo con curvatura 1. El gráfico de la app usa la misma cuenta
const COMBA: f64 = 8.;

#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Punto {
    /// Lo que tarda en llegar desde el punto anterior
    pub tarda: f64,
    /// De 0 a 1
    pub valor: f64,
    /// Del tramo que llega hasta él, de -1 a 1. Positiva: se mueve rápido al principio
    pub comba: f64,
}

/// Para qué es la curva: cambia lo que puede tener
#[derive(Clone, Copy, PartialEq)]
pub enum Clase {
    /// El volumen de un oscilador: siempre termina en silencio
    Volumen,
    Libre,
    /// Una vuelta del LFO: los tramos suman 1
    Vuelta,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Curva {
    puntos: [Punto; MAX_PUNTOS],
    cuantos: usize,
    /// El punto en el que espera mientras dure la nota. Sin él, la curva pasa entera: un golpe
    sostiene: Option<usize>,
}

impl Curva {
    pub const VACIA: Curva = Curva { puntos: [Punto { tarda: 0., valor: 0., comba: 0. }; MAX_PUNTOS], cuantos: 1, sostiene: None };

    pub fn nueva(l: &[(f64, f64, f64)], sostiene: Option<usize>) -> Curva {
        let mut c = Curva { cuantos: l.len().clamp(1, MAX_PUNTOS), sostiene, ..Curva::VACIA };
        for (p, (tarda, valor, comba)) in c.puntos.iter_mut().zip(l) {
            *p = Punto { tarda: *tarda, valor: *valor, comba: *comba };
        }
        c
    }

    /// Con sostenido 0 es un golpe: ataque y caída completos, dure lo que dure la nota
    pub fn adsr(ataque: f64, caida: f64, sostenido: f64, liberacion: f64) -> Curva {
        let l = [(0., 0., 0.), (ataque, 1., 0.), (caida, sostenido, 0.), (liberacion, 0., 0.)];
        if sostenido > 0. {
            Curva::nueva(&l, Some(2))
        } else {
            Curva::nueva(&l[..3], None)
        }
    }

    /// Las ondas que se elegían antes de poder dibujarlas
    pub fn onda(clave: &str) -> Option<Curva> {
        const C: f64 = 0.22;
        Some(match clave {
            "sin" => Curva::nueva(&[(0., 0.5, 0.), (0.25, 1., C), (0.25, 0.5, -C), (0.25, 0., C), (0.25, 0.5, -C)], None),
            "tri" => Curva::nueva(&[(0., 0.5, 0.), (0.25, 1., 0.), (0.5, 0., 0.), (0.25, 0.5, 0.)], None),
            "sq" => Curva::nueva(&[(0., 1., 0.), (0.5, 1., 0.), (0., 0., 0.), (0.5, 0., 0.)], None),
            "saw" => Curva::nueva(&[(0., 0., 0.), (1., 1., 0.)], None),
            // Ocho escalones desparejos
            "rnd" => {
                let mut l = vec![];
                for v in [0.7, 0.2, 0.95, 0.45, 0.05, 0.8, 0.35, 0.6] {
                    l.extend([(0., v, 0.), (0.125, v, 0.)]);
                }
                Curva::nueva(&l, None)
            }
            _ => return None,
        })
    }

    pub fn de_valor(x: &Value, clase: Clase) -> Option<Curva> {
        let l: Vec<&Vec<Value>> = campo(x, "p").as_array()?.iter().filter_map(Value::as_array).take(MAX_PUNTOS).collect();
        if l.len() < 2 {
            return None;
        }
        let mut c = Curva { cuantos: l.len(), ..Curva::VACIA };
        for (p, v) in c.puntos.iter_mut().zip(&l) {
            let n = |i: usize, min, max| numero(v.get(i).unwrap_or(&Value::Null), min, max, 0.);
            *p = Punto { tarda: n(0, 0., MAX_TRAMO), valor: n(1, 0., 1.), comba: n(2, -1., 1.) };
        }
        c.puntos[0].tarda = 0.;
        c.puntos[0].comba = 0.;
        let ultimo = c.cuantos - 1;
        c.sostiene = campo(x, "sus").as_u64().map(|k| k as usize).filter(|k| *k < ultimo && clase != Clase::Vuelta);
        match clase {
            Clase::Volumen => c.puntos[ultimo].valor = 0.,
            Clase::Libre => {}
            Clase::Vuelta => {
                let total = c.tramos(0);
                if total <= 0. {
                    return None;
                }
                if (total - 1.).abs() > 1e-6 {
                    c.puntos.iter_mut().for_each(|p| p.tarda /= total);
                }
            }
        }
        Some(c)
    }

    pub fn a_valor(&self) -> Value {
        let p: Vec<Value> = self.puntos().iter().map(|p| json!([p.tarda, p.valor, p.comba].map(numero_json))).collect();
        json!({"p": p, "sus": self.sostiene})
    }

    pub fn puntos(&self) -> &[Punto] {
        &self.puntos[..self.cuantos]
    }

    pub fn sostiene(&self) -> bool {
        self.sostiene.is_some()
    }

    /// Lo que se entiende de la curva como ataque, caída, sostenido y, si sostiene, liberación. Es
    /// exacto para las que salen de `adsr`.
    pub fn como_adsr(&self) -> (f64, f64, f64, Option<f64>) {
        let hasta = self.sostiene.unwrap_or(self.cuantos - 1);
        let mut pico = 0;
        for i in 1..=hasta {
            if self.puntos[i].valor > self.puntos[pico].valor {
                pico = i;
            }
        }
        let suma = |a: usize, b: usize| self.puntos[a..b].iter().fold(0., |t, p| t + p.tarda);
        (
            suma(1, pico + 1).clamp(0., 1.),
            suma(pico + 1, hasta + 1).clamp(0.03, 2.),
            self.sostiene.map_or(0., |k| self.puntos[k].valor),
            self.sostiene.map(|k| self.tramos(k).clamp(0.01, 2.)),
        )
    }

    /// Cuánto duran los tramos que siguen a un punto
    fn tramos(&self, desde: usize) -> f64 {
        self.puntos()[desde + 1..].iter().fold(0., |t, p| t + p.tarda)
    }

    /// Cuánto dura en total una nota que se suelta en ese momento
    pub fn dura(&self, suelta: f64) -> f64 {
        match self.sostiene {
            Some(k) => suelta + self.tramos(k),
            None => self.tramos(0),
        }
    }

    /// Cuánto sube desde el principio, si es lo primero que hace
    pub fn ataque(&self) -> f64 {
        if self.cuantos > 1 && self.puntos[1].valor > self.puntos[0].valor {
            self.puntos[1].tarda
        } else {
            0.
        }
    }

    /// El valor a `s` segundos, sin esperar en ningún lado
    pub fn en(&self, s: f64) -> f64 {
        self.recorrer(self.puntos[0].valor, 0, s)
    }

    /// El valor a `s` segundos de una nota que se suelta en `suelta`
    pub fn con_nota(&self, s: f64, suelta: f64) -> f64 {
        let Some(k) = self.sostiene else { return self.en(s) };
        let antes = |s: f64| {
            let hasta = Curva { cuantos: k + 1, ..*self };
            hasta.en(s)
        };
        // Al soltar sigue desde donde haya llegado
        if s > suelta {
            self.recorrer(antes(suelta), k, s - suelta)
        } else {
            antes(s)
        }
    }

    fn recorrer(&self, mut desde: f64, punto: usize, s: f64) -> f64 {
        let mut t = 0.;
        for p in &self.puntos()[punto + 1..] {
            if s < t + p.tarda {
                let x = combar((s - t) / p.tarda, p.comba);
                return if p.valor > desde { desde + (p.valor - desde) * x } else { p.valor + (desde - p.valor) * (1. - x) };
            }
            t += p.tarda;
            desde = p.valor;
        }
        desde
    }
}

fn combar(x: f64, comba: f64) -> f64 {
    let k = comba * COMBA;
    if k.abs() < 1e-3 {
        x
    } else {
        (1. - (-k * x).exp()) / (1. - (-k).exp())
    }
}

#[cfg(test)]
mod pruebas {
    use super::*;

    #[test]
    fn sostiene_y_suelta_desde_donde_este() {
        let c = Curva::adsr(0.1, 0.2, 0.5, 0.4);
        let cerca = |a: f64, b: f64| assert!((a - b).abs() < 1e-9, "{a} {b}");
        cerca(c.con_nota(0.05, 1.), 0.5);
        cerca(c.con_nota(0.2, 1.), 0.75);
        cerca(c.con_nota(0.9, 1.), 0.5);
        cerca(c.con_nota(1.2, 1.), 0.25);
        // Se suelta en pleno ataque
        cerca(c.con_nota(0.25, 0.05), 0.25);
        cerca(c.dura(1.), 1.4);
        assert_eq!(c.como_adsr(), (0.1, 0.2, 0.5, Some(0.4)));
        let golpe = Curva::adsr(0., 0.3, 0., 0.05);
        assert!(!golpe.sostiene());
        assert_eq!((golpe.en(0.), golpe.dura(9.), golpe.como_adsr()), (1., 0.3, (0., 0.3, 0., None)));
    }

    #[test]
    fn corrige_lo_que_venga_mal() {
        let c = Curva::de_valor(&json!({"p": [[5, 2, 0], ["a", -1], [99, 1, 7]], "sus": 2}), Clase::Volumen).unwrap();
        assert_eq!(c.a_valor(), json!({"p": [[0, 1, 0], [0, 0, 0], [8, 0, 1]], "sus": null}));
        for x in [json!(null), json!({"p": [[0, 1, 0]]}), json!({"p": 3})] {
            assert!(Curva::de_valor(&x, Clase::Libre).is_none());
        }
        let v = Curva::de_valor(&json!({"p": [[0, 0, 0], [3, 1, 0], [1, 0, 0]]}), Clase::Vuelta).unwrap();
        assert_eq!((v.en(0.75), v.tramos(0)), (1., 1.));
        assert_eq!(Curva::de_valor(&v.a_valor(), Clase::Vuelta), Some(v));
    }

    #[test]
    fn la_senoidal_se_parece() {
        let c = Curva::onda("sin").unwrap();
        for i in 0..100 {
            let x = i as f64 / 100.;
            assert!((c.en(x) * 2. - 1. - (x * std::f64::consts::TAU).sin()).abs() < 0.07, "{x}");
        }
    }
}

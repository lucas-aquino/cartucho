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

    /// Media vuelta del LFO. La otra media sale de esta: ver [`Curva::vuelta`]
    pub fn media(clave: &str) -> Option<Curva> {
        const C: f64 = 0.22;
        Some(match clave {
            "sin" => Curva::nueva(&[(0., 0., 0.), (0.5, 1., C), (0.5, 0., -C)], None),
            "tri" => Curva::nueva(&[(0., 0., 0.), (0.5, 1., 0.), (0.5, 0., 0.)], None),
            "sq" => Curva::nueva(&[(0., 1., 0.), (1., 1., 0.)], None),
            "saw" => Curva::nueva(&[(0., 0., 0.), (1., 1., 0.)], None),
            // La que era al azar: escalones desparejos
            "rnd" => {
                let mut l = vec![];
                for v in [0.4, 1., 0.1, 0.7] {
                    l.extend([(0., v, 0.), (0.25, v, 0.)]);
                }
                Curva::nueva(&l, None)
            }
            _ => return None,
        })
    }

    /// El LFO en una parte de la vuelta, de -1 a 1. La segunda mitad es la primera dada vuelta en
    /// los dos sentidos: así media onda alcanza para una senoidal, una cuadrada o una sierra.
    pub fn vuelta(&self, x: f64) -> f64 {
        if x < 0.5 {
            self.en(x * 2.)
        } else {
            -self.en(2. - x * 2.)
        }
    }

    fn leer(x: &Value) -> Option<Curva> {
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
        c.sostiene = campo(x, "sus").as_u64().map(|k| k as usize).filter(|k| *k < c.cuantos - 1);
        Some(c)
    }

    /// Los tramos suman 1
    pub fn media_de_valor(x: &Value) -> Option<Curva> {
        let mut c = Curva { sostiene: None, ..Curva::leer(x)? };
        let total = c.tramos(0);
        if total <= 0. {
            return None;
        }
        if (total - 1.).abs() > 1e-6 {
            c.puntos.iter_mut().for_each(|p| p.tarda /= total);
        }
        Some(c)
    }

    /// De cuando se dibujaba la vuelta entera: se queda con la primera mitad
    pub fn media_de_entera(x: &Value) -> Option<Curva> {
        let entera = Curva::media_de_valor(x)?;
        let (mut l, mut t) = (vec![], 0.);
        for p in entera.puntos() {
            let alto = |v: f64| (2. * v - 1.).abs();
            if t + p.tarda >= 0.5 - 1e-6 {
                l.push((1. - 2. * t, alto(entera.en(0.5 - 1e-9)), p.comba));
                break;
            }
            t += p.tarda;
            l.push((p.tarda * 2., alto(p.valor), p.comba));
        }
        Some(Curva::nueva(&l, None))
    }

    pub fn a_valor(&self) -> Value {
        let p: Vec<Value> = self.puntos().iter().map(|p| json!([p.tarda, p.valor, p.comba].map(numero_json))).collect();
        json!({"p": p})
    }

    pub fn puntos(&self) -> &[Punto] {
        &self.puntos[..self.cuantos]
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

/// Delay, attack, hold, decay, sustain y release, con los tramos que suben o bajan combados.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Envolvente {
    /// En silencio, antes de empezar
    pub retardo: f64,
    pub ataque: f64,
    /// Arriba, antes de caer
    pub espera: f64,
    pub caida: f64,
    /// Con sostenido 0 es un golpe: pasa entera, dure lo que dure la nota
    pub sostenido: f64,
    pub liberacion: f64,
    /// Del ataque, la caída y la liberación
    pub combas: [f64; 3],
}

impl Envolvente {
    pub const CAMPOS: [&'static str; 9] = ["delay", "attack", "hold", "decay", "sus", "release", "ca", "cd", "cr"];
    pub const VACIA: Envolvente =
        Envolvente { retardo: 0., ataque: 0., espera: 0., caida: 0.3, sostenido: 0.5, liberacion: 0.05, combas: [0.; 3] };

    /// `larga`: la que no es de un oscilador, que puede ser más lenta
    pub fn limites(campo: &str, larga: bool) -> (f64, f64) {
        let max = if larga { 4. } else { 2. };
        match campo {
            "attack" if !larga => (0., 1.),
            "delay" | "attack" | "hold" => (0., max),
            "decay" => (0.03, max),
            "release" => (0.01, max),
            "sus" => (0., 1.),
            _ => (-1., 1.),
        }
    }

    fn campo(&mut self, campo: &str) -> Option<&mut f64> {
        Some(match campo {
            "delay" => &mut self.retardo,
            "attack" => &mut self.ataque,
            "hold" => &mut self.espera,
            "decay" => &mut self.caida,
            "sus" => &mut self.sostenido,
            "release" => &mut self.liberacion,
            "ca" => &mut self.combas[0],
            "cd" => &mut self.combas[1],
            "cr" => &mut self.combas[2],
            _ => return None,
        })
    }

    /// Devuelve si ese campo es de la envolvente
    pub fn poner(&mut self, campo: &str, valor: f64, larga: bool) -> bool {
        let (min, max) = Envolvente::limites(campo, larga);
        self.campo(campo).map(|x| *x = valor.clamp(min, max)).is_some()
    }

    pub fn a_valores(mut self) -> [(&'static str, Value); 9] {
        Envolvente::CAMPOS.map(|k| (k, numero_json(*self.campo(k).unwrap())))
    }

    /// De cuando eran puntos sueltos: lo que más se le parece
    pub fn de_puntos(x: &Value, larga: bool) -> Option<Envolvente> {
        let c = Curva::leer(x)?;
        let hasta = c.sostiene.unwrap_or(c.cuantos - 1);
        let mut pico = 0;
        for i in 1..=hasta {
            if c.puntos[i].valor > c.puntos[pico].valor {
                pico = i;
            }
        }
        let suma = |a: usize, b: usize| c.puntos[a..b].iter().fold(0., |t, p| t + p.tarda);
        let mut e = Envolvente::VACIA;
        e.poner("attack", suma(1, pico + 1), larga);
        e.poner("decay", suma(pico + 1, hasta + 1), larga);
        e.sostenido = c.sostiene.map_or(0., |k| c.puntos[k].valor);
        if let Some(k) = c.sostiene {
            e.poner("release", c.tramos(k), larga);
        }
        if hasta == pico + 1 {
            e.combas[1] = c.puntos[hasta].comba;
        }
        Some(e)
    }

    fn curva(&self) -> Curva {
        let [a, d, r] = self.combas;
        let l = [
            (0., 0., 0.),
            (self.retardo, 0., 0.),
            (self.ataque, 1., a),
            (self.espera, 1., 0.),
            (self.caida, self.sostenido, d),
            (self.liberacion, 0., r),
        ];
        if self.sostiene() {
            Curva::nueva(&l, Some(4))
        } else {
            Curva::nueva(&l[..5], None)
        }
    }

    pub fn sostiene(&self) -> bool {
        self.sostenido > 0.
    }

    pub fn dura(&self, suelta: f64) -> f64 {
        self.curva().dura(suelta)
    }

    /// El valor a `s` segundos de una nota que se suelta en `suelta`
    pub fn con_nota(&self, s: f64, suelta: f64) -> f64 {
        self.curva().con_nota(s, suelta)
    }

    /// Lo mismo, para un cuadro que empieza en `s`. En el ataque se toma el final: si no, el primero
    /// sería mudo.
    pub fn con_cuadro(&self, s: f64, cuadro: f64, suelta: f64) -> f64 {
        let fin = self.retardo + self.ataque;
        self.con_nota(if s >= self.retardo && s < fin { fin.min(s + cuadro) } else { s }, suelta)
    }
}

#[cfg(test)]
mod pruebas {
    use super::*;

    fn cerca(a: f64, b: f64) {
        assert!((a - b).abs() < 1e-9, "{a} {b}");
    }

    #[test]
    fn sostiene_y_suelta_desde_donde_este() {
        let e = Envolvente { ataque: 0.1, caida: 0.2, liberacion: 0.4, ..Envolvente::VACIA };
        cerca(e.con_nota(0.05, 1.), 0.5);
        cerca(e.con_nota(0.2, 1.), 0.75);
        cerca(e.con_nota(0.9, 1.), 0.5);
        cerca(e.con_nota(1.2, 1.), 0.25);
        // Se suelta en pleno ataque
        cerca(e.con_nota(0.25, 0.05), 0.25);
        cerca(e.dura(1.), 1.4);
        let golpe = Envolvente { sostenido: 0., ..Envolvente::VACIA };
        assert!(!golpe.sostiene());
        assert_eq!((golpe.con_nota(0., 0.01), golpe.dura(9.)), (1., 0.3));
    }

    #[test]
    fn el_retardo_la_espera_y_las_combas() {
        let mut e = Envolvente { retardo: 0.5, ataque: 0.1, espera: 0.2, sostenido: 0., ..Envolvente::VACIA };
        cerca(e.con_nota(0.4, 9.), 0.);
        cerca(e.con_nota(0.55, 9.), 0.5);
        cerca(e.con_nota(0.7, 9.), 1.);
        cerca(e.dura(9.), 1.1);
        let recta = e.con_nota(0.95, 9.);
        e.combas[1] = 0.5;
        assert!(e.con_nota(0.95, 9.) < recta - 0.1, "cae rápido al principio");
    }

    #[test]
    fn convierte_los_puntos_de_antes() {
        let e = Envolvente::de_puntos(&json!({"p": [[0, 1, 0], [0.2, 0, 0.3]], "sus": null}), true).unwrap();
        assert_eq!((e.ataque, e.caida, e.sostenido, e.combas[1]), (0., 0.2, 0., 0.3));
        let e = Envolvente::de_puntos(&json!({"p": [[0, 0, 0], [0.1, 1, 0], [0.2, 0.4, 0], [0.5, 0, 0]], "sus": 2}), true).unwrap();
        assert_eq!((e.ataque, e.caida, e.sostenido, e.liberacion), (0.1, 0.2, 0.4, 0.5));
        for x in [json!(null), json!({"p": [[0, 1, 0]]}), json!({"p": 3})] {
            assert!(Envolvente::de_puntos(&x, true).is_none() && Curva::media_de_valor(&x).is_none());
        }
    }

    #[test]
    fn media_onda_alcanza() {
        let compara = |c: &Curva, f: fn(f64) -> f64, margen| {
            for i in 0..100 {
                let x = i as f64 / 100.;
                assert!((c.vuelta(x) - f(x)).abs() < margen, "{x}: {} {}", c.vuelta(x), f(x));
            }
        };
        compara(&Curva::media("sin").unwrap(), |x| (x * std::f64::consts::TAU).sin(), 0.07);
        compara(&Curva::media("saw").unwrap(), |x| if x < 0.5 { 2. * x } else { 2. * x - 2. }, 1e-9);
        compara(&Curva::media("sq").unwrap(), |x| if x < 0.5 { 1. } else { -1. }, 1e-9);
        // La vuelta entera de antes: senoidal y cuadrada
        let v = json!({"p": [[0, 0.5, 0], [0.25, 1, 0.22], [0.25, 0.5, -0.22], [0.25, 0, 0.22], [0.25, 0.5, -0.22]]});
        compara(&Curva::media_de_entera(&v).unwrap(), |x| (x * std::f64::consts::TAU).sin(), 0.07);
        let v = json!({"p": [[0, 1, 0], [0.5, 1, 0], [0, 0, 0], [0.5, 0, 0]]});
        compara(&Curva::media_de_entera(&v).unwrap(), |x| if x < 0.5 { 1. } else { -1. }, 1e-6);
        let c = Curva::media_de_valor(&json!({"p": [[7, 0, 0], [3, 1, 9], [1, 0, 0]]})).unwrap();
        assert_eq!((c.en(0.75), c.tramos(0)), (1., 1.));
        assert_eq!(Curva::media_de_valor(&c.a_valor()), Some(c));
    }
}

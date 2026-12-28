//! Las canciones de ejemplo, escritas como texto: `x` golpe, `o` golpe suave, `.` silencio y
//! `-` alarga la nota anterior.

use crate::proyecto::Proyecto;
use serde_json::{json, Value};

pub const DEMOS: usize = 3;

const BOMBO: &str = "x . . . x . . . x . . . x . . .";
const CAJA: &str = ". . . . x . . . . . . . x . . o";
const HIHAT: &str = "x . o . x . o . x . o . x . o o";

struct Demo {
    nombre: &'static str,
    bpm: u32,
    swing: f64,
    arpegio: &'static str,
    cancion: &'static [usize],
    /// Por patrón, una línea por instrumento
    patrones: &'static [[&'static str; 8]],
}

#[rustfmt::skip]
const LISTA: [Demo; 3] = [
    Demo {
        nombre: "Aventura", bpm: 138, swing: 0.0, arpegio: "maj", cancion: &[0, 1, 2, 3, 0, 1, 2, 4],
        patrones: &[
            [
                BOMBO,
                CAJA,
                HIHAT,
                "C3 . C3 C4 . C3 . C3 C4 . C3 . G2 . B2 .",
                "E5 - G5 . C6 - B5 G5 . E5 G5 - . D5 E5 .",
                "C5 - - - . . E5 - - - . . D5 - . .",
                "C4 - . C4 - . C4 - . C4 - . C4 - C4 -",
                "",
            ],
            [
                BOMBO,
                CAJA,
                HIHAT,
                "G2 . G2 G3 . G2 . G2 G3 . G2 . D3 . G2 .",
                "D5 - G5 . B5 - A5 G5 . D5 G5 - . A5 B5 .",
                "B4 - - - . . D5 - - - . . G4 - . .",
                "G3 - . G3 - . G3 - . G3 - . G3 - G3 -",
                "",
            ],
            [
                "x . . x . . x . x . . x . . x .",
                CAJA,
                HIHAT,
                "F2 . F2 F3 . F2 . F2 F3 . F2 . C3 . F2 .",
                "C6 - A5 . F5 - A5 C6 . D6 C6 - . A5 G5 .",
                "A4 - - - . . C5 - - - . . F4 - . .",
                "F3 - . F3 - . F3 - . F3 - . F3 - F3 -",
                "",
            ],
            [
                "x . . x . . x . x . . . x . x .",
                ". . . . x . . . . . x . x x o x",
                HIHAT,
                "G2 . G2 G3 . G2 . G2 A2 . A2 . B2 . B2 .",
                "B5 - G5 . D5 - G5 B5 . C6 D6 - - - . .",
                "G4 - - - . . B4 - - - . . D5 - . .",
                "G3 - . G3 - . G3 - . G3 - . G3 - G3 -",
                "",
            ],
            [
                "x . . x . . x . x . . . . . . .",
                ". . . . x . . . x . . . . . . .",
                "x . o . x . o . x . . . . . . .",
                "G2 . A2 . B2 . G2 . C3 - - - - - . .",
                "D5 . E5 . F5 . G5 . C6 - - - - - . .",
                "B4 . C5 . D5 . B4 . E5 - - - - - . .",
                "G3 - - - - - - - C4 - - - - - - .",
                ". . . . . . . . . . . . B5 E6 - -",
            ],
        ],
    },
    Demo {
        nombre: "Mazmorra", bpm: 92, swing: 0.25, arpegio: "min", cancion: &[0, 1, 0, 2],
        patrones: &[
            [
                "x . . . . . x . . . x . . . . .",
                ". . . . x . . . . . . . x . . .",
                "x . . o . . x . . o . . x . o .",
                "A2 - - . A2 . C3 . E3 - - . D3 . C3 .",
                ". . A4 - C5 - E5 - D#5 - - - . . E5 .",
                "A4 - - - - - - - G4 - - - - - - -",
                "A3 - - - . . A3 - - - . . A3 - . .",
                "",
            ],
            [
                "x . . . . . x . . . x . . . . .",
                ". . . . x . . . . . . . x . o x",
                "x . . o . . x . . o . . x . o .",
                "D3 - - . D3 . F3 . A3 - - . G3 . F3 .",
                ". . D5 - F5 - A5 - G#5 - - - . . A5 .",
                "F4 - - - - - - - D4 - - - - - - -",
                "D4 - - - . . D4 - - - . . D4 - . .",
                "",
            ],
            [
                "x . . . . . x . . . x . x . x .",
                ". . . . x . . . . . . . x . x x",
                "x . . o . . x . . o . . x . o .",
                "E3 - - . E3 . G3 . B3 - - . G#2 . B2 .",
                ". . B4 - E5 - G5 - F#5 - D#5 - B4 - - .",
                "G4 - - - - - - - F#4 - - - - - - -",
                "E4 - - - . . E4 - - - . . E4 - . .",
                ". . . . . . . . . . . . . . B5 .",
            ],
        ],
    },
    Demo {
        nombre: "Jefe final", bpm: 172, swing: 0.0, arpegio: "min", cancion: &[0, 0, 1, 2],
        patrones: &[
            [
                "x . x . . . x . x . x . . . x .",
                ". . . . x . . . . . . . x . . .",
                "x o x o x o x o x o x o x o x o",
                "E2 E2 E3 E2 E2 E3 E2 E2 E3 E2 E2 E3 G2 G2 F#2 F#2",
                "E5 . . E5 . . G5 - F#5 . D#5 . E5 - - .",
                "B4 . . B4 . . E5 - D#5 . B4 . B4 - - .",
                "E4 . . E4 . . E4 - E4 . E4 . E4 - - -",
                "",
            ],
            [
                "x . x . . . x . x . x . . . x .",
                ". . . . x . . . . . . . x . . .",
                "x o x o x o x o x o x o x o x o",
                "C3 C3 C4 C3 C3 C4 C3 C3 D3 D3 D4 D3 D3 D4 D3 D3",
                "G5 - E5 . C5 - E5 G5 A5 - F#5 . D5 - F#5 A5",
                "E5 - - - C5 - - - F#5 - - - D5 - - -",
                "A3 - - - A3 - - - B3 - - - B3 - - -",
                "",
            ],
            [
                "x x x x . . x . x x x x . . x .",
                ". . . . x . . . x . x . x x x x",
                "x o x o x o x o x o x o x o x o",
                "B2 B2 B3 B2 B2 B3 B2 B2 B2 A2 G2 F#2 G2 F#2 F2 E2",
                "B5 A#5 B5 A#5 B5 - - - F#5 F5 F#5 F5 F#5 - D#5 -",
                "D#5 - - - - - - - B4 - - - - - - -",
                "B3 - - - - - - - B3 - - - - - - -",
                "",
            ],
        ],
    },
];

fn pista(texto: &str, base: u8) -> Value {
    let tonos = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
    let mut pasos: Vec<Option<(usize, f64, usize)>> = vec![None; 32];
    let mut ultima = None;
    for (i, t) in texto.split_whitespace().enumerate() {
        let nota = match t {
            "-" => {
                if let Some(u) = ultima {
                    let n: &mut Option<(usize, f64, usize)> = &mut pasos[u];
                    n.as_mut().unwrap().2 += 1;
                }
                continue;
            }
            "." => None,
            "x" => Some((base as usize, 1., 1)),
            "o" => Some((base as usize, 0.5, 1)),
            _ => {
                let (nombre, octava) = t.split_at(t.len() - 1);
                let tono = tonos.iter().position(|x| *x == nombre).expect("nota de una demo");
                Some((tono + 12 * (octava.parse::<usize>().expect("octava de una demo") + 1), 0.9, 1))
            }
        };
        ultima = nota.map(|_| i);
        pasos[i] = nota;
    }
    json!(pasos)
}

/// Los ocho instrumentos con los que empieza todo proyecto
fn instrumentos(arpegio: &str) -> Vec<Value> {
    let canal = |nombre: &str, onda: &str, base: u8, caida: f64, sostenido: f64, volumen: f64, paneo: f64, extra: Value, segundo: Value| {
        let osc = |o: Value| {
            let mut e = json!({"attack": 0, "decay": caida, "sus": sostenido, "release": 0.05});
            for x in [&extra, &o] {
                e.as_object_mut().unwrap().extend(x.as_object().unwrap().clone());
            }
            e
        };
        json!({"name": nombre, "base": base, "vol": volumen, "pan": paneo, "osc": [osc(json!({"on": true, "wave": onda, "vol": 1})), osc(segundo), osc(json!({"on": false, "wave": "tri", "vol": 0.6}))]})
    };
    let nada = || json!({"on": false, "wave": "p50", "vol": 0.6});
    let otro = |onda: &str, vol: f64, semi: i32, fino: i32| json!({"on": true, "wave": onda, "vol": vol, "semi": semi, "fine": fino});
    vec![
        canal("Bombo", "tri", 36, 0.18, 0., 1., 0., json!({"slide": 30}), nada()),
        canal("Caja", "noise", 68, 0.16, 0., 0.6, 0., json!({"slide": 8}), otro("tri", 0.6, -14, 0)),
        canal("Hi-hat", "noise", 88, 0.05, 0., 0.4, 0.2, json!({}), nada()),
        canal("Bajo", "tri", 36, 0.4, 0.8, 0.9, 0., json!({}), otro("p25", 0.15, 12, 0)),
        canal("Melodía", "p25", 72, 0.35, 0.5, 0.55, 0., json!({"vib": 0.3}), otro("p12", 0.4, 0, 8)),
        canal("Armonía", "p50", 64, 0.3, 0.4, 0.3, -0.3, json!({}), nada()),
        canal("Arpegio", "p12", 60, 0.4, 0.4, 0.32, 0.3, json!({"arp": arpegio}), nada()),
        canal("Moneda", "p50", 83, 0.35, 0., 0.35, 0., json!({"slide": -5}), nada()),
    ]
}

fn armar(nombre: &str, bpm: u32, swing: f64, arpegio: &str, cancion: &[usize], patrones: &[[&str; 8]]) -> Proyecto {
    let ch = instrumentos(arpegio);
    let base = |k: usize| ch[k]["base"].as_u64().unwrap() as u8;
    let pats: Vec<Value> =
        patrones.iter().map(|p| json!({"len": 16, "d": (0..8).map(|k| pista(p[k], base(k))).collect::<Vec<_>>()})).collect();
    let modo = if patrones.is_empty() { "pat" } else { "song" };
    Proyecto::de_valor(
        &json!({"name": nombre, "bpm": bpm, "swing": swing, "master": 0.7, "mode": modo, "song": cancion, "ch": ch, "pats": pats}),
    )
    .expect("una demo siempre es un proyecto")
}

pub fn demo(i: usize) -> Proyecto {
    let d = &LISTA[i % DEMOS];
    armar(d.nombre, d.bpm, d.swing, d.arpegio, d.cancion, d.patrones)
}

pub fn vacio() -> Proyecto {
    armar("Proyecto", 120, 0., "maj", &[0], &[])
}

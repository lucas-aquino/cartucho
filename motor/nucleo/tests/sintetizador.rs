//! El LFO, las voces por oscilador, el ecualizador y el legato, escuchando lo que sale.

use cartucho_nucleo::curva::{Curva, Envolvente};
use cartucho_nucleo::proyecto::{Canal, Destino, Onda, Tipo};
use cartucho_nucleo::{Motor, Proyecto, Que};
use serde_json::json;
use std::sync::Arc;

const HZ: u32 = 48000;

/// Un patrón con un solo instrumento, que suena parejo. Las notas son `(paso, tono, largo)`
fn proyecto(notas: &[(usize, u8, usize)], swing: f64, ajustar: impl Fn(&mut Canal)) -> Arc<Proyecto> {
    let mut d = vec![json!(null); 16];
    for (paso, tono, largo) in notas {
        match &mut d[*paso] {
            serde_json::Value::Array(a) => a.push(json!([[tono, 1, largo]])),
            x => *x = json!([tono, 1, largo]),
        }
    }
    let osc = json!([{"on": true, "wave": "p50", "vol": 1, "attack": 0, "decay": 0.03, "sus": 0.5, "release": 0.01}]);
    let mut p =
        Proyecto::de_valor(&json!({"v": 4, "bpm": 120, "swing": swing, "ch": [{"vol": 0.5, "osc": osc}], "pats": [{"len": 16, "d": [d]}]}))
            .unwrap();
    ajustar(&mut p.canales[0]);
    Arc::new(p)
}
fn sale(m: &mut Motor, segundos: f64) -> Vec<f32> {
    let n = (segundos * HZ as f64) as usize;
    let (mut l, mut r) = (vec![0.; n], vec![0.; n]);
    m.llenar(&mut l, &mut r);
    l
}
fn tocar(p: &Arc<Proyecto>, segundos: f64) -> Vec<f32> {
    let mut m = Motor::nuevo(HZ, p.clone());
    m.tocar(Que::Patron(0), 0, true);
    // Arranca 20 ms después
    sale(&mut m, 0.02);
    sale(&mut m, segundos)
}
fn nivel(a: &[f32]) -> f64 {
    (a.iter().map(|x| (*x as f64).powi(2)).sum::<f64>() / a.len() as f64).sqrt()
}
/// Qué frecuencia se oye, contando las veces que sube por el cero
fn tono(a: &[f32]) -> f64 {
    let c: Vec<usize> = (1..a.len()).filter(|i| a[i - 1] < 0. && a[*i] >= 0.).collect();
    (c.len() - 1) as f64 * HZ as f64 / (c[c.len() - 1] - c[0]) as f64
}
fn cerca(a: f64, b: f64) {
    assert!((a / b - 1.).abs() < 0.03, "{a} en vez de {b}");
}
/// En qué muestra de un segundo
fn en(s: f64) -> usize {
    (s * HZ as f64) as usize
}
/// Cuánto baja, como mucho, entre una nota y otra. Cada paso dura 0,125 s
fn pozo(a: &[f32], donde: f64) -> f64 {
    let v: Vec<f64> = a[en(donde - 0.02)..en(donde + 0.03)].chunks(240).map(nivel).collect();
    v.iter().cloned().fold(f64::MAX, f64::min) / v.iter().cloned().fold(0., f64::max)
}

#[test]
fn el_legato_une_las_notas_pegadas() {
    let notas = [(0, 60, 1), (1, 64, 1), (2, 67, 2)];
    for swing in [0., 0.6] {
        let separado = tocar(&proyecto(&notas, swing, |_| {}), 0.6);
        let ligado = tocar(&proyecto(&notas, swing, |c| c.legato = true), 0.6);
        let segunda = 0.125 * (1. + swing / 2.);
        for cuando in [segunda, 0.25] {
            assert!(pozo(&separado, cuando) < 0.7, "swing {swing}: {}", pozo(&separado, cuando));
            assert!(pozo(&ligado, cuando) > 0.95, "swing {swing}: {}", pozo(&ligado, cuando));
        }
        // Cambia de tono justo a tiempo
        cerca(tono(&ligado[en(0.03)..en(segunda)]), 261.6);
        cerca(tono(&ligado[en(segunda)..en(0.25)]), 329.6);
        cerca(tono(&ligado[en(0.25)..en(0.49)]), 392.);
        assert!(nivel(&ligado[en(0.55)..]) < 1e-4, "termina con la última nota");
    }
    // Con un silencio en el medio vuelve a atacar
    let a = tocar(&proyecto(&[(0, 60, 1), (2, 60, 1)], 0., |c| c.legato = true), 0.5);
    assert!(nivel(&a[en(0.16)..en(0.24)]) < 1e-4 && nivel(&a[en(0.25)..en(0.26)]) > 0.01);
}

#[test]
fn al_ligar_se_puede_deslizar_de_un_tono_al_otro() {
    let a = tocar(
        &proyecto(&[(0, 48, 4), (4, 72, 4)], 0., |c| {
            c.legato = true;
            c.deslizar = 0.2;
        }),
        1.,
    );
    cerca(tono(&a[en(0.1)..en(0.5)]), 130.8);
    let medio = tono(&a[en(0.58)..en(0.62)]);
    assert!((200. ..340.).contains(&medio), "{medio}");
    cerca(tono(&a[en(0.72)..en(0.98)]), 523.3);
}

#[test]
fn los_acordes_con_legato_suenan_enteros() {
    let armar = |notas: &[(usize, u8, usize)], legato| tocar(&proyecto(notas, 0., |c| c.legato = legato), 0.5);
    let uno = nivel(&armar(&[(0, 60, 4)], true)[en(0.1)..en(0.4)]);
    let dos = nivel(&armar(&[(0, 60, 4), (0, 67, 4)], true)[en(0.1)..en(0.4)]);
    assert!(dos / uno > 1.25, "{}", dos / uno);
    // De un acorde a otro siguen siendo dos voces
    let [sigue, separado] = [true, false].map(|l| armar(&[(0, 60, 2), (0, 67, 2), (2, 62, 2), (2, 69, 2)], l));
    assert!(pozo(&sigue, 0.25) > pozo(&separado, 0.25) * 1.3 && nivel(&sigue[en(0.3)..en(0.45)]) / uno > 1.25);
}

#[test]
fn las_teclas_suenan_hasta_soltarlas() {
    let p = proyecto(&[], 0., |c| c.legato = true);
    let mut m = Motor::nuevo(HZ, p);
    m.apretar(0, 60, 1.);
    sale(&mut m, 1.);
    cerca(tono(&sale(&mut m, 0.2)), 261.6);
    m.apretar(0, 67, 1.);
    sale(&mut m, 0.02);
    cerca(tono(&sale(&mut m, 0.2)), 392.);
    // La primera ya no manda: su voz siguió con la segunda
    m.soltar(60);
    sale(&mut m, 0.1);
    cerca(tono(&sale(&mut m, 0.2)), 392.);
    m.soltar(67);
    sale(&mut m, 0.1);
    assert!(m.en_silencio());

    // Sin legato son notas aparte
    let mut m = Motor::nuevo(HZ, proyecto(&[], 0., |_| {}));
    for t in [60, 64, 67] {
        m.apretar(0, t, 1.);
    }
    let tres = nivel(&sale(&mut m, 0.5)[en(0.2)..]);
    m.soltar(64);
    m.soltar(67);
    sale(&mut m, 0.1);
    let una = sale(&mut m, 0.3);
    cerca(tono(&una), 261.6);
    assert!(tres > nivel(&una) * 1.4);
}

#[test]
fn el_lfo_mueve_el_tono_el_volumen_y_el_pulso() {
    let con = |destino, forma: &str| {
        tocar(
            &proyecto(&[(0, 69, 16)], 0., |c| {
                c.lfo.encendido = true;
                (c.lfo.destino, c.lfo.forma, c.lfo.velocidad, c.lfo.cantidad) = (destino, Curva::media(forma).unwrap(), 2., 1.);
            }),
            1.5,
        )
    };
    // Cuadrada a 2 Hz: un cuarto de segundo arriba y otro abajo
    let a = con(Destino::Tono, "sq");
    cerca(tono(&a[en(0.05)..en(0.24)]), 880.);
    cerca(tono(&a[en(0.3)..en(0.49)]), 220.);
    cerca(tono(&a[en(0.55)..en(0.74)]), 880.);
    let a = con(Destino::Volumen, "sq");
    assert!(nivel(&a[en(0.3)..en(0.49)]) < 1e-4 && nivel(&a[en(0.55)..en(0.74)]) > 0.01);
    let a = con(Destino::Volumen, "sin");
    assert!(nivel(&a[en(0.6)..en(0.65)]) > 3. * nivel(&a[en(0.85)..en(0.9)]));
    // El pulso se angosta: pasa menos tiempo arriba
    let a = con(Destino::Pulso, "sq");
    let arriba = |a: &[f32]| {
        let medio = (a.iter().cloned().fold(f32::MIN, f32::max) + a.iter().cloned().fold(f32::MAX, f32::min)) / 2.;
        a.iter().filter(|x| **x > medio).count() as f64 / a.len() as f64
    };
    assert!((arriba(&a[en(0.1)..en(0.2)]) - 0.5).abs() < 0.03 && arriba(&a[en(0.35)..en(0.45)]) < 0.2);
    for forma in ["tri", "saw", "rnd"] {
        let a = con(Destino::Volumen, forma);
        assert!(a.iter().all(|x| x.is_finite()) && nivel(&a) > 0.005, "{forma:?}");
    }
}

#[test]
fn mas_voces_suenan_mas_anchas_y_no_mas_fuertes() {
    for onda in [Onda::Sierra, Onda::Cuadrada, Onda::Ruido] {
        let con = |voces| {
            tocar(
                &proyecto(&[(0, 57, 16)], 0., |c| {
                    let o = &mut c.osciladores[0];
                    (o.onda, o.voces, o.apertura) = (onda, voces, 20.);
                }),
                1.9,
            )
        };
        let una = con(1);
        for voces in [2, 4, 8] {
            let a = con(voces);
            let db = 20. * (nivel(&a) / nivel(&una)).log10();
            assert!(db.abs() < 2.5, "{onda:?} x{voces}: {db}");
            // Las voces corridas laten: el nivel sube y baja
            if onda != Onda::Ruido {
                let v: Vec<f64> = a[en(0.1)..].chunks(en(0.03)).map(nivel).collect();
                assert!(v.iter().cloned().fold(0., f64::max) > 1.3 * v.iter().cloned().fold(f64::MAX, f64::min), "{onda:?} x{voces}");
            }
        }
    }
}

#[test]
fn el_ecualizador_es_de_cada_instrumento() {
    let con = |db| nivel(&tocar(&proyecto(&[(0, 36, 16)], 0., |c| c.bandas[0].db = db), 1.));
    let plano = con(0.);
    assert!(con(-12.) < plano * 0.6);
    assert!(con(9.) > plano * 1.5);
    let corte = tocar(
        &proyecto(&[(0, 36, 16)], 0., |c| {
            let b = &mut c.bandas[1];
            (b.tipo, b.hz) = (Tipo::CorteGraves, 2000.);
        }),
        1.,
    );
    assert!(nivel(&corte) < plano * 0.3);
}

#[test]
fn la_segunda_envolvente_mueve_varias_cosas_a_la_vez() {
    let a = tocar(
        &proyecto(&[(0, 57, 16)], 0., |c| {
            let m = &mut c.modulacion;
            // Un segundo arriba y el resto abajo
            m.envolvente = Envolvente { espera: 1., caida: 0.03, sostenido: 0., ..Envolvente::VACIA };
            (m.encendida, m.tono, m.volumen) = (true, 12., 0.5);
        }),
        1.9,
    );
    let (antes, despues) = (&a[en(0.1)..en(0.9)], &a[en(1.1)..en(1.8)]);
    cerca(tono(antes), 440.);
    cerca(tono(despues), 220.);
    assert!((nivel(despues) / nivel(antes) - 0.5).abs() < 0.1, "{}", nivel(despues) / nivel(antes));
}

#[test]
fn el_lfo_y_la_segunda_envolvente_mueven_solo_los_osciladores_elegidos() {
    // El primero, apagado para la modulación, suena parejo
    let con = |cual: usize, lfo: bool| {
        tocar(
            &proyecto(&[(0, 57, 16)], 0., |c| {
                let mut cuales = [false; 3];
                cuales[cual] = true;
                (c.lfo.encendido, c.lfo.osciladores, c.lfo.forma, c.lfo.velocidad, c.lfo.cantidad) =
                    (lfo, cuales, Curva::media("sq").unwrap(), 0.5, 1.);
                (c.modulacion.encendida, c.modulacion.osciladores, c.modulacion.tono) = (!lfo, cuales, 12.);
                c.modulacion.envolvente = Envolvente { espera: 2., ..Envolvente::VACIA };
            }),
            0.9,
        )
    };
    for lfo in [true, false] {
        cerca(tono(&con(0, lfo)[en(0.1)..]), 440.);
        cerca(tono(&con(1, lfo)[en(0.1)..]), 220.);
    }
}

#[test]
fn el_retardo_y_la_espera_se_oyen() {
    let a = tocar(
        &proyecto(&[(0, 69, 16)], 0., |c| {
            let e = &mut c.osciladores[0].envolvente;
            (e.retardo, e.espera, e.sostenido) = (0.3, 0.3, 0.);
        }),
        1.,
    );
    let n = |x, y| nivel(&a[en(x)..en(y)]);
    assert!(n(0., 0.28) < 1e-4 && n(0.32, 0.55) > 0.02 && n(0.7, 1.) < 1e-4);
}

#[test]
fn la_senoidal_es_pura() {
    let a = tocar(&proyecto(&[(0, 69, 16)], 0., |c| c.osciladores[0].onda = Onda::Senoidal), 1.);
    let a = &a[en(0.2)..en(0.7)];
    cerca(tono(a), 440.);
    // Cuánto hay en cada múltiplo
    let armonico = |k: f64| {
        let (mut s, mut c) = (0., 0.);
        for (i, x) in a.iter().enumerate() {
            let w = std::f64::consts::TAU * 440. * k * i as f64 / HZ as f64;
            s += *x as f64 * w.sin();
            c += *x as f64 * w.cos();
        }
        s.hypot(c)
    };
    for k in [2., 3., 5.] {
        assert!(armonico(k) < armonico(1.) * 0.005, "{k}");
    }
}

#[test]
fn cada_oscilador_tiene_su_ecualizador() {
    // El primero es una senoidal grave y el segundo una aguda: se corta solo lo del segundo
    let con = |corte: Option<usize>| {
        tocar(
            &proyecto(&[(0, 45, 16)], 0., |c| {
                c.osciladores[1] = c.osciladores[0];
                c.osciladores[1].semitonos = 24.;
                for o in &mut c.osciladores[..2] {
                    o.onda = Onda::Senoidal;
                }
                if let Some(i) = corte {
                    let b = &mut c.osciladores[i].bandas[0];
                    (b.tipo, b.hz) = (Tipo::CorteGraves, 8000.);
                }
            }),
            1.,
        )
    };
    let parte = |corte| con(corte)[en(0.2)..en(0.9)].to_vec();
    cerca(tono(&parte(Some(1))), 110.);
    cerca(tono(&parte(Some(0))), 440.);
    assert!(nivel(&parte(None)) > nivel(&parte(Some(1))) * 1.3);
}

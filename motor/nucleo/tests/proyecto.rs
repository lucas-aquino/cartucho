use cartucho_nucleo::proyecto::{Nota, Proyecto};
use serde_json::{json, Value};
use std::fs;

fn leer(n: &str) -> Value {
    serde_json::from_str(&fs::read_to_string(format!("{}/tests/proyectos/{n}", env!("CARGO_MANIFEST_DIR"))).unwrap()).unwrap()
}

/// Saca lo que aquella versión todavía no tenía
fn sin_lo_nuevo(mut v: Value) -> Value {
    for c in v["ch"].as_array_mut().unwrap() {
        for k in ["lfo", "mod", "eq", "legato", "glide"] {
            assert!(c.as_object_mut().unwrap().remove(k).is_some());
        }
        for o in c["osc"].as_array_mut().unwrap() {
            for k in ["uni", "det", "delay", "hold", "ca", "cd", "cr", "eq"] {
                assert!(o.as_object_mut().unwrap().remove(k).is_some());
            }
        }
    }
    v
}

/// `*.web.json` es lo que la versión web entiende de cada archivo
#[test]
fn lee_lo_mismo_que_la_web() {
    for n in ["aventura", "dificil", "antiguo"] {
        let p = Proyecto::de_valor(&leer(&format!("{n}.json"))).unwrap();
        let web = leer(&format!("{n}.web.json"));
        assert_eq!(sin_lo_nuevo(p.a_valor()), web, "{n}");
        assert_eq!(Proyecto::de_valor(&web).unwrap(), p, "{n}: guardar y volver a abrir");
    }
}

#[test]
fn rechaza_lo_que_no_es_un_proyecto() {
    for s in ["", "hola", "{}", "[]", r#"{"ch":[],"pats":[]}"#, r#"{"ch":[{}]}"#] {
        assert!(Proyecto::de_json(s).is_err(), "{s}");
    }
}

#[test]
fn corrige_los_valores_dañados() {
    let p = Proyecto::de_valor(&json!({"v": 4, "bpm": 9999, "ch": [null, {"osc": "x", "vol": -3}], "pats": [{"len": 13, "d": [[["a", 7, -1]]]}], "clips": [{"p": 5}, {"p": 0, "l": 0}]})).unwrap();
    assert_eq!((p.bpm, p.canales[1].volumen, p.patrones[0].largo, p.bloques.len(), p.bloques[0].largo), (260., 0., 16, 1, 1));
    assert_eq!(p.patrones[0].notas(0), [Nota { paso: 0, tono: 60, fuerza: 1., largo: 1 }]);
    assert!(p.canales.iter().all(|c| c.osciladores.iter().any(|o| o.encendido)));
}

#[test]
fn un_tono_no_se_pisa_consigo_mismo() {
    let mut p = Proyecto::de_valor(&leer("aventura.json")).unwrap();
    let n = |paso, tono, largo| Nota { paso, tono, fuerza: 1., largo };
    std::sync::Arc::make_mut(&mut p.patrones[0]).poner(0, vec![n(4, 60, 2), n(0, 60, 8), n(0, 64, 8)]);
    assert_eq!(p.patrones[0].notas(0), [n(0, 60, 4), n(0, 64, 8), n(4, 60, 2)]);
}

/// Los guardados con las primeras versiones de prueba de la app
#[test]
fn convierte_el_lfo_y_el_ecualizador_de_antes() {
    let c = json!({"osc": [], "lfo": {"on": true, "wave": "sq", "dest": "vol"}, "eq": [-6, 0, 3]});
    let p = Proyecto::de_valor(&json!({"v": 4, "ch": [c], "pats": [{"len": 16, "d": [[]]}]})).unwrap();
    let c = &p.canales[0];
    assert_eq!((c.lfo.forma.vuelta(0.2), c.lfo.forma.vuelta(0.7)), (1., -1.));
    assert_eq!(c.bandas.map(|b| (b.hz, b.db)), [(250., -6.), (1000., 0.), (4000., 3.)]);
    assert_eq!(Proyecto::de_valor(&p.a_valor()).unwrap(), p);
    // Y los de la segunda, con curvas de puntos
    let puntos = json!({"p": [[0, 0, 0], [0.5, 1, 0], [0.3, 0.2, 0], [1, 0, 0]], "sus": 2});
    let lfo = json!({"on": true, "shape": {"p": [[0, 1, 0], [0.5, 1, 0], [0, 0, 0], [0.5, 0, 0]]}});
    let c = json!({"osc": [{"on": true, "env": puntos, "attack": 0.5}], "lfo": lfo, "mod": {"on": true, "env": puntos, "pitch": -5}});
    let p = Proyecto::de_valor(&json!({"v": 4, "ch": [c], "pats": [{"len": 16, "d": [[]]}]})).unwrap();
    let (c, e) = (&p.canales[0], p.canales[0].modulacion.envolvente);
    assert_eq!((e.ataque, e.caida, e.sostenido, e.liberacion, c.modulacion.tono), (0.5, 0.3, 0.2, 1., -5.));
    assert_eq!((c.osciladores[0].envolvente.ataque, c.lfo.forma.vuelta(0.2)), (0.5, 1.));
}

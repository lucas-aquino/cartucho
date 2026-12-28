use cartucho_nucleo::secuenciador::{largo, recorrer, vuelta};
use cartucho_nucleo::{Proyecto, Que};
use serde_json::{json, Value};

fn proyecto(d: Value, extra: Value) -> Proyecto {
    let mut o = json!({"v": 4, "ch": [{}, {}], "pats": [{"len": 16, "lp": [true, false], "d": d}], "clips": []});
    o.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
    Proyecto::de_valor(&o).unwrap()
}
fn suena(p: &Proyecto, que: Que) -> Vec<(usize, usize, usize)> {
    let mut v = vec![];
    for s in 0..largo(p, que) {
        recorrer(p, que, s, |c, n| v.push((s, c, n.largo)));
    }
    v
}

#[test]
fn el_loop_repite_solo_su_canal() {
    let p = proyecto(json!([[[60, 1, 1]], [[60, 1, 1]]]), json!({}));
    assert_eq!(vuelta(&p.patrones[0], 0), 4);
    assert_eq!(suena(&p, Que::Patron(0)), [(0, 0, 1), (0, 1, 1), (4, 0, 1), (8, 0, 1), (12, 0, 1)]);
}

#[test]
fn la_vuelta_se_redondea_a_uno_o_dos_beats_o_compases() {
    for (n, u) in [(1, 4), (4, 4), (5, 8), (9, 16)] {
        assert_eq!(vuelta(&proyecto(json!([[[60, 1, n]]]), json!({})).patrones[0], 0), u, "largo {n}");
    }
}

#[test]
fn los_bloques_recortan_y_arrancan_desde_adentro() {
    let d = json!([[], [null, null, null, null, [60, 1, 9], null, null, null, [62, 1, 1]]]);
    // Un bloque de 1 beat que empieza en el segundo beat del patrón
    let p = proyecto(d, json!({"clips": [{"t": 0, "s": 2, "l": 1, "p": 0, "o": 1}]}));
    assert_eq!(largo(&p, Que::Cancion), 16);
    assert_eq!(suena(&p, Que::Cancion), [(8, 1, 4)]);
}

#[test]
fn silencio_y_solo() {
    let d = json!([[], [[60, 1, 1]]]);
    let clips = json!([{"t": 0, "s": 0, "l": 1, "p": 0}, {"t": 1, "s": 1, "l": 1, "p": 0}]);
    let pasos = |x: Value| {
        let mut e = json!({"clips": clips});
        e.as_object_mut().unwrap().extend(x.as_object().unwrap().clone());
        suena(&proyecto(d.clone(), e), Que::Cancion).iter().map(|x| x.0).collect::<Vec<_>>()
    };
    assert_eq!(pasos(json!({})), [0, 4]);
    assert_eq!(pasos(json!({"tm": [true]})), [4]);
    assert_eq!(pasos(json!({"ts": [true]})), [0]);
    // El solo manda sobre el silencio
    assert_eq!(pasos(json!({"ts": [true], "tm": [true]})), [0]);
    assert_eq!(pasos(json!({"ch": [{"solo": true}, {}]})), [0usize; 0]);
}

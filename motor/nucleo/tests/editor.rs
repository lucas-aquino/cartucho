use cartucho_nucleo::demos;
use cartucho_nucleo::editor::{Ficha, Respuesta};
use cartucho_nucleo::proyecto::Proyecto;
use cartucho_nucleo::{Editor, Orden};
use serde_json::{json, Value};

const N: Option<(usize, usize)> = Some((0, 0));

fn nuevo() -> Editor {
    Editor::nuevo(demos::vacio())
}
fn o(e: &mut Editor, v: Value) -> Respuesta {
    let orden: Orden = serde_json::from_value(v).expect("orden mal escrita");
    e.cumplir(orden)
}
fn poner(e: &mut Editor, l: &[(usize, usize, usize)]) {
    let fichas = l.iter().map(|&(paso, fila, largo)| Ficha { paso, fila, largo, fuerza: 1., patron: 0, desde: 0 }).collect();
    e.cumplir(Orden::Poner { lugar: N, fichas });
}
fn notas(e: &Editor) -> Vec<(usize, u8, usize)> {
    e.proyecto().patrones[0].notas(0).iter().map(|n| (n.paso, n.tono, n.largo)).collect()
}
fn largo(e: &Editor) -> usize {
    e.proyecto().patrones[0].largo
}

#[test]
fn el_patron_crece_y_se_achica_de_a_ocho() {
    let mut e = nuevo();
    let base = largo(&e);
    assert_eq!(base, 8);
    o(&mut e, json!({"orden":"paso","patron":0,"canal":0,"paso":17,"poner":true}));
    assert_eq!(largo(&e), 24);
    o(&mut e, json!({"orden":"paso","patron":0,"canal":0,"paso":2,"poner":true}));
    o(&mut e, json!({"orden":"paso","patron":0,"canal":0,"paso":17,"poner":false}));
    assert_eq!(largo(&e), 8);
    o(&mut e, json!({"orden":"deshacer"}));
    assert_eq!(largo(&e), 24);
}

#[test]
fn deshacer_y_rehacer() {
    let mut e = nuevo();
    let r = o(&mut e, json!({"orden":"bpm","valor":150}));
    assert!(r.deshacer && !r.rehacer && r.guardar);
    let r = o(&mut e, json!({"orden":"bpm","valor":150}));
    assert!(!r.guardar, "sin cambios no se anota nada");
    let r = o(&mut e, json!({"orden":"deshacer"}));
    assert!(!r.deshacer && r.rehacer);
    assert_eq!(r.cambios["bpm"], json!(120));
    assert_eq!(o(&mut e, json!({"orden":"rehacer"})).cambios["bpm"], json!(150));
    // Una perilla en movimiento no llena el historial
    for v in 0..50 {
        assert!(!o(&mut e, json!({"orden":"volumen","canal":0,"valor":v as f64 / 100.,"vivo":true})).guardar);
    }
    assert!(o(&mut e, json!({"orden":"confirmar"})).guardar);
    o(&mut e, json!({"orden":"deshacer"}));
    assert_eq!(e.proyecto().canales[0].volumen, 1.);
}

#[test]
fn la_respuesta_trae_solo_lo_que_cambio() {
    let mut e = Editor::nuevo(demos::demo(0));
    assert!(o(&mut e, json!({"orden":"confirmar"})).cambios.contains_key("ch"));
    assert!(o(&mut e, json!({"orden":"confirmar"})).cambios.is_empty());
    let r = o(&mut e, json!({"orden":"paso","patron":1,"canal":0,"paso":1,"poner":true}));
    assert_eq!(r.cambios.keys().collect::<Vec<_>>(), ["pats"]);
    assert_eq!(r.cambios["pats"]["nuevos"].as_object().unwrap().keys().collect::<Vec<_>>(), ["1"]);
}

#[test]
fn pegar_alarga_el_patron_y_no_pierde_nada() {
    let mut e = nuevo();
    poner(&mut e, &[(0, 60, 2), (6, 64, 2)]);
    o(&mut e, json!({"orden":"copiar","lugar":[0,0],"claves":[[0,60],[6,64]]}));
    let r = o(&mut e, json!({"orden":"pegar","lugar":[0,0],"en":20}));
    assert_eq!((r.largo, r.no_entro_todo), (Some(32), false));
    assert_eq!(notas(&e), [(0, 60, 2), (6, 64, 2), (20, 60, 2), (26, 64, 2)]);
}

#[test]
fn mover_respeta_los_bordes_y_reemplaza() {
    let mut e = nuevo();
    poner(&mut e, &[(1, 60, 1), (3, 62, 1)]);
    let r = o(&mut e, json!({"orden":"mover","lugar":[0,0],"claves":[[1,60]],"pasos":-5,"filas":2}));
    assert_eq!((r.movido, r.claves), (Some((-1, 2)), Some(vec![(0, 62)])));
    o(&mut e, json!({"orden":"mover","lugar":[0,0],"claves":[[0,62]],"pasos":3,"filas":0}));
    assert_eq!(notas(&e), [(3, 62, 1)]);
}

#[test]
fn un_arrastre_es_un_solo_paso_y_se_puede_cancelar() {
    let mut e = nuevo();
    poner(&mut e, &[(0, 60, 1)]);
    let antes = e.proyecto().clone();
    o(&mut e, json!({"orden":"empezar_gesto","lugar":[0,0]}));
    for i in 1..5 {
        o(&mut e, json!({"orden":"gesto_mover","claves":[[0,60]],"pasos":i,"filas":i}));
    }
    assert_eq!(notas(&e), [(4, 64, 1)]);
    o(&mut e, json!({"orden":"cancelar_gesto"}));
    assert_eq!(e.proyecto(), &antes);

    o(&mut e, json!({"orden":"empezar_gesto","lugar":[0,0]}));
    o(&mut e, json!({"orden":"gesto_crear","paso":4,"fila":67,"largo":4}));
    let r = o(&mut e, json!({"orden":"gesto_crear","paso":4,"fila":69,"largo":8,"estirando":true}));
    assert_eq!(r.ficha.unwrap().largo, 8);
    assert_eq!(o(&mut e, json!({"orden":"terminar_gesto","estirada":true})).largo, Some(16));
    assert_eq!(notas(&e), [(0, 60, 1), (4, 69, 8)]);
    assert_eq!(e.proyecto().canales[0].base, 69);
    o(&mut e, json!({"orden":"deshacer"}));
    assert_eq!(e.proyecto(), &antes);
}

#[test]
fn dividir_un_bloque_sigue_por_donde_iba() {
    let mut e = nuevo();
    poner(&mut e, &[(0, 60, 1), (15, 60, 1)]);
    let f = |paso, largo| json!({"paso":paso,"fila":0,"largo":largo});
    o(&mut e, json!({"orden":"poner","lugar":null,"fichas":[f(0, 4)]}));
    o(&mut e, json!({"orden":"dividir","lugar":null,"claves":[],"en":1}));
    let b: Vec<_> = e.proyecto().bloques.iter().map(|b| (b.inicio, b.largo, b.desde)).collect();
    assert_eq!(b, [(0, 1, 0), (1, 3, 1)]);
}

#[test]
fn los_bloques_acompanan_al_patron_si_hay_lugar() {
    let mut e = nuevo();
    let f = |paso, fila| json!({"paso":paso,"fila":fila,"largo":2});
    o(&mut e, json!({"orden":"poner","lugar":null,"fichas":[f(0, 0), f(3, 0), f(0, 1)]}));
    o(&mut e, json!({"orden":"paso","patron":0,"canal":0,"paso":15,"poner":true}));
    let mut b: Vec<_> = e.proyecto().bloques.iter().map(|b| (b.track, b.inicio, b.largo)).collect();
    b.sort();
    assert_eq!(b, [(0, 0, 3), (0, 3, 4), (1, 0, 4)]);
}

#[test]
fn canales_patrones_y_tracks() {
    let mut e = nuevo();
    poner(&mut e, &[(0, 60, 1)]);
    assert_eq!(o(&mut e, json!({"orden":"duplicar_canal","canal":0})).elegir, Some(8));
    assert_eq!(e.proyecto().canales[8].nombre, "Bombo 2");
    assert_eq!(e.proyecto().patrones[0].notas(8).len(), 1);
    o(&mut e, json!({"orden":"eliminar_canal","canal":0}));
    assert!(e.proyecto().patrones[0].notas(0).is_empty());
    for _ in 0..8 {
        o(&mut e, json!({"orden":"agregar_canal"}));
    }
    assert_eq!(o(&mut e, json!({"orden":"agregar_canal"})).error, Some("lleno"));
    assert_eq!(o(&mut e, json!({"orden":"agregar_patron"})).elegir, Some(1));
    assert_ne!(e.proyecto().patrones[0].nombre, e.proyecto().patrones[1].nombre);
    assert_eq!(o(&mut e, json!({"orden":"quitar_track"})).error, Some("ultimo"));
    // Tocar el elegido lo deja solo; otra vez, vuelven todos; con uno solo, el solo pasa al nuevo
    let solos = |e: &Editor| e.proyecto().canales.iter().map(|c| c.solo as usize).collect::<Vec<_>>();
    o(&mut e, json!({"orden":"tocar_canal","canal":2,"elegido":2}));
    assert!(solos(&e)[2] == 1 && solos(&e).iter().sum::<usize>() == 1);
    o(&mut e, json!({"orden":"tocar_canal","canal":4,"elegido":2}));
    assert!(solos(&e)[4] == 1 && solos(&e).iter().sum::<usize>() == 1);
    o(&mut e, json!({"orden":"tocar_canal","canal":4,"elegido":4}));
    assert_eq!(solos(&e).iter().sum::<usize>(), 0);
}

#[test]
fn siempre_queda_un_oscilador_encendido() {
    let mut e = nuevo();
    let osc = |campo: &str, valor: Value| json!({"orden":"oscilador","canal":3,"osc":0,"campo":campo,"valor":valor});
    o(&mut e, osc("on", json!(false)));
    assert!(!e.proyecto().canales[3].osciladores[0].encendido);
    o(&mut e, json!({"orden":"oscilador","canal":3,"osc":1,"campo":"on","valor":false}));
    assert!(e.proyecto().canales[3].osciladores[1].encendido);
    assert_eq!(o(&mut e, osc("wave", json!("nada"))).error, Some("valor"));
    o(&mut e, osc("hold", json!(0.5)));
    o(&mut e, osc("cd", json!(-7)));
    assert_eq!(o(&mut e, osc("hold", json!([]))).error, Some("valor"));
    o(&mut e, osc("eq.1.hz", json!(300)));
    o(&mut e, osc("eq.1.type", json!("lp")));
    assert_eq!(o(&mut e, osc("eq.3.hz", json!(300))).error, Some("campo"));
    let c = &e.proyecto().canales[3];
    assert_eq!((c.osciladores[0].bandas[1].hz, c.osciladores[1].bandas[1].hz, c.bandas[1].hz), (300., 1000., 1000.));
    o(&mut e, osc("decay", json!(99)));
    assert_eq!(e.proyecto().canales[3].osciladores[0].envolvente.caida, 2.);
    let v = e.proyecto().canales[3].osciladores[0].envolvente;
    assert_eq!((v.espera, v.combas), (0.5, [0., -1., 0.]));
}

/// Miles de órdenes al azar, también absurdas: nunca se cae, y el proyecto siempre se puede guardar
/// y abrir igual. Deshacer todo vuelve al principio.
#[test]
fn aguanta_cualquier_orden() {
    let mut x = 7u32;
    let mut d = move |n: u32| {
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        x % n
    };
    for vuelta in 0..40 {
        let inicio = demos::demo(vuelta);
        let mut e = Editor::nuevo(inicio.clone());
        // A mitad de un arrastre las notas pueden pasar del final: el patrón crece al soltar
        let mut arrastrando = false;
        for _ in 0..90 {
            let lugar = if d(3) == 0 { Value::Null } else { json!([d(7), d(10)]) };
            let claves: Vec<_> = if d(4) == 0 {
                vec![]
            } else if lugar.is_null() {
                e.proyecto().bloques.iter().filter(|_| d(3) == 0).map(|b| (b.inicio, b.track)).collect()
            } else {
                (0..4).map(|_| (d(40) as usize, d(110) as usize)).collect()
            };
            let (a, b, c) = (d(9), d(9), d(60));
            let (p, f) = (d(60) as i64 - 30, d(30) as i64 - 15);
            let cs = json!([[0, d(3), 0], [d(5), d(2), d(3) as f64 - 1.], [d(2), 0.5, 0], [d(3), d(2), 9]]);
            let curva = json!({"p": cs.as_array().unwrap()[..d(5) as usize], "sus": d(6)});
            let v = match d(27) {
                0 => json!({"orden":"paso","patron":a,"canal":b,"paso":c,"poner":d(2)==0}),
                1 => json!({"orden":"mover","lugar":lugar,"claves":claves,"pasos":p,"filas":f}),
                2 => json!({"orden":"copiar","lugar":lugar,"claves":claves}),
                3 => json!({"orden":"pegar","lugar":lugar,"en":d(1100)}),
                4 => json!({"orden":"cortar","lugar":lugar,"claves":claves}),
                5 => json!({"orden":"dividir","lugar":lugar,"claves":claves,"en":c}),
                6 => json!({"orden":"borrar","lugar":lugar,"claves":claves}),
                7 => json!({"orden":"empezar_gesto","lugar":lugar}),
                8 => json!({"orden":"gesto_mover","claves":claves,"pasos":p,"filas":f}),
                9 => json!({"orden":"gesto_estirar","claves":claves,"cuanto":p}),
                10 => {
                    json!({"orden":"gesto_crear","paso":d(1100),"fila":d(140),"largo":d(50),"patron":a,"estirando":d(2)==0,"fijar":d(2)==0})
                }
                11 => json!({"orden":"terminar_gesto","borrar":claves,"estirada":d(2)==0}),
                12 => json!({"orden":"cancelar_gesto"}),
                13 => json!({"orden":"agregar_canal"}),
                14 => json!({"orden":"eliminar_canal","canal":b}),
                15 => json!({"orden":"duplicar_canal","canal":b}),
                16 => json!({"orden":"agregar_patron"}),
                17 => json!({"orden":"copiar_patron","patron":a}),
                18 => json!({"orden":"pegar_patron","patron":a}),
                19 => json!({"orden":"azar","patron":a,"canal":b,"semilla":c}),
                20 => json!({"orden":"agregar_track"}),
                21 => json!({"orden":"quitar_track"}),
                22 => json!({"orden":"deshacer"}),
                23 => {
                    json!({"orden":"oscilador","canal":b,"osc":d(4),"campo":(["hold", "eq.1.hz", "sus", "eq.2.db"][d(4) as usize]),"valor":p})
                }
                24 => json!({"orden":"sonido","canal":b,"campo":(["mod.hold","lfo.half"][d(2) as usize]),"valor":curva}),
                25 => {
                    let campo =
                        ["eq.0.hz", "eq.1.q", "eq.2.db", "eq.9.hz", "eq.", "mod.pitch", "mod.lfo", "mod.attack", "mod.osc.1", "lfo.osc.9"]
                            [d(10) as usize];
                    json!({"orden":"sonido","canal":b,"campo":campo,"valor":p * 100,"vivo":d(2)==0})
                }
                _ => json!({"orden":"subir_paso","patron":a,"canal":b,"paso":c,"cuanto":f}),
            };
            o(&mut e, v.clone());
            let orden = v["orden"].as_str().unwrap();
            arrastrando = orden == "empezar_gesto" || arrastrando && orden.starts_with("gesto_");
            if arrastrando {
                continue;
            }
            let texto = e.proyecto().a_json();
            assert_eq!(&Proyecto::de_json(&texto).unwrap(), e.proyecto(), "tras {v}");
        }
        o(&mut e, json!({"orden":"cancelar_gesto"}));
        o(&mut e, json!({"orden":"confirmar"}));
        while o(&mut e, json!({"orden":"deshacer"})).deshacer {}
        assert_eq!(e.proyecto(), &inicio);
    }
}

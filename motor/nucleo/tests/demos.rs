use cartucho_nucleo::{demos, Proyecto};

#[test]
fn las_demos_son_las_mismas_que_tenia_la_web() {
    for (i, n) in ["aventura", "mazmorra", "jefe_final"].iter().enumerate() {
        let ruta = format!("{}/tests/proyectos/{n}.json", env!("CARGO_MANIFEST_DIR"));
        let antes = Proyecto::de_json(&std::fs::read_to_string(ruta).unwrap()).unwrap();
        assert_eq!(demos::demo(i), antes, "{n}");
    }
}

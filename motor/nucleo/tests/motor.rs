use cartucho_nucleo::exportar::{mezclar, recortar, wav, Bits};
use cartucho_nucleo::{Motor, Proyecto, Que};
use std::alloc::{GlobalAlloc, Layout, System};
use std::cell::Cell;
use std::sync::Arc;

/// Cuenta los pedidos de memoria de cada hilo
struct Contador;
thread_local!(static PEDIDOS: Cell<usize> = const { Cell::new(0) });
unsafe impl GlobalAlloc for Contador {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        let _ = PEDIDOS.try_with(|p| p.set(p.get() + 1));
        System.alloc(l)
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        let _ = PEDIDOS.try_with(|p| p.set(p.get() + 1));
        System.dealloc(p, l)
    }
}
#[global_allocator]
static MEMORIA: Contador = Contador;

fn proyecto(n: &str) -> Proyecto {
    Proyecto::de_json(&std::fs::read_to_string(format!("{}/tests/proyectos/{n}.json", env!("CARGO_MANIFEST_DIR"))).unwrap()).unwrap()
}
fn nivel(a: &[Vec<f32>; 2]) -> f64 {
    let (s, n) = a.iter().flatten().fold((0., 0), |(s, n), x| (s + (*x as f64).powi(2), n + 1));
    (s / n as f64).sqrt()
}

/// Niveles medidos en la versión web, con cada instrumento solo
#[test]
fn cada_instrumento_suena_tan_fuerte_como_en_la_web() {
    let web = [
        ("aventura", [0.07324, 0.02569, 0.00941, 0.09736, 0.05169, 0.01227, 0.01208, 0.00371]),
        ("dificil", [0.02992, 0.05427, 0.05121, 0.03306, 0.03162, 0.04391, 0.06884, 0.05850]),
    ];
    for (n, niveles) in web {
        for (c, esperado) in niveles.into_iter().enumerate() {
            let mut p = proyecto(n);
            p.canales.iter_mut().enumerate().for_each(|(i, x)| x.solo = i == c);
            let db = 20. * (nivel(&mezclar(&Arc::new(p), Que::Cancion, 44100)) / esperado).log10();
            assert!(db.abs() < 0.15, "{n}, canal {c}: {db:.2} dB de diferencia");
        }
    }
}

#[test]
fn no_pide_memoria_mientras_suena() {
    let (a, b) = (Arc::new(proyecto("dificil")), Arc::new(proyecto("aventura")));
    let mut m = Motor::nuevo(48000, a.clone());
    let (mut l, mut r) = ([0f32; 256], [0f32; 256]);
    let antes = PEDIDOS.get();
    m.metronomo(true);
    m.tocar(Que::Cancion, 0, true);
    for i in 0..4000 {
        m.llenar(&mut l, &mut r);
        if i % 50 == 0 {
            m.probar(i % 8, 60, 1., 0.1);
            m.cambiar(if i % 100 == 0 { b.clone() } else { a.clone() });
            m.niveles();
        }
    }
    assert_eq!(PEDIDOS.get() - antes, 0);
}

#[test]
fn da_igual_de_a_cuantas_muestras_se_pida() {
    let p = Arc::new(proyecto("dificil"));
    let entero = mezclar(&p, Que::Cancion, 44100);
    let mut m = Motor::nuevo(44100, p);
    m.tocar(Que::Cancion, 0, false);
    let (mut i, mut k) = (0, 0);
    while i + 700 < entero[0].len() {
        let n = [1, 480, 37, 512, 699][k % 5];
        let (mut l, mut r) = (vec![0.; n], vec![0.; n]);
        m.llenar(&mut l, &mut r);
        let dif = |a: &[f32], b: &[f32]| a.iter().zip(b).map(|(x, y)| (x - y).abs()).fold(0., f32::max);
        assert!(dif(&l, &entero[0][i..i + n]).max(dif(&r, &entero[1][i..i + n])) < 1e-5, "muestra {i}");
        i += n;
        k += 1;
    }
}

#[test]
fn repite_para_y_avisa_el_paso() {
    let mut m = Motor::nuevo(44100, Arc::new(proyecto("aventura")));
    let (mut l, mut r) = (vec![0.; 441], vec![0.; 441]);
    assert!(m.en_silencio() && m.paso().is_none());
    m.tocar(Que::Patron(0), 14, true);
    let mut vistos = vec![];
    for _ in 0..60 {
        m.llenar(&mut l, &mut r);
        if m.paso() != vistos.last().copied() {
            vistos.extend(m.paso());
        }
    }
    assert_eq!(vistos[..4], [14, 15, 0, 1]);
    assert!(m.niveles()[0] > 0.1);
    m.parar();
    assert!(m.en_silencio() && !m.tocando());
    m.tocar(Que::Patron(99), 0, true);
    assert!(!m.tocando(), "un patrón que no existe no rompe nada");
}

#[test]
fn el_wav_tiene_el_formato_correcto() {
    let mut a = mezclar(&Arc::new(proyecto("aventura")), Que::Patron(0), 48000);
    let antes = a[0].len();
    recortar(&mut a);
    assert!(a[0].len() < antes && a[0].len() == a[1].len());
    assert!(a.iter().flatten().all(|x| x.is_finite()));
    for (bits, b) in [(Bits::B16, 2), (Bits::B24, 3)] {
        let w = wav(&a, 48000, bits);
        assert_eq!((&w[..4], &w[8..16], w.len()), (&b"RIFF"[..], &b"WAVEfmt "[..], 44 + a[0].len() * 2 * b));
    }
}

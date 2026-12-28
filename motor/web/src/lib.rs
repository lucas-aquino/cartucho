//! El motor como módulo de WebAssembly. La página usa una instancia para editar y otra, que dura un
//! momento, para exportar; el hilo de audio usa la suya para sonar.
//!
//! Los textos y proyectos pasan por un buzón en la memoria del módulo: el front pide lugar con
//! `entrada`, escribe ahí, y la función deja su respuesta en el mismo lugar y dice cuánto mide.

use cartucho_nucleo::editor::Respuesta;
use cartucho_nucleo::exportar::{a_mono, recortar, wav, Bits, Mezclado};
use cartucho_nucleo::secuenciador::patrones_en;
use cartucho_nucleo::{demos, Editor, Motor, Proyecto, Que};
use std::cell::RefCell;
use std::sync::Arc;

/// Muestras por lado que entran en la salida
const SALIDA: usize = 4096;

struct Estado {
    editor: Option<Editor>,
    mezcla: Option<Mezclado>,
    audio: Vec<Vec<f32>>,
    motor: Option<Motor>,
    entrada: Vec<u8>,
    izq: [f32; SALIDA],
    der: [f32; SALIDA],
    niveles: [f32; 16],
}

thread_local!(static ESTADO: RefCell<Estado> = const { RefCell::new(Estado { editor: None, mezcla: None, audio: vec![], motor: None, entrada: vec![], izq: [0.; SALIDA], der: [0.; SALIDA], niveles: [0.; 16] }) });

fn con<T>(f: impl FnOnce(&mut Estado) -> T) -> T {
    ESTADO.with_borrow_mut(f)
}
fn motor(f: impl FnOnce(&mut Motor)) {
    con(|e| e.motor.as_mut().map(f));
}
/// Un número negativo es la canción
fn que(n: i32) -> Que {
    usize::try_from(n).map_or(Que::Cancion, Que::Patron)
}

/// Hace lugar para `n` bytes y dice dónde escribirlos
#[no_mangle]
pub extern "C" fn entrada(n: usize) -> *mut u8 {
    con(|e| {
        e.entrada.resize(n, 0);
        e.entrada.as_mut_ptr()
    })
}

fn responder(e: &mut Estado, datos: Vec<u8>) -> usize {
    e.entrada = datos;
    e.entrada.len()
}

// ---------- Editar ----------

/// Cumple la orden en JSON que hay en `entrada`. La respuesta es otro JSON
#[no_mangle]
pub extern "C" fn orden() -> usize {
    con(|e| {
        let editor = e.editor.get_or_insert_with(|| Editor::nuevo(demos::vacio()));
        let r = match serde_json::from_slice(&e.entrada) {
            Ok(o) => editor.cumplir(o),
            Err(_) => Respuesta { error: Some("orden"), ..Respuesta::default() },
        };
        responder(e, serde_json::to_vec(&r).unwrap_or_default())
    })
}

/// El proyecto como se guarda, en JSON
#[no_mangle]
pub extern "C" fn texto() -> usize {
    con(|e| {
        let t = e.editor.as_ref().map(|x| x.proyecto().a_json()).unwrap_or_default();
        responder(e, t.into_bytes())
    })
}

/// El proyecto en un formato compacto, para mandarlo a la instancia que suena. Si `solo` no es
/// negativo, suena solo ese canal
#[no_mangle]
pub extern "C" fn para_sonar(solo: i32) -> usize {
    con(|e| {
        let datos = e.editor.as_ref().and_then(|x| {
            let Ok(solo) = usize::try_from(solo) else { return postcard::to_allocvec(x.proyecto()).ok() };
            let mut p = x.proyecto().clone();
            p.canales.iter_mut().enumerate().for_each(|(i, c)| c.solo = i == solo);
            postcard::to_allocvec(&p).ok()
        });
        responder(e, datos.unwrap_or_default())
    })
}

/// Qué patrones suenan en un paso de la canción: `[[patrón, paso dentro de él], ...]`
#[no_mangle]
pub extern "C" fn suenan(paso: usize) -> usize {
    con(|e| {
        let mut l = vec![];
        if let Some(x) = &e.editor {
            patrones_en(x.proyecto(), Que::Cancion, paso, |p, s, _| l.push((p, s)));
        }
        responder(e, serde_json::to_vec(&l).unwrap_or_default())
    })
}

// ---------- Exportar ----------

/// Empieza a mezclar el proyecto compacto que hay en `entrada`. Devuelve 0 si no se pudo
#[no_mangle]
pub extern "C" fn mezclar(n: i32, hz: u32) -> u32 {
    con(|e| {
        let Ok(p) = postcard::from_bytes::<Proyecto>(&e.entrada) else { return 0 };
        if usize::try_from(n).is_ok_and(|i| i >= p.patrones.len()) {
            return 0;
        }
        e.mezcla = Some(Mezclado::nuevo(Arc::new(p), que(n), hz));
        1
    })
}
/// Calcula `n` muestras más y dice qué parte lleva, de 0 a 1
#[no_mangle]
pub extern "C" fn avanzar(n: usize) -> f64 {
    con(|e| e.mezcla.as_mut().map_or(1., |m| m.avanzar(n)))
}
/// Termina la mezcla y devuelve cuántas muestras tiene cada lado
#[no_mangle]
pub extern "C" fn terminar(mono: u32) -> usize {
    con(|e| {
        let Some(m) = e.mezcla.take() else { return 0 };
        let mut a = m.terminar();
        recortar(&mut a);
        e.audio = if mono != 0 { vec![a_mono(&a)] } else { a.into() };
        e.audio[0].len()
    })
}
#[no_mangle]
pub extern "C" fn audio(lado: usize) -> *const f32 {
    con(|e| e.audio.get(lado).map_or(std::ptr::null(), |a| a.as_ptr()))
}
/// El archivo WAV de lo mezclado
#[no_mangle]
pub extern "C" fn a_wav(hz: u32, bits: u32) -> usize {
    con(|e| {
        if e.audio.is_empty() {
            return responder(e, vec![]);
        }
        let w = wav(&e.audio, hz, if bits == 24 { Bits::B24 } else { Bits::B16 });
        responder(e, w)
    })
}

// ---------- Sonar ----------

/// Toma el proyecto compacto que hay en `entrada`. Crea el motor si no lo había. Devuelve 0 si no se pudo.
#[no_mangle]
pub extern "C" fn proyecto(hz: u32) -> u32 {
    con(|e| {
        let Ok(p) = postcard::from_bytes(&e.entrada).map(Arc::new) else { return 0 };
        match &mut e.motor {
            Some(m) => drop(m.cambiar(p)),
            None => e.motor = Some(Motor::nuevo(hz, p)),
        }
        1
    })
}

#[no_mangle]
pub extern "C" fn tocar(n: i32, desde: usize, repite: u32) {
    motor(|m| {
        m.parar();
        m.tocar(que(n), desde, repite != 0)
    })
}

/// Con `paso` negativo sigue por donde iba
#[no_mangle]
pub extern "C" fn seguir(n: i32, paso: i32) {
    motor(|m| m.seguir(que(n), usize::try_from(paso).ok()))
}

#[no_mangle]
pub extern "C" fn parar() {
    motor(|m| m.parar())
}

#[no_mangle]
pub extern "C" fn metronomo(encendido: u32) {
    motor(|m| m.metronomo(encendido != 0))
}

#[no_mangle]
pub extern "C" fn probar(canal: usize, tono: u32, fuerza: f64, largo: f64) {
    motor(|m| m.probar(canal, tono.min(127) as u8, fuerza, largo))
}

/// Calcula `n` muestras (hasta 4096), que quedan en `izq` y `der`
#[no_mangle]
pub extern "C" fn llenar(n: usize) {
    con(|e| {
        let n = n.min(SALIDA);
        if let Some(m) = &mut e.motor {
            m.llenar(&mut e.izq[..n], &mut e.der[..n])
        }
    })
}
#[no_mangle]
pub extern "C" fn izq() -> *const f32 {
    con(|e| e.izq.as_ptr())
}
#[no_mangle]
pub extern "C" fn der() -> *const f32 {
    con(|e| e.der.as_ptr())
}

/// Cuántos pasos sonaron: si cambió, `paso` y `que_suena` tienen uno nuevo
#[no_mangle]
pub extern "C" fn cuenta() -> u32 {
    con(|e| e.motor.as_ref().and_then(|m| m.pulso()).map_or(0, |p| p.cuenta as u32))
}
#[no_mangle]
pub extern "C" fn paso() -> i32 {
    con(|e| e.motor.as_ref().and_then(|m| m.pulso()).map_or(-1, |p| p.paso as i32))
}
#[no_mangle]
pub extern "C" fn que_suena() -> i32 {
    con(|e| match e.motor.as_ref().and_then(|m| m.pulso()).map(|p| p.que) {
        Some(Que::Patron(p)) => p as i32,
        _ => -1,
    })
}

/// 16 números: el nivel de cada canal desde la última consulta
#[no_mangle]
pub extern "C" fn niveles() -> *const f32 {
    con(|e| {
        e.niveles = e.motor.as_mut().map_or([0.; 16], |m| m.niveles());
        e.niveles.as_ptr()
    })
}

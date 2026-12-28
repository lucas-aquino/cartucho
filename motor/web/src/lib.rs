//! El motor como módulo de WebAssembly. Cada instancia del módulo tiene un solo motor.
//!
//! Los datos pasan por dos buzones en la memoria del módulo: `entrada`, donde el front escribe el
//! proyecto, y `salida`, donde queda el audio.

use cartucho_nucleo::{Motor, Proyecto, Que};
use std::cell::RefCell;
use std::sync::Arc;

/// Muestras por lado que entran en la salida
const SALIDA: usize = 4096;

struct Estado {
    motor: Option<Motor>,
    entrada: Vec<u8>,
    izq: [f32; SALIDA],
    der: [f32; SALIDA],
    niveles: [f32; 16],
}

thread_local!(static ESTADO: RefCell<Estado> = const { RefCell::new(Estado { motor: None, entrada: vec![], izq: [0.; SALIDA], der: [0.; SALIDA], niveles: [0.; 16] }) });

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

/// Traduce el proyecto en JSON que hay en `entrada` a un formato compacto, que queda ahí mismo.
/// Devuelve cuánto mide, o 0 si no es un proyecto. Es la parte lenta: se hace fuera del hilo de audio.
#[no_mangle]
pub extern "C" fn traducir() -> usize {
    con(|e| {
        let p = std::str::from_utf8(&e.entrada).ok().and_then(|s| Proyecto::de_json(s).ok());
        e.entrada = p.and_then(|p| postcard::to_allocvec(&p).ok()).unwrap_or_default();
        e.entrada.len()
    })
}

/// Toma el proyecto ya traducido que hay en `entrada`. Crea el motor si no lo había. Devuelve 0 si no se pudo.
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

//! El motor como biblioteca nativa, con funciones de C para que la llame cualquier front.
//!
//! El front pide un [`Cartucho`] con `cartucho_nuevo` y lo pasa en cada llamada, siempre desde el
//! mismo hilo. Las órdenes de edición y sus respuestas son el mismo JSON que en la web.

mod audio;
mod exportar;

use audio::Salida;
use cartucho_nucleo::editor::Respuesta;
use cartucho_nucleo::{demos, Editor, Proyecto, Que};
use exportar::{Pedido, Trabajo};
use std::sync::Arc;

pub struct Cartucho {
    editor: Editor,
    salida: Option<Salida>,
    metronomo: bool,
    /// Se oye solo este instrumento, sin tocar los M y S del proyecto
    solo: Option<usize>,
    trabajo: Option<Trabajo>,
    respuesta: Vec<u8>,
    /// Por qué no se pudo abrir el audio la última vez
    error: String,
}

impl Cartucho {
    fn para_sonar(&self) -> Arc<Proyecto> {
        let mut p = self.editor.proyecto().clone();
        if let Some(solo) = self.solo {
            p.canales.iter_mut().enumerate().for_each(|(i, c)| c.solo = i == solo);
        }
        Arc::new(p)
    }
    /// La salida de audio se abre recién al necesitarla, y otra vez si se perdió (por ejemplo, al
    /// desconectar los auriculares)
    fn salida(&mut self) -> Option<&Salida> {
        if self.salida.as_ref().is_none_or(Salida::perdida) {
            self.salida = None;
            match Salida::abrir(self.para_sonar()) {
                Ok(s) => {
                    s.metronomo(self.metronomo);
                    (self.salida, self.error) = (Some(s), String::new());
                }
                Err(e) => self.error = e,
            }
        }
        self.salida.as_ref()
    }
}

fn que(n: i32) -> Que {
    usize::try_from(n).map_or(Que::Cancion, Que::Patron)
}

#[no_mangle]
pub extern "C" fn cartucho_nuevo() -> *mut Cartucho {
    Box::into_raw(Box::new(Cartucho {
        editor: Editor::nuevo(demos::vacio()),
        salida: None,
        metronomo: false,
        solo: None,
        trabajo: None,
        respuesta: vec![],
        error: String::new(),
    }))
}

/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y no se puede volver a usar.
#[no_mangle]
pub unsafe extern "C" fn cartucho_cerrar(c: *mut Cartucho) {
    drop(Box::from_raw(c));
}

/// Cumple una orden en JSON de `n` bytes. Deja el largo de la respuesta en `largo`; la respuesta
/// vale hasta la próxima llamada.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, `orden` apuntar a `n` bytes y `largo` a un número.
#[no_mangle]
pub unsafe extern "C" fn cartucho_orden(c: *mut Cartucho, orden: *const u8, n: usize, largo: *mut usize) -> *const u8 {
    let c = &mut *c;
    let r = match serde_json::from_slice(std::slice::from_raw_parts(orden, n)) {
        Ok(o) => c.editor.cumplir(o),
        Err(_) => Respuesta { error: Some("orden"), ..Respuesta::default() },
    };
    if !r.cambios.is_empty() {
        if let Some(s) = &c.salida {
            s.cambiar(c.para_sonar());
        }
    }
    c.respuesta = serde_json::to_vec(&r).unwrap_or_default();
    *largo = c.respuesta.len();
    c.respuesta.as_ptr()
}

/// El proyecto como se guarda. Igual que `cartucho_orden`, vale hasta la próxima llamada.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `largo` apuntar a un número.
#[no_mangle]
pub unsafe extern "C" fn cartucho_texto(c: *mut Cartucho, largo: *mut usize) -> *const u8 {
    let c = &mut *c;
    c.respuesta = c.editor.proyecto().a_json().into_bytes();
    *largo = c.respuesta.len();
    c.respuesta.as_ptr()
}

/// Por qué no se pudo abrir el audio, o nada. Vale hasta la próxima llamada.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `largo` apuntar a un número.
#[no_mangle]
pub unsafe extern "C" fn cartucho_error(c: *const Cartucho, largo: *mut usize) -> *const u8 {
    let c = &*c;
    *largo = c.error.len();
    c.error.as_ptr()
}

/// Abre la salida de audio, para que la primera nota no espere. Devuelve 0 si no se pudo.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_preparar(c: *mut Cartucho) -> u32 {
    (*c).salida().is_some() as u32
}

/// Toca un patrón, o la canción si `n` es negativo. Devuelve 0 si no hay salida de audio.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_tocar(c: *mut Cartucho, n: i32, desde: usize) -> u32 {
    (*c).salida().map(|s| s.tocar(que(n), desde)).is_some() as u32
}

/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_seguir(c: *mut Cartucho, n: i32) {
    if let Some(s) = &(*c).salida {
        s.seguir(que(n));
    }
}

/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_parar(c: *mut Cartucho) {
    if let Some(s) = &(*c).salida {
        s.parar();
    }
}

/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_metronomo(c: *mut Cartucho, encendido: u32) {
    let c = &mut *c;
    c.metronomo = encendido != 0;
    if let Some(s) = &c.salida {
        s.metronomo(c.metronomo);
    }
}

/// Se oye solo ese instrumento, o todos si `canal` es negativo.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_solo(c: *mut Cartucho, canal: i32) {
    let c = &mut *c;
    let solo = usize::try_from(canal).ok();
    if c.solo != solo {
        c.solo = solo;
        if let Some(s) = &c.salida {
            s.cambiar(c.para_sonar());
        }
    }
}

/// Los picos de los 16 canales y de la salida, de 0 a 1 o un poco más, desde la última lectura.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `niveles` apuntar a lugar para 17 números.
#[no_mangle]
pub unsafe extern "C" fn cartucho_niveles(c: *const Cartucho, niveles: *mut f32) {
    let v = (*c).salida.as_ref().map_or([0.; audio::NIVELES], Salida::niveles);
    niveles.copy_from_nonoverlapping(v.as_ptr(), v.len());
}

/// Las últimas 1024 muestras que salieron, en mono.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `onda` apuntar a lugar para 1024 números.
#[no_mangle]
pub unsafe extern "C" fn cartucho_onda(c: *const Cartucho, onda: *mut f32) {
    let v = (*c).salida.as_ref().map_or([0.; audio::ONDA], Salida::onda);
    onda.copy_from_nonoverlapping(v.as_ptr(), v.len());
}

/// Empieza a armar un archivo de audio en otro hilo, según un [`Pedido`] en JSON de `n` bytes. Si había
/// otro en marcha, lo deja. Devuelve 0 si el pedido está mal.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `pedido` apuntar a `n` bytes.
#[no_mangle]
pub unsafe extern "C" fn cartucho_exportar(c: *mut Cartucho, pedido: *const u8, n: usize) -> u32 {
    let c = &mut *c;
    c.trabajo = None;
    let Ok(p) = serde_json::from_slice::<Pedido>(std::slice::from_raw_parts(pedido, n)) else { return 0 };
    c.trabajo = Trabajo::empezar(Arc::new(c.editor.proyecto().clone()), p);
    c.trabajo.is_some() as u32
}

/// Cuánto lleva, de 0 a 1. Con 1 el archivo ya está; -1 si no se pudo o no hay nada en marcha.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_avance(c: *mut Cartucho) -> f32 {
    (*c).trabajo.as_mut().map_or(-1., Trabajo::avance)
}

/// El archivo terminado, o nada. Vale hasta `cartucho_soltar` u otro `cartucho_exportar`.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `largo` apuntar a un número.
#[no_mangle]
pub unsafe extern "C" fn cartucho_archivo(c: *const Cartucho, largo: *mut usize) -> *const u8 {
    let b = (*c).trabajo.as_ref().map_or(&[][..], Trabajo::archivo);
    *largo = b.len();
    b.as_ptr()
}

/// Deja lo que se esté exportando y libera el archivo.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_soltar(c: *mut Cartucho) {
    (*c).trabajo = None;
}

/// Hace sonar una nota suelta. Devuelve 0 si no hay salida de audio.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_probar(c: *mut Cartucho, canal: usize, tono: u8, fuerza: f64, largo: f64) -> u32 {
    (*c).salida().map(|s| s.probar(canal, tono, fuerza, largo)).is_some() as u32
}

/// Aprieta una tecla: suena hasta `cartucho_tecla_suelta`. Devuelve 0 si no hay salida de audio.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_tecla(c: *mut Cartucho, canal: usize, tono: u8, fuerza: f64) -> u32 {
    (*c).salida().map(|s| s.apretar(canal, tono, fuerza)).is_some() as u32
}

/// Levanta la tecla de ese tono.
///
/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_tecla_suelta(c: *const Cartucho, tono: u8) {
    if let Some(s) = &(*c).salida {
        s.soltar(tono);
    }
}

/// Cómo va el sonido
#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
pub struct Estado {
    /// Cuántos pasos sonaron; 0 si está parado
    pub cuenta: u32,
    pub paso: i32,
    /// El patrón que suena, o -1 si es la canción
    pub que: i32,
    pub hz: u32,
    /// Muestras que pide el sistema cada vez
    pub bloque: u32,
    /// Microsegundos entre el último `probar` y su sonido saliendo del equipo, según el sistema
    pub retraso: u32,
    /// Veces que el sistema avisó un corte
    pub cortes: u32,
    /// 1 si hay salida de audio
    pub hay_salida: u32,
}

/// # Safety
/// `c` tiene que venir de `cartucho_nuevo`, y `estado` apuntar a un `Estado`.
#[no_mangle]
pub unsafe extern "C" fn cartucho_estado(c: *const Cartucho, estado: *mut Estado) {
    *estado = (*c).salida.as_ref().map(Salida::estado).unwrap_or_default();
}

#[cfg(test)]
mod pruebas {
    use super::*;

    #[test]
    fn el_solo_del_piano_no_cambia_el_proyecto() {
        let c = cartucho_nuevo();
        unsafe {
            cartucho_solo(c, 2);
            let solos: Vec<_> = (*c).para_sonar().canales.iter().map(|x| x.solo).collect();
            assert!(solos[2] && solos.iter().filter(|x| **x).count() == 1);
            assert!((*c).editor.proyecto().canales.iter().all(|x| !x.solo));
            cartucho_solo(c, -1);
            assert!((*c).para_sonar().canales.iter().all(|x| !x.solo));
            cartucho_cerrar(c);
        }
    }
}

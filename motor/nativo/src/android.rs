//! La salida en Android, con AAudio, el audio de baja latencia del sistema.

use super::Salida;
use cartucho_nucleo::Proyecto;
use ndk::audio::{
    AudioCallbackResult, AudioDirection, AudioFormat, AudioPerformanceMode, AudioSharingMode, AudioStream, AudioStreamBuilder, Clockid,
};
use std::sync::{atomic::Ordering::Relaxed, Arc};

pub type Corriente = AudioStream;

fn pedido() -> ndk::audio::Result<AudioStreamBuilder> {
    Ok(AudioStreamBuilder::new()?
        .direction(AudioDirection::Output)
        .performance_mode(AudioPerformanceMode::LowLatency)
        // Si no se puede, el sistema da la compartida
        .sharing_mode(AudioSharingMode::Exclusive)
        .format(AudioFormat::PCM_Float)
        .channel_count(2))
}

pub fn abrir(p: &Arc<Proyecto>) -> Result<Salida, String> {
    con(p).map_err(|e| format!("AAudio: {e:?}"))
}

fn con(p: &Arc<Proyecto>) -> ndk::audio::Result<Salida> {
    // Primero se averigua la frecuencia propia del equipo: con otra, el sistema convierte y tarda más
    let hz = pedido()?.open_stream()?.sample_rate();
    let (mut hilo, salida) = Salida::partes(p, hz as u32);
    let c = salida.compartido.clone();
    let mut cortes = 0;
    let corriente = pedido()?
        .sample_rate(hz)
        .data_callback(Box::new(move |s, datos, n| {
            let nuevos = s.x_run_count();
            if nuevos > cortes {
                cortes = nuevos;
                hilo.c.cortes.store(nuevos as u32, Relaxed);
                // Un poco más de margen, hasta lo que permita el sistema
                let _ = s.set_buffer_size_in_frames(s.buffer_size_in_frames() + s.frames_per_burst());
            }
            hilo.atender(falta(s, hz));
            // SAFETY: AAudio da lugar para `n` muestras de los dos canales pedidos, en f32
            let sale = unsafe { std::slice::from_raw_parts_mut(datos.cast::<f32>(), n as usize * 2) };
            hilo.llenar(sale, 2);
            AudioCallbackResult::Continue
        }))
        // Por ejemplo, al enchufar o sacar los auriculares
        .error_callback(Box::new(move |_, _| c.perdida.store(true, Relaxed)))
        .open_stream()?;
    // Dos ráfagas es lo mínimo que recomienda Android para no cortarse
    let _ = corriente.set_buffer_size_in_frames(corriente.frames_per_burst() * 2);
    corriente.request_start()?;
    Ok(Salida { _corriente: Some(corriente), ..salida })
}

/// Microsegundos hasta que se oiga la próxima muestra que se escriba
fn falta(s: &AudioStream, hz: i32) -> u32 {
    let us = |muestras: i64| muestras * 1_000_000 / hz as i64;
    // Recién abierta, la salida todavía no sabe por dónde va: vale lo que hay en espera
    let Ok(t) = s.timestamp(Clockid::Monotonic) else { return us(s.buffer_size_in_frames() as i64) as u32 };
    let mut ya = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    // SAFETY: `ya` es un timespec válido
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut ya) };
    // En los teléfonos de 32 bits estos números son más chicos
    #[allow(clippy::unnecessary_cast)]
    let ya = ya.tv_sec as i64 * 1_000_000_000 + ya.tv_nsec as i64;
    (us(s.frames_written() - t.frame_position) + (t.time_nanoseconds - ya) / 1000).clamp(0, 5_000_000) as u32
}

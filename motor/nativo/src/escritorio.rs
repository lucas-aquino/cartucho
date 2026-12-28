//! La salida en Windows y Linux, con cpal.

use super::{Hilo, Salida};
use cartucho_nucleo::Proyecto;
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{BufferSize, Device, ErrorKind, FromSample, SampleFormat, SizedSample, Stream, StreamConfig};
use std::sync::{atomic::Ordering::Relaxed, Arc};

pub type Corriente = Stream;

pub fn abrir(p: &Arc<Proyecto>) -> Result<Salida, String> {
    let d = cpal::default_host().default_output_device().ok_or("No hay ningún dispositivo de audio")?;
    let mut error = String::from("Formato de audio desconocido");
    for (c, f) in opciones(&d) {
        let r = match f {
            SampleFormat::F32 => con::<f32>(&d, c, p),
            SampleFormat::I16 => con::<i16>(&d, c, p),
            SampleFormat::I32 => con::<i32>(&d, c, p),
            _ => continue,
        };
        match r {
            Ok(s) => return Ok(s),
            Err(e) => error = e.to_string(),
        }
    }
    Err(error)
}

/// Las configuraciones a intentar, en orden
fn opciones(d: &Device) -> Vec<(StreamConfig, SampleFormat)> {
    let fija = |hz| (StreamConfig { channels: 2, sample_rate: hz, buffer_size: BufferSize::Default }, SampleFormat::F32);
    d.default_output_config().map(|c| (c.config(), c.sample_format())).into_iter().chain([fija(48000), fija(44100)]).collect()
}

fn con<T: SizedSample + FromSample<f32>>(d: &Device, config: StreamConfig, p: &Arc<Proyecto>) -> Result<Salida, cpal::Error> {
    let (mut hilo, salida): (Hilo, Salida) = Salida::partes(p, config.sample_rate);
    let c = salida.compartido.clone();
    let canales = config.channels as usize;
    let corriente = d.build_output_stream(
        config,
        move |sale: &mut [T], info: &cpal::OutputCallbackInfo| {
            let t = info.timestamp();
            let falta = t.playback.checked_duration_since(t.callback).unwrap_or_default();
            hilo.atender(falta.as_micros() as u32);
            hilo.llenar(sale, canales);
        },
        move |error: cpal::Error| match error.kind() {
            ErrorKind::Xrun => drop(c.cortes.fetch_add(1, Relaxed)),
            // Suena igual, solo que con menos prioridad
            ErrorKind::RealtimeDenied => {}
            _ => c.perdida.store(true, Relaxed),
        },
        None,
    )?;
    corriente.play()?;
    Ok(Salida { _corriente: Some(corriente), ..salida })
}

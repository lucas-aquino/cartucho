//! La salida de audio del equipo. El motor vive en el hilo de audio: se le habla por un canal y
//! contesta con números sueltos, así ese hilo nunca espera a nadie.

use crate::Estado;
use cartucho_nucleo::{Motor, Proyecto, Que};
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{BufferSize, Device, ErrorKind, FromSample, SampleFormat, SizedSample, Stream, StreamConfig};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering::Relaxed};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender};
use std::sync::Arc;
use std::time::Instant;

/// Muestras que se calculan de una vez
const TROZO: usize = 1024;

pub enum Aviso {
    Cambiar(Arc<Proyecto>),
    Tocar(Que, usize),
    Seguir(Que),
    Parar,
    Probar { canal: usize, tono: u8, fuerza: f64, largo: f64, cuando: Instant },
}

#[derive(Default)]
struct Compartido {
    /// Cuenta (32 bits), qué suena más uno (16) y paso (16), juntos para que no se mezclen dos pulsos
    pulso: AtomicU64,
    bloque: AtomicU32,
    retraso: AtomicU32,
    cortes: AtomicU32,
    perdida: AtomicBool,
}

pub struct Salida {
    avisos: SyncSender<Aviso>,
    /// Los proyectos viejos vuelven por aquí: soltar memoria en el hilo de audio podría cortarlo
    basura: Receiver<Arc<Proyecto>>,
    compartido: Arc<Compartido>,
    hz: u32,
    _corriente: Stream,
}

impl Salida {
    pub fn abrir(p: Arc<Proyecto>) -> Option<Salida> {
        // En Android, consultar los dispositivos pasa por Java y puede no estar disponible
        catch_unwind(AssertUnwindSafe(|| {
            let d = cpal::default_host().default_output_device()?;
            opciones(&d).into_iter().find_map(|(c, f)| match f {
                SampleFormat::F32 => Self::con::<f32>(&d, c, &p),
                SampleFormat::I16 => Self::con::<i16>(&d, c, &p),
                SampleFormat::I32 => Self::con::<i32>(&d, c, &p),
                _ => None,
            })
        }))
        .ok()
        .flatten()
    }

    fn con<T: SizedSample + FromSample<f32>>(d: &Device, config: StreamConfig, p: &Arc<Proyecto>) -> Option<Salida> {
        let (avisos, recibe) = sync_channel(256);
        let (tira, basura) = sync_channel(256);
        let compartido = Arc::new(Compartido::default());
        let (c, e) = (compartido.clone(), compartido.clone());
        let mut hilo = Hilo { motor: Motor::nuevo(config.sample_rate, p.clone()), recibe, tira, c, izq: [0.; TROZO], der: [0.; TROZO] };
        let canales = config.channels as usize;
        let corriente = d
            .build_output_stream(
                config,
                move |sale: &mut [T], info: &cpal::OutputCallbackInfo| {
                    let t = info.timestamp();
                    let falta = t.playback.checked_duration_since(t.callback).unwrap_or_default();
                    hilo.atender(falta.as_micros() as u32);
                    hilo.llenar(sale, canales);
                },
                move |error: cpal::Error| match error.kind() {
                    ErrorKind::Xrun => drop(e.cortes.fetch_add(1, Relaxed)),
                    // Suena igual, solo que con menos prioridad
                    ErrorKind::RealtimeDenied => {}
                    _ => e.perdida.store(true, Relaxed),
                },
                None,
            )
            .ok()?;
        corriente.play().ok()?;
        Some(Salida { avisos, basura, compartido, hz: config.sample_rate, _corriente: corriente })
    }

    fn avisar(&self, a: Aviso) {
        while self.basura.try_recv().is_ok() {}
        // Si se llena es que el audio está detenido: no hay a quién esperar
        let _ = self.avisos.try_send(a);
    }
    pub fn cambiar(&self, p: Arc<Proyecto>) {
        self.avisar(Aviso::Cambiar(p));
    }
    pub fn tocar(&self, que: Que, desde: usize) {
        self.avisar(Aviso::Tocar(que, desde));
    }
    pub fn seguir(&self, que: Que) {
        self.avisar(Aviso::Seguir(que));
    }
    pub fn parar(&self) {
        self.avisar(Aviso::Parar);
    }
    pub fn probar(&self, canal: usize, tono: u8, fuerza: f64, largo: f64) {
        self.avisar(Aviso::Probar { canal, tono, fuerza, largo, cuando: Instant::now() });
    }
    pub fn perdida(&self) -> bool {
        self.compartido.perdida.load(Relaxed)
    }
    pub fn estado(&self) -> Estado {
        let (c, p) = (&self.compartido, self.compartido.pulso.load(Relaxed));
        Estado {
            cuenta: (p >> 32) as u32,
            que: (p >> 16 & 0xffff) as i32 - 1,
            paso: (p & 0xffff) as i32,
            hz: self.hz,
            bloque: c.bloque.load(Relaxed),
            retraso: c.retraso.load(Relaxed),
            cortes: c.cortes.load(Relaxed),
            hay_salida: !self.perdida() as u32,
        }
    }
}

/// Las configuraciones a intentar, en orden
fn opciones(d: &Device) -> Vec<(StreamConfig, SampleFormat)> {
    let fija = |hz| (StreamConfig { channels: 2, sample_rate: hz, buffer_size: BufferSize::Default }, SampleFormat::F32);
    if cfg!(target_os = "android") {
        return vec![fija(48000), fija(44100)];
    }
    d.default_output_config().map(|c| (c.config(), c.sample_format())).into_iter().chain([fija(48000), fija(44100)]).collect()
}

struct Hilo {
    motor: Motor,
    recibe: Receiver<Aviso>,
    tira: SyncSender<Arc<Proyecto>>,
    c: Arc<Compartido>,
    izq: [f32; TROZO],
    der: [f32; TROZO],
}

impl Hilo {
    /// `falta`: microsegundos hasta que se oiga lo que se calcule ahora
    fn atender(&mut self, falta: u32) {
        while let Ok(a) = self.recibe.try_recv() {
            match a {
                Aviso::Cambiar(p) => drop(self.tira.try_send(self.motor.cambiar(p))),
                Aviso::Tocar(que, desde) => {
                    self.motor.parar();
                    self.motor.tocar(que, desde, true);
                }
                Aviso::Seguir(que) => self.motor.seguir(que, None),
                Aviso::Parar => self.motor.parar(),
                Aviso::Probar { canal, tono, fuerza, largo, cuando } => {
                    self.motor.probar(canal, tono, fuerza, largo);
                    self.c.retraso.store(cuando.elapsed().as_micros() as u32 + falta, Relaxed);
                }
            }
        }
    }

    fn llenar<T: SizedSample + FromSample<f32>>(&mut self, sale: &mut [T], canales: usize) {
        self.c.bloque.store((sale.len() / canales) as u32, Relaxed);
        for parte in sale.chunks_mut(TROZO * canales) {
            let n = parte.len() / canales;
            self.motor.llenar(&mut self.izq[..n], &mut self.der[..n]);
            for (i, marco) in parte.chunks_mut(canales).enumerate() {
                let (l, r) = (self.izq[i], self.der[i]);
                match marco {
                    [uno] => *uno = T::from_sample((l + r) / 2.),
                    [a, b, resto @ ..] => {
                        (*a, *b) = (T::from_sample(l), T::from_sample(r));
                        resto.fill(T::EQUILIBRIUM);
                    }
                    [] => {}
                }
            }
        }
        let p = self.motor.pulso().filter(|_| self.motor.tocando()).map_or(0, |p| {
            let que = if let Que::Patron(i) = p.que { i as u64 + 1 } else { 0 };
            (p.cuenta & 0xffff_ffff) << 32 | que << 16 | p.paso as u64 & 0xffff
        });
        self.c.pulso.store(p, Relaxed);
    }
}

#[cfg(test)]
mod pruebas {
    use super::*;
    use cartucho_nucleo::demos;

    #[test]
    fn atiende_avisos_y_llena_cualquier_formato() {
        let p = Arc::new(demos::demo(0));
        let (avisos, recibe) = sync_channel(8);
        let (tira, basura) = sync_channel(8);
        let c = Arc::new(Compartido::default());
        let mut h = Hilo { motor: Motor::nuevo(48000, p.clone()), recibe, tira, c: c.clone(), izq: [0.; TROZO], der: [0.; TROZO] };
        avisos.send(Aviso::Tocar(Que::Patron(1), 0)).unwrap();
        avisos.send(Aviso::Cambiar(p)).unwrap();
        h.atender(0);
        assert!(basura.try_recv().is_ok());
        for canales in [1, 2, 6] {
            let mut b = vec![0i16; 3000 * canales];
            h.llenar(&mut b, canales);
            assert!(b.iter().any(|x| x.abs() > 500), "{canales}");
            assert!(canales < 3 || b.chunks(canales).all(|m| m[2..].iter().all(|x| *x == 0)));
        }
        let v = c.pulso.load(Relaxed);
        assert!(v >> 32 > 0 && v >> 16 & 0xffff == 2);
        avisos.send(Aviso::Parar).unwrap();
        avisos.send(Aviso::Probar { canal: 4, tono: 72, fuerza: 1., largo: 0.2, cuando: Instant::now() }).unwrap();
        h.atender(5000);
        h.llenar(&mut [0f32; 256], 2);
        assert_eq!(c.pulso.load(Relaxed), 0);
        assert!(c.retraso.load(Relaxed) >= 5000);
    }
}

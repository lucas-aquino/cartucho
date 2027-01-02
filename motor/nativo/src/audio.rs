//! La salida de audio del equipo. El motor vive en el hilo de audio: se le habla por un canal y
//! contesta con números sueltos, así ese hilo nunca espera a nadie.

use crate::Estado;
use cartucho_nucleo::{proyecto::MAX_CANALES, Motor, Proyecto, Que};
use dasp_sample::{FromSample, Sample};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering::Relaxed};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender};
use std::sync::Arc;
use std::time::Instant;

#[cfg_attr(target_os = "android", path = "android.rs")]
#[cfg_attr(not(target_os = "android"), path = "escritorio.rs")]
mod equipo;

pub const NIVELES: usize = MAX_CANALES + 1;

/// Muestras que se guardan para dibujar lo que suena
pub const ONDA: usize = 1024;

/// Muestras que se calculan de una vez
const TROZO: usize = 1024;

pub enum Aviso {
    Cambiar(Arc<Proyecto>),
    Tocar(Que, usize),
    Seguir(Que),
    Parar,
    Metronomo(bool),
    Apretar { canal: usize, tono: u8, fuerza: f64 },
    Soltar(u8),
    Probar { canal: usize, tono: u8, fuerza: f64, largo: f64, cuando: Instant },
}

/// Las últimas muestras que salieron, en mono. Se pisan en ronda, y `van` cuenta cuántas pasaron
struct Onda {
    van: AtomicU32,
    muestras: [AtomicU32; ONDA * 2],
}

impl Default for Onda {
    fn default() -> Onda {
        Onda { van: AtomicU32::new(0), muestras: [const { AtomicU32::new(0) }; ONDA * 2] }
    }
}

#[derive(Default)]
struct Compartido {
    /// Cuenta (32 bits), qué suena más uno (16) y paso (16), juntos para que no se mezclen dos pulsos
    pulso: AtomicU64,
    bloque: AtomicU32,
    retraso: AtomicU32,
    cortes: AtomicU32,
    /// El pico de cada canal desde la última lectura, y al final el de la salida. Son f32 positivos: sus
    /// bits crecen igual que el número
    niveles: [AtomicU32; NIVELES],
    onda: Onda,
    perdida: AtomicBool,
}

pub struct Salida {
    avisos: SyncSender<Aviso>,
    /// Los proyectos viejos vuelven por aquí: soltar memoria en el hilo de audio podría cortarlo
    basura: Receiver<Arc<Proyecto>>,
    compartido: Arc<Compartido>,
    hz: u32,
    /// Mientras exista, suena
    _corriente: Option<equipo::Corriente>,
}

impl Salida {
    /// Si no se puede, dice por qué
    pub fn abrir(p: Arc<Proyecto>) -> Result<Salida, String> {
        equipo::abrir(&p)
    }

    /// Las dos puntas: lo que se queda en el hilo de audio y lo que usa el resto
    fn partes(p: &Arc<Proyecto>, hz: u32) -> (Hilo, Salida) {
        let (avisos, recibe) = sync_channel(256);
        let (tira, basura) = sync_channel(256);
        let compartido = Arc::new(Compartido::default());
        let hilo = Hilo { motor: Motor::nuevo(hz, p.clone()), recibe, tira, c: compartido.clone(), izq: [0.; TROZO], der: [0.; TROZO] };
        (hilo, Salida { avisos, basura, compartido, hz, _corriente: None })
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
    pub fn metronomo(&self, encendido: bool) {
        self.avisar(Aviso::Metronomo(encendido));
    }
    /// Los picos desde la última vez que se preguntó
    pub fn niveles(&self) -> [f32; NIVELES] {
        std::array::from_fn(|i| f32::from_bits(self.compartido.niveles[i].swap(0, Relaxed)))
    }
    /// Las últimas muestras, de la más vieja a la más nueva
    pub fn onda(&self) -> [f32; ONDA] {
        let o = &self.compartido.onda;
        let van = o.van.load(Relaxed) as usize;
        std::array::from_fn(|i| f32::from_bits(o.muestras[van.wrapping_add(ONDA + i) % (ONDA * 2)].load(Relaxed)))
    }
    pub fn probar(&self, canal: usize, tono: u8, fuerza: f64, largo: f64) {
        self.avisar(Aviso::Probar { canal, tono, fuerza, largo, cuando: Instant::now() });
    }
    pub fn apretar(&self, canal: usize, tono: u8, fuerza: f64) {
        self.avisar(Aviso::Apretar { canal, tono, fuerza });
    }
    pub fn soltar(&self, tono: u8) {
        self.avisar(Aviso::Soltar(tono));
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
                Aviso::Metronomo(si) => self.motor.metronomo(si),
                Aviso::Apretar { canal, tono, fuerza } => self.motor.apretar(canal, tono, fuerza),
                Aviso::Soltar(tono) => self.motor.soltar(tono),
                Aviso::Probar { canal, tono, fuerza, largo, cuando } => {
                    self.motor.probar(canal, tono, fuerza, largo);
                    self.c.retraso.store(cuando.elapsed().as_micros() as u32 + falta, Relaxed);
                }
            }
        }
    }

    fn llenar<T: Sample + FromSample<f32>>(&mut self, sale: &mut [T], canales: usize) {
        self.c.bloque.store((sale.len() / canales) as u32, Relaxed);
        let mut pico = 0f32;
        let mut van = self.c.onda.van.load(Relaxed);
        for parte in sale.chunks_mut(TROZO * canales) {
            let n = parte.len() / canales;
            self.motor.llenar(&mut self.izq[..n], &mut self.der[..n]);
            for (i, marco) in parte.chunks_mut(canales).enumerate() {
                let (l, r) = (self.izq[i], self.der[i]);
                pico = pico.max(l.abs()).max(r.abs());
                self.c.onda.muestras[van as usize % (ONDA * 2)].store(((l + r) / 2.).to_bits(), Relaxed);
                van = van.wrapping_add(1);
                match marco {
                    [uno] => *uno = T::from_sample_((l + r) / 2.),
                    [a, b, resto @ ..] => {
                        (*a, *b) = (T::from_sample_(l), T::from_sample_(r));
                        resto.fill(T::EQUILIBRIUM);
                    }
                    [] => {}
                }
            }
        }
        self.c.onda.van.store(van, Relaxed);
        for (n, v) in self.c.niveles.iter().zip(self.motor.niveles().into_iter().chain([pico])) {
            n.fetch_max(v.to_bits(), Relaxed);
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
        let (mut h, s) = Salida::partes(&p, 48000);
        let (avisos, basura, c) = (s.avisos.clone(), &s.basura, s.compartido.clone());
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
        let n = s.niveles();
        assert!(n[0] > 0. && n[7] == 0. && n[NIVELES - 1] > 0., "{n:?}");
        assert_eq!(s.niveles(), [0.; NIVELES]);
        assert!(s.onda().iter().any(|x| x.abs() > 0.02));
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

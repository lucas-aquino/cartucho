//! Del proyecto a un archivo MP3 o WAV, en otro hilo y de a partes: así no hace falta tener toda la
//! canción sin comprimir en memoria, que en un teléfono puede no entrar.

use cartucho_nucleo::exportar::{a_mono, cabecera, muestras, muestras_wav, ultima, Bits, COLA};
use cartucho_nucleo::{Motor, Proyecto, Que};
use mp3lame_encoder::{max_required_buffer_size, Bitrate, Builder, DualPcm, Encoder, FlushNoGap, Mode, MonoPcm, Quality};
use serde::Deserialize;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::Arc;
use std::thread::{spawn, JoinHandle};

/// Muestras que se calculan entre un aviso de avance y otro
const TROZO: usize = 1152 * 40;

/// Un WAV más grande que esto no entra cómodo en la memoria de un teléfono
const MAX_WAV: usize = 400 << 20;

#[derive(Clone, Debug, Deserialize)]
pub struct Pedido {
    /// El patrón, o la canción si es negativo
    pub que: i32,
    pub hz: u32,
    pub mono: bool,
    #[serde(flatten)]
    pub formato: Formato,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(tag = "formato", rename_all = "lowercase")]
pub enum Formato {
    Wav { bits: u32 },
    Mp3 { kbps: u32, artista: String },
}

pub struct Trabajo {
    c: Arc<Comun>,
    hilo: Option<JoinHandle<Option<Vec<u8>>>>,
    listo: Option<Vec<u8>>,
}

#[derive(Default)]
struct Comun {
    avance: AtomicU32,
    dejar: AtomicBool,
}

impl Trabajo {
    pub fn empezar(p: Arc<Proyecto>, pedido: Pedido) -> Option<Trabajo> {
        let que = usize::try_from(pedido.que).map_or(Que::Cancion, Que::Patron);
        let vale = match que {
            Que::Patron(i) => i < p.patrones.len(),
            Que::Cancion => true,
        };
        if !vale || !matches!(pedido.hz, 44100 | 48000) {
            return None;
        }
        let c = Arc::new(Comun::default());
        let suyo = c.clone();
        let hilo = spawn(move || armar(&p, que, &pedido, &suyo));
        Some(Trabajo { c, hilo: Some(hilo), listo: None })
    }

    pub fn avance(&mut self) -> f32 {
        if let Some(h) = self.hilo.take_if(|h| h.is_finished()) {
            self.listo = h.join().ok().flatten();
        }
        match (&self.hilo, &self.listo) {
            // El 1 queda para cuando ya está el archivo
            (Some(_), _) => f32::from_bits(self.c.avance.load(Relaxed)).min(0.99),
            (None, Some(_)) => 1.,
            (None, None) => -1.,
        }
    }

    pub fn archivo(&self) -> &[u8] {
        self.listo.as_deref().unwrap_or_default()
    }
}

impl Drop for Trabajo {
    fn drop(&mut self) {
        // El hilo se da cuenta solo; no hace falta esperarlo
        self.c.dejar.store(true, Relaxed);
    }
}

enum Salida {
    Wav { bits: Bits, datos: Vec<u8> },
    Mp3 { lame: Encoder, datos: Vec<u8> },
}

impl Salida {
    fn escribir(&mut self, audio: [Vec<f32>; 2], mono: bool) -> Option<()> {
        let canales = if mono { vec![a_mono(&audio)] } else { audio.to_vec() };
        match self {
            Salida::Wav { bits, datos } => {
                if datos.len() > MAX_WAV {
                    return None;
                }
                muestras_wav(datos, &canales, *bits);
            }
            Salida::Mp3 { lame, datos } => {
                let a_16 = |x: &Vec<f32>| -> Vec<i16> { x.iter().map(|v| (v.clamp(-1., 1.) * 32767.) as i16).collect() };
                let c: Vec<_> = canales.iter().map(a_16).collect();
                datos.reserve(max_required_buffer_size(c[0].len()));
                match &c[..] {
                    [uno] => lame.encode_to_vec(MonoPcm(uno), datos),
                    [left, right, ..] => lame.encode_to_vec(DualPcm { left, right }, datos),
                    [] => return None,
                }
                .ok()?;
            }
        }
        Some(())
    }
}

fn armar(p: &Arc<Proyecto>, que: Que, pedido: &Pedido, c: &Comun) -> Option<Vec<u8>> {
    let (hz, mono) = (pedido.hz, pedido.mono);
    let mut sale = match &pedido.formato {
        Formato::Wav { bits } => Salida::Wav { bits: if *bits == 24 { Bits::B24 } else { Bits::B16 }, datos: vec![0; 44] },
        Formato::Mp3 { kbps, artista } => {
            let mut b = Builder::new()?;
            b.set_num_channels(if mono { 1 } else { 2 }).ok()?;
            b.set_sample_rate(hz).ok()?;
            b.set_brate(match kbps {
                128 => Bitrate::Kbps128,
                256 => Bitrate::Kbps256,
                320 => Bitrate::Kbps320,
                _ => Bitrate::Kbps192,
            })
            .ok()?;
            b.set_mode(if mono { Mode::Mono } else { Mode::JointStereo }).ok()?;
            b.set_quality(Quality::VeryNice).ok()?;
            b.set_to_write_vbr_tag(false).ok()?;
            Salida::Mp3 { lame: b.build().ok()?, datos: etiquetas(&p.nombre, artista, p.bpm) }
        }
    };

    let total = muestras(p, que, hz);
    let mut motor = Motor::nuevo(hz, p.clone());
    motor.tocar(que, 0, false);
    // Lo que se calculó pero todavía es silencio: si después no suena nada más, se saca
    let mut espera = [vec![], vec![]];
    let (mut hechas, mut escritas) = (0, 0);
    while hechas < total {
        if c.dejar.load(Relaxed) {
            return None;
        }
        let (n, antes) = (TROZO.min(total - hechas), espera[0].len());
        let [izq, der] = &mut espera;
        izq.resize(antes + n, 0.);
        der.resize(antes + n, 0.);
        motor.llenar(&mut izq[antes..], &mut der[antes..]);
        let suena = ultima(&espera);
        if suena > 0 {
            sale.escribir(espera.each_mut().map(|x| x.drain(..suena).collect()), mono)?;
            escritas += suena;
        }
        hechas += n;
        c.avance.store((hechas as f32 / total as f32).to_bits(), Relaxed);
    }
    let cola = (COLA + (escritas == 0) as usize).min(espera[0].len());
    espera.iter_mut().for_each(|x| x.truncate(cola));
    sale.escribir(espera, mono)?;

    Some(match sale {
        Salida::Wav { bits, mut datos } => {
            let tam = (datos.len() - 44) as u32;
            datos[..44].copy_from_slice(&cabecera(if mono { 1 } else { 2 }, hz, bits, tam));
            datos
        }
        Salida::Mp3 { mut lame, mut datos } => {
            datos.reserve(max_required_buffer_size(0));
            lame.flush_to_vec::<FlushNoGap>(&mut datos).ok()?;
            datos
        }
    })
}

/// Título, artista y BPM dentro del MP3 (ID3v2.3, texto en UTF-16)
fn etiquetas(titulo: &str, artista: &str, bpm: f64) -> Vec<u8> {
    let bpm = format!("{}", bpm.round());
    let mut marcos = vec![];
    for (clave, texto) in [("TIT2", titulo), ("TPE1", artista.trim()), ("TBPM", &bpm)] {
        if texto.is_empty() {
            continue;
        }
        let t: Vec<u8> = texto.encode_utf16().flat_map(u16::to_le_bytes).collect();
        marcos.extend(clave.bytes());
        marcos.extend((3 + t.len() as u32).to_be_bytes());
        marcos.extend([0, 0, 1, 0xff, 0xfe]);
        marcos.extend(t);
    }
    let n = marcos.len();
    let mut o = b"ID3\x03\0\0".to_vec();
    o.extend([21, 14, 7, 0].map(|k| (n >> k & 127) as u8));
    o.extend(marcos);
    o
}

#[cfg(test)]
mod pruebas {
    use super::*;
    use cartucho_nucleo::demos;
    use cartucho_nucleo::exportar::{mezclar, recortar, wav};
    use std::time::Duration;

    fn exportar(p: &Arc<Proyecto>, pedido: &str) -> Vec<u8> {
        let mut t = Trabajo::empezar(p.clone(), serde_json::from_str(pedido).unwrap()).unwrap();
        while (0. ..1.).contains(&t.avance()) {
            std::thread::sleep(Duration::from_millis(5));
        }
        assert_eq!(t.avance(), 1.);
        t.archivo().to_vec()
    }

    #[test]
    fn de_a_partes_sale_el_mismo_wav() {
        let p = Arc::new(demos::demo(0));
        let mut a = mezclar(&p, Que::Patron(1), 48000);
        recortar(&mut a);
        assert!(exportar(&p, r#"{"que":1,"hz":48000,"mono":false,"formato":"wav","bits":24}"#) == wav(&a, 48000, Bits::B24));
        let mono = wav(&[a_mono(&a)], 48000, Bits::B16);
        assert!(exportar(&p, r#"{"que":1,"hz":48000,"mono":true,"formato":"wav","bits":16}"#) == mono);
        // Un proyecto sin notas también da un archivo válido
        let nada = Arc::new(demos::vacio());
        let mut a = mezclar(&nada, Que::Cancion, 44100);
        recortar(&mut a);
        assert!(exportar(&nada, r#"{"que":-1,"hz":44100,"mono":false,"formato":"wav","bits":16}"#) == wav(&a, 44100, Bits::B16));
    }

    #[test]
    fn mp3_con_sus_datos() {
        let p = Arc::new(demos::demo(0));
        for (kbps, hz, mono) in [(128, 44100, true), (192, 44100, false), (320, 48000, false)] {
            let b = exportar(&p, &format!(r#"{{"que":0,"hz":{hz},"mono":{mono},"formato":"mp3","kbps":{kbps},"artista":"Ñandú"}}"#));
            let largo = b[6..10].iter().fold(0, |n, x| n << 7 | *x as usize);
            assert_eq!(&b[..3], b"ID3");
            // Justo después de los datos empieza el primer cuadro
            assert!(b[10 + largo] == 0xff && b[11 + largo] & 0xfe == 0xfa, "{:x?}", &b[8 + largo..14 + largo]);
            let mut a = mezclar(&p, Que::Patron(0), hz);
            recortar(&mut a);
            let segundos = a[0].len() as f64 / hz as f64;
            let espera = segundos * kbps as f64 * 125.;
            assert!((b.len() as f64 - espera).abs() < espera * 0.05 + 2000., "{} {espera}", b.len());
        }
    }

    #[test]
    fn se_puede_dejar_y_no_acepta_cualquier_cosa() {
        let p = Arc::new(demos::demo(0));
        let mal = |s: &str| Trabajo::empezar(p.clone(), serde_json::from_str(s).unwrap()).is_none();
        assert!(mal(r#"{"que":99,"hz":44100,"mono":true,"formato":"wav","bits":16}"#));
        assert!(mal(r#"{"que":0,"hz":1,"mono":true,"formato":"wav","bits":16}"#));
        let t =
            Trabajo::empezar(p.clone(), serde_json::from_str(r#"{"que":-1,"hz":44100,"mono":true,"formato":"wav","bits":16}"#).unwrap())
                .unwrap();
        let c = Arc::downgrade(&t.c);
        drop(t);
        for _ in 0..400 {
            if c.strong_count() == 0 {
                return;
            }
            std::thread::sleep(Duration::from_millis(5));
        }
        panic!("el hilo siguió");
    }
}

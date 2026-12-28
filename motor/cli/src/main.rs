use cartucho_nucleo::exportar::{a_mono, mezclar, recortar, wav, Bits};
use cartucho_nucleo::{Proyecto, Que};
use std::{env, fs, process::exit, sync::Arc};

const AYUDA: &str = "Uso: cartucho proyecto.json salida.wav [opciones]

  --patron N   exporta solo el patrón N (el primero es 0) en vez de la canción
  --hz N       frecuencia de muestreo: 44100 (normal) o 48000
  --bits N     16 (normal) o 24
  --mono       un solo canal
  --entero     no recorta el silencio del final

Si la salida termina en .json, guarda el proyecto revisado en vez del audio.";

fn main() {
    if let Err(e) = correr() {
        eprintln!("{e}");
        exit(1)
    }
}

fn correr() -> Result<(), Box<dyn std::error::Error>> {
    let (mut archivos, mut que, mut hz, mut bits, mut mono, mut entero) = (vec![], Que::Cancion, 44100, Bits::B16, false, false);
    let mut a = env::args().skip(1);
    while let Some(x) = a.next() {
        let mut valor = || a.next().ok_or(format!("Falta el valor de {x}"));
        match x.as_str() {
            "--patron" => que = Que::Patron(valor()?.parse()?),
            "--hz" => hz = valor()?.parse()?,
            "--bits" => bits = if valor()? == "24" { Bits::B24 } else { Bits::B16 },
            "--mono" => mono = true,
            "--entero" => entero = true,
            _ if x.starts_with("--") => return Err(AYUDA.into()),
            _ => archivos.push(x),
        }
    }
    let [entrada, salida] = &archivos[..] else { return Err(AYUDA.into()) };
    let p = Arc::new(Proyecto::de_json(&fs::read_to_string(entrada)?)?);
    if salida.ends_with(".json") {
        return Ok(fs::write(salida, p.a_json())?);
    }
    if !(8000..=192000).contains(&hz) {
        return Err("La frecuencia tiene que estar entre 8000 y 192000".into());
    }
    if matches!(que, Que::Patron(i) if i >= p.patrones.len()) {
        return Err(format!("El proyecto tiene {} patrones", p.patrones.len()).into());
    }
    let mut audio = mezclar(&p, que, hz);
    if !entero {
        recortar(&mut audio);
    }
    let datos = if mono { wav(&[a_mono(&audio)], hz, bits) } else { wav(&audio, hz, bits) };
    Ok(fs::write(salida, datos)?)
}

//! Qué suena en cada paso. No sabe de audio ni de tiempo real: solo consulta el proyecto.

use crate::proyecto::{Nota, Patron, Proyecto};

/// Qué se reproduce
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Que {
    Cancion,
    Patron(usize),
}

/// Lo que se repite en un canal con loop: hasta su última nota, redondeado a 1 beat, 2 beats o
/// compases enteros. 0 si no tiene loop.
pub fn vuelta(p: &Patron, canal: usize) -> usize {
    if !p.bucle.get(canal).copied().unwrap_or(false) {
        return 0;
    }
    let fin = p.notas(canal).iter().map(|n| p.largo.min(n.paso + n.largo)).max().unwrap_or(0);
    let beats = fin.div_ceil(4);
    p.largo.min(4 * if beats < 3 { beats } else { beats.div_ceil(4) * 4 })
}

/// Las notas que arrancan en un paso, contando las repeticiones del loop
pub fn notas_en(p: &Patron, canal: usize, paso: usize) -> &[Nota] {
    let u = vuelta(p, canal);
    p.en(canal, if u > 0 && paso < p.largo { paso % u } else { paso })
}

/// Si un canal tiene melodía: acordes, notas largas o más de una altura
pub fn es_melodia(p: &Patron, canal: usize) -> bool {
    let n = p.notas(canal);
    n.iter().any(|x| x.largo > 1 || x.tono != n[0].tono)
}

/// Con algún solo, suenan solo esos
pub fn canal_suena(p: &Proyecto, canal: usize) -> bool {
    if p.canales.iter().any(|c| c.solo) {
        p.canales[canal].solo
    } else {
        !p.canales[canal].silencio
    }
}
pub fn track_suena(p: &Proyecto, track: usize) -> bool {
    if p.solo.iter().any(|x| *x) {
        p.solo[track]
    } else {
        !p.silencio[track]
    }
}

/// Largo en pasos. La canción siempre ocupa compases completos.
pub fn largo(p: &Proyecto, que: Que) -> usize {
    match que {
        Que::Cancion => (p.bloques.iter().map(|b| b.inicio + b.largo).max().unwrap_or(0).div_ceil(4) * 16).max(16),
        Que::Patron(i) => p.patrones[i].largo,
    }
}

/// Los patrones que suenan en un paso, como `(patrón, paso dentro de él, cuánto le queda al bloque)`
pub fn patrones_en(p: &Proyecto, que: Que, paso: usize, mut f: impl FnMut(usize, usize, usize)) {
    match que {
        Que::Patron(i) => f(i, paso, usize::MAX),
        Que::Cancion => {
            for t in (0..p.tracks).filter(|t| track_suena(p, *t)) {
                for b in p.bloques.iter().filter(|b| b.track == t && (b.inicio * 4..(b.inicio + b.largo) * 4).contains(&paso)) {
                    f(b.patron, (paso - b.inicio * 4 + b.desde * 4) % p.patrones[b.patron].largo, (b.inicio + b.largo) * 4 - paso);
                }
            }
        }
    }
}

/// Recorre todo lo que arranca en un paso, como `(canal, nota)`. El largo ya viene recortado al
/// final del patrón y del bloque. No reserva memoria: se llama desde el hilo de audio.
pub fn recorrer(p: &Proyecto, que: Que, paso: usize, mut f: impl FnMut(usize, Nota)) {
    patrones_en(p, que, paso, |i, s, queda| {
        let pt = &p.patrones[i];
        for canal in (0..p.canales.len()).filter(|c| canal_suena(p, *c)) {
            for n in notas_en(pt, canal, s) {
                f(canal, Nota { largo: n.largo.min(pt.largo.saturating_sub(s)).min(queda), ..*n });
            }
        }
    });
}

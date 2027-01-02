//! Lo que usa un front: carga un proyecto, da órdenes y pide audio por bloques.
//!
//! [`Motor::llenar`] corre en el hilo de audio, así que no reserva ni libera memoria.

use crate::proyecto::{Proyecto, MAX_CANALES};
use crate::secuenciador::{largo, recorrer, Que};
use crate::sonido::{Mezcla, Origen, Pedido, BLOQUE};
use std::sync::Arc;

/// Lo próximo que va a sonar
#[derive(Clone, Copy)]
struct Marcha {
    que: Que,
    paso: usize,
    /// En qué segundo cae el paso, sin swing
    cuando: f64,
    repite: bool,
}

/// El último paso que arrancó
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pulso {
    pub que: Que,
    pub paso: usize,
    /// Cuántos van desde que se creó el motor: si cambió, hay un paso nuevo
    pub cuenta: u64,
}

pub struct Motor {
    hz: f64,
    muestra: u64,
    proyecto: Arc<Proyecto>,
    mezcla: Mezcla,
    marcha: Option<Marcha>,
    sonando: Option<Pulso>,
    cuenta: u64,
    metronomo: bool,
}

impl Motor {
    pub fn nuevo(hz: u32, proyecto: Arc<Proyecto>) -> Motor {
        let hz = hz as f64;
        let mut mezcla = Mezcla::nueva(hz);
        mezcla.ajustar(&proyecto.canales, proyecto.master, true);
        Motor { hz, muestra: 0, proyecto, mezcla, marcha: None, sonando: None, cuenta: 0, metronomo: false }
    }

    /// Cambia el proyecto sin cortar la música. Devuelve el anterior, para liberarlo fuera del hilo de audio.
    pub fn cambiar(&mut self, nuevo: Arc<Proyecto>) -> Arc<Proyecto> {
        self.mezcla.ajustar(&nuevo.canales, nuevo.master, false);
        if matches!(self.marcha, Some(Marcha { que: Que::Patron(p), .. }) if p >= nuevo.patrones.len()) {
            self.parar();
        }
        std::mem::replace(&mut self.proyecto, nuevo)
    }

    pub fn proyecto(&self) -> &Arc<Proyecto> {
        &self.proyecto
    }

    fn segundos(&self) -> f64 {
        self.muestra as f64 / self.hz
    }

    /// Toca desde un paso. `repite`: al llegar al final vuelve a empezar. No hace nada si el patrón no existe.
    pub fn tocar(&mut self, que: Que, desde: usize, repite: bool) {
        if matches!(que, Que::Patron(p) if p >= self.proyecto.patrones.len()) {
            return;
        }
        self.marcha = Some(Marcha { que, paso: desde, cuando: self.segundos() + 0.02, repite });
    }

    /// Cambia lo que suena sin perder el pulso. Sin `paso`, sigue por donde iba
    pub fn seguir(&mut self, que: Que, paso: Option<usize>) {
        if matches!(que, Que::Patron(p) if p >= self.proyecto.patrones.len()) {
            return;
        }
        if let Some(m) = &mut self.marcha {
            m.que = que;
            m.paso = paso.unwrap_or(m.paso) % largo(&self.proyecto, que);
        }
    }

    pub fn parar(&mut self) {
        self.marcha = None;
        self.sonando = None;
        self.mezcla.callar();
    }

    pub fn metronomo(&mut self, encendido: bool) {
        self.metronomo = encendido;
    }

    /// Hace sonar una nota suelta, para escucharla al editar
    pub fn probar(&mut self, canal: usize, tono: u8, fuerza: f64, largo: f64) {
        if let Some(c) = self.proyecto.canales.get(canal) {
            let (inicio, origen) = (self.segundos(), Origen::Prueba);
            self.mezcla.sonar(&Pedido { sonido: c, canal, origen, tono, fuerza, inicio, en_grilla: inicio, largo, suelta: largo * 0.95 });
        }
    }

    /// Una tecla apretada: suena hasta [`Motor::soltar`]. Pueden ser varias a la vez
    pub fn apretar(&mut self, canal: usize, tono: u8, fuerza: f64) {
        if let Some(c) = self.proyecto.canales.get(canal) {
            // Si se pierde el aviso de que se soltó, no queda sonando para siempre
            let (inicio, origen, largo) = (self.segundos(), Origen::Tecla, 60.);
            self.mezcla.sonar(&Pedido { sonido: c, canal, origen, tono, fuerza, inicio, en_grilla: inicio, largo, suelta: largo });
        }
    }
    pub fn soltar(&mut self, tono: u8) {
        self.mezcla.soltar(tono, self.segundos());
    }

    /// El paso que está sonando
    pub fn pulso(&self) -> Option<Pulso> {
        self.sonando
    }
    pub fn tocando(&self) -> bool {
        self.marcha.is_some()
    }
    /// Terminó de tocar y ya se apagaron las colas
    pub fn en_silencio(&self) -> bool {
        self.marcha.is_none() && self.mezcla.en_silencio()
    }
    /// Nivel de cada canal desde la última consulta, para los medidores
    pub fn niveles(&mut self) -> [f32; MAX_CANALES] {
        self.mezcla.picos()
    }

    /// Dispara el paso pendiente si ya es hora. Devuelve la muestra en la que cae el siguiente.
    fn avanzar(&mut self) -> u64 {
        while let Some(m) = &mut self.marcha {
            let p = &self.proyecto;
            let dura = 15. / p.bpm;
            let total = largo(p, m.que);
            if m.paso >= total {
                if !m.repite {
                    self.marcha = None;
                    self.sonando = None;
                    break;
                }
                m.paso = 0;
            }
            // El swing atrasa los pasos impares
            let swing = |paso: usize| if paso % 2 == 1 { p.swing * dura * 0.5 } else { 0. };
            let inicio = m.cuando + swing(m.paso);
            let cae = (inicio * self.hz).ceil() as u64;
            if cae > self.muestra {
                return cae;
            }
            let mezcla = &mut self.mezcla;
            recorrer(p, m.que, m.paso, |canal, n| {
                let (sonido, largo) = (&p.canales[canal], n.largo as f64 * dura);
                // Para ligarse, la nota tiene que llegar hasta donde arranca la siguiente, con su swing
                let suelta = if sonido.legato { m.cuando + largo + swing(m.paso + n.largo) - inicio + 0.002 } else { largo * 0.95 };
                mezcla.sonar(&Pedido {
                    sonido,
                    canal,
                    origen: Origen::Musica,
                    tono: n.tono,
                    fuerza: n.fuerza,
                    inicio,
                    en_grilla: m.cuando,
                    largo,
                    suelta,
                })
            });
            if self.metronomo && m.paso % 4 == 0 {
                mezcla.golpe(inicio, m.paso % 16 == 0);
            }
            self.cuenta += 1;
            self.sonando = Some(Pulso { que: m.que, paso: m.paso, cuenta: self.cuenta });
            m.paso += 1;
            m.cuando += dura;
        }
        u64::MAX
    }

    /// Escribe el audio que sigue. Los dos lados tienen que medir lo mismo.
    pub fn llenar(&mut self, izq: &mut [f32], der: &mut [f32]) {
        assert_eq!(izq.len(), der.len());
        let mut i = 0;
        while i < izq.len() {
            let proximo = self.avanzar();
            let n = (izq.len() - i).min(BLOQUE).min((proximo - self.muestra).min(BLOQUE as u64) as usize);
            self.mezcla.llenar(self.muestra, &mut izq[i..i + n], &mut der[i..i + n]);
            self.muestra += n as u64;
            i += n;
        }
    }
}

//! El motor de Cartucho, sin pantalla.
//!
//! - [`proyecto`]: los datos y su formato de archivo.
//! - [`editor`]: las órdenes que cambian un proyecto, con sus reglas y el deshacer.
//! - [`demos`]: las canciones de ejemplo y el proyecto vacío.
//! - [`secuenciador`]: qué nota suena en cada paso.
//! - [`sonido`]: convierte notas en audio. No sabe de proyectos en disco ni de dispositivos.
//! - [`motor`]: une todo y entrega audio por bloques. Es lo que usa un front.
//! - [`exportar`]: lo mismo, pero a un archivo.
//!
//! Vocabulario: un paso es una cajita; un beat, 4 pasos; un compás, 4 beats.

pub mod curva;
pub mod demos;
pub mod editor;
pub mod exportar;
pub mod motor;
pub mod proyecto;
pub mod secuenciador;
pub mod sonido;

pub use editor::{Editor, Orden};
pub use motor::Motor;
pub use proyecto::Proyecto;
pub use secuenciador::Que;

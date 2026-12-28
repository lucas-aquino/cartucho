# Motor de Cartucho

Todo Cartucho menos las pantallas, en Rust: los proyectos, las reglas de edición, el secuenciador y el sonido. Lo usa la web y lo usará la app.

## Partes

| Módulo | Qué hace |
|---|---|
| `proyecto` | Los datos y su archivo, el mismo JSON que exporta la web |
| `editor` | Las órdenes que cambian un proyecto, sus reglas y el deshacer |
| `demos` | Las canciones de ejemplo y el proyecto vacío |
| `secuenciador` | Qué nota suena en cada paso |
| `sonido` | Osciladores, envolventes, mixer y limitador |
| `motor` | Une todo y entrega audio por bloques |
| `exportar` | Lo mismo, a un archivo WAV |

Un front usa dos piezas:

- **`Editor`** es el dueño del proyecto. Todo cambio es una `Orden`, y la `Respuesta` trae solo lo que cambió, para volver a dibujarlo. El front no repite reglas ni toca los datos.
- **`Motor`** suena. El front le da órdenes (`tocar`, `parar`, `probar`, `cambiar`) y le pide audio con `llenar`. Mientras suena, el motor no pide ni libera memoria.

## Usarlo

```sh
cargo run --release -- proyecto.json cancion.wav   # exporta un proyecto
cargo test --release                               # corre las pruebas
```

## En la web

`web/` compila el motor a WebAssembly y arma `lib/motor.js`. Hay que volver a correrlo después de cada cambio en Rust:

```sh
rustup target add wasm32-unknown-unknown
./web/armar.sh
```

El `Editor` corre en la página y recibe las órdenes en JSON, por ejemplo `{"orden":"bpm","valor":140}`. El `Motor` corre en el hilo de audio: recibe el proyecto en un formato compacto con cada cambio, y avisa qué paso suena y el nivel de cada canal.

## En una app

`nativo/` es el motor como biblioteca con funciones de C, y además abre la salida de audio del equipo. La usa la app de `../app`.

## Lo que viene

- **MP3** en el motor. Hoy la web lo hace con lamejs.
- **Efectos en el mixer:** una cadena por canal y otra en el master, en `sonido/mezcla.rs`, entre el volumen y el limitador. Se guardarían en el proyecto.
- **VST en escritorio:** un tipo más de efecto o instrumento, solo en el adaptador de escritorio. El navegador no puede cargarlos, así que un proyecto que los use tiene que poder abrirse igual sin ellos.

## Comparación con el motor anterior

El primer Cartucho sonaba con la Web Audio API del navegador. Con las tres demos y un proyecto que usa todas las ondas, el nivel de cada instrumento difiere menos de 0,1 dB. Hay dos diferencias conocidas:

- Los agudos por encima de 12 kHz salen hasta 2 dB más fuertes.
- La fase de cada nota es distinta, porque el navegador toca sus primeras muestras a otro tono. Por eso los picos de la mezcla no son idénticos.

Licencia MIT, salvo lo que indica [LICENCIAS.txt](LICENCIAS.txt).

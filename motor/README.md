# Motor de Cartucho

El sonido y el secuenciador de Cartucho en Rust, sin pantalla. En la web se elige en Configuración, Motor de sonido, mientras está en prueba. Es el mismo que usará la app.

## Partes

| Módulo | Qué hace |
|---|---|
| `proyecto` | Los datos y su archivo, el mismo JSON que exporta la web |
| `secuenciador` | Qué nota suena en cada paso |
| `sonido` | Osciladores, envolventes, mixer y limitador |
| `motor` | Une todo y entrega audio por bloques. Es lo que usa un front |
| `exportar` | Lo mismo, a un archivo WAV |

Un front crea un `Motor`, le da órdenes (`tocar`, `parar`, `probar`, `cambiar`) y le pide audio con `llenar`. Mientras suena, el motor no pide ni libera memoria.

## Usarlo

```sh
cargo run --release -- proyecto.json cancion.wav   # exporta un proyecto
cargo test --release                               # corre las pruebas
```

## En la web

`web/` compila el motor a WebAssembly y arma `lib/motor.js`, que se carga solo si se elige el motor nuevo:

```sh
rustup target add wasm32-unknown-unknown
./web/armar.sh
```

El motor corre en el hilo de audio. La página traduce el proyecto a un formato compacto, que es la parte lenta, y se lo manda en cada cambio. El motor avisa qué paso suena y el nivel de cada canal.

## Lo que viene

- **Edición y deshacer** dentro del motor, para que todos los fronts compartan las reglas.
- **Efectos en el mixer:** una cadena por canal y otra en el master, en `sonido/mezcla.rs`, entre el volumen y el limitador. Se guardarían en el proyecto.
- **VST en escritorio:** un tipo más de efecto o instrumento, solo en el adaptador de escritorio. El navegador no puede cargarlos, así que un proyecto que los use tiene que poder abrirse igual sin ellos.

## Comparación con la web

Con las tres demos y un proyecto que usa todas las ondas, el nivel de cada instrumento difiere menos de 0,1 dB. Hay dos diferencias conocidas:

- Los agudos por encima de 12 kHz salen hasta 2 dB más fuertes.
- La fase de cada nota es distinta, porque el navegador toca sus primeras muestras a otro tono. Por eso los picos de la mezcla no son idénticos.

Licencia MIT, salvo lo que indica [LICENCIAS.txt](LICENCIAS.txt).

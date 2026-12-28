# Motor de Cartucho

El sonido y el secuenciador de Cartucho en Rust, sin pantalla. La versión web todavía usa su propio motor: este la va a reemplazar, y es el mismo que usará la app.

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

## Comparación con la web

Con las tres demos y un proyecto que usa todas las ondas, el nivel de cada instrumento difiere menos de 0,1 dB. Hay dos diferencias conocidas:

- Los agudos por encima de 12 kHz salen hasta 2 dB más fuertes.
- La fase de cada nota es distinta, porque el navegador toca sus primeras muestras a otro tono. Por eso los picos de la mezcla no son idénticos.

Licencia MIT, salvo lo que indica [LICENCIAS.txt](LICENCIAS.txt).

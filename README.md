# <img src="docs/logo.svg" width="40" alt=""> Cartucho

Secuenciador de 8 bits para el navegador. Armas ritmos en un channel rack, diseñas tus propios sonidos y ordenas los patrones en tracks hasta tener una canción, todo con el timbre de las consolas clásicas.

**[Abrir Cartucho](https://lucas-aquino.github.io/cartucho/)**

![Channel rack, piano roll y canción con la demo Aventura sonando](docs/cartucho.png)

## Cómo usarlo

Entra en [lucas-aquino.github.io/cartucho](https://lucas-aquino.github.io/cartucho/). También puedes descargar el repositorio y abrir `index.html` en tu navegador: no hay nada que instalar ni compilar.

La primera vez hay una canción de ejemplo: pulsa el botón dorado para escucharla. La barra flotante de abajo cambia de pantalla: inicio, channel rack, piano roll, canción, exportar y configuración.

## Qué puedes hacer

- **Channel rack:** hasta 16 instrumentos y 64 patrones con nombre que se alargan solos al agregar notas, con loop por instrumento y swing.
- **Sonidos propios:** hasta 3 osciladores por instrumento. Cada uno tiene su onda, volumen, afinación, ADSR, barrido de tono, vibrato y arpegio.
- **7 ondas:** pulso de 12 %, pulso de 25 %, cuadrada, triangular, sierra, ruido y metálica.
- **ADSR visual:** arrastra los puntos del gráfico para dar forma al sonido.
- **Mixer:** volumen, paneo, silencio, solo y medidor por canal, más un master.
- **Metrónomo** con contador de beats y tiempo.
- **Piano roll a pantalla completa**, pensado para usarlo con los dedos: acordes, notas con duración e intensidad, selección múltiple, cortar, copiar, pegar, mover y dividir, y zoom horizontal y vertical por separado.
- **Canción por tracks:** los patrones son bloques de colores en 8 a 16 tracks, y pueden sonar a la vez.
- **Proyectos:** varios proyectos con recientes, guardar como y cargar desde un archivo.
- **Exportar:** la canción o un patrón en MP3 (128 a 320 kbps) o WAV (16 o 24 bits), o el proyecto completo para abrirlo en otro equipo.
- **Visualizador:** seis vistas; tócalo para cambiar.
- **Dos temas:** negro y granate.

Los cambios se guardan solos, en el navegador donde lo usas. Si borras los datos del navegador se pierden: exporta en formato Proyecto lo que quieras conservar.

## Controles

| Acción | Control |
|---|---|
| Tocar o parar | Espacio |
| Deshacer / rehacer | Ctrl+Z / Ctrl+Y (Cmd en Mac) |
| Tocar el instrumento elegido | Teclas Z a M y Q a U |
| Poner o quitar un paso | Clic, o arrastrar para pintar |
| Borrar un paso | Clic derecho |
| Cambiar la nota de un paso | Flechas arriba y abajo, con el paso enfocado |
| Piano roll: desplazar y hacer zoom | Dos dedos; con mouse, rueda, Ctrl + rueda (ancho) y Alt + rueda (alto) |
| Piano roll: cortar, copiar, pegar, elegir todo | Botones, o Ctrl + X, C, V, A |
| Piano roll: dividir notas en la barra de tiempo | Botón, o K |
| Piano roll: mover notas | Arrastrar, botones o flechas |
| Escuchar un instrumento solo | Clic en su nombre cuando ya está elegido |

Junto al botón de tocar, **P** repite el patrón actual y **C** toca la canción completa.

## Cómo suena a 8 bits

Todo se sintetiza en vivo, sin samples, con un motor propio hecho en Rust:

- El tono y el volumen se actualizan 60 veces por segundo, como en las consolas de la época.
- La envolvente usa 4 bits: 15 niveles de volumen más el silencio.
- El ruido sale de un registro de desplazamiento (LFSR) de 15 bits.
- El arpegio imita los acordes de las consolas; en el piano roll también puedes poner acordes de verdad.

## Archivos

- `index.html`: las pantallas, en HTML, CSS y JavaScript. Solo las tipografías se cargan de Google Fonts; sin conexión se usan las del sistema.
- `lib/lamejs.js`: el codificador de MP3. Se carga solo al exportar en ese formato.
- `motor/`: el motor, en Rust. Tiene los proyectos, las reglas de edición, el sonido y la exportación a WAV.
- `lib/motor.js`: ese motor listo para el navegador. Se genera con `motor/web/armar.sh`.
- `app/`: la app para Android y Windows, en Flutter. Está en desarrollo.
- `index-granate.html`: copia de una versión anterior con el diseño granate original.
- `CHANGELOG.md`: qué cambió en cada versión.

## Licencia

[MIT](LICENSE), salvo `lib/lamejs.js`, que es [lamejs](https://github.com/shijinyu/lamejs), basado en [LAME](https://lame.sourceforge.net), con licencia [LGPL 3.0](lib/LICENSE-lamejs.txt). El limitador del motor (`motor/` y `lib/motor.js`) está adaptado de Chromium, con [licencia BSD](motor/LICENCIAS.txt).

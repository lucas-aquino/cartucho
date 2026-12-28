# Cartucho

Secuenciador de 8 bits para el navegador. Armas ritmos en un channel rack, diseñas tus propios sonidos y ordenas los patrones en tracks hasta tener una canción, todo con el timbre de las consolas clásicas.

**[Abrir Cartucho](https://lucas-aquino.github.io/cartucho/)**

![Cartucho con la demo Aventura sonando](docs/cartucho.png)

## Cómo usarlo

Entra en [lucas-aquino.github.io/cartucho](https://lucas-aquino.github.io/cartucho/). También puedes descargar el repositorio y abrir `index.html` en tu navegador: no hay nada que instalar ni compilar.

Al abrirlo aparece una canción de ejemplo: pulsa el botón dorado o la barra espaciadora para escucharla.

## Qué puedes hacer

- **Channel rack:** hasta 16 instrumentos y 64 patrones con nombre que se alargan solos al agregar notas, con loop por instrumento y swing.
- **Sonidos propios:** hasta 3 osciladores por instrumento. Cada uno tiene su onda, volumen, afinación, ADSR, barrido de tono, vibrato y arpegio.
- **7 ondas:** pulso de 12 %, pulso de 25 %, cuadrada, triangular, sierra, ruido y metálica.
- **ADSR visual:** arrastra los puntos del gráfico para dar forma al sonido.
- **Mixer:** volumen, paneo, silencio, solo y medidor por canal, más un master.
- **Metrónomo** con contador de beats y tiempo.
- **Piano roll a pantalla completa**, pensado para usarlo con los dedos: acordes, notas con duración e intensidad, selección múltiple, cortar, copiar, pegar, mover y dividir, y zoom horizontal y vertical por separado.
- **Canción por tracks:** los patrones son bloques de colores en 8 a 16 tracks, y pueden sonar a la vez.
- **Exportar:** guarda la canción en WAV, o copia el proyecto como texto para abrirlo en otro equipo.
- **Visualizador:** seis vistas; tócalo para cambiar.
- **Dos temas:** negro y granate.

El proyecto se guarda solo en el navegador donde lo usas.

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

En la barra, **P** repite el patrón actual y **C** toca la canción completa.

## Cómo suena a 8 bits

Todo se sintetiza en vivo con la Web Audio API, sin samples:

- El tono y el volumen se actualizan 60 veces por segundo, como en las consolas de la época.
- La envolvente usa 4 bits: 15 niveles de volumen más el silencio.
- El ruido sale de un registro de desplazamiento (LFSR) de 15 bits.
- Cada canal toca una sola nota a la vez. Para hacer acordes, usa el arpegio o varios canales.

## Archivos

- `index.html`: la aplicación completa, en HTML, CSS y JavaScript sin dependencias. Solo las tipografías se cargan de Google Fonts; sin conexión se usan las del sistema.
- `index-granate.html`: copia de una versión anterior con el diseño granate original.
- `CHANGELOG.md`: qué cambió en cada versión.

## Licencia

[MIT](LICENSE)

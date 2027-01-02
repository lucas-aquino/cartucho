# Cambios

## En desarrollo

- App para Android y Windows, en Flutter, con el mismo motor: inicio con los proyectos guardados, channel rack, mixer, editor de instrumento, metrónomo, piano roll, canción, exportación a MP3, WAV o proyecto, visualizador de audio, tema violeta, negro o granate, configuración e icono.
- En la app, exportar y la configuración están en Inicio, y la barra de abajo queda con cuatro pantallas.
- Los instrumentos tienen degradados, y la barra de abajo deja ver desenfocado lo que hay detrás.
- Copia automática en la app: guarda cada proyecto también en una carpeta del equipo, a elección.
- Envelopes que se dibujan, en la app: delay, attack, hold, decay, sustain y release, con cada tramo curvado a gusto. Hay uno por oscilador y otro por instrumento, que mueve a la vez el tono, el volumen, el pulso, la apertura y el LFO de los osciladores que se elijan.
- Un LFO por instrumento (tono, volumen o ancho de pulso), con la forma que se le dibuje en media onda, para los osciladores que se elijan.
- Una onda nueva, la sinusoidal, y perillas redondas en el instrumento.
- Ecualizador de 3 bandas, uno por oscilador y otro para todo el instrumento: cada banda con su frecuencia, su ganancia, su ancho y su tipo (cortes, graves, campana, agudos y muesca).
- Legato con deslizamiento y hasta 8 voces por oscilador. Los proyectos de antes suenan igual.
- Un pianito de una octava debajo del instrumento, para probarlo; también con varios dedos y con el teclado de la computadora.

## v0.1.0 (28 de diciembre de 2026)

- Motor nuevo, hecho en Rust. Se encarga del sonido, las reglas de edición, el deshacer y la exportación a WAV, y reemplaza al anterior.
- Las melodías se ven en miniatura en el channel rack y en los bloques de la canción. Al tocarlas en el rack se abren en el piano roll.
- Los bloques de la canción muestran el nombre del patrón.
- Al pegar notas, el patrón se alarga para que entren todas completas.
- Logo propio, y un inicio más limpio: sin barra de reproducción ni gráfico.
- Mover o crear notas ya no las hace sonar mientras se reproduce la música.
- Barra flotante para cambiar de pantalla: inicio, channel rack, piano roll, canción, exportar y configuración.
- Varios proyectos guardados en el navegador, con recientes, guardar como y cargar desde un archivo.
- Exportación a MP3 (128 a 320 kbps), WAV (16 o 24 bits) o archivo de proyecto.
- Los patrones tienen nombre, se eligen en una lista y se agregan con el botón + (hasta 64).
- Loop por instrumento: repite lo que tiene hasta completar el patrón.
- Línea suave cada 4 beats para separar los compases.
- Los patrones ya no tienen tope de 32 pasos: el largo se ajusta solo a las notas, desde 8 pasos y de 8 en 8.
- El rack muestra 16 pasos y se desliza con su propia barra; al final hay 4 beats (16 pasos) apagados para seguir agregando.
- La canción se arma en su propia pantalla, con los patrones como bloques en 8 tracks, ampliables hasta 16.
- Varios patrones pueden sonar a la vez, repetirse y dividirse.
- M y S en cada track, para silenciarlo o escucharlo solo.
- Contador de beats y tiempo en la barra; al tocarlo suena el metrónomo.
- El BPM pasa arriba, junto a los selectores.

Piano roll:

- Piano roll en su propia pantalla completa, pensado para usarlo con los dedos.
- Zoom horizontal y vertical por separado con dos dedos, y barras de desplazamiento.
- Acordes: varias notas a la vez en el mismo instrumento.
- La manito: un toque crea una nota de 4 pasos, y arrastrar mueve notas o selecciona varias.
- Cortar, copiar, pegar, borrar, mover y dividir notas.
- Barra de tiempo que se arrastra: marca dónde se empieza a tocar, se pega y se divide.
- Líneas que muestran en qué paso empieza y termina la nota al crearla o alargarla.
- Zonas de toque más grandes.
- Los proyectos de la versión anterior se abren sin hacer nada.

## v0.0.1: primera versión

- Channel rack de 16 o 32 pasos, 8 patrones y modo canción.
- Tres osciladores por canal, cada uno con su propia configuración.
- Mixer, visualizador, demos y exportación a WAV.

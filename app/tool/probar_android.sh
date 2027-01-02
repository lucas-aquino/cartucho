#!/usr/bin/env bash
# Instala la app en el Android conectado y comprueba que guarde, toque y mida el retraso.
set -eu
app=io.github.lucasaquino.cartucho
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
# En un emulador lento, los avisos de otras apps que no responden tapan la pantalla
adb shell settings put global hide_error_dialogs 1

mirar() {
  rm -f v.xml
  for _ in 1 2 3; do
    adb shell rm -f /sdcard/v.xml
    adb shell uiautomator dump /sdcard/v.xml
    adb shell cat /sdcard/v.xml > v.xml && break
    sleep 2
  done
  [ -s v.xml ] || fallo 'no se puede leer la pantalla'
  grep -oE '(text|content-desc|tooltip-text)="[^"]+"' v.xml | sort -u || true
}
# Toca el centro de lo que tenga ese texto
tocar() {
  grep -qE "<node[^>]*$1" v.xml || fallo "no se ve $1"
  read -r a b c d < <(grep -oE "<node[^>]*$1[^>]*>" v.xml | head -1 | sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/')
  adb shell input tap $(((a + c) / 2)) $(((b + d) / 2))
  sleep 1
}
fallo() {
  echo "FALLA: $1"
  adb logcat -d | grep -iE 'flutter|aaudio|rust|FATAL|cartucho' | tail -60
  exit 1
}

abrir() {
  adb shell am start -W -n $app/.MainActivity
  sleep 8
  mirar; echo ---
}

abrir
tocar 'Proyecto nuevo'
sleep 1
# Se cierra a la fuerza: el proyecto tiene que seguir ahí
adb shell am force-stop $app
abrir
grep -q 'Proyecto 1' v.xml || fallo 'no guardó el proyecto'

tocar 'content-desc="Aventura"'
mirar >/dev/null
tocar 'content-desc="Tocar'
sleep 4
# Mientras suena la pantalla no queda quieta y no se puede leer: se para con el mismo botón
tocar 'content-desc="Tocar'
sleep 2
mirar; echo ---
grep -q 'No se pudo' v.xml && fallo 'no abre el audio'

grep -q 'Volumen general' v.xml || adb shell input swipe 500 1500 500 500 400
sleep 1
mirar; echo ---
grep -q 'Volumen general' v.xml || fallo 'no está el mixer'
tocar 'content-desc="Piano roll"'
mirar >/dev/null
notas() { grep -oE 'Notas de [^"]*: [0-9]+' v.xml | grep -oE '[0-9]+$' || true; }
antes=$(notas)
[ -n "$antes" ] || fallo 'no está el piano roll'
# Un toque en el medio de la grilla pone o saca una nota
tocar 'Notas de '
mirar; echo ---
[ "$(notas)" != "$antes" ] || fallo 'el piano roll no responde al toque'
tocar 'content-desc="Canción"'
mirar; echo ---
grep -q 'Patrones de la canción: [1-9]' v.xml || fallo 'no está la canción'
tocar 'content-desc="Tocar"'
sleep 3
tocar 'content-desc="Tocar"'
sleep 1
mirar >/dev/null
grep -q 'No se pudo' v.xml && fallo 'no suena la canción'
tocar 'content-desc="Inicio"'
mirar >/dev/null
tocar '(text|content-desc)="Exportar"'
mirar; echo ---
tocar 'Exportar archivo'
sleep 6
# Se abre la pantalla de Android para elegir dónde
mirar; echo ---
tocar '(text|content-desc)="(SAVE|Save|GUARDAR|Guardar)"'
# Android crea el archivo vacío y la app lo escribe después: en un emulador lento puede tardar
for i in $(seq 20); do
  sleep 2
  peso=$(adb shell 'stat -c %s /sdcard/Download/*.mp3' 2>/dev/null | tr -d '\r' | head -1)
  echo "$((i * 2)) s: ${peso:-nada} bytes"
  [ "$i" = 1 ] && { mirar | grep -iE 'guard|archivo' || true; }
  [[ "$peso" =~ ^[0-9]+$ ]] && [ "$peso" -gt 100000 ] && break
done
adb shell ls -l /sdcard/Download
mp3=$(adb shell ls /sdcard/Download | grep -m1 'mp3' | tr -d '\r') || fallo 'no guardó el MP3'
adb pull "/sdcard/Download/$mp3" prueba.mp3
head -c 3 prueba.mp3 | grep -q ID3 || fallo 'el MP3 está mal'
[ "$(stat -c %s prueba.mp3)" -gt 100000 ] || fallo 'el MP3 está incompleto'
mirar >/dev/null
tocar 'content-desc="Volver"'
mirar >/dev/null
tocar 'content-desc="Configuración"'
mirar; echo ---
# La copia automática, en una carpeta que se elige con la pantalla de Android
adb shell input swipe 500 1500 500 900 400
sleep 2
mirar >/dev/null
tocar 'Copia automática'
sleep 5
mirar; echo ---
tocar '(text|content-desc)="(USE THIS FOLDER|Use this folder)"'
sleep 2
mirar; echo ---
tocar '(text|content-desc)="(ALLOW|Allow)"'
sleep 6
mirar; echo ---
adb shell ls -l /sdcard/Documents
adb shell cat "'/sdcard/Documents/Proyecto 1.json'" | head -c 300 | grep -q '"name"' || fallo 'no hizo la copia'
# El retraso está más abajo: se baja hasta que la barra flotante no lo tape
for _ in 1 2 3; do adb shell input swipe 500 1500 500 500 400; done
sleep 2
mirar; echo ---
for _ in 1 2 3 4 5; do tocar 'medir el retraso'; done
sleep 1
mirar; echo ---
grep -qE 'Mediana de ([5-9]|1[0-9])' v.xml || fallo 'no mide'
adb shell pidof $app || fallo 'se cerró'

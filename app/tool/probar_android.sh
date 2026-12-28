#!/usr/bin/env bash
# Instala la app en el Android conectado y comprueba que abra el audio, mida el retraso y toque.
set -eu
app=io.github.lucasaquino.cartucho
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n $app/.MainActivity
sleep 8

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
  read -r a b c d < <(grep -oE "<node[^>]*$1[^>]*>" v.xml | head -1 | sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/')
  adb shell input tap $(((a + c) / 2)) $(((b + d) / 2))
  sleep 1
}
fallo() {
  echo "FALLA: $1"
  adb logcat -d | grep -iE 'flutter|aaudio|rust|FATAL|cartucho' | tail -60
  exit 1
}

mirar; echo ---
for _ in 1 2 3 4 5; do tocar 'medir el retraso'; done
mirar; echo ---
grep -q 'No se pudo' v.xml && fallo 'no abre el audio'
grep -qE '[1-9][0-9]* Hz' v.xml || fallo 'no hay salida'
grep -qE 'Mediana de [1-9]' v.xml || fallo 'no mide'
tocar 'Tocar"'
sleep 4
adb shell dumpsys media.audio_flinger > audio.txt
grep -iE 'mmap|underrun|signal power|standby:' audio.txt | head -30 || true
# Mientras suena la pantalla no queda quieta y no se puede leer: se para con el mismo botón
tocar 'Tocar"'
sleep 1
tocar 'medir el retraso'
sleep 2
mirar; echo ---
grep -q 'No se pudo' v.xml && fallo 'se perdió el audio al tocar'
grep -q 'Mediana de 6' v.xml || fallo 'dejó de medir'
adb shell pidof $app || fallo 'se cerró'

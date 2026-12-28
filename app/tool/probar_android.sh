#!/usr/bin/env bash
# Instala la app en el Android conectado y comprueba que abra el audio, mida el retraso y toque.
set -eu
app=io.github.lucasaquino.cartucho
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n $app/.MainActivity
sleep 8

mirar() {
  adb shell uiautomator dump /sdcard/v.xml >/dev/null
  adb shell cat /sdcard/v.xml | tee v.xml | grep -oE '(text|content-desc|tooltip-text)="[^"]+"' | sort -u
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
mirar; echo ---
grep -q 'Parar' v.xml || fallo 'no toca'
adb shell dumpsys media.audio_flinger | grep -iE 'fast|mmap|underrun' | head -20 || true
adb shell pidof $app || fallo 'se cerró'

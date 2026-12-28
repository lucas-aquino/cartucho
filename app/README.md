# App de Cartucho

La app para Android y Windows, en Flutter. Las reglas y el sonido son los de `../motor`; esta app solo dibuja, manda órdenes y guarda los proyectos en el equipo. Por ahora tiene Inicio, el rack con el mixer y el editor de instrumento, el piano roll, la canción, exportar el proyecto y la configuración básica.

- `lib/motor.dart`: habla con el motor (`../motor/nativo`).
- `lib/estudio.dart`: lo que comparten las pantallas: el proyecto abierto, lo que suena y el guardado solo.
- `lib/almacen.dart`: los archivos de los proyectos. Son iguales a los que exporta la web.
- `lib/pantallas/`: una por archivo.

Para probarla en Linux:

```sh
(cd ../motor && cargo build --release -p cartucho-nativo)
flutter test
flutter run -d linux
```

GitHub compila el APK y el programa de Windows en cada cambio, y prueba la app en un Android emulado (`.github/workflows/app.yml`).

## Firma

Android solo actualiza una app si la versión nueva tiene la misma firma. GitHub la toma del secreto `FIRMA`, con la forma `clave:archivo`, donde `archivo` es un almacén PKCS12 en base64 con la clave de alias `cartucho`. Sin ese secreto, el APK sale con una firma de pruebas distinta cada vez.

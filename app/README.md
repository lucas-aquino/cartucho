# App de Cartucho

Por ahora, una prueba en Flutter para Android y Windows: tocar, un rack simple y medir cuánto tarda en salir el sonido. Las reglas y el sonido son los de `../motor`; esta app solo dibuja y manda órdenes.

- `lib/motor.dart`: habla con el motor (`../motor/nativo`).
- `lib/main.dart`: la pantalla.

GitHub compila el APK y el programa de Windows en cada cambio (`.github/workflows/prueba-app.yml`). Para probarla en Linux:

```sh
(cd ../motor && cargo build --release -p cartucho-nativo)
flutter test
flutter run -d linux
```

El retraso que muestra va desde que la app recibe el toque hasta que, según el sistema, el sonido sale del equipo. No incluye lo que tarda la pantalla táctil ni unos auriculares Bluetooth.

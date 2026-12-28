#!/bin/sh
# Compila el motor a WebAssembly y arma lib/motor.js
# Necesita: rustup target add wasm32-unknown-unknown
set -e
cd "$(dirname "$0")"
# Por tamaño y no por velocidad: suena igual de rápido y el archivo es más chico
cargo build --config 'profile.release.opt-level="s"' --release --target wasm32-unknown-unknown -p cartucho-web
python3 - <<'PY'
import base64
w = open('../target/wasm32-unknown-unknown/release/cartucho_web.wasm', 'rb').read()
js = open('motor.js').read().replace('@WASM@', base64.b64encode(w).decode())
js = '/*\n' + open('../LICENCIAS.txt').read().replace('*/', '* /') + '*/\n' + js
open('../../lib/motor.js', 'w').write(js)
print(f'lib/motor.js: {len(js) // 1024} KB')
PY

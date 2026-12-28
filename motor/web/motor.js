// Motor de sonido de Cartucho, hecho en Rust: ver motor/ en el repositorio.
// Este archivo se genera con motor/web/armar.sh; los cambios van en motor/web/motor.js.
// Sirve en dos lugares: en la página, y en el hilo de audio, donde define el procesador.
(() => {
  // Envuelve el módulo con funciones cómodas. Tiene que valerse sola: también viaja como texto
  const abrir = (bytes, hz) => {
    const x = new WebAssembly.Instance(new WebAssembly.Module(bytes), {}).exports;
    // La memoria puede mudarse al crecer, así que las vistas se piden cada vez
    const ver = (p, n) => new Float32Array(x.memory.buffer, p, n);
    // Primero se pide el lugar, porque eso puede mudar la memoria
    const buzon = (n) => {
      const p = x.entrada(n);
      return new Uint8Array(x.memory.buffer, p, n);
    };
    return {
      x,
      // Escribe en el buzón, llama a la función y devuelve una copia de lo que respondió
      pedir(funcion, datos, ...a) {
        if (datos) buzon(datos.length).set(datos);
        const n = x[funcion](...a);
        return buzon(n).slice();
      },
      mezclar(b, que, hz) {
        buzon(b.length).set(b);
        return !!x.mezclar(que, hz);
      },
      audio: (lado, n) => ver(x.audio(lado), n),
      proyecto(b) {
        buzon(b.length).set(b);
        return !!x.proyecto(hz);
      },
      llenar(n) {
        x.llenar(n);
        return [ver(x.izq(), n), ver(x.der(), n)];
      },
      niveles: () => ver(x.niveles(), 16).slice(),
    };
  };
  const definir = (abrir) => {
    registerProcessor('cartucho', class extends AudioWorkletProcessor {
      constructor(o) {
        super();
        const m = (this.m = abrir(o.processorOptions.wasm, sampleRate));
        this.cuenta = 0;
        this.vuelta = 0;
        this.port.onmessage = ({ data: d }) => {
          // El número de tocada viaja de ida y vuelta: así la página descarta avisos viejos
          if ('toma' in d) this.toma = d.toma;
          if (d.proyecto) this.hay = m.proyecto(d.proyecto) || this.hay;
          if ('metronomo' in d) m.x.metronomo(+d.metronomo);
          if (d.seguir) m.x.seguir(...d.seguir);
          if (d.parar) m.x.parar();
          if (d.tocar) m.x.tocar(...d.tocar, 1);
          if (d.probar) m.x.probar(...d.probar);
        };
      }
      process(_, [sal]) {
        const m = this.m;
        if (!this.hay) return true;
        const [l, r] = m.llenar(sal[0].length);
        sal[0].set(l);
        sal[1].set(r);
        const c = m.x.cuenta();
        if (c != this.cuenta) {
          this.cuenta = c;
          if (c) this.port.postMessage({ toma: this.toma, t: currentTime, paso: m.x.paso(), que: m.x.que_suena() });
        }
        if (++this.vuelta % 8 == 0) this.port.postMessage({ niveles: m.niveles() });
        return true;
      }
    });
  };
  if (globalThis.registerProcessor) return definir(abrir);
  const bytes = Uint8Array.from(atob('@WASM@'), (c) => c.charCodeAt(0));
  const aca = document.currentScript?.src;
  const letras = new TextEncoder(), lector = new TextDecoder();
  self.motorCartucho = {
    // El dueño del proyecto: todo cambio es una orden (ver motor/nucleo/src/editor.rs)
    editor() {
      const m = abrir(bytes);
      const texto = (b) => lector.decode(b);
      return {
        orden: (o) => JSON.parse(texto(m.pedir('orden', letras.encode(JSON.stringify(o))))),
        texto: () => texto(m.pedir('texto')),
        paraSonar: (solo = -1) => m.pedir('para_sonar', null, solo),
        suenan: (paso) => JSON.parse(texto(m.pedir('suenan', null, paso))),
      };
    },
    // proyecto: lo que da paraSonar. que: número de patrón, o -1 para la canción. Devuelve el WAV, o
    // el audio de cada lado si no se piden bits
    async exportar(proyecto, { que, hz, mono, bits }) {
      const m = abrir(bytes);
      if (!m.mezclar(proyecto, que, hz)) throw new Error('No se pudo mezclar');
      // De a un segundo de audio, para que la página siga respondiendo
      while (m.x.avanzar(hz) < 1) await new Promise((r) => setTimeout(r));
      const n = m.x.terminar(+mono);
      if (bits) return m.pedir('a_wav', null, hz, bits);
      return (mono ? [0] : [0, 1]).map((lado) => m.audio(lado, n).slice());
    },
    async nodo(ac) {
      const texto = `(${definir})(${abrir})`;
      const vias = [
        () => aca,
        // Abriendo index.html desde el disco, el navegador no deja cargar el archivo en el hilo de audio
        () => URL.createObjectURL(new Blob([texto], { type: 'text/javascript' })),
        () => 'data:text/javascript,' + encodeURIComponent(texto),
      ];
      let error;
      for (const via of vias) {
        try {
          await ac.audioWorklet.addModule(via());
          error = null;
          break;
        } catch (e) {
          error = e;
        }
      }
      if (error) throw error;
      return new AudioWorkletNode(ac, 'cartucho', { numberOfInputs: 0, outputChannelCount: [2], processorOptions: { wasm: bytes } });
    },
  };
})();

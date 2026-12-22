// The Lang engine: starts the WebAssembly module and calls it.
// The page runs it inside a Web Worker; web/test.mjs runs it in Node.
// `bytes` is the module (lang_web.wasm). The result is a function:
//   await call("run", [program, inputLines], page)
//   await call("test" | "explain", [program], page)
//   await call("translate", [program, "ja"], page)
// page: the language of messages, 0 to 6 for en ja zh ko es fr pt (the
// order of Lang::ALL in src/diag.rs). It resolves to
// { ok, text, notes }, plus crashed: true if the module itself failed.
// The clock and the dice of programs can be others than those of JavaScript.
export async function langEngine(bytes, { now = Date.now, random = Math.random } = {}) {
  const enc = new TextEncoder();
  const dec = new TextDecoder();
  const imports = {
    lang: {
      now_ms: () => now(),
      utc_offset_minutes: (ms) => -new Date(ms).getTimezoneOffset(),
      random: () => random(),
    },
  };
  const module = await WebAssembly.compile(bytes);
  let k = null;
  return async function call(fn, texts, page) {
    if (!k) k = (await WebAssembly.instantiate(module, imports)).exports;
    const args = texts.map((s) => {
      const b = enc.encode(s);
      const p = k.alloc(b.length);
      new Uint8Array(k.memory.buffer, p, b.length).set(b);
      return [p, b.length];
    });
    const read = (p, n) => dec.decode(new Uint8Array(k.memory.buffer, p, n));
    try {
      const ok = k[fn](...args.flat(), page) === 1;
      const out = { ok, text: read(k.text_ptr(), k.text_len()), notes: read(k.notes_ptr(), k.notes_len()) };
      for (const [p, n] of args) k.dealloc(p, n);
      return out;
    } catch (e) {
      // The module stopped (out of stack, or a bug in Lang). Start a
      // fresh one for the next call.
      k = null;
      return { ok: false, crashed: true, text: String(e), notes: "" };
    }
  };
}

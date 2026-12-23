const wasmOptions = { builtins: ["js-string"], importedStringConstants: "_" };

// Convert file bytes to the string ABI used by the media exports.
export function encodeMediaBytes(bytes) {
  const parts = [];
  const block = new Uint16Array(Math.min(bytes.length, 8192));
  for (let offset = 0; offset < bytes.length; offset += block.length) {
    const length = Math.min(block.length, bytes.length - offset);
    for (let i = 0; i < length; i++) block[i] = bytes[offset + i] + 0x100;
    parts.push(String.fromCharCode(...block.subarray(0, length)));
  }
  return parts.join("");
}

// Convert a binary field in a media result back to file bytes.
export function decodeMediaBytes(value) {
  const bytes = new Uint8Array(value.length);
  for (let index = 0; index < value.length; index++) {
    bytes[index] = value.charCodeAt(index) - 0x100;
  }
  return bytes;
}

// Accept a URL or bytes for either edition's single-module browser build.
export async function loadMediaWasm(source) {
  let bytes = source;
  if (typeof source === "string" || source instanceof URL) {
    const response = await fetch(source);
    if (!response.ok) {
      throw new Error(`Wasm load failed with HTTP ${response.status}`);
    }
    bytes = await response.arrayBuffer();
  }
  const module = await WebAssembly.compile(bytes, wasmOptions);
  const { exports } = await WebAssembly.instantiate(module, {});
  if (typeof exports.ff_edition !== "function") {
    throw new Error("Unsupported MoonFFmpeg browser module");
  }
  const actions = new Map(Object.entries(exports)
    .filter(([name, value]) => name !== "ff_edition" && name.startsWith("ff_") && typeof value === "function")
    .map(([name, value]) => [name.slice(3), value]));
  const operations = Object.freeze([...actions.keys()].sort());

  return Object.freeze({
    edition: exports.ff_edition(),
    operations,
    supports(operation) {
      return actions.has(operation);
    },
    call(operation, ...args) {
      const action = actions.get(operation);
      if (!action) {
        throw Object.assign(new Error(`Unavailable operation: ${operation}`), { code: "UNSUPPORTED_OPERATION" });
      }
      const input = args.map(value => value instanceof Uint8Array ? encodeMediaBytes(value) : value);
      const response = action(...input);
      if (response === undefined) return { ok: true };
      const result = JSON.parse(response);
      if (!result.ok) {
        throw Object.assign(new Error(result.error.message), { code: result.error.code });
      }
      return result;
    },
  });
}

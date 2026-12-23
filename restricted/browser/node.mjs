import { readFile } from "node:fs/promises";
import { createFFmpeg as createMedia } from "./index.mjs";

export async function createFFmpeg(source = new URL("./browser.wasm", import.meta.url)) {
  const url = typeof source === "string" && source.startsWith("file:") ? new URL(source) : source;
  return createMedia(url instanceof URL && url.protocol === "file:" ? await readFile(url) : url);
}

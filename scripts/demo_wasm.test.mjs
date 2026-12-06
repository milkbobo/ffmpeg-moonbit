import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";

const demo = new URL("../demo/", import.meta.url);
const sample = new File([await readFile(new URL("sample.mp4", demo))], "sample.mp4");
let workerCount = 0;

async function startWorker(t, mode, { missVideo = false } = {}) {
  const previousFetch = globalThis.fetch;
  const replies = new Map();
  const requests = [];
  const worker = {};
  globalThis.self = worker;
  globalThis.postMessage = ({ id, result, error }) => {
    const { resolve, reject } = replies.get(id);
    replies.delete(id);
    if (error) reject(new Error(error));
    else resolve(result);
  };
  globalThis.fetch = async (url) => {
    assert.ok(url.href.startsWith(demo.href));
    const name = url.href.slice(demo.href.length);
    requests.push(name);
    if (name === "wasm/layout.json") {
      return mode ? Response.json({ mode }) : new Response(null, { status: 404 });
    }
    if (name === "wasm/video.wasm" && missVideo) {
      missVideo = false;
      return new Response(null, { status: 404 });
    }
    return new Response(await readFile(url), {
      headers: { "Content-Type": name === "api.wasm" ? "application/octet-stream" : "application/wasm" },
    });
  };
  t.after(() => {
    globalThis.fetch = previousFetch;
    delete globalThis.self;
    delete globalThis.postMessage;
  });
  await import(new URL(`worker.js?test=${++workerCount}`, demo));
  let nextId = 0;
  function send(action, options = {}) {
    return new Promise((resolve, reject) => {
      const id = ++nextId;
      replies.set(id, { resolve, reject });
      worker.onmessage({ data: { id, fileId: 1, action, ...options } });
    });
  }
  return { requests, send };
}

test("split worker loads features lazily and preserves player state", async (t) => {
  const { requests, send } = await startWorker(t, "split", { missVideo: true });
  assert.deepEqual(requests, []);

  const probe = await send("probe", { file: sample });
  assert.equal(probe.streams[0].codec_name, "h264");
  assert.deepEqual(requests, ["wasm/layout.json", "wasm/probe.wasm"]);

  await assert.rejects(send("thumbnail", { format: "png" }), /缺少 .\/wasm\/video\.wasm/);
  const thumbnail = await send("thumbnail", { format: "png" });
  assert.equal(thumbnail.blob.type, "image/png");
  assert.deepEqual(requests.slice(-2), ["wasm/video.wasm", "wasm/video.wasm"]);

  await send("diagnostics", { hasAudio: false });
  assert.ok(!requests.includes("wasm/audio.wasm"));
  const diagnostics = await send("diagnostics", { hasAudio: true });
  assert.equal(diagnostics.audioError, undefined);
  assert.equal(requests.at(-1), "wasm/audio.wasm");

  const audio = await send("audio", { format: "wav", rate: 48000 });
  assert.equal(audio.rate, 48000);
  assert.ok(audio.blob.size > 44);

  const clipped = await send("trim", { start: 0, end: 0.25 });
  assert.ok(clipped.blob.size > 0);
  const joined = await send("concat", { files: [sample] });
  assert.ok(joined.blob.size > 0);

  const { duration } = await send("playerOpen", { file: sample });
  const frame = await send("playerFrame", { target: 0 });
  assert.ok(duration > 0);
  assert.equal(frame.rgba.length, frame.width * frame.height * 4);
  assert.ok(!requests.includes("wasm/transcode.wasm"));

  const file = new File([clipped.blob], "clipped.mp4");
  const converted = await send("transcode", { file, codec: "h264" });
  assert.ok(converted.blob.size > 0);
  assert.deepEqual(requests, [
    "wasm/layout.json", "wasm/probe.wasm", "wasm/video.wasm", "wasm/video.wasm",
    "wasm/audio.wasm", "wasm/edit.wasm", "wasm/transcode.wasm",
  ]);
});

for (const mode of ["single", null]) {
  test(`single-file worker (${mode ? "manifest" : "legacy"}) reuses one module`, async (t) => {
    const { requests, send } = await startWorker(t, mode);
    assert.deepEqual(requests, []);
    assert.equal((await send("probe", { file: sample })).streams[0].codec_name, "h264");
    assert.equal((await send("thumbnail", { format: "png" })).blob.type, "image/png");
    assert.deepEqual(requests, ["wasm/layout.json", "api.wasm"]);
  });
}

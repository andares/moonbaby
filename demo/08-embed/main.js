// demo/08-embed — S9 static page: the npm ESM facade `mount()` plus the
// `<moonbaby-scene>` Web Component, driven straight from the built package
// (`dist/moonbaby.js` / `dist/element.js`, see tools/build_npm_package.sh).
// Normal visits capture once at startup and once after interaction settles;
// there is no per-frame readback loop.

import { mount } from "./dist/moonbaby.js";
import "./dist/element.js";

const $ = (id) => document.getElementById(id);
const setText = (id, text) => {
  const el = $(id);
  if (el) el.textContent = text;
};

function fnv1aHex(bytes) {
  let hash = 0x811c9dc5;
  for (let i = 0; i < bytes.length; i++) {
    hash ^= bytes[i];
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, "0");
}

function pixelAt(shot, x, y) {
  const i = (y * shot.width + x) * 4;
  return [shot.data[i], shot.data[i + 1], shot.data[i + 2], shot.data[i + 3]].join(",");
}

// ── Web Component path: `<moonbaby-scene>` ────────────────────────────────
const element = $("demo08-element");
const markElementOk = () => setText("demo08-element-status", "MOONBABY_DEMO08_ELEMENT_OK");
element.addEventListener("ready", markElementOk);
element.addEventListener("error", (event) => {
  const detail = event.detail || {};
  setText("demo08-element-status", "MOONBABY_DEMO08_ELEMENT_FAIL: " + (detail.message || detail));
});
if (element.app) markElementOk();

// ── npm facade path: `mount(canvas, options)` ─────────────────────────────
async function main() {
  const canvas = $("gpu");
  let app = null;
  let firstCaptureDone = false;
  let captureTimer = null;
  let captureInFlight = false;

  const captureNow = async () => {
    if (!app || captureInFlight) return;
    captureInFlight = true;
    try {
      const shot = await app.capture();
      const center = pixelAt(shot, (shot.width >> 1), (shot.height >> 1));
      const corner = pixelAt(shot, 0, 0);
      setText("demo08-pixel", center);
      setText("demo08-corner", corner);
      setText("demo08-hash", fnv1aHex(shot.data));
      if (!firstCaptureDone) {
        firstCaptureDone = true;
        setText("demo08-status", "MOONBABY_DEMO08_OK");
      }
    } catch (err) {
      setText("demo08-status", "MOONBABY_DEMO08_FAIL: capture " + (err.message || err));
    } finally {
      captureInFlight = false;
    }
  };

  const scheduleCapture = (delay = 150) => {
    if (captureTimer) clearTimeout(captureTimer);
    captureTimer = setTimeout(() => {
      captureTimer = null;
      captureNow();
    }, delay);
  };

  canvas.addEventListener("pointerup", () => scheduleCapture(250));
  canvas.addEventListener("wheel", () => scheduleCapture(300), { passive: true });
  window.addEventListener("resize", () => {
    if (!app) return;
    app.resize();
    scheduleCapture(250);
  });

  setText("demo08-info", "model=animation-rig,env=hdr,primitives=4,shadows=true,pick=on");

  try {
    app = await mount(canvas, {
      model: "/assets/gltf/animation/animation-rig.glb",
      environment: "/assets/environment/studio_small_09_1k.hdr",
      camera: { alpha: 1.2, beta: 1.05, radius: 6.5, target: [0, 0.4, 0] },
      shadows: true,
      background: "#0b0e1a",
      primitives: [
        {
          kind: "ground",
          width: 14,
          height: 14,
          subdivisions: 4,
          position: [0, -0.75, 0],
          material: { type: "standard", baseColor: "#30364a" },
        },
        {
          kind: "sphere",
          diameter: 1.4,
          position: [2.2, 0.6, 0.4],
          material: { type: "pbr", baseColor: "#ff8800", metallic: 0.3, roughness: 0.35, emissive: "#331100" },
        },
        {
          kind: "box",
          size: 1.1,
          position: [-2.2, 0.4, 0.2],
          rotation: [0, 0.3826834, 0, 0.9238795],
          material: { type: "standard", baseColor: "#4a8cff" },
        },
        {
          kind: "torus",
          diameter: 1.2,
          thickness: 0.25,
          position: [0, 1.4, -1.2],
          material: { type: "pbr", baseColor: "#9be564", metallic: 0.8, roughness: 0.25 },
        },
      ],
      animation: { clip: "BoneMove", loop: true },
      toneMapping: { exposure: 0.9, contrast: 1.1 },
      onPick: (info) => {
        const id = info.id === null ? "-" : info.id;
        setText("demo08-pick", `hit=${info.hit},id=${id},face=${info.faceId}`);
      },
    });
  } catch (err) {
    setText("demo08-status", "MOONBABY_DEMO08_FAIL: " + (err.message || err));
    return;
  }

  $("demo08-dispose").addEventListener("click", () => {
    if (!app) return;
    app.dispose();
    app = null;
    setText("demo08-lifecycle", "disposed=true");
  });

  requestAnimationFrame(() => requestAnimationFrame(() => scheduleCapture(200)));
}

main();

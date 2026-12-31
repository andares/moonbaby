// Minimal Vite project consuming the built `moonbaby` npm package. The
// facade is pure MoonBit compiled to ESM, so Vite bundles it with no plugin.
import { mount } from "moonbaby";

const status = document.getElementById("vite-status");

async function main() {
  const canvas = document.getElementById("scene");
  const app = await mount(canvas, {
    background: "#0b0e1a",
    primitives: [
      {
        kind: "sphere",
        diameter: 1.6,
        position: [0, 0.4, 0],
        material: { type: "pbr", baseColor: "#ff8800", metallic: 0.3, roughness: 0.35 },
      },
      {
        kind: "ground",
        width: 10,
        height: 10,
        subdivisions: 4,
        position: [0, -0.8, 0],
        material: { type: "standard", baseColor: "#30364a" },
      },
    ],
    camera: { alpha: 1.2, beta: 1.05, radius: 5, target: [0, 0.2, 0] },
    shadows: true,
  });
  window.addEventListener("resize", () => app.resize());
  await app.capture();
  status.textContent = "MOONBABY_VITE_OK";
  window.__moonbabyApp = app;
}

main().catch((err) => {
  status.textContent = "MOONBABY_VITE_FAIL: " + (err && err.message ? err.message : err);
});

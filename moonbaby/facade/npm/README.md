# moonbaby

Bring Babylon Lite's WebGPU experience to JavaScript/TypeScript — an ESM
bundle with a tiny `mount` API and a `<moonbaby-scene>` Web Component.

> Unofficial community port of `@babylonjs/lite@1.48.0` (Apache-2.0). Not
> affiliated with or endorsed by the Babylon.js project. See LICENSE/NOTICE.

**Status: pre-release packaging.** The package is built and locally verified
from this repository (`tools/build_npm_package.sh`); it is not published yet.

## Install

```bash
npm install moonbaby
```

## Usage — `mount`

```html
<canvas id="scene" style="width: 100%; height: 480px"></canvas>
<script type="module">
  import { mount } from "moonbaby";

  const canvas = document.getElementById("scene");
  const app = await mount(canvas, {
    model: "/assets/boombox.glb",
    environment: "/assets/sky.hdr",
    camera: { alpha: 1.2, beta: 1.1, radius: 3 },
    shadows: true,
    background: "#101018",
    primitives: [
      {
        kind: "sphere",
        diameter: 1,
        position: [0, 1, 0],
        material: { type: "pbr", baseColor: "#ff8800", metallic: 0.2, roughness: 0.4 },
      },
    ],
    animation: { clip: "Idle", autoplay: true },
    toneMapping: { exposure: 0.8, contrast: 1.2 },
    onPick: (info) => console.log("picked", info.id),
  });

  app.setCamera({ alpha: 2.0 });
  app.playAnimation("Walk");
  app.seekAnimation(0.5);
  const shot = await app.capture(); // { width, height, data: Uint8Array }
  app.dispose();
</script>
```

`mount` resolves with the app object; it rejects with `{ code, message }` when
options are invalid or a resource fails to load (the partial scene is
released). `capture()` returns RGBA8 pixels; `dispose()` is idempotent and
turns the other methods into no-ops.

## Usage — `<moonbaby-scene>`

```html
<moonbaby-scene
  src="/assets/boombox.glb"
  skybox="/assets/sky.hdr"
  camera='{"alpha":1.2,"beta":1.1,"radius":3}'
  shadows
  background="#101018"
  style="display:block; width:100%; height:480px"
></moonbaby-scene>
<script type="module">
  import "moonbaby/element";
  const el = document.querySelector("moonbaby-scene");
  el.addEventListener("ready", (event) => console.log(event.detail));
</script>
```

Attributes: `src`, `skybox`, `camera` (JSON), `shadows`, `background`,
`autoplay`. Events: `ready` (`detail` = app) and `error` (`detail` =
`{ code, message }`). Changing an attribute after mount remounts the scene.

## Notes and limits

- Requires a WebGPU-capable browser and a secure context (`https` or
  `localhost`). No WebGL fallback.
- `<moonbaby-scene>` needs `HTMLElement` / `customElements`; it cannot run in
  Node/SSR.
- `environment` treats any URL ending in `.env` (case-insensitive) as a
  Babylon `.env` file; everything else is loaded as a Radiance `.hdr`.
- This package is pure ESM (no bundler required) with no runtime dependencies;
  advanced usage (custom materials, shadows, picking, animation blending)
  lives in the MoonBit API `andares/moonbaby`.

## License

Apache-2.0. See LICENSE and NOTICE.

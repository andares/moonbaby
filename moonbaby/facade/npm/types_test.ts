// Type-level acceptance for the hand-written `moonbaby.d.ts` / `element.d.ts`.
// Compiled with `tsc --noEmit --strict` by `tools/check_npm_types.sh`; the
// `@ts-expect-error` lines assert that invalid shapes are rejected.

import { mount, type MoonbabyApp, type MountOptions, type PickInfo } from "./moonbaby.js";
import { defineMoonbabyScene, type MoonbabyScene } from "./element.js";

const canvas = document.createElement("canvas");

const options: MountOptions = {
  model: "/assets/boombox.glb",
  environment: "/assets/sky.hdr",
  camera: { alpha: 1.2, beta: 1.1, radius: 3, target: [0, 1, 0] },
  shadows: true,
  background: "#101018",
  primitives: [
    {
      kind: "sphere",
      segments: 32,
      diameter: 1,
      position: [0, 1, 0],
      rotation: [0, 0, 0, 1],
      scale: [1, 1, 1],
      material: {
        type: "pbr",
        baseColor: "#ff8800",
        metallic: 0.2,
        roughness: 0.4,
        emissive: "#000000",
        alpha: 1,
      },
    },
    { kind: "box", size: 1, width: 1, height: 2, depth: 3 },
    {
      kind: "ground",
      width: 10,
      height: 10,
      subdivisions: 4,
      minHeight: 0,
      maxHeight: 1,
      uvScale: [2, 2],
      material: { type: "standard", baseColor: "#336699" },
    },
    { kind: "plane", size: 2 },
    { kind: "torus", diameter: 1, thickness: 0.2, tessellation: 24 },
  ],
  animation: { autoplay: true, clip: "Walk", loop: true },
  toneMapping: { exposure: 0.8, contrast: 1.2 },
  onPick: (info: PickInfo) => {
    const _hit: boolean = info.hit;
    const _id: string | null = info.id;
    const _point: [number, number, number] | null = info.point;
    void _hit;
    void _id;
    void _point;
  },
};

async function exercise(): Promise<void> {
  const app: MoonbabyApp = await mount(canvas, options);
  app.setCamera({ alpha: 2.0 });
  app.resize();
  app.playAnimation();
  app.playAnimation("Walk");
  app.pauseAnimation();
  app.pauseAnimation("Walk");
  app.stopAnimation("Walk");
  app.seekAnimation(0.5);
  app.seekAnimation(0.5, "Walk");
  const shot = await app.capture();
  const _width: number = shot.width;
  const _data: Uint8Array = shot.data;
  void _width;
  void _data;
  app.dispose();
  await mount(canvas);
}

void exercise;

const element: MoonbabyScene = document.createElement("moonbaby-scene");
void element.app;
void element.error;
defineMoonbabyScene();
defineMoonbabyScene("my-scene");

// Negative cases: the declarations must reject these.
// @ts-expect-error model must be a string
const badModel: MountOptions = { model: 42 };
// @ts-expect-error kind must be one of the five primitive kinds
const badPrimitive: MountOptions = { primitives: [{ kind: "cone" }] };
const badMaterial: MountOptions = {
  // @ts-expect-error material type is "pbr" or "standard"
  primitives: [{ kind: "box", material: { type: "lambert" } }],
};
// @ts-expect-error position is a 3-tuple
const badPosition: MountOptions = { primitives: [{ kind: "box", position: [1, 2] }] };
// @ts-expect-error resolution is a string
const badAnimation: MountOptions = { animation: { clip: 1 } };
// @ts-expect-error unknown option field
const badExtra: MountOptions = { unknownOption: true };
async function badMethod(app: MoonbabyApp): Promise<void> {
  // @ts-expect-error remove() does not exist
  app.remove();
}
// @ts-expect-error camelCase option names are not part of the API
const badToneMapping: MountOptions = { toneMapping: { toneMappingEnabled: true } };
void badModel;
void badPrimitive;
void badMaterial;
void badPosition;
void badAnimation;
void badExtra;
void badMethod;
void badToneMapping;

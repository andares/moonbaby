// Hand-written public types for the `moonbaby` npm package.
// The runtime module (`./moonbaby.js`) is the ESM build of the MoonBit facade
// package and exports only `mount`.

/** Orbit camera overrides applied after the automatic framing camera is built. */
export interface CameraSpec {
  alpha?: number;
  beta?: number;
  radius?: number;
  target?: [number, number, number];
}

export interface SphereOptions {
  segments?: number;
  diameter?: number;
  diameterX?: number;
  diameterY?: number;
  diameterZ?: number;
}

export interface BoxOptions {
  size?: number;
  width?: number;
  height?: number;
  depth?: number;
}

export interface GroundOptions {
  width?: number;
  height?: number;
  subdivisions?: number;
  minHeight?: number;
  maxHeight?: number;
  uvScale?: [number, number];
}

export interface PlaneOptions {
  size?: number;
  width?: number;
  height?: number;
}

export interface TorusOptions {
  diameter?: number;
  thickness?: number;
  tessellation?: number;
}

/** Material for a primitive: PBR metal/rough or Standard diffuse. */
export interface MaterialSpec {
  type: "pbr" | "standard";
  /** CSS hex color (`#rgb`, `#rrggbb`, `#rrggbbaa`). */
  baseColor?: string;
  metallic?: number;
  roughness?: number;
  /** CSS hex color. */
  emissive?: string;
  alpha?: number;
}

export interface PrimitiveCommon {
  position?: [number, number, number];
  /** Rotation quaternion `[x, y, z, w]`. */
  rotation?: [number, number, number, number];
  scale?: [number, number, number];
  material?: MaterialSpec;
}

export type PrimitiveSpec =
  | ({ kind: "sphere" } & SphereOptions & PrimitiveCommon)
  | ({ kind: "box" } & BoxOptions & PrimitiveCommon)
  | ({ kind: "ground" } & GroundOptions & PrimitiveCommon)
  | ({ kind: "plane" } & PlaneOptions & PrimitiveCommon)
  | ({ kind: "torus" } & TorusOptions & PrimitiveCommon);

export interface AnimationSpec {
  /** Play the selected clip as soon as the scene is ready (default `true`). */
  autoplay?: boolean;
  /** Clip (animation group) name; defaults to the first clip. */
  clip?: string;
  /** Override looping for every clip of the loaded model. */
  loop?: boolean;
}

export interface ToneMappingSpec {
  exposure?: number;
  contrast?: number;
}

export interface PickInfo {
  hit: boolean;
  id: string | null;
  point: [number, number, number] | null;
  distance: number;
  faceId: number;
  thinInstanceIndex: number;
}

export interface MoonbabyError {
  /** Upstream LiteError code, `-1` for GPU / option validation errors. */
  code: number;
  message: string;
}

export interface Screenshot {
  width: number;
  height: number;
  /** Tightly packed RGBA8 pixels, `width * height * 4` bytes. */
  data: Uint8Array;
}

export interface MountOptions {
  /** glTF / GLB URL. */
  model?: string;
  /** `.hdr` or `.env` environment URL (dispatch is by `.env` suffix). */
  environment?: string;
  camera?: CameraSpec;
  /** Add a directional light + PCF shadow generator (default `false`). */
  shadows?: boolean;
  /** CSS hex clear color (`#rgb`, `#rrggbb`, `#rrggbbaa`). */
  background?: string;
  primitives?: PrimitiveSpec[];
  animation?: AnimationSpec;
  toneMapping?: ToneMappingSpec;
  /** Enables GPU picking on clicks and reports each pick. */
  onPick?: (info: PickInfo) => void;
}

export interface MoonbabyApp {
  setCamera(camera: CameraSpec): void;
  resize(): void;
  playAnimation(name?: string): void;
  pauseAnimation(name?: string): void;
  stopAnimation(name?: string): void;
  /** Seeks the clip to `seconds` (pauses playback). */
  seekAnimation(seconds: number, name?: string): void;
  capture(): Promise<Screenshot>;
  dispose(): void;
}

/**
 * Mounts a moonbaby scene on `canvas` and resolves with the app object.
 * Rejects with {@link MoonbabyError} when the options are invalid or a
 * resource fails to load (the partially built scene is released first).
 */
export function mount(
  canvas: HTMLCanvasElement,
  options?: MountOptions,
): Promise<MoonbabyApp>;

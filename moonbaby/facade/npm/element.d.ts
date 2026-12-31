// Types for the <moonbaby-scene> Web Component shell (`./element.js`).

import type { MoonbabyApp, MoonbabyError } from "./moonbaby.js";

/**
 * `<moonbaby-scene>` mounts a moonbaby scene from attributes:
 * `src` (glTF URL), `skybox` (`.hdr` / `.env` URL), `camera` (JSON
 * `CameraSpec`), `shadows`, `background` (CSS hex color) and `autoplay`.
 * Dispatches `ready` (`detail: MoonbabyApp`) and `error`
 * (`detail: MoonbabyError`) events.
 */
export class MoonbabyScene extends HTMLElement {
  readonly app: MoonbabyApp | null;
  readonly error: MoonbabyError | null;
}

/** Registers the element under `name` (default `"moonbaby-scene"`). */
export function defineMoonbabyScene(name?: string): void;

declare global {
  interface HTMLElementTagNameMap {
    "moonbaby-scene": MoonbabyScene;
  }
}

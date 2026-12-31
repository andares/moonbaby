// <moonbaby-scene> — a small Web Component shell over the moonbaby facade.
// Import this module to register the element; it mounts a scene from attributes.

import { mount } from "./moonbaby.js";

const OBSERVED = ["src", "skybox", "camera", "shadows", "background", "autoplay"];

export class MoonbabyScene extends HTMLElement {
  static get observedAttributes() {
    return OBSERVED;
  }

  constructor() {
    super();
    this.attachShadow({ mode: "open" });
    this._canvas = null;
    this._app = null;
    this._observer = null;
    this._generation = 0;
    this._error = null;
  }

  /** The mounted app object, or `null` before mount / after dispose. */
  get app() {
    return this._app;
  }

  /** The last mount error, or `null`. */
  get error() {
    return this._error;
  }

  connectedCallback() {
    if (!this._canvas) {
      const style = document.createElement("style");
      style.textContent =
        ":host{display:block;position:relative;contain:content}" +
        "canvas{display:block;width:100%;height:100%}";
      this._canvas = document.createElement("canvas");
      this.shadowRoot.append(style, this._canvas);
    }
    if (!this._observer && typeof ResizeObserver === "function") {
      this._observer = new ResizeObserver(() => {
        if (this._app) this._app.resize();
      });
      this._observer.observe(this._canvas);
    }
    this._mount();
  }

  disconnectedCallback() {
    if (this._observer) {
      this._observer.disconnect();
      this._observer = null;
    }
    this._generation += 1;
    if (this._app) {
      this._app.dispose();
      this._app = null;
    }
  }

  attributeChangedCallback() {
    if (this.isConnected && this._app) this._remount();
  }

  _options() {
    const options = {};
    if (this.hasAttribute("src")) options.model = this.getAttribute("src");
    if (this.hasAttribute("skybox")) {
      options.environment = this.getAttribute("skybox");
    }
    if (this.hasAttribute("camera")) {
      try {
        options.camera = JSON.parse(this.getAttribute("camera"));
      } catch {
        this._fail({ code: -1, message: "moonbaby-scene: invalid camera JSON" });
        return null;
      }
    }
    if (this.hasAttribute("shadows")) options.shadows = true;
    if (this.hasAttribute("background")) {
      options.background = this.getAttribute("background");
    }
    if (this.hasAttribute("autoplay")) {
      options.animation = { autoplay: this.getAttribute("autoplay") !== "false" };
    }
    return options;
  }

  _fail(error) {
    this._error = error;
    this.dispatchEvent(new CustomEvent("error", { detail: error }));
  }

  _remount() {
    this._generation += 1;
    if (this._app) {
      this._app.dispose();
      this._app = null;
    }
    this._mount();
  }

  _mount() {
    const options = this._options();
    if (options === null) return;
    const generation = this._generation;
    this._error = null;
    mount(this._canvas, options).then(
      (app) => {
        if (generation !== this._generation) {
          app.dispose();
          return;
        }
        this._app = app;
        this.dispatchEvent(new CustomEvent("ready", { detail: app }));
      },
      (error) => {
        if (generation !== this._generation) return;
        this._fail(error);
      },
    );
  }
}

export function defineMoonbabyScene(name = "moonbaby-scene") {
  if (globalThis.customElements && !globalThis.customElements.get(name)) {
    globalThis.customElements.define(name, MoonbabyScene);
  }
}

defineMoonbabyScene();

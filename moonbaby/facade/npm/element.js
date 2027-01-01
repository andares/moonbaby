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
    this._mounting = false;
    this._needsMount = false;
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
    this._requestMount();
  }

  disconnectedCallback() {
    if (this._observer) {
      this._observer.disconnect();
      this._observer = null;
    }
    this._generation += 1;
    this._needsMount = false;
    if (this._app) {
      this._app.dispose();
      this._app = null;
    }
  }

  attributeChangedCallback() {
    // Retry after an error, replace an existing app, and coalesce changes made
    // while an older mount is still loading into one mount of the latest state.
    if (this.isConnected) this._requestMount();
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

  _requestMount() {
    this._generation += 1;
    if (this._app) {
      this._app.dispose();
      this._app = null;
    }
    if (this._mounting) {
      this._needsMount = true;
      return;
    }
    this._startMount();
  }

  _startMount() {
    if (!this.isConnected || this._mounting) return;
    this._needsMount = false;
    const options = this._options();
    if (options === null) return;
    const generation = this._generation;
    this._error = null;
    this._mounting = true;
    mount(this._canvas, options).then(
      (app) => {
        this._mounting = false;
        if (generation !== this._generation || !this.isConnected) {
          app.dispose();
          if (this._needsMount && this.isConnected) this._startMount();
          return;
        }
        this._app = app;
        this.dispatchEvent(new CustomEvent("ready", { detail: app }));
      },
      (error) => {
        this._mounting = false;
        if (generation !== this._generation || !this.isConnected) {
          if (this._needsMount && this.isConnected) this._startMount();
          return;
        }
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

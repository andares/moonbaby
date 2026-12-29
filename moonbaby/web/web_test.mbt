// Node tests for moonbaby/web using a fake DOM, fake navigator.gpu and a fake
// requestAnimationFrame queue.

///|
extern "js" fn fake_install() -> Unit =
  #|() => {
  #|  const state = {
  #|    elements: {},
  #|    rafQueue: [],
  #|    rafCallbacks: {},
  #|    rafNextId: 1,
  #|    cancelledRaf: [],
  #|    rafAvailable: true,
  #|    mode: 'ok',
  #|    canvasContextNull: false,
  #|    calls: [],
  #|    submitted: 0,
  #|    drawIndexed: 0,
  #|  };
  #|  globalThis.__webFake = state;
  #|  const resolveWith = (v) => ({ then(cb, _err) { cb(v); return { then(_a, err2) { if (err2) err2('chain'); } }; }, catch(_cb) {} });
  #|  const rejectWith = (e) => ({ then(_cb, errCb) { if (errCb) errCb(e); }, catch(cb) { cb(e); } });
  #|  const makeGpu = () => ({
  #|    getPreferredCanvasFormat() { return 'bgra8unorm'; },
  #|    requestAdapter(opts) {
  #|      state.calls.push('requestAdapter:' + (opts && opts.powerPreference));
  #|      if (state.mode === 'no-adapter') return resolveWith(null);
  #|      if (state.mode === 'adapter-reject') return rejectWith(new Error('adapter fail'));
  #|      const device = {
  #|        features: new Set(),
  #|        queue: {
  #|          submit() { state.submitted += 1; },
  #|          writeBuffer() {},
  #|          writeTexture() { state.calls.push('writeTexture'); },
  #|          copyExternalImageToTexture() { state.calls.push('copyExternalImageToTexture'); },
  #|          onSubmittedWorkDone() { return Promise.resolve(); },
  #|        },
  #|        createBuffer(d) {
  #|          return {
  #|            size: Number(d.size), usage: d.usage, label: d.label || '',
  #|            destroy() {}, unmap() {},
  #|            mapAsync() { return Promise.resolve(); },
  #|            getMappedRange() { return new ArrayBuffer(Number(d.size)); },
  #|          };
  #|        },
  #|        createTexture(d) {
  #|          return {
  #|            width: d.size.width, height: d.size.height,
  #|            depthOrArrayLayers: d.size.depthOrArrayLayers || 1,
  #|            format: d.format, usage: d.usage, sampleCount: d.sampleCount || 1, mipLevelCount: 1,
  #|            dimension: '2d',
  #|            createView() { return { label: d.label || 'view' }; },
  #|            destroy() {},
  #|          };
  #|        },
  #|        createShaderModule(d) { return { label: d.label || '', getCompilationInfo() { return Promise.resolve({ messages: [] }); } }; },
  #|        createBindGroupLayout() { return {}; },
  #|        createPipelineLayout() { return {}; },
  #|        createBindGroup() { return {}; },
  #|        createRenderPipeline() { return { getBindGroupLayout() { return {}; } }; },
  #|        createSampler() { return {}; },
  #|        pushErrorScope() {},
  #|        popErrorScope() {
  #|          if (state.mode === 'upload-reject') return rejectWith(new Error('pop failed'));
  #|          return state.mode === 'upload-error'
  #|            ? resolveWith({ name: 'GPUValidationError', message: 'upload failed' })
  #|            : resolveWith(null);
  #|        },
  #|        createCommandEncoder() {
  #|          return {
  #|            beginRenderPass() {
  #|              return {
  #|                setPipeline() {}, setBindGroup() {}, setVertexBuffer() {}, setIndexBuffer() {},
  #|                drawIndexed() { state.drawIndexed += 1; }, end() {},
  #|              };
  #|            },
  #|            finish() { return {}; },
  #|            copyTextureToBuffer() {},
  #|          };
  #|        },
  #|        addEventListener() {}, removeEventListener() {},
  #|        destroy() { state.calls.push('device.destroy'); },
  #|      };
  #|      const adapter = {
  #|        features: new Set(),
  #|        limits: {},
  #|        requestDevice() { return resolveWith(device); },
  #|      };
  #|      return resolveWith(adapter);
  #|    },
  #|  });
  #|  globalThis.__makeFakeGpu = makeGpu;
  #|  Object.defineProperty(globalThis, 'navigator', { value: { gpu: makeGpu() }, configurable: true });
  #|
  #|  globalThis.__makeFakeCanvas = (id, clientWidth, clientHeight) => {
  #|    const canvas = {
  #|      id, width: 300, height: 150, clientWidth, clientHeight,
  #|      _listeners: {}, _opts: {}, _passive: {}, _captures: [],
  #|      addEventListener(type, cb, opts) {
  #|        if (!this._listeners[type]) { this._listeners[type] = []; this._opts[type] = {}; }
  #|        this._listeners[type].push(cb);
  #|        this._opts[type][this._listeners[type].length - 1] = opts;
  #|        this._passive[type] = (opts && opts.passive === false) ? false : true;
  #|      },
  #|      removeEventListener(type, cb) {
  #|        const arr = this._listeners[type] || [];
  #|        const i = arr.indexOf(cb);
  #|        if (i >= 0) arr.splice(i, 1);
  #|      },
  #|      setPointerCapture(pid) { this._captures.push('set:' + pid); },
  #|      releasePointerCapture(pid) { this._captures.push('release:' + pid); },
  #|      getContext(kind) {
  #|        if (kind !== 'webgpu' || state.canvasContextNull) return null;
  #|        const self = this;
  #|        return {
  #|          canvas: self,
  #|          configure(cfg) { self._config = cfg; },
  #|          unconfigure() { self._config = null; },
  #|          getCurrentTexture() {
  #|            return {
  #|              width: self.width, height: self.height,
  #|              depthOrArrayLayers: 1,
  #|              format: (self._config && self._config.format) || 'bgra8unorm',
  #|              sampleCount: 1,
  #|              createView() { return {}; },
  #|              destroy() {},
  #|            };
  #|          },
  #|        };
  #|      },
  #|    };
  #|    globalThis.__webFake.elements[id] = canvas;
  #|    return canvas;
  #|  };
  #|
  #|  globalThis.document = {
  #|    getElementById(id) { return globalThis.__webFake.elements[id] || null; },
  #|  };
  #|  globalThis.devicePixelRatio = 1;
  #|
  #|  const rafImpl = (cb) => {
  #|    if (!state.rafAvailable) throw new Error('rAF called while disabled');
  #|    const id = state.rafNextId++;
  #|    state.rafQueue.push({ id, cb });
  #|    state.rafCallbacks[id] = cb;
  #|    return id;
  #|  };
  #|  globalThis.requestAnimationFrame = rafImpl;
  #|  globalThis.__rafImpl = rafImpl;
  #|  globalThis.cancelAnimationFrame = (id) => {
  #|    state.cancelledRaf.push(id);
  #|    state.rafQueue = state.rafQueue.filter((e) => e.id !== id);
  #|  };
  #|}

///|
extern "js" fn fake_reset() -> Unit =
  #|() => {
  #|  const s = globalThis.__webFake;
  #|  s.elements = {}; s.rafQueue = []; s.rafCallbacks = {};
  #|  s.cancelledRaf = []; s.rafAvailable = true; s.mode = 'ok';
  #|  s.canvasContextNull = false; s.calls = []; s.submitted = 0; s.drawIndexed = 0;
  #|  globalThis.navigator.gpu = globalThis.__makeFakeGpu();
  #|  globalThis.requestAnimationFrame = globalThis.__rafImpl;
  #|  globalThis.document = { getElementById(id) { return s.elements[id] || null; } };
  #|  globalThis.devicePixelRatio = 1;
  #|}

///|
extern "js" fn fake_make_canvas(
  id : String,
  w : Int32,
  h : Int32,
) -> @js.JsValue =
  #|(id, w, h) => globalThis.__makeFakeCanvas(id, w, h)

///|
extern "js" fn fake_dispatch(
  canvas : @js.JsValue,
  event : String,
  client_x : Double,
  client_y : Double,
  button : Int32,
  delta_y : Double,
) -> Bool =
  #|(c, ev, x, y, btn, dy) => {
  #|  const list = (c._listeners[ev] || []).slice();
  #|  const e = { clientX: x, clientY: y, button: btn, deltaY: dy, pointerId: 7, pointerType: 'mouse', _prevented: false,
  #|    preventDefault() { this._prevented = true; } };
  #|  for (const cb of list) cb(e);
  #|  return e._prevented;
  #|}

///|
extern "js" fn fake_dispatch_pointer(
  canvas : @js.JsValue,
  event : String,
  client_x : Double,
  client_y : Double,
  button : Int32,
  pointer_type : String,
) -> Bool =
  #|(c, ev, x, y, btn, pointerType) => {
  #|  const list = (c._listeners[ev] || []).slice();
  #|  const e = { clientX: x, clientY: y, button: btn, deltaY: 0, pointerId: 7, pointerType, _prevented: false,
  #|    preventDefault() { this._prevented = true; } };
  #|  for (const cb of list) cb(e);
  #|  return e._prevented;
  #|}

///|
extern "js" fn fake_dispatch_touch(
  canvas : @js.JsValue,
  event : String,
  touch_list : String,
) -> Bool =
  #|(c, ev, spec) => {
  #|  const list = (c._listeners[ev] || []).slice();
  #|  const touches = (spec || '').split(';').filter(Boolean).map((part) => {
  #|    const [id, x, y] = part.split(',').map(Number);
  #|    return { identifier: id, clientX: x, clientY: y };
  #|  });
  #|  const e = { changedTouches: touches, touches, _prevented: false,
  #|    preventDefault() { this._prevented = true; } };
  #|  for (const cb of list) cb(e);
  #|  return e._prevented;
  #|}

///|
extern "js" fn fake_set_external_image(spec : String) -> @js.JsValue =
  #|(spec) => {
  #|  const [kind, w, h] = spec.split(',');
  #|  const value = {};
  #|  if (kind === 'display') { value.displayWidth = Number(w); value.displayHeight = Number(h); }
  #|  else if (kind === 'video') { value.videoWidth = Number(w); value.videoHeight = Number(h); }
  #|  else if (kind === 'natural') { value.naturalWidth = Number(w); value.naturalHeight = Number(h); }
  #|  else if (kind === 'width') { value.width = Number(w); value.height = Number(h); }
  #|  else if (kind === 'fraction') { value.width = 2.5; value.height = 2; }
  #|  else { value.bogus = true; }
  #|  return value;
  #|}

///|
extern "js" fn fake_step_raf(now : Double) -> Int32 =
  #|(now) => {
  #|  const s = globalThis.__webFake;
  #|  const batch = s.rafQueue.slice();
  #|  s.rafQueue = [];
  #|  for (const e of batch) e.cb(now);
  #|  return s.rafQueue.length;
  #|}

///|
extern "js" fn fake_cancelled_cb_run(index : Int32, now : Double) -> Unit =
  #|(index, now) => {
  #|  const s = globalThis.__webFake;
  #|  const id = s.cancelledRaf[index];
  #|  s.rafCallbacks[id](now);
  #|}

///|
extern "js" fn fake_raf_queue_len() -> Int32 =
  #|() => globalThis.__webFake.rafQueue.length

///|
extern "js" fn fake_calls() -> String =
  #|() => globalThis.__webFake.calls.join(",")

///|
extern "js" fn fake_stats() -> String =
  #|() => {
  #|  const s = globalThis.__webFake;
  #|  return s.submitted + "," + s.drawIndexed;
  #|}

///|
extern "js" fn fake_set_dpr(dpr : Double) -> Unit =
  #|(dpr) => { globalThis.devicePixelRatio = dpr; }

///|
extern "js" fn fake_set_mode(mode : String) -> Unit =
  #|(m) => {
  #|  const s = globalThis.__webFake;
  #|  if (m === 'no-navigator') { globalThis.navigator.gpu = undefined; }
  #|  else if (m === 'restore-navigator') { globalThis.navigator.gpu = globalThis.__makeFakeGpu(); }
  #|  else { s.mode = m; }
  #|}

///|
extern "js" fn fake_set_canvas_context_null(null_flag : Bool) -> Unit =
  #|(b) => { globalThis.__webFake.canvasContextNull = b; }

///|
extern "js" fn fake_set_raf_available(flag : Bool) -> Unit =
  #|(b) => {
  #|  globalThis.__webFake.rafAvailable = b;
  #|  globalThis.requestAnimationFrame = b ? globalThis.__rafImpl : undefined;
  #|}

///|
extern "js" fn fake_listener_count(
  canvas : @js.JsValue,
  event : String,
) -> Int32 =
  #|(c, ev) => (c._listeners[ev] || []).length

///|
extern "js" fn fake_listener_passive(
  canvas : @js.JsValue,
  event : String,
) -> Bool =
  #|(c, ev) => c._passive[ev]

///|
extern "js" fn fake_captures(canvas : @js.JsValue) -> String =
  #|(c) => c._captures.join(",")

///|
extern "js" fn fake_prop(canvas : @js.JsValue, key : String) -> Int32 =
  #|(c, k) => c[k]

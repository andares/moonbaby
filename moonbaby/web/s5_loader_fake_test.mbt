// Test-only controllable fake network / ImageBitmap / script / KTX2 decoder
// environment for Node `moon test`. Synchronous thenables let tests drive exact
// completion interleavings (late arrivals, failures before siblings finish,
// engine/scene disposal mid-load) deterministically without timers.

///|
extern "js" fn ld_install() -> Unit =
  #|() => {
  #|  const g = globalThis;
  #|  if (!g.__ldOrigEnv) {
  #|    g.__ldOrigEnv = {
  #|      fetch: g.fetch,
  #|      createImageBitmap: g.createImageBitmap,
  #|      Blob: g.Blob,
  #|      document: g.document,
  #|      KTX2DECODER: g.KTX2DECODER,
  #|    };
  #|  }
  #|  const st = {
  #|    routes: {},
  #|    fetchLog: [],
  #|    bodyReads: [],
  #|    fetchDeferred: false,
  #|    pendingFetch: [],
  #|    bmpDeferred: false,
  #|    bmpPending: [],
  #|    bmpFailIndices: [],
  #|    bmpCallCount: 0,
  #|    bmpDefaultSize: [8, 8],
  #|    bitmaps: [],
  #|    bmpOptsLog: [],
  #|    warnLog: [],
  #|    scripts: [],
  #|    scriptMode: 'manual',
  #|    decodeCalls: [],
  #|    decodeResult: null,
  #|    decodeReject: null,
  #|    decodeThrow: false,
  #|  };
  #|  g.__ldFake = st;
  #| 
  #|  const makeThenable = (run) => ({
  #|    then(onF, onR) {
  #|      // Do not convert an exception thrown by a fulfillment callback into
  #|      // that same call's rejection: native Promise.then rejects the derived
  #|      // promise instead. Propagating here keeps such test failures visible.
  #|      run(onF, onR || (() => {}));
  #|      return { then() {} };
  #|    },
  #|  });
  #|  st.makeThenable = makeThenable;
  #| 
  #|  const findRoute = (url) => st.routes[url] || { status: 404, body: [], ct: 'text/plain', netErr: null };
  #|  const makeResp = (url) => {
  #|    const route = findRoute(url);
  #|    return {
  #|      ok: route.status >= 200 && route.status < 300,
  #|      status: route.status,
  #|      headers: {
  #|        get(k) { return (k && String(k).toLowerCase() === 'content-type') ? (route.ct || '') : null; },
  #|      },
  #|      arrayBuffer() {
  #|        st.bodyReads.push('arrayBuffer:' + url);
  #|        return makeThenable((onF, onR) => {
  #|          if (route.bodyErr) { onR(new Error(route.bodyErr)); return; }
  #|          const arr = Uint8Array.from(route.body || []);
  #|          onF(arr.buffer.slice(arr.byteOffset, arr.byteOffset + arr.byteLength));
  #|        });
  #|      },
  #|      blob() {
  #|        st.bodyReads.push('blob:' + url);
  #|        return makeThenable((onF, onR) => {
  #|          if (route.bodyErr) { onR(new Error(route.bodyErr)); return; }
  #|          onF({ __route: route, size: (route.body || []).length, type: route.ct || '' });
  #|        });
  #|      },
  #|    };
  #|  };
  #| 
  #|  g.fetch = (url) => makeThenable((onF, onR) => {
  #|    st.fetchLog.push(String(url));
  #|    const complete = (okFn, errFn) => {
  #|      const route = findRoute(String(url));
  #|      if (route.netErr) { errFn(new Error(route.netErr)); return; }
  #|      okFn(makeResp(String(url)));
  #|    };
  #|    if (st.fetchDeferred) {
  #|      st.pendingFetch.push({ url: String(url), run: complete, onF, onR });
  #|    } else {
  #|      complete(onF, onR);
  #|    }
  #|  });
  #| 
  #|  g.Blob = function(parts, opts) {
  #|    const p = (parts && parts[0]) || [];
  #|    return { size: p.length !== undefined ? p.length : 0, type: (opts && opts.type) || '' };
  #|  };
  #| 
  #|  g.createImageBitmap = (blob, opts) => makeThenable((onF, onR) => {
  #|    const callIdx = st.bmpCallCount++;
  #|    st.bmpOptsLog.push({ pm: opts && opts.premultiplyAlpha, cs: opts && opts.colorSpaceConversion });
  #|    let w = st.bmpDefaultSize[0];
  #|    let h = st.bmpDefaultSize[1];
  #|    if (blob && blob.__route) {
  #|      if (blob.__route.bmpW !== undefined) w = blob.__route.bmpW;
  #|      if (blob.__route.bmpH !== undefined) h = blob.__route.bmpH;
  #|    }
  #|    const bmp = {
  #|      id: st.bitmaps.length,
  #|      width: w,
  #|      height: h,
  #|      closed: false,
  #|      closeCount: 0,
  #|      close() { this.closed = true; this.closeCount += 1; },
  #|    };
  #|    st.bitmaps.push(bmp);
  #|    const deliver = (okFn, errFn, fail) => {
  #|      if (fail) errFn(new Error('bitmap decode failed #' + callIdx));
  #|      else okFn(bmp);
  #|    };
  #|    if (st.bmpDeferred) {
  #|      st.bmpPending.push({ deliver, onF, onR });
  #|    } else {
  #|      deliver(onF, onR, st.bmpFailIndices.indexOf(callIdx) >= 0);
  #|    }
  #|  });
  #| 
  #|  const origConsoleWarn = console.warn;
  #|  st.origConsoleWarn = origConsoleWarn;
  #|  console.warn = (...args) => { st.warnLog.push(args.map((a) => String(a && a.message ? a.message : a)).join(' ')); };
  #| 
  #|  g.document = {
  #|    createElement(tag) { return { tagName: tag, attributes: {}, setAttribute(k, v) { this[k] = v; } }; },
  #|    head: {
  #|      appendChild(s) {
  #|        st.scripts.push(s);
  #|        if (st.scriptMode === 'error') {
  #|          if (s.onerror) s.onerror();
  #|        } else if (st.scriptMode === 'immediate-load') {
  #|          if (s.onload) s.onload();
  #|        }
  #|        return s;
  #|      },
  #|    },
  #|  };
  #|  g.KTX2DECODER = undefined;
  #|}

///|
extern "js" fn ld_restore() -> Unit =
  #|() => {
  #|  const g = globalThis;
  #|  const orig = g.__ldOrigEnv;
  #|  if (!orig) return;
  #|  if (g.__ldFake && g.__ldFake.origConsoleWarn) console.warn = g.__ldFake.origConsoleWarn;
  #|  g.fetch = orig.fetch;
  #|  g.createImageBitmap = orig.createImageBitmap;
  #|  g.Blob = orig.Blob;
  #|  if (orig.document !== undefined) g.document = orig.document;
  #|  if (orig.KTX2DECODER === undefined) delete g.KTX2DECODER; else g.KTX2DECODER = orig.KTX2DECODER;
  #|}

///|
extern "js" fn ld_clear_routes() -> Unit =
  #|() => { globalThis.__ldFake.routes = {}; }

///|
extern "js" fn ld_set_route(
  url : String,
  status : Int32,
  body : Bytes,
  ct : String,
  net_err : String,
  bmp_w : Int32,
  bmp_h : Int32,
) -> Unit =
  #|(url, status, body, ct, netErr, bmpW, bmpH) => {
  #|  globalThis.__ldFake.routes[url] = {
  #|    status, body: Array.from(body), ct, netErr: netErr || null,
  #|    bmpW: bmpW >= 0 ? bmpW : undefined,
  #|    bmpH: bmpH >= 0 ? bmpH : undefined,
  #|  };
  #|}

///|
extern "js" fn ld_set_body_error(url : String, msg : String) -> Unit =
  #|(url, msg) => {
  #|  const r = globalThis.__ldFake.routes[url] || (globalThis.__ldFake.routes[url] = { status: 200, body: [], ct: '' });
  #|  r.bodyErr = msg;
  #|}

///|
extern "js" fn ld_set_fetch_deferred(v : Bool) -> Unit =
  #|(v) => { globalThis.__ldFake.fetchDeferred = v; }

///|
extern "js" fn ld_pending_fetch_count() -> Int32 =
  #|() => globalThis.__ldFake.pendingFetch.length

///|
extern "js" fn ld_pending_fetch_url(i : Int32) -> String =
  #|(i) => (globalThis.__ldFake.pendingFetch[i] || { url: '' }).url

///|
extern "js" fn ld_flush_fetch_index(i : Int32) -> Unit =
  #|(i) => {
  #|  const st = globalThis.__ldFake;
  #|  const e = st.pendingFetch.splice(i, 1)[0];
  #|  if (e) e.run(e.onF, e.onR);
  #|}

///|
extern "js" fn ld_flush_all_fetch() -> Unit =
  #|() => {
  #|  const st = globalThis.__ldFake;
  #|  while (st.pendingFetch.length) {
  #|    const e = st.pendingFetch.shift();
  #|    e.run(e.onF, e.onR);
  #|  }
  #|}

///|
extern "js" fn ld_set_bmp_deferred(v : Bool) -> Unit =
  #|(v) => { globalThis.__ldFake.bmpDeferred = v; }

///|
extern "js" fn ld_set_bmp_size(w : Int32, h : Int32) -> Unit =
  #|(w, h) => { globalThis.__ldFake.bmpDefaultSize = [w, h]; }

///|
extern "js" fn ld_fail_bitmap_call(index : Int32) -> Unit =
  #|(i) => { globalThis.__ldFake.bmpFailIndices.push(i); }

///|
extern "js" fn ld_pending_bitmap_count() -> Int32 =
  #|() => globalThis.__ldFake.bmpPending.length

///|
extern "js" fn ld_resolve_bitmap(i : Int32) -> Unit =
  #|(i) => {
  #|  const st = globalThis.__ldFake;
  #|  const e = st.bmpPending.splice(i, 1)[0];
  #|  if (e) e.deliver(e.onF, e.onR, false);
  #|}

///|
extern "js" fn ld_reject_bitmap(i : Int32) -> Unit =
  #|(i) => {
  #|  const st = globalThis.__ldFake;
  #|  const e = st.bmpPending.splice(i, 1)[0];
  #|  if (e) e.deliver(e.onF, e.onR, true);
  #|}

///|
extern "js" fn ld_bitmap_count() -> Int32 =
  #|() => globalThis.__ldFake.bitmaps.length

///|
extern "js" fn ld_bitmap_close_count(i : Int32) -> Int32 =
  #|(i) => (globalThis.__ldFake.bitmaps[i] || { closeCount: -1 }).closeCount

///|
extern "js" fn ld_max_bitmap_close_count() -> Int32 =
  #|() => globalThis.__ldFake.bitmaps.reduce((m, b) => Math.max(m, b.closeCount), 0)

///|
extern "js" fn ld_fetch_count() -> Int32 =
  #|() => globalThis.__ldFake.fetchLog.length

///|
extern "js" fn ld_fetch_url(i : Int32) -> String =
  #|(i) => globalThis.__ldFake.fetchLog[i] || ''

///|
extern "js" fn ld_body_read_count(kind_url : String) -> Int32 =
  #|(k) => globalThis.__ldFake.bodyReads.filter((x) => x === k).length

///|
extern "js" fn ld_warn_count() -> Int32 =
  #|() => globalThis.__ldFake.warnLog.length

///|
extern "js" fn ld_bmp_pm(i : Int32) -> String =
  #|(i) => (globalThis.__ldFake.bmpOptsLog[i] || {}).pm || ''

///|
extern "js" fn ld_bmp_cs(i : Int32) -> String =
  #|(i) => (globalThis.__ldFake.bmpOptsLog[i] || {}).cs || ''

///|
extern "js" fn ld_set_script_mode(mode : String) -> Unit =
  #|(m) => { globalThis.__ldFake.scriptMode = m; }

///|
extern "js" fn ld_script_count() -> Int32 =
  #|() => globalThis.__ldFake.scripts.length

///|
extern "js" fn ld_script_src(i : Int32) -> String =
  #|(i) => (globalThis.__ldFake.scripts[i] || {}).src || ''

///|
extern "js" fn ld_script_fire(i : Int32, load : Bool) -> Unit =
  #|(i, load) => {
  #|  const s = globalThis.__ldFake.scripts[i];
  #|  if (!s) return;
  #|  if (load && s.onload) s.onload();
  #|  if (!load && s.onerror) s.onerror();
  #|}

///|
extern "js" fn ld_install_fake_ktx2mod(throw_ctor : Bool) -> Unit =
  #|(throwCtor) => {
  #|  const st = globalThis.__ldFake;
  #|  const g = globalThis;
  #|  const mod = {
  #|    MSCTranscoder: {
  #|      UseFromWorkerThread: true,
  #|      WasmModuleURL: 'https://cdn.example/msc.wasm',
  #|      JSModuleURL: 'https://cdn.example/msc.js',
  #|    },
  #|    Transcoder: { WasmBaseUrl: '' },
  #|    WASMMemoryManager: {
  #|      LoadBinariesFromCurrentThread: false,
  #|      LoadWASM(path) { return Promise.resolve(path); },
  #|    },
  #|  };
  #|  mod.KTX2Decoder = function() {
  #|    if (throwCtor) throw new Error('ctor boom');
  #|    this.decode = (bytes, caps, opts) => ({
  #|      then(onOk, onErr) {
  #|        st.decodeCalls.push({
  #|          byteLen: bytes.length,
  #|          caps: JSON.parse(JSON.stringify(caps)),
  #|          hasOpts: opts !== undefined,
  #|          forceRGBA: !!(opts && opts.forceRGBA),
  #|        });
  #|        if (st.decodeThrow) { throw new Error('decode sync boom'); }
  #|        if (st.decodeReject !== null) { onErr(new Error(st.decodeReject)); return { then() {} }; }
  #|        onOk(st.decodeResult);
  #|        return { then() {} };
  #|      },
  #|    });
  #|  };
  #|  g.KTX2DECODER = mod;
  #|}

///|
extern "js" fn ld_ktx2_mod_prop(obj_name : String, prop : String) -> String =
  #|(o, p) => String(globalThis.KTX2DECODER[o][p])

///|
extern "js" fn ld_ktx2_load_wasm_retry_flag() -> Bool =
  #|() => !!(globalThis.KTX2DECODER && globalThis.KTX2DECODER.WASMMemoryManager.LoadWASM && globalThis.KTX2DECODER.WASMMemoryManager.LoadWASM._ktx2Retry)

///|
extern "js" fn ld_decode_call_caps(i : Int32, key : String) -> Bool =
  #|(i, k) => globalThis.__ldFake.decodeCalls[i].caps[k]

///|
extern "js" fn ld_decode_call_force_rgba(i : Int32) -> Bool =
  #|(i) => globalThis.__ldFake.decodeCalls[i].forceRGBA

///|
extern "js" fn ld_set_decode_result(
  width : Int32,
  height : Int32,
  transcoded_format : Int32,
  transcoder : String,
  errors : String,
  errors_null : Bool,
  mips_null : Bool,
  mip_count : Int32,
  null_data_mip : Int32,
  bytes_per_mip : Int32,
  bmp_w : Int32,
) -> Unit =
  #|(w, h, tf, tn, errs, errsNull, mipsNull, mipCount, nullMip, bppBytes, bmpW) => {
  #|  const mips = [];
  #|  for (let i = 0; i < mipCount; i++) {
  #|    const mw = Math.max(1, Math.floor(w / (1 << i)));
  #|    const mh = Math.max(1, Math.floor(h / (1 << i)));
  #|    const blockBytes = (tf === 0x83f0 || tf === 0x83f1 || tf === 0x8dbb || tf === 0x8dbc || tf === 0x9270 || tf === 0x9271 || (tf >= 0x9274 && tf <= 0x9277)) ? 8 : 16;
  #|    const autoN = (tf === 32856) ? mw*mh*4 : ((tf === 33321) ? mw*mh : ((tf === 33323) ? mw*mh*2 : Math.ceil(mw/4)*Math.ceil(mh/4)*blockBytes));
  #|    const n = bppBytes >= 0 ? bppBytes : autoN;
  #|    mips.push({
  #|      width: i === 0 && bmpW > 0 ? bmpW : mw,
  #|      height: mh,
  #|      data: (nullMip === i) ? null : new Uint8Array(n).fill(0x3c),
  #|    });
  #|  }
  #|  globalThis.__ldFake.decodeResult = {
  #|    width: w, height: h, transcodedFormat: tf,
  #|    isInGammaSpace: false, hasAlpha: true, transcoderName: tn,
  #|    errors: errsNull ? null : errs,
  #|    mipmaps: mipsNull ? null : mips,
  #|  };
  #|}

///|
extern "js" fn ld_set_decode_mip_bytes(index : Int32, length : Int32) -> Unit =
  #|(i, n) => {
  #|  const d = globalThis.__ldFake.decodeResult;
  #|  if (d && d.mipmaps && d.mipmaps[i]) d.mipmaps[i].data = new Uint8Array(n).fill(0x3c);
  #|}

///|
extern "js" fn ld_set_decode_reject(msg : String) -> Unit =
  #|(m) => { globalThis.__ldFake.decodeReject = m || null; }

///|
extern "js" fn ld_set_decode_throw(v : Bool) -> Unit =
  #|(v) => { globalThis.__ldFake.decodeThrow = v; }

///|
extern "js" fn ld_make_empty_mip_env() -> Bytes =
  #|() => {
  #|  const zero = [0, 0, 0];
  #|  const irr = {};
  #|  for (const k of ['x','y','z','xx','yy','zz','yz','zx','xy']) irr[k] = zero;
  #|  const manifest = { width: 8, imageType: 'image/png', irradiance: irr, specular: { mipmaps: [] } };
  #|  const json = new TextEncoder().encode(JSON.stringify(manifest));
  #|  const out = new Uint8Array(8 + json.length + 1);
  #|  out.set([0x86, 0x16, 0x87, 0x96, 0xf6, 0xd6, 0x96, 0x36], 0);
  #|  out.set(json, 8);
  #|  out[8 + json.length] = 0;
  #|  return out;
  #|}

///|
extern "js" fn ld_reject_fetch_index(i : Int32, msg : String) -> Unit =
  #|(i, msg) => {
  #|  const st = globalThis.__ldFake;
  #|  const e = st.pendingFetch.splice(i, 1)[0];
  #|  if (e) e.onR(new Error(msg || 'fetch failed'));
  #|}

///|
extern "js" fn ld_decode_call_count() -> Int32 =
  #|() => globalThis.__ldFake.decodeCalls.length

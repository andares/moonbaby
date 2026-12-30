// Thin JS fetch / Blob / ImageBitmap bridges for URL texture and environment
// loaders in `moonbaby/web`. All branching, caching, join-owned release and
// error-code mapping live in MoonBit (`loader_dom.mbt`, `environment_dom.mbt`,
// `texture_dom.mbt`). Every async JS chain attaches both fulfilment and
// rejection handlers so no derived Promise is left unhandled.

///|
/// Fetches `url`. With `check_ok = true`, non-2xx responses report through
/// `on_resp(false, status, emptyBytes, contentType)` WITHOUT reading the body
/// (upstream `loadHdrEnvironment` / `loadCubeTexture` / `loadKtx2Texture2D`).
/// With `check_ok = false`, the body is read regardless of `r.ok` (upstream
/// `loadEnvironment` and `loadTexture2D`). Network/read errors go to `on_err`.
extern "js" fn js_fetch_bytes_cb(
  url : String,
  check_ok : Bool,
  on_resp~ : (Bool, Int32, Bytes, String) -> Unit,
  on_err~ : (String) -> Unit,
) -> Unit =
  #|(url, checkOk, onResp, onErr) => {
  #|  const msgOf = (e) => String(e && e.message !== undefined ? e.message : e);
  #|  fetch(url).then((r) => {
  #|    const ct = (r.headers && typeof r.headers.get === 'function') ? (r.headers.get('content-type') || '') : '';
  #|    if (checkOk && !r.ok) {
  #|      onResp(false, r.status, new Uint8Array(0), ct);
  #|      return;
  #|    }
  #|    r.arrayBuffer().then(
  #|      (ab) => onResp(!!r.ok, r.status, new Uint8Array(ab), ct),
  #|      (e) => onErr(msgOf(e)),
  #|    );
  #|  }, (e) => onErr(msgOf(e)));
  #|}

///|
/// Fetches and decodes an image as an `ImageBitmap` with raw RGBD-friendly
/// colorSpaceConversion (`none`). `premultiply_mode` is `"none"` or
/// `"premultiply"`. When `check_ok` is false, HTTP errors are NOT intercepted
/// so `createImageBitmap` reports decode failure (upstream `loadTexture2D`).
extern "js" fn js_fetch_bitmap_cb(
  url : String,
  premultiply_mode : String,
  check_ok : Bool,
  on_ok~ : (Int32, @js.JsValue) -> Unit,
  on_http~ : (Int32, String) -> Unit,
  on_err~ : (String, Int32, String) -> Unit,
) -> Unit =
  #|(url, pm, checkOk, onOk, onHttp, onErr) => {
  #|  const msgOf = (e) => String(e && e.message !== undefined ? e.message : e);
  #|  fetch(url).then((r) => {
  #|    const ct = (r.headers && typeof r.headers.get === 'function') ? (r.headers.get('content-type') || '') : '';
  #|    if (checkOk && !r.ok) {
  #|      onHttp(r.status, ct);
  #|      return;
  #|    }
  #|    r.blob().then((b) => {
  #|      createImageBitmap(b, { premultiplyAlpha: pm, colorSpaceConversion: 'none' }).then(
  #|        (bmp) => onOk(r.status, bmp),
  #|        (e) => onErr(msgOf(e), r.status, ct),
  #|      );
  #|    }, (e) => onErr(msgOf(e), r.status, ct));
  #|  }, (e) => onErr(msgOf(e), 0, ''));
  #|}

///|
/// Decodes an encoded image byte slice (e.g. a `.env` face blob or the bundled
/// BRDF PNG bytes) into an `ImageBitmap` with raw RGBD decode options.
extern "js" fn js_bytes_bitmap_cb(
  bytes : Bytes,
  mime : String,
  on_ok~ : (@js.JsValue) -> Unit,
  on_err~ : (String) -> Unit,
) -> Unit =
  #|(bytes, mime, onOk, onErr) => {
  #|  const blob = new Blob([bytes], { type: mime });
  #|  createImageBitmap(blob, { premultiplyAlpha: 'none', colorSpaceConversion: 'none' }).then(
  #|    (bmp) => onOk(bmp),
  #|    (e) => onErr(String(e && e.message !== undefined ? e.message : e)),
  #|  );
  #|}

///|
/// Decodes a base64 string (bundled BRDF LUT PNG asset) to `Bytes`.
extern "js" fn js_base64_to_bytes(b64 : String) -> Bytes = "(s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0))"

///|
/// Views a JS `Uint8Array` / typed-array view as MoonBit `Bytes`, respecting
/// `byteOffset` and `byteLength`.
extern "js" fn js_bytes_view(v : @js.JsValue) -> Bytes = "(v) => (v instanceof Uint8Array) ? v : new Uint8Array(v.buffer, v.byteOffset || 0, v.byteLength)"

///|
/// Closes an `ImageBitmap` if it exposes `close`.
extern "js" fn js_close_bitmap(b : @js.JsValue) -> Unit = "(b) => { if (b && typeof b.close === 'function') b.close(); }"

///|
/// Reads an integer property from a JS object (`0` when nullish).
extern "js" fn js_prop_int(v : @js.JsValue, key : String) -> Int32 = "(v, k) => (v && v[k] !== undefined && v[k] !== null) ? (Number(v[k]) | 0) : 0"

///|
/// Reads a string property from a JS object (`""` when nullish).
extern "js" fn js_prop_string(v : @js.JsValue, key : String) -> String = "(v, k) => (v && v[k] !== undefined && v[k] !== null) ? String(v[k]) : ''"

///|
/// Emits a `console.warn` line (upstream `loadKtxTexture2D` warns on suffix failures).
extern "js" fn js_console_warn(msg : String) -> Unit = "(m) => { if (typeof console !== 'undefined' && typeof console.warn === 'function') console.warn(m); }"

///|
/// Lower-case suffix check (upstream `.toLowerCase().endsWith(...)`).
extern "js" fn js_lower_ends_with(s : String, suffix : String) -> Bool = "(s, suf) => String(s).toLowerCase().endsWith(suf)"

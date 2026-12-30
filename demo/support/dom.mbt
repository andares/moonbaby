// DOM and probe plumbing shared by demo pages (js-only). Demo code stays on
// the moonbaby API; page wiring lives here.

///|
extern "js" fn js_set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
extern "js" fn js_log_error(text : String) -> Unit = "(t) => console.error(t)"

///|
extern "js" fn js_fail_status(
  id : String,
  prefix : String,
  reason : String,
) -> Unit =
  #|(id, prefix, reason) => {
  #|  const el = document.getElementById(id);
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith(prefix)) return;
  #|  el.textContent = prefix + ' ' + reason;
  #|}

///|
extern "js" fn js_query_param(key : String) -> String = "(k) => new URLSearchParams(globalThis.location.search).get(k) || ''"

///|
extern "js" fn js_show_controls(mode : String) -> Unit =
  #|(mode) => {
  #|  for (const r of document.querySelectorAll('.ctl')) {
  #|    const list = (r.getAttribute('data-modes') || '').split(/\s+/);
  #|    r.style.display = list.indexOf(mode) >= 0 ? 'contents' : 'none';
  #|  }
  #|}

///|
extern "js" fn js_bind_slider(id : String, cb : (Double) -> Unit) -> Unit =
  #|(id, cb) => {
  #|  const el = document.getElementById(id);
  #|  if (el) el.addEventListener('input', () => cb(Number(el.value)));
  #|}

///|
extern "js" fn js_bind_click(id : String, cb : () -> Unit) -> Unit =
  #|(id, cb) => {
  #|  const el = document.getElementById(id);
  #|  if (el) el.addEventListener('click', () => cb());
  #|}

///|
extern "js" fn js_on_interaction(cb : () -> Unit) -> Unit =
  #|(cb) => {
  #|  const mark = () => cb();
  #|  globalThis.addEventListener('pointerdown', mark, { passive: true });
  #|  globalThis.addEventListener('pointermove', (e) => { if (e.buttons !== 0 || e.pointerType === 'touch') cb(); }, { passive: true });
  #|  globalThis.addEventListener('pointerup', mark, { passive: true });
  #|  globalThis.addEventListener('pointercancel', mark, { passive: true });
  #|  globalThis.addEventListener('wheel', mark, { passive: true });
  #|  globalThis.addEventListener('input', mark, { passive: true });
  #|  globalThis.addEventListener('change', mark, { passive: true });
  #|  globalThis.addEventListener('click', mark, { passive: true });
  #|  globalThis.addEventListener('keydown', mark, { passive: true });
  #|  globalThis.addEventListener('resize', mark, { passive: true });
  #|}

///|
/// Writes `text` into `#<id>` (no-op when the element is absent).
pub fn set_text(id : String, text : String) -> Unit {
  js_set_text(id, text)
}

///|
/// Logs a demo error to the browser console.
pub fn log_error(text : String) -> Unit {
  js_log_error(text)
}

///|
/// Value of `?<key>=` in the page URL (`""` when absent).
pub fn query_param(key : String) -> String {
  js_query_param(key)
}

///|
/// Shows the `.ctl` control rows tagged for `mode` and hides the rest.
pub fn show_controls_for(mode : String) -> Unit {
  js_show_controls(mode)
}

///|
/// Binds a range slider's `input` event to `cb`.
pub fn bind_slider(id : String, cb : (Double) -> Unit) -> Unit {
  js_bind_slider(id, cb)
}

///|
/// Binds a button's `click` event to `cb`.
pub fn bind_click(id : String, cb : () -> Unit) -> Unit {
  js_bind_click(id, cb)
}

///|
fn fail_status(id : String, prefix : String, reason : String) -> Unit {
  js_fail_status(id, prefix, reason)
}

///|
fn on_interaction(cb : () -> Unit) -> Unit {
  js_on_interaction(cb)
}

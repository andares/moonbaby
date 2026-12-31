
- glTF animation sampler/channel strict pre-publish validation (arity, CUBICSPLINE layout, monotonic finite input, finite output, SCALAR morph weights) rejects malformed assets with `GltfError` and rolls back GPU resources (`DIV-188`); later-primitive morph discovery is `DIV-186`, closed `TargetedAnimation.target` / `createAnimationGroups` target mapping `DIV-187`/`DIV-190`.

## facade export conventions (S9)

- `moonbaby/facade` is the only library package that carries `#export_name`; only `mount` is exported (`#export_name` cannot be used on generics / optional-argument functions / methods — use fixed positional parameters). DCE keeps just mount-reachable code: `dist/moonbaby.js` has a single `export { ... as mount }` statement and no imports.
- Async boundary: `mount(canvas, options)` and `app.capture()` return JS Promises built with `Promise.withResolvers` (fallback `new Promise`); the MoonBit side stays callback-based (`on_done~` / `on_error~`), with no `core/async` dependency.
- App methods are attached to a plain JS object (`FacadeApp::to_js`) as thin closures calling MoonBit methods. Failures reject with `{ code, message }`: `code` is the upstream LiteError code (`-1` for GPU errors and facade option-validation errors), `message` comes from `decode_error` / the option validator; partially built resources are released in reverse order before rejecting.
- Platform capabilities are injected through `@facade.FacadePlatform`: `WebPlatform` delegates to `@web`, tests inject a stub platform plus `@gpu/mock`. `@web` and the pure packages are unchanged by the facade.
- Hand-written declarations live in `moonbaby/facade/npm/` (`moonbaby.d.ts`, `element.d.ts`) instead of the generated `moonbit.d.ts` (which types `#external` values as `any`); `tools/check_npm_types.sh` runs the pinned TypeScript compiler over `types_test.ts` including `@ts-expect-error` negative cases.
- `<moonbaby-scene>` is an external JS shell (`npm/element.js` + `npm/element.d.ts`), not MoonBit `extern "js"`: Shadow DOM canvas + ResizeObserver, attribute changes remount (dispose + mount) behind a generation token, and `ready` / `error` events carry the app / error.

# Toolkit registry (`andares/moonkit`)

> Manual list of the `moonkit` packages plus the libraries evaluated for reuse. Keep the table in sync with `moonkit/*`: every `moonkit/<pkg>/pkg.generated.mbti` must appear below (checked by `tools/ci.sh`).

| Package | What | Source (self / core / moonbitlang/x / moonbitstack) | Used by | Coverage |
| --- | --- | --- | --- | --- |
| `andares/moonkit/js` | JS value / Promise / typed-array bridge over `extern "js"`: `JsValue` (object, get/set, from/as conversions, `Bytes` ↔ `ArrayBuffer`, fixed arrays), `JsPromise` (`then`, `on_error`) | self | `andares/moonbaby/gpu/js`, `andares/moonbaby/web`, `demo/00-smoke` | 100% (branch) |

## Evaluated, not adopted

| Library | Verdict | Why |
| --- | --- | --- |
| es-toolkit (TS) | not adoptable | MoonBit cannot import npm ESM (MoonBit compiles name bindings to globals, not imports); a JS dependency would break the pure-MoonBit and cross-backend goals (`docs/plan-v2.md` §7). API design may inspire own utilities. |
| lodash (JS) | not adoptable | same; the only MoonBit lodash-style package, `chensuiyi/fndash`, is a personal small library and not dependency-grade. |
| `moonbitlang/core` (76 packages) | preferred first | stdlib: json, encoding/*, bytes, deque, priority_queue, hashmap, sorted_map, bigint, math, random, quickcheck, bench... |
| `moonbitlang/x` 0.5.10 | preferred first | codec, crypto, decimal, encoding, fs, json5, jwt, num, path, rational, stack, sys, time, unicode, uuid, bcrypt |
| `moonbitlang/async` | as needed | io/fs/http/process/socket/websocket/tls — not needed by the renderer core |
| `moonbitstack/*` | as needed | moonbase encodings, moondate, mooncrypt, moonnet, moonmedia, ... — protocol/encoding/security, little overlap with renderer utilities |
| `Milky2018/toolkit`, `TheWaWaR/clap`, `Yoorkin/ArgParser`, `mizchi/semver`, `moonbit-community/yaml`, `hustcer/fzip` | as needed | small / CLI / parsing helpers |

Rule: search the libraries above first; only add a `moonkit` package when nothing fits (`docs/plan-v2.md` §7.2). `moonkit` never depends on `moonbaby`.

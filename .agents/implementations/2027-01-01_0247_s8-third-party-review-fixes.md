# 2027-01-01T02:47+08:00 — S8 third-party review: animation, deformation and lifecycle correctness fixes

Third-party S8 review against specs/开始规划第8阶段.md, independently cross-checked with two reviewer agents and pinned Babylon Lite 1.48.0 source.

Confirmed and fixed in this round:
- Property play-range clock no longer resets to full-clip duration; weighted property mixer implements zero-weight, direct/uncontested and contested paths, explicit stride/mix-strategy errors, afterWrite dedup, and does not freeze glTF groups.
- Matrix glTF nodes decompose authored matrices into rest TRS and unlock live writeback; weighted matrix nodes compose TRS. Controllers filter skeletons per clip instead of resetting every rig.
- Weighted node writeback uses per-channel T/R/S masks instead of resetting absent or masked channels; near-linear quaternion slerp normalizes; sampler zero-dt fallbacks restored.
- glTF animation sampler input/output arity, length, interpolation layout, monotonicity and finite values are validated as GltfError before groups are published; parsed samplers are Float32-canonicalized.
- Frame interpolation handles reentrant cancel exactly once and compacts retired drivers after scene callback iteration.
- Standard skeleton binding/variant behavior follows the effective opt-in, including late changes; live skeleton × thin is rejected at adopt/set/add mutation entry points in both orders.
- PickRange captures SkeletonData/MorphTargetData identities plus arrays, so resource replacement during readback cannot mix poses. Morph and skeleton CPU mirrors use the same Float32 values as GPU uploads.
- Morph/skeleton versions invalidate deformation shadows only on actual changes; direct morph setters participate in dirty tracking and unchanged paused poses no longer force redraws.
- TargetedAnimation.target now exposes the approved closed AnimationTarget.Node/Property mapping; later-primitive morph discovery is registered as DIV-186; the closed TargetedAnimation.target mapping is registered as DIV-187 with parity evidence.
- demo07 now uses only clip 0 autoplay by default and implements real crossfade/mask/additive, camera/light/property fade, real interpolation completion, morph×thin, actual ignore, deformed CPU helper and disposed-picker callbacks. Added deterministic seek/freeze and a separate control field to avoid HUD races. tools/check_demo.sh now exercises these interactions via CDP.

Validation: full tools/ci.sh passes — JS 487 tests, wasm-gc 415 tests, pure-layer check, 100% branch coverage in every library package, deterministic generated artifacts, parity/WebGPU gates, headless Chrome smoke and all demo01–07 modes including new animation interaction assertions. No #coverage.skip was added.

Remaining explicit gaps: the spec's full upstream-generated mixer/bone/morph/deformation WGSL/descriptor golden corpus and independent normalized/interleaved skin fixture families are still incomplete; current animation goldens cover easing and 7 sampler cases. Per-frame scratch/matrix allocations remain a performance concern. These are reported in the review rather than hidden by the green CI gate.

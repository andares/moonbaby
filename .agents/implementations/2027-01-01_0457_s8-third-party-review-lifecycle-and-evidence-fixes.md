# 2027-01-01T04:57+08:00 — S8 third-party review: weighted-skeleton lifecycle, scratch reuse and golden evidence fixes

Third-party review follow-up for commit 0373efc (S8 upstream-golden closure), scoped strictly to that round. Independently inspected the actual diff, pinned upstream sources and tests; did not touch unrelated pre-existing code.

Confirmed and fixed:
- `gltf_blend_upload_target` no longer marks/upload skeletons when Float32 bone matrices are unchanged. This restores the spec's bounds/version-only-change refit semantics and prevents paused/zero-delta weighted poses from forcing shadow redraws.
- Weighted targets now rebuild a deduplicated active-skeleton union from participating non-stopped clips each tick instead of resetting every skeleton in the animation data. The union is built without aliasing the controller's binding array. Upstream resets unrelated skeletons; this intentional spec-required difference is registered as DIV-191 and the unrelated extra-skeleton golden is explicitly excluded from the asserted weighted-upload set.
- Disposed skeletons still compute/update `bone_matrices`; only the existing `upload_bone_texture` guard suppresses GPU writes, as required by D11 and the disposed-controller contract.
- Property and glTF mixer scratch are released on group disposal, preventing removed groups, nodes, skeletons and custom owner closures from being retained by long-lived managers.
- Bone and morph upload bytes are now allocated once per runtime (`FixedArray[Byte]` plus a single `Bytes` view) and rewritten in place, instead of allocating new `f32_bytes` on every pose upload. Added mock texture-payload recording and a regression proving the first payload changes to the second pose (live view, not a fresh copy). Weighted IBM data is cached by binding identity across ticks, with an identity regression.
- Removed the now-unused `all_skeletons` field from AnimationController.

Verification-test gaps fixed (the original tests could pass while missing real behavior):
- Shadow bounds goldens now drive actual setters/dirty paths and assert real MoonBit caster/deformation version deltas in addition to upstream bounds values and upstream bounds-only proxy versions, including unchanged-repeat and unused-bone cases; removed the manual version increment that made the test self-confirming.
- Picking CPU golden now takes success flags from upstream values instead of the implementation's own `ok`, and explicitly checks live pose B before validating the captured pose A snapshot. Bind sequences compare full ordered call strings and call counts, and real mock draws cover all five deform projection combinations including deform BGL entry counts.
- glTF morph initial weights now compare every header and weight byte against the actual mock upload. Resource/controller goldens now check exact joint u32/weight f32 vertex bytes, texture-upload float payloads and counts, and morph weight upload offsets, float payloads and counts.

Validation:
- Full `tools/ci.sh` green on the staged candidate tree: JS 510/510, pure layers OK, wasm-gc 436/436, 100% branch coverage in every library package (core 6775/6775, mock 728/728, etc.), deterministic generators and positive/negative tests, parity/WebGPU gates, Chrome smoke and demos 01–07 all modes (including Standard skeleton disabled/late-opt-in). `tools/check_demo.sh 07-animated-gltf` also passes all five modes.
- Regenerated parity and companion docs: 205 ported, 153 partial, 184 divergence rows (new DIV-191). PORTING, skill, AGENTS, both READMEs, specs/PLAN and ARCHITECTURE D22 updated. No `#coverage.skip` added.

Out-of-scope note: `AnimationController::sync_mask` still does not compare mask.names.length(), a pre-existing edge case already present in the parent commit (upstream invalidates cache on length change). It is recorded in the review report as a follow-up suggestion rather than silently changed under this round's hard scope.

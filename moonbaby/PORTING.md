
- glTF animation sampler/channel strict pre-publish validation (arity, CUBICSPLINE layout, monotonic finite input, finite output, SCALAR morph weights) rejects malformed assets with `GltfError` and rolls back GPU resources (`DIV-188`); later-primitive morph discovery is `DIV-186`, closed `TargetedAnimation.target` / `createAnimationGroups` target mapping `DIV-187`/`DIV-190`.

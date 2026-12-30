// Node-side integration tests for the JS backend: a fake `navigator.gpu`
// records every WebGPU call; promises resolve/reject synchronously.

///|
extern "js" fn fake_install() -> Unit =
  #|() => {
  #|  const calls = [];
  #|  globalThis.__mbCalls = calls;
  #|  globalThis.__mbAdapterMode = 'adapter';
  #|  globalThis.__mbDeviceMode = 'device';
  #|  globalThis.__mbMapMode = 'resolve';
  #|  globalThis.__mbFormatMode = 'ok';
  #|  globalThis.__mbMessageMode = 'ok';
  #|  globalThis.__mbWorkDoneMode = 'resolve';
  #|  globalThis.__mbBufferStateMode = 'mapped';
  #|  globalThis.__mbTextureFieldMode = 'ok';
  #|  globalThis.__mbQueryMode = 'ok';
  #|  globalThis.__mbPopMode = 'ok';
  #|  globalThis.__mbPipeAsyncMode = 'ok';
  #|  globalThis.__mbLostMode = 'ok';
  #|  globalThis.__mbCreateMode = 'ok';
  #|  globalThis.__mbCreateErrorName = 'Error';
  #|  globalThis.__mbConfigMode = 'ok';
  #|  globalThis.__mbMappedRangeMode = 'ok';
  #|  globalThis.__mbWgslMode = 'ok';
  #|  globalThis.__mbUncapturedListener = null;
  #|  globalThis.__mbExternalImage = { kind: 'external-image' };
  #|  const resolveWith = (v) => ({ then(cb, err) { cb(v); return { then(_a, err2) { if (err2) err2('chain'); } }; }, catch(_cb) {} });
  #|  const rejectWith = (e) => ({ then(_cb, errCb) { if (errCb) errCb(e); }, catch(cb) { cb(e); } });
  #|  const asyncOutcome = (make) => {
  #|    const m = globalThis.__mbPipeAsyncMode;
  #|    if (m === 'null') return resolveWith(null);
  #|    if (m === 'reject') return rejectWith('async pipeline failed');
  #|    if (m === 'throw') throw new Error('async pipeline sync failed');
  #|    return resolveWith(make());
  #|  };
  #|  const queue = {
  #|    submit(bufs) { calls.push('submit:' + bufs.length); },
  #|    writeBuffer(_b, offset, data, dataOffset, size) {
  #|      calls.push('writeBuffer:' + offset + ':' + data.length + ':' + (dataOffset === undefined ? 'u' : dataOffset) + ':' + (size === undefined ? 'u' : size));
  #|    },
  #|    writeTexture(_d, data, _l, size) { calls.push('writeTexture:' + size.width + 'x' + size.height + ':' + data.length); },
  #|    onSubmittedWorkDone() { calls.push('onSubmittedWorkDone'); if (globalThis.__mbWorkDoneMode === 'reject') return rejectWith('work failed'); return resolveWith(undefined); },
  #|    copyExternalImageToTexture(src, dst, size) {
  #|      calls.push('copyExternalImageToTexture:' + src.source.kind + ':' + (src.origin ? src.origin.x + ',' + src.origin.y : 'no-origin') + ':' + src.flipY + ':' + dst.texture + ':' + (dst.colorSpace || 'none') + ':' + dst.premultipliedAlpha + ':' + size.width + 'x' + size.height);
  #|    },
  #|  };
  #|  const makePass = () => ({
  #|    setPipeline() { calls.push('pass.setPipeline'); },
  #|    setBindGroup(index, group, offsets, start, length) {
  #|      calls.push('pass.setBindGroup:' + index + ':' + (group === null ? 'null' : (group === undefined ? 'u' : 'g')) + ':' + (offsets === undefined ? 'u' : (offsets.constructor === Uint32Array ? 'u32:' : 'array:') + offsets.length) + ':start-' + (start === undefined ? 'u' : start) + ':length-' + (length === undefined ? 'u' : length));
  #|    },
  #|    setVertexBuffer(slot, buf) { calls.push('pass.setVertexBuffer:' + slot + ':' + (buf === null ? 'null' : 'buf')); },
  #|    setIndexBuffer(_b, format) { calls.push('pass.setIndexBuffer:' + format); },
  #|    draw(count, instance) { calls.push('draw:' + count + ':' + (instance === undefined ? 'u' : instance)); },
  #|    drawIndexed(count) { calls.push('drawIndexed:' + count); },
  #|    drawIndirect(_b, offset) { calls.push('pass.drawIndirect:' + offset); },
  #|    drawIndexedIndirect(_b, offset) { calls.push('pass.drawIndexedIndirect:' + offset); },
  #|    setViewport() { calls.push('setViewport'); },
  #|    setScissorRect() { calls.push('setScissorRect'); },
  #|    setBlendConstant(c) { calls.push('pass.setBlendConstant:' + c.r + ',' + c.g + ',' + c.b + ',' + c.a); },
  #|    setStencilReference(r) { calls.push('pass.setStencilReference:' + r); },
  #|    beginOcclusionQuery(i) { calls.push('pass.beginOcclusionQuery:' + i); },
  #|    endOcclusionQuery() { calls.push('pass.endOcclusionQuery'); },
  #|    executeBundles(bundles) { calls.push('pass.executeBundles:' + bundles.length); },
  #|    setImmediates(start, data, offset, size) { calls.push('pass.setImmediates:' + start + ':' + data.length + ':offset-' + (offset === undefined ? 'u' : offset) + ':size-' + (size === undefined ? 'u' : size)); },
  #|    pushDebugGroup(label) { calls.push('pass.pushDebugGroup:' + label); },
  #|    popDebugGroup() { calls.push('pass.popDebugGroup'); },
  #|    insertDebugMarker(marker) { calls.push('pass.insertDebugMarker:' + marker); },
  #|    end() { calls.push('pass.end'); },
  #|  });
  #|  const makeComputePass = () => ({
  #|    setPipeline() { calls.push('compute.setPipeline'); },
  #|    setBindGroup(index, group, offsets, start, length) {
  #|      calls.push('compute.setBindGroup:' + index + ':' + (group === null ? 'null' : 'g') + ':' + (offsets === undefined ? 'u' : (offsets.constructor === Uint32Array ? 'u32:' : 'array:') + offsets.length) + ':start-' + (start === undefined ? 'u' : start) + ':length-' + (length === undefined ? 'u' : length));
  #|    },
  #|    dispatchWorkgroups(x, y) { calls.push('dispatch:' + x + ':' + (y === undefined ? 'u' : y)); },
  #|    dispatchWorkgroupsIndirect(_b, offset) { calls.push('compute.dispatchWorkgroupsIndirect:' + offset); },
  #|    setImmediates(start, data, offset, size) { calls.push('compute.setImmediates:' + start + ':' + data.length + ':offset-' + (offset === undefined ? 'u' : offset) + ':size-' + (size === undefined ? 'u' : size)); },
  #|    pushDebugGroup(label) { calls.push('compute.pushDebugGroup:' + label); },
  #|    popDebugGroup() { calls.push('compute.popDebugGroup'); },
  #|    insertDebugMarker(marker) { calls.push('compute.insertDebugMarker:' + marker); },
  #|    end() { calls.push('compute.end'); },
  #|  });
  #|  const makeBundleEncoder = () => ({
  #|    setPipeline() { calls.push('bundle.setPipeline'); },
  #|    setBindGroup(index, group, offsets, start, length) {
  #|      calls.push('bundle.setBindGroup:' + index + ':' + (group === null ? 'null' : 'g') + ':' + (offsets === undefined ? 'u' : (offsets.constructor === Uint32Array ? 'u32:' : 'array:') + offsets.length) + ':start-' + (start === undefined ? 'u' : start) + ':length-' + (length === undefined ? 'u' : length));
  #|    },
  #|    setImmediates(start, data, offset, size) { calls.push('bundle.setImmediates:' + start + ':' + data.length + ':offset-' + (offset === undefined ? 'u' : offset) + ':size-' + (size === undefined ? 'u' : size)); },
  #|    setIndexBuffer(_b, format) { calls.push('bundle.setIndexBuffer:' + format); },
  #|    setVertexBuffer(slot, buf) { calls.push('bundle.setVertexBuffer:' + slot + ':' + (buf === null ? 'null' : 'buf')); },
  #|    draw(count) { calls.push('bundle.draw:' + count); },
  #|    drawIndexed(count) { calls.push('bundle.drawIndexed:' + count); },
  #|    drawIndirect(_b, offset) { calls.push('bundle.drawIndirect:' + offset); },
  #|    drawIndexedIndirect(_b, offset) { calls.push('bundle.drawIndexedIndirect:' + offset); },
  #|    pushDebugGroup(label) { calls.push('bundle.pushDebugGroup:' + label); },
  #|    popDebugGroup() { calls.push('bundle.popDebugGroup'); },
  #|    insertDebugMarker(marker) { calls.push('bundle.insertDebugMarker:' + marker); },
  #|    finish(desc) { calls.push('bundle.finish:' + (desc ? desc.label : 'u')); return { kind: 'bundle' }; },
  #|  });
  #|  const makeEncoder = () => ({
  #|    beginRenderPass(desc) {
  #|      const load = desc.colorAttachments.length > 0 ? (desc.colorAttachments[0] ? desc.colorAttachments[0].loadOp : 'null-slot') : 'none';
  #|      const nullColors = desc.colorAttachments.filter((a) => a === null).length;
  #|      const ds = desc.depthStencilAttachment;
  #|      const dsTag = ds ? ((ds.depthLoadOp === undefined && ds.depthClearValue === undefined && ds.stencilClearValue === undefined) ? 'omit' : 'present') : 'none';
  #|      const dsRo = ds && ds.depthReadOnly ? '-ro' : '';
  #|      calls.push('beginRenderPass:' + desc.colorAttachments.length + ':' + (ds ? 'depth' : 'nodepth') + ':' + load + ':' + (desc.occlusionQuerySet ? 'oq' : 'nooq') + ':' + (desc.timestampWrites ? 'ts' : 'nots') + ':' + (desc.maxDrawCount === undefined ? 'u' : desc.maxDrawCount) + ':nulls-' + nullColors + ':ds-' + dsTag + dsRo);
  #|      return makePass();
  #|    },
  #|    beginComputePass(desc) { calls.push('beginComputePass:' + (desc ? desc.label + ':' + (desc.timestampWrites ? 'ts' : 'nots') : 'u')); return makeComputePass(); },
  #|    copyBufferToBuffer(...args) { calls.push('copyBufferToBuffer:' + args.length + ':size-' + (args[args.length - 1] === undefined ? 'u' : args[args.length - 1])); },
  #|    copyBufferToTexture() { calls.push('copyBufferToTexture'); },
  #|    copyTextureToBuffer() { calls.push('copyTextureToBuffer'); },
  #|    copyTextureToTexture() { calls.push('copyTextureToTexture'); },
  #|    clearBuffer(_b, offset, size) { calls.push('clearBuffer:' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size)); },
  #|    resolveQuerySet(_q, first, count, _d, off) { calls.push('resolveQuerySet:' + first + ':' + count + ':' + off); },
  #|    pushDebugGroup(label) { calls.push('encoder.pushDebugGroup:' + label); },
  #|    popDebugGroup() { calls.push('encoder.popDebugGroup'); },
  #|    insertDebugMarker(marker) { calls.push('encoder.insertDebugMarker:' + marker); },
  #|    finish(desc) { calls.push('finish:' + (desc ? desc.label : (desc === undefined ? 'u' : 'null'))); return { kind: 'command-buffer' }; },
  #|  });
  #|  const makeBuffer = (desc) => ({
  #|    size: desc.size,
  #|    usage: desc.usage,
  #|    get mapState() { if (globalThis.__mbBufferStateMode === 'throw') throw new Error('mapState boom'); return globalThis.__mbBufferStateMode === 'mapped' ? 'mapped' : globalThis.__mbBufferStateMode; },
  #|    mapAsync(mode, offset, size) {
  #|      calls.push('mapAsync:' + mode + ':' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size));
  #|      if (globalThis.__mbMapMode === 'throw') throw new Error('map sync failed');
  #|      if (globalThis.__mbMapMode === 'reject') return rejectWith('map failed');
  #|      return resolveWith(undefined);
  #|    },
  #|    getMappedRange(offset, size) {
  #|      calls.push('getMappedRange:' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size));
  #|      if ((offset !== undefined && typeof offset !== 'number') || (size !== undefined && typeof size !== 'number')) calls.push('badMappedArgType');
  #|      if (globalThis.__mbMappedRangeMode === 'throw') throw new RangeError('buffer not mapped');
  #|      return new Uint8Array([51, 102, 153, 255]).buffer;
  #|    },
  #|    unmap() { calls.push('unmap'); },
  #|    destroy() { calls.push('buffer.destroy'); },
  #|  });
  #|  const fakeDevice = {
  #|    features: new Set(['timestamp-query']),
  #|    limits: { maxTextureDimension2D: 16384, maxBindGroups: 4, maxStorageBuffersInVertexStage: 8 },
  #|    adapterInfo: { vendor: 'dev-vendor', architecture: 'dev-arch', device: 'dev-device', description: 'dev-desc', isFallbackAdapter: true },
  #|    queue,
  #|    get lost() {
  #|      const m = globalThis.__mbLostMode;
  #|      if (m === 'reject') return rejectWith('lost rejected');
  #|      if (m === 'badreason') return resolveWith({ reason: 'weird', message: 'bad reason' });
  #|      return resolveWith({ reason: 'destroyed', message: 'lost ok' });
  #|    },
  #|    createBuffer(desc) {
  #|      calls.push('createBuffer:' + desc.size + ':' + desc.usage + ':' + desc.mappedAtCreation);
  #|      if (globalThis.__mbCreateMode === 'null') return null;
  #|      if (globalThis.__mbCreateMode === 'throw') { const e = new Error('buffer creation failed'); e.name = globalThis.__mbCreateErrorName; throw e; }
  #|      return makeBuffer(desc);
  #|    },
  #|    createTexture(desc) {
  #|      calls.push('createTexture:' + desc.size.width + 'x' + desc.size.height + ':' + desc.format + ':' + desc.usage);
  #|      const bad = globalThis.__mbTextureFieldMode === 'bad';
  #|      return {
  #|        width: desc.size.width, height: desc.size.height,
  #|        depthOrArrayLayers: desc.size.depthOrArrayLayers,
  #|        mipLevelCount: desc.mipLevelCount, sampleCount: desc.sampleCount,
  #|        dimension: bad ? 'bogus' : desc.dimension,
  #|        format: bad ? 'bogus' : desc.format,
  #|        usage: desc.usage,
  #|        textureBindingViewDimension: bad ? 'bogus' : desc.textureBindingViewDimension,
  #|        createView(desc) { calls.push('createView:' + (desc ? desc.format + ':' + desc.dimension + ':' + desc.baseMipLevel + ':' + (desc.usage === undefined ? 'u' : desc.usage) + ':' + (desc.swizzle === undefined ? 'u' : desc.swizzle) : 'u')); return { kind: 'view' }; },
  #|        destroy() { calls.push('texture.destroy'); },
  #|      };
  #|    },
  #|    createSampler(desc) { calls.push('createSampler:' + (desc ? desc.addressModeU + ':' + desc.maxAnisotropy + ':' + (desc.compare === undefined ? 'u' : desc.compare) : 'u')); return { kind: 'sampler' }; },
  #|    createShaderModule(desc) { calls.push('createShaderModule:' + desc.code.length + ':' + desc.label + ':hints' + desc.compilationHints.length + ':' + (desc.compilationHints.length > 0 && desc.compilationHints[0].layout ? 'layout' : 'nolayout')); return { getCompilationInfo() { calls.push('getCompilationInfo'); const mode = globalThis.__mbMessageMode; if (mode === 'reject') return rejectWith('compile failed'); const messages = mode === 'bad'
  #|      ? [{ message: 'odd', type: 'not-a-kind', lineNum: 2, linePos: 3, offset: 4, length: 5 }]
  #|      : [{ message: 'ok', type: 'warning', lineNum: 1, linePos: 7, offset: 0, length: 3 }]; return resolveWith({ messages }); } }; },
  #|    createBindGroupLayout(desc) {
  #|      const kinds = desc.entries.map((e) => ['buffer', 'sampler', 'texture', 'storageTexture', 'externalTexture'].filter((k) => e[k] !== undefined));
  #|      calls.push('createBindGroupLayout:' + desc.entries.length + ':' + kinds.map((k) => k.join('+')).join(','));
  #|      return { kind: 'bgl' };
  #|    },
  #|    createBindGroup(desc) {
  #|      const resources = desc.entries.map((e) => e.resource && e.resource.buffer !== undefined
  #|        ? 'buffer:size-' + (e.resource.size === undefined ? 'u' : e.resource.size)
  #|        : (e.resource && e.resource.kind) || 'unknown');
  #|      calls.push('createBindGroup:' + desc.entries.length + ':' + resources.join(','));
  #|      return { kind: 'bg' };
  #|    },
  #|    createPipelineLayout(desc) { calls.push('createPipelineLayout:' + desc.bindGroupLayouts.length + ':' + (desc.immediateSize === undefined ? 'u' : desc.immediateSize) + ':nulls-' + desc.bindGroupLayouts.filter((x) => x === null).length); return { kind: 'pl' }; },
  #|    createRenderPipeline(desc) { globalThis.__lastRpDesc = desc; const vEntry = desc.vertex.entryPoint === undefined ? 'u' : desc.vertex.entryPoint; const vbuf = desc.vertex.buffers.map((b) => b === null ? 'null' : 'laid').join(','); calls.push('createRenderPipeline:' + (desc.depthStencil ? 'depth' : 'nodepth') + ':' + (desc.fragment ? desc.fragment.targets.length : 'nofrag') + ':entry-' + vEntry + ':vbuf-' + vbuf); return { getBindGroupLayout(i) { calls.push('rp.getBindGroupLayout:' + i); return { kind: 'layout' }; } }; },
  #|    createComputePipeline(desc) { calls.push('createComputePipeline:' + (desc.compute.entryPoint === undefined ? 'no-entry' : desc.compute.entryPoint) + ':top-' + (desc.entryPoint === undefined ? 'u' : 'bad')); return { getBindGroupLayout(i) { calls.push('cp.getBindGroupLayout:' + i); return { kind: 'layout' }; } }; },
  #|    createRenderPipelineAsync(desc) { calls.push('createRenderPipelineAsync:' + desc.label); return asyncOutcome(() => ({ getBindGroupLayout(i) { calls.push('rpa.getBindGroupLayout:' + i); return { kind: 'layout' }; } })); },
  #|    createComputePipelineAsync(desc) { calls.push('createComputePipelineAsync:' + desc.label); return asyncOutcome(() => ({ getBindGroupLayout(i) { calls.push('cpa.getBindGroupLayout:' + i); return { kind: 'layout' }; } })); },
  #|    createRenderBundleEncoder(desc) { calls.push('createRenderBundleEncoder:' + desc.label + ':' + desc.colorFormats.length + ':nulls-' + desc.colorFormats.filter((f) => f === null).length + ':' + (desc.depthStencilFormat || 'none') + ':' + desc.sampleCount + ':' + desc.depthReadOnly + ':' + desc.stencilReadOnly); return makeBundleEncoder(); },
  #|    importExternalTexture(desc) { calls.push('importExternalTexture:' + desc.label + ':' + desc.source.kind + ':' + (desc.colorSpace || 'none')); return { kind: 'external-texture' }; },
  #|    createCommandEncoder(desc) { calls.push('createCommandEncoder:' + (desc ? desc.label : 'u')); return makeEncoder(); },
  #|    createQuerySet(desc) { calls.push('createQuerySet:' + desc.type + ':' + desc.count); return { type: globalThis.__mbQueryMode === 'bad' ? 'bogus' : desc.type, count: desc.count, destroy() { calls.push('queryset.destroy'); } }; },
  #|    pushErrorScope(filter) { calls.push('pushErrorScope:' + filter); },
  #|    popErrorScope() {
  #|      calls.push('popErrorScope');
  #|      const m = globalThis.__mbPopMode;
  #|      if (m === 'throw') throw new Error('pop sync failed');
  #|      if (m === 'reject') return rejectWith('pop rejected');
  #|      if (m === 'native') return resolveWith({ name: 'GPUValidationError', message: 'native scope error' });
  #|      return resolveWith(null);
  #|    },
  #|    addEventListener(type, cb) { if (type === 'uncapturederror') globalThis.__mbUncapturedListener = cb; },
  #|    removeEventListener(type, cb) { if (type === 'uncapturederror' && globalThis.__mbUncapturedListener === cb) globalThis.__mbUncapturedListener = null; },
  #|    destroy() { calls.push('device.destroy'); },
  #|  };
  #|  const fakeAdapter = {
  #|    features: new Set(['timestamp-query', 'float32-filterable']),
  #|    limits: { maxTextureDimension2D: 16384, maxBindGroups: 4 },
  #|    info: { vendor: 'fake', architecture: 'arch', device: 'device', description: 'desc', subgroupMinSize: 8, subgroupMaxSize: 16, isFallbackAdapter: false },
  #|    requestDevice(desc) {
  #|      globalThis.__mbLastLimits = desc ? desc.requiredLimits : null;
  #|      calls.push('requestDevice:' + (desc ? desc.label + ':' + desc.requiredFeatures.length : 'u'));
  #|      const m = globalThis.__mbDeviceMode;
  #|      if (m === 'null') return resolveWith(null);
  #|      if (m === 'reject') return rejectWith('device failed');
  #|      return resolveWith(fakeDevice);
  #|    },
  #|  };
  #|  const fakeGpu = {
  #|    getPreferredCanvasFormat() { calls.push('getPreferredCanvasFormat'); return globalThis.__mbFormatMode === 'bad' ? 'not-a-format' : 'bgra8unorm'; },
  #|    get wgslLanguageFeatures() { calls.push('wgslLanguageFeatures'); return new Set(globalThis.__mbWgslMode === 'empty' ? [] : ['uniform_buffer_standard_layout', 'subgroups']); },
  #|    requestAdapter(opts) {
  #|      calls.push('requestAdapter:' + (opts ? String(opts.forceFallbackAdapter) : 'u'));
  #|      const m = globalThis.__mbAdapterMode;
  #|      if (m === 'null') return resolveWith(null);
  #|      if (m === 'reject') return rejectWith('adapter failed');
  #|      if (m === 'throw') throw new Error('adapter sync failed');
  #|      return resolveWith(fakeAdapter);
  #|    },
  #|  };
  #|  let currentConfig = null;
  #|  const fakeCtx = {
  #|    configure(cfg) {
  #|      calls.push('configure:' + cfg.format + ':' + cfg.alphaMode + ':' + cfg.usage + ':vf' + cfg.viewFormats.length + ':' + (cfg.colorSpace || 'none') + ':' + (cfg.toneMapping ? cfg.toneMapping.mode : 'none'));
  #|      currentConfig = cfg;
  #|    },
  #|    unconfigure() { calls.push('unconfigure'); currentConfig = null; },
  #|    getConfiguration() {
  #|      calls.push('getConfiguration');
  #|      if (globalThis.__mbConfigMode === 'bad') return { format: 'bogus', usage: 7, alphaMode: 'bogus', colorSpace: 'bogus', viewFormats: ['bogus', 'rgba8unorm'], toneMapping: { mode: 'bogus' } };
  #|      return currentConfig;
  #|    },
  #|    getCurrentTexture() { calls.push('getCurrentTexture'); return { createView() { calls.push('canvas.createView'); return {}; } }; },
  #|  };
  #|  globalThis.__mbCanvas = { getContext(kind) { calls.push('getContext:' + kind); return fakeCtx; } };
  #|  globalThis.__mbNullCanvas = { getContext(kind) { calls.push('nullCanvas.getContext:' + kind); return null; } };
  #|  globalThis.__mbThrowCanvas = { getContext(kind) { calls.push('throwCanvas.getContext:' + kind); throw new Error('context failed'); } };
  #|  Object.defineProperty(globalThis, 'navigator', { value: { gpu: fakeGpu }, configurable: true });
  #|}

///|
extern "js" fn fake_clear_navigator() -> Unit = "() => { Object.defineProperty(globalThis, 'navigator', { value: {}, configurable: true }); }"

///|
extern "js" fn fake_canvas() -> @mjs.JsValue = "() => globalThis.__mbCanvas"

///|
extern "js" fn fake_null_canvas() -> @mjs.JsValue = "() => globalThis.__mbNullCanvas"

///|
extern "js" fn fake_calls() -> String = "() => globalThis.__mbCalls.join('|')"

///|
extern "js" fn fake_count(token : String) -> Int32 = "(t) => globalThis.__mbCalls.filter((line) => line.startsWith(t)).length"

///|
extern "js" fn fake_set_mode(key : String, mode : String) -> Unit = "(k, m) => { globalThis[k] = m; }"

///|
extern "js" fn fake_external_image() -> @mjs.JsValue = "() => globalThis.__mbExternalImage"

///|
extern "js" fn fake_throw_canvas() -> @mjs.JsValue = "() => globalThis.__mbThrowCanvas"

///|
extern "js" fn fake_emit_uncaptured(name : String, message : String) -> Unit = "(n, m) => { const e = new Error(m); e.name = n; if (globalThis.__mbUncapturedListener) globalThis.__mbUncapturedListener({ error: e }); }"

///|
test "navigator_gpu is None without WebGPU" {
  fake_clear_navigator()
  assert_true(@js.navigator_gpu() is None)
}

///|
test "canvas context null and surface surface operations" {
  fake_install()
  assert_true(@js.canvas_context(fake_null_canvas()) is None)
  let surface = @js.canvas_context(fake_canvas()).unwrap()
  let caps = surface.capabilities()
  assert_eq(caps.alpha_modes.length(), 2)
  let gpu = @js.navigator_gpu().unwrap()
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) {
      device_ref.val = device
      let device = device.unwrap()
      let config = @gpu.SurfaceConfiguration::new(
        device,
        gpu.preferred_canvas_format(),
      )
      surface.configure(config)
      let tex = surface.get_current_texture()
      let _ = tex.create_view()
      surface.present()
      surface.unconfigure()
      // Also exercise destroying a device for which no queue handle was made.
      device.destroy()
    })
  })
  let log = fake_calls()
  assert_true(log.contains("getContext:webgpu"))
  assert_true(log.contains("configure:bgra8unorm:premultiplied:16"))
  assert_true(log.contains("getCurrentTexture"))
  assert_true(log.contains("canvas.createView"))
  assert_true(log.contains("unconfigure"))
  fake_clear_navigator()
}

///|
test "preferred canvas format falls back on unknown format" {
  fake_install()
  fake_set_mode("__mbFormatMode", "bad")
  let gpu = @js.navigator_gpu().unwrap()
  let fmt = gpu.preferred_canvas_format()
  assert_eq(fmt.to_string(), "bgra8unorm")
  fake_clear_navigator()
}

///|
test "full contract flow through the js backend" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  assert_eq(gpu.backend_name(), "js")
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  let _ = gpu.request_adapter(
    options=@gpu.RequestAdapterOptions::{
      power_preference: Some(@gpu.PowerPreference::HighPerformance),
      force_fallback_adapter: false,
      feature_level: Some("core"),
      xr_compatible: false,
    },
    on_done=fn(a) { adapter_ref.val = a },
  )
  let adapter = adapter_ref.val.unwrap()
  assert_true(adapter.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_false(adapter.features().has(@gpu.FEATURE_SHADER_F16))
  assert_true(adapter.limits().max_texture_dimension2d == 16384L)
  let _ = adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "dev",
      required_features: @gpu.GpuFeatures::from_bits(
        @gpu.FEATURE_TIMESTAMP_QUERY,
      ),
      required_limits: Some(@gpu.GpuLimits::default()),
      default_queue_label: Some("q"),
    },
    on_done=fn(d) { device_ref.val = d },
  )
  let device = device_ref.val.unwrap()
  assert_true(device.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_true(device.limits().max_bind_groups == 4L)
  let queue = device.queue()
  let queue_again = device.queue()
  assert_eq(queue.id, queue_again.id)
  // resources
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      256L,
      @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
      mapped_at_creation=true,
    ),
  )
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
      view_formats=[@gpu.TextureFormat::Rgba8Unorm],
    ),
  )
  let view_default = texture.create_view()
  let view_desc = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(2, 2),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  let view_full = view_desc.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "view",
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
    dimension: Some(@gpu.TextureViewDimension::D2D),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: Some(1),
    base_array_layer: 0,
    array_layer_count: Some(1),
    usage: Some(@gpu.TEXTURE_USAGE_TEXTURE_BINDING),
    swizzle: Some("rgba"),
  })
  let sampler = device.create_sampler(descriptor=@gpu.SamplerDescriptor::{
    label: "s",
    address_mode_u: @gpu.AddressMode::Repeat,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::MirrorRepeat,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Linear,
    lod_min_clamp: 0.0,
    lod_max_clamp: 16.0,
    max_anisotropy: 4,
    compare: Some(@gpu.CompareFunction::Less),
  })
  let _ = device.create_sampler()
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("@vertex fn vs() {}", label="sh"),
  )
  let reported : Ref[Array[@gpu.CompilationMessage]] = { val: [], }
  shader.get_compilation_info(on_done=fn(msgs) { reported.val = msgs })
  assert_eq(reported.val.length(), 1)
  assert_eq(reported.val[0].kind, @gpu.CompilationMessageKind::Warning)
  assert_eq(reported.val[0].line_num, 1)
  // bad message kind falls back to Error
  fake_set_mode("__mbMessageMode", "bad")
  let reported_bad : Ref[Array[@gpu.CompilationMessage]] = { val: [], }
  shader.get_compilation_info(on_done=fn(msgs) { reported_bad.val = msgs })
  assert_eq(reported_bad.val[0].kind, @gpu.CompilationMessageKind::Error)
  fake_set_mode("__mbMessageMode", "ok")
  // Each bind group layout entry has exactly one resource kind.
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([
      @gpu.BindGroupLayoutEntry::{
        binding: 0,
        visibility: @gpu.SHADER_STAGE_VERTEX,
        resource: @gpu.BindGroupLayoutEntryResource::Buffer(
          @gpu.BufferBindingLayout::default(),
        ),
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 1,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        resource: @gpu.BindGroupLayoutEntryResource::Sampler(
          @gpu.SamplerBindingLayout::default(),
        ),
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 2,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        resource: @gpu.BindGroupLayoutEntryResource::Texture(
          @gpu.TextureBindingLayout::default(),
        ),
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 3,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        resource: @gpu.BindGroupLayoutEntryResource::StorageTexture(@gpu.StorageTextureBindingLayout::{
          access: @gpu.StorageTextureAccess::WriteOnly,
          format: @gpu.TextureFormat::Rgba8Unorm,
          view_dimension: @gpu.TextureViewDimension::D2D,
        }),
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 4,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        resource: @gpu.BindGroupLayoutEntryResource::ExternalTexture,
      },
    ]),
  )
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(buffer)),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::Sampler(sampler),
      },
      @gpu.BindGroupEntry::{
        binding: 2,
        resource: @gpu.BindingResource::TextureView(view_default),
      },
    ],
  })
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)]),
  )
  let bg_explicit_size = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg-explicit-size",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(buffer, size=16L),
        ),
      },
    ],
  })
  let render_pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      constants: [@gpu.ConstantEntry::{ key: "speed", value: 1.5, }],
      buffers: [
        Some(@gpu.VertexBufferLayout::{
          array_stride: 32L,
          step_mode: @gpu.VertexStepMode::Vertex,
          attributes: [
            @gpu.VertexAttribute::{
              format: @gpu.VertexFormat::Float32X3,
              offset: 0L,
              shader_location: 0,
            },
          ],
        }),
      ],
    },
    primitive: @gpu.PrimitiveState::{
      topology: @gpu.PrimitiveTopology::TriangleList,
      strip_index_format: Some(@gpu.IndexFormat::Uint16),
      front_face: @gpu.FrontFace::Ccw,
      cull_mode: @gpu.CullMode::Back,
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(@gpu.TextureFormat::Depth24Plus),
    ),
    multisample: @gpu.MultisampleState::default(),
    fragment: Some(@gpu.FragmentState::{
      shader_module: shader,
      entry_point: Some("fs"),
      constants: [],
      targets: [
        Some(
          @gpu.ColorTargetState::new(
            @gpu.TextureFormat::Bgra8Unorm,
            blend=@gpu.BlendState::default(),
          ),
        ),
        None,
      ],
    }),
  })
  let minimal_pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp2",
    layout: None,
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  })
  let compute_pipeline = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp",
    layout: Some(pl),
    shader_module: shader,
    entry_point: Some("cs"),
    constants: [],
  })
  let query_set = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "q",
    type_: @gpu.QueryType::Timestamp,
    count: 2,
  })
  // encoding
  let encoder = device.create_command_encoder(descriptor=@gpu.CommandEncoderDescriptor::{
    label: "enc",
  })
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "pass",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: view_default,
        resolve_target: Some(view_full),
        clear_value: @gpu.Color::new(0.2, 0.4, 0.6),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: view_default,
      depth_clear_value: Some(1.0),
      depth_load_op: Some(@gpu.LoadOp::Clear),
      depth_store_op: Some(@gpu.StoreOp::Store),
      depth_read_only: false,
      stencil_clear_value: Some(0),
      stencil_load_op: Some(@gpu.LoadOp::Load),
      stencil_store_op: Some(@gpu.StoreOp::Discard),
      stencil_read_only: true,
    }),
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.set_pipeline(render_pipeline)
  pass.set_bind_group(0, Some(bg))
  pass.set_bind_group(1, None)
  pass.set_bind_group(2, Some(bg), dynamic_offsets=[0, 16])
  pass.set_vertex_buffer(0, Some(buffer))
  pass.set_vertex_buffer(1, Some(buffer), offset=8L, size=64L)
  pass.set_vertex_buffer(2, None)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint16)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint32, offset=4L, size=16L)
  pass.draw(3)
  pass.draw(6, instance_count=2)
  pass.draw_indexed(6)
  pass.draw_indexed(
    9,
    instance_count=1,
    first_index=0,
    base_vertex=0,
    first_instance=0,
  )
  pass.set_viewport(0.0, 0.0, 1.0, 1.0, 0.0, 1.0)
  pass.set_scissor_rect(0, 0, 1, 1)
  pass.end()
  // A finished pass is removed from the JS resource table; later accidental
  // use is a defined no-op rather than retaining and invoking the JS pass.
  pass.set_pipeline(render_pipeline)
  let cpass = encoder.begin_compute_pass(
    descriptor=@gpu.ComputePassDescriptor::default(),
  )
  cpass.set_pipeline(compute_pipeline)
  cpass.set_bind_group(0, Some(bg))
  cpass.set_bind_group(1, None)
  cpass.dispatch_workgroups(4)
  cpass.dispatch_workgroups(4, y=2, z=1)
  cpass.end()
  cpass.set_pipeline(compute_pipeline)
  let cpass_default = encoder.begin_compute_pass()
  cpass_default.end()
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 256L)
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 0L)
  encoder.copy_buffer_to_buffer(buffer, 16L, buffer, 0L, size=16L)
  let copy_buffer = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: Some(256),
    rows_per_image: Some(1),
  }
  let copy_buffer_no_layout = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: None,
    rows_per_image: None,
  }
  let copy_texture = @gpu.TexelCopyTextureInfo::{
    texture,
    mip_level: 0,
    origin: @gpu.Origin3D::new(),
    aspect: @gpu.TextureAspect::All,
  }
  encoder.copy_buffer_to_texture(
    copy_buffer,
    copy_texture,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_buffer(
    copy_texture,
    copy_buffer_no_layout,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_texture(
    copy_texture,
    copy_texture,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.clear_buffer(buffer)
  encoder.clear_buffer(buffer, offset=0L, size=16L)
  let command_buffer = encoder.finish()
  let labeled_encoder = device.create_command_encoder()
  let labeled_buffer = labeled_encoder.finish(descriptor=@gpu.CommandBufferDescriptor::{
    label: "labeled-cb",
  })
  labeled_buffer.release()
  encoder.clear_buffer(buffer)
  queue.submit([command_buffer])
  queue.write_buffer(buffer, 0L, b"\x01\x02")
  queue.write_buffer(buffer, 16L, b"\x03", data_offset=0L, size=1L)
  queue.write_texture(
    copy_texture,
    b"\x01",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: Some(256),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(1, 1),
  )
  queue.write_texture(
    copy_texture,
    b"\x02",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: None,
      rows_per_image: None,
    },
    @gpu.Extent3D::new(1, 1),
  )
  let done : Ref[Bool] = { val: false, }
  queue.on_submitted_work_done(on_done=fn() { done.val = true })
  assert_true(done.val)
  fake_set_mode("__mbWorkDoneMode", "reject")
  let work_error : Ref[@gpu.GpuError?] = { val: None, }
  queue.on_submitted_work_done(on_done=fn() { done.val = false }, on_error=fn(
    e,
  ) {
    work_error.val = Some(e)
  })
  assert_eq(work_error.val.unwrap().message, "work failed")
  fake_set_mode("__mbWorkDoneMode", "resolve")
  // readback
  let mapped : Ref[Bool] = { val: false, }
  buffer.map_async_read(on_done=fn() { mapped.val = true })
  assert_true(mapped.val)
  buffer.map_async(@gpu.MAP_MODE_READ, on_done=fn() {  }, offset=0L, size=256L)
  let bytes_all = buffer.get_mapped_range()
  assert_eq(bytes_all[0].to_int(), 51)
  let bytes_partial = buffer.get_mapped_range(offset=0L, size=4L)
  assert_eq(bytes_partial[3].to_int(), 255)
  let _ = buffer.get_mapped_range(size=4L)
  buffer.unmap()
  // release/destroy
  buffer.destroy()
  assert_eq(buffer.get_mapped_range().length(), 0)
  texture.destroy()
  view_full.release()
  sampler.release()
  shader.release()
  bgl.release()
  bg.release()
  bg_explicit_size.release()
  pl.release()
  render_pipeline.release()
  compute_pipeline.release()
  minimal_pipeline.release()
  command_buffer.release()
  query_set.destroy()
  device.destroy()
  // use-after-release produces a defined error, not a JS throw
  let released_error : Ref[@gpu.GpuError?] = { val: None, }
  let released_ok : Ref[Bool] = { val: false, }
  shader.get_compilation_info(on_done=fn(_) { released_ok.val = true }, on_error=fn(
    e,
  ) {
    released_error.val = Some(e)
  })
  assert_false(released_ok.val)
  assert_true(released_error.val is Some(_))
  assert_eq(released_error.val.unwrap().kind, @gpu.GpuErrorKind::Unknown)
  let log = fake_calls()
  assert_true(log.contains("requestAdapter:false"))
  assert_true(log.contains("requestDevice:dev:1"))
  assert_true(log.contains("createBuffer:256:9:true"))
  assert_true(log.contains("createTexture:1x1:rgba8unorm:17"))
  assert_true(log.contains("createShaderModule:"))
  assert_true(
    log.contains(
      "createBindGroupLayout:5:buffer,sampler,texture,storageTexture,externalTexture",
    ),
  )
  assert_true(log.contains("createBindGroup:3:buffer:size-u,sampler,view"))
  assert_true(log.contains("createBindGroup:1:buffer:size-16"))
  assert_true(log.contains("createPipelineLayout:1"))
  assert_true(log.contains("createRenderPipeline:depth:2"))
  assert_true(log.contains("createComputePipeline:cs:top-u"))
  assert_true(log.contains("beginRenderPass:1:depth:clear"))
  assert_true(log.contains("pass.setBindGroup:0:g:u:start-u:length-u"))
  assert_true(log.contains("pass.setBindGroup:1:null:u:start-u:length-u"))
  assert_true(log.contains("pass.setBindGroup:2:g:array:2:start-u:length-u"))
  assert_true(log.contains("draw:3:u"))
  assert_true(log.contains("drawIndexed:6"))
  assert_true(log.contains("setViewport"))
  assert_true(log.contains("setScissorRect"))
  assert_true(log.contains("beginComputePass:"))
  assert_true(log.contains("compute.setBindGroup:1:null:u:start-u:length-u"))
  assert_true(log.contains("dispatch:4:u"))
  assert_true(log.contains("copyBufferToBuffer:5:size-u"))
  assert_true(log.contains("copyBufferToBuffer:5:size-16"))
  assert_true(log.contains("copyBufferToTexture"))
  assert_true(log.contains("copyTextureToBuffer"))
  assert_true(log.contains("copyTextureToTexture"))
  assert_true(log.contains("clearBuffer:u:u"))
  assert_true(log.contains("clearBuffer:0:16"))
  assert_true(log.contains("submit:1"))
  assert_true(log.contains("writeBuffer:16:1:0:1"))
  assert_true(log.contains("writeTexture:1x1:1"))
  assert_true(log.contains("onSubmittedWorkDone"))
  assert_true(log.contains("mapAsync:1:u:u"))
  assert_true(log.contains("getMappedRange:u:u"))
  assert_false(log.contains("badMappedArgType"))
  assert_true(log.contains("getMappedRange:0:4"))
  assert_true(log.contains("unmap"))
  assert_true(log.contains("buffer.destroy"))
  assert_true(log.contains("texture.destroy"))
  assert_true(log.contains("queryset.destroy"))
  assert_true(log.contains("device.destroy"))
  assert_eq(fake_count("pass.setPipeline"), 1)
  assert_eq(fake_count("compute.setPipeline"), 1)
  assert_eq(fake_count("clearBuffer"), 2)
  assert_true(log.contains("pass.setVertexBuffer:0:buf"))
  assert_true(log.contains("pass.setVertexBuffer:2:null"))
  assert_true(log.contains("finish:labeled-cb"))
  assert_eq(fake_count("getMappedRange"), 3)
  fake_clear_navigator()
}

///|
test "error and null paths" {
  fake_install()
  // null adapter
  fake_set_mode("__mbAdapterMode", "null")
  let gpu = @js.navigator_gpu().unwrap()
  let saw_none : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(a) { saw_none.val = a is None })
  assert_true(saw_none.val)
  // rejected adapter: on_error is called with the mapped error
  fake_set_mode("__mbAdapterMode", "reject")
  let adapter_error : Ref[@gpu.GpuError?] = { val: None, }
  let resolved : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(_) { resolved.val = true }, on_error=fn(e) {
    adapter_error.val = Some(e)
  })
  assert_false(resolved.val)
  assert_eq(adapter_error.val.unwrap().message, "adapter failed")
  // null device (no descriptor)
  fake_set_mode("__mbAdapterMode", "adapter")
  fake_set_mode("__mbDeviceMode", "null")
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  let device_none : Ref[Bool] = { val: false, }
  adapter.request_device(on_done=fn(d) { device_none.val = d is None })
  assert_true(device_none.val)
  // rejected device
  fake_set_mode("__mbDeviceMode", "reject")
  let device_error : Ref[@gpu.GpuError?] = { val: None, }
  let device_ok : Ref[Bool] = { val: false, }
  adapter.request_device(on_done=fn(_) { device_ok.val = true }, on_error=fn(
    e,
  ) {
    device_error.val = Some(e)
  })
  assert_false(device_ok.val)
  assert_eq(device_error.val.unwrap().message, "device failed")
  // rejected mapAsync
  fake_set_mode("__mbDeviceMode", "device")
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let buf = device.create_buffer(
    @gpu.BufferDescriptor::new(256L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  fake_set_mode("__mbMapMode", "reject")
  let mapped : Ref[Bool] = { val: false, }
  let map_error : Ref[@gpu.GpuError?] = { val: None, }
  buf.map_async_read(on_done=fn() { mapped.val = true }, on_error=fn(e) {
    map_error.val = Some(e)
  })
  assert_false(mapped.val)
  assert_eq(map_error.val.unwrap().message, "map failed")
  fake_set_mode("__mbMapMode", "resolve")
  buf.map_async_read(on_done=fn() { mapped.val = true })
  assert_true(mapped.val)
  // shader compilation rejection
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("x"),
  )
  fake_set_mode("__mbMessageMode", "reject")
  let compile_error : Ref[@gpu.GpuError?] = { val: None, }
  let compile_ok : Ref[Bool] = { val: false, }
  shader.get_compilation_info(on_done=fn(_) { compile_ok.val = true }, on_error=fn(
    e,
  ) {
    compile_error.val = Some(e)
  })
  assert_false(compile_ok.val)
  assert_eq(compile_error.val.unwrap().message, "compile failed")
  fake_clear_navigator()
}

///|
test "device descriptor limits serialize Some and omit None requiredLimits" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  let base_limits = @gpu.GpuLimits::default()
  let some_limits = @gpu.GpuLimits::{
    ..base_limits,
    max_storage_buffers_in_vertex_stage: Some(8L),
    max_storage_buffers_in_fragment_stage: Some(4L),
    max_storage_textures_in_vertex_stage: Some(6L),
    max_storage_textures_in_fragment_stage: Some(3L),
  }
  let desc_some = @gpu.RequestDeviceDescriptor::{
    ..@gpu.RequestDeviceDescriptor::default(),
    required_limits: Some(some_limits),
  }
  adapter.request_device(descriptor=desc_some, on_done=fn(_) {  })
  assert_eq(fake_last_limits_prop("maxStorageBuffersInVertexStage"), "8")
  assert_eq(fake_last_limits_prop("maxStorageBuffersInFragmentStage"), "4")
  assert_eq(fake_last_limits_prop("maxStorageTexturesInVertexStage"), "6")
  assert_eq(fake_last_limits_prop("maxStorageTexturesInFragmentStage"), "3")
  adapter.request_device(descriptor=@gpu.RequestDeviceDescriptor::default(), on_done=fn(
    _,
  ) {

  })
  assert_eq(fake_last_limits_prop("maxTextureDimension2D"), "none")
  assert_eq(fake_last_limits_prop("maxStorageBuffersInVertexStage"), "none")
  fake_clear_navigator()
}

///|
extern "js" fn fake_last_limits_prop(prop : String) -> String = "(p) => { const s = globalThis.__mbLastLimits; return s && s[p] !== undefined ? String(s[p]) : 'none'; }"

///|
test "optional and nullable descriptor shapes reach WebGPU verbatim" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter_ref.val.unwrap().request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([]),
  )
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([None, Some(bgl)]),
  )
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("@vertex fn vs() {}"),
  )
  // entry_point None -> entryPoint undefined on vertex/compute; buffers has null slot
  let rp = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "omitted-entry",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: None,
      buffers: [
        None,
        Some(@gpu.VertexBufferLayout::{
          array_stride: 16L,
          step_mode: @gpu.VertexStepMode::Vertex,
          attributes: [],
        }),
      ],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: Some(@gpu.FragmentState::{
      shader_module: shader,
      entry_point: Some("fs"),
      targets: [],
      constants: [],
    }),
  })
  rp.release()
  let cp = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp-no-entry",
    layout: None,
    shader_module: shader,
    entry_point: None,
    constants: [],
  })
  cp.release()
  // read-only depth/stencil attachment omitting load/store/clear values; nullable color slot
  let tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(2, 2),
      @gpu.TextureFormat::Depth24Plus,
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    ),
  )
  let view = tex.create_view()
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "readonly",
    color_attachments: [
      None,
      Some(@gpu.RenderPassColorAttachment::{
        view,
        resolve_target: None,
        clear_value: @gpu.Color::new(0.0, 0.0, 0.0),
        load_op: @gpu.LoadOp::Load,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view,
      depth_clear_value: None,
      depth_load_op: None,
      depth_store_op: None,
      depth_read_only: true,
      stencil_clear_value: None,
      stencil_load_op: None,
      stencil_store_op: None,
      stencil_read_only: true,
    }),
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.end()
  encoder.copy_buffer_to_buffer(
    viewless_buffer(device),
    0L,
    viewless_buffer(device),
    0L,
  )
  let _cb = encoder.finish()
  let be = device.create_render_bundle_encoder(
    @gpu.RenderBundleEncoderDescriptor::new(
      [None, Some(@gpu.TextureFormat::Rgba8Unorm)],
      label="nullable-formats",
    ),
  )
  let _bundle = be.finish(descriptor=@gpu.RenderBundleDescriptor::{
    label: "rb-default",
  })
  // shorthand region copy (offsets 0L) + explicit None size via map render
  let log = fake_calls()
  assert_true(
    log.contains("createRenderPipeline:nodepth:0:entry-u:vbuf-null,laid"),
  )
  assert_true(log.contains("createComputePipeline:no-entry"))
  assert_true(log.contains("createPipelineLayout:2:u:nulls-1"))
  assert_true(log.contains("createPipelineLayout"))
  assert_true(log.contains("beginRenderPass:2:depth:null-slot:"))
  assert_true(log.contains(":nulls-1:ds-omit-ro"))
  assert_true(log.contains("copyBufferToBuffer:3:size-u"))
  assert_true(log.contains("finish:u"))
  assert_true(
    log.contains(
      "createRenderBundleEncoder:nullable-formats:2:nulls-1:none:1:false:false",
    ),
  )
  fake_clear_navigator()
}

///|
fn viewless_buffer(device : @gpu.Device) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(64L, @gpu.BUFFER_USAGE_COPY_SRC),
  )
}

///|
test "generated webgpu schema and feature tables" {
  assert_eq(@js.webgpu_source_version(), "0.1.74")
  assert_eq(@js.webgpu_parser_version(), "5.9.3")
  let interfaces = @js.webgpu_interfaces()
  assert_eq(interfaces.length(), 106)
  let mut found_device = false
  let mut found_create_buffer = false
  let mut found_copy_overloads = false
  let mut found_gpu_root = false
  for it in interfaces {
    if it.name == "GPU" {
      found_gpu_root = true
    }
    if it.name == "GPUDevice" {
      found_device = true
      for m in it.methods {
        if m.name == "createBuffer" {
          found_create_buffer = true
          assert_eq(m.overloads.length(), 1)
          assert_eq(m.overloads[0].params.length(), 1)
          assert_false(m.overloads[0].params[0].optional)
        }
      }
    }
    if it.name == "GPURenderPassEncoder" {
      for m in it.methods {
        if m.name == "setBindGroup" {
          assert_eq(m.overloads.length(), 2)
          assert_true(m.overloads[0].params[1].nullable)
          assert_true(m.overloads[0].params[1].optional)
        }
      }
    }
    if it.name == "GPUCommandEncoder" {
      for m in it.methods {
        if m.name == "copyBufferToBuffer" {
          found_copy_overloads = true
          assert_eq(m.overloads.length(), 2)
          assert_eq(m.overloads[0].params.length(), 3)
          assert_eq(m.overloads[1].params.length(), 5)
          assert_true(m.overloads[1].params[4].optional)
        }
      }
    }
  }
  assert_false(
    interfaces[0].fields.length() == 0 && interfaces[0].fields[0].nullable,
  )
  assert_true(found_gpu_root)
  assert_true(found_device)
  assert_true(found_create_buffer)
  assert_true(found_copy_overloads)
  let names = @gpu.all_feature_names()
  assert_true(names.length() > 20)
  let mut bits = 0L
  for i in 0..<names.length() {
    let one = 1L << i
    bits = bits | one
    assert_eq(@gpu.feature_bits_of_name(names[i]), one)
  }
  assert_eq(@gpu.feature_bits_of_name("nope"), 0L)
  assert_eq(@gpu.feature_names_of_bits(bits).length(), names.length())
  assert_eq(@gpu.feature_names_of_bits(0L).length(), 0)
}

///|
test "js backend error scopes, sync exceptions and device state" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  // adapter/device identity and wgsl language features
  let info = adapter.info()
  assert_eq(info.vendor, "fake")
  assert_eq(info.subgroup_min_size, Some(8))
  assert_eq(info.subgroup_max_size, Some(16))
  assert_false(info.is_fallback_adapter)
  assert_eq(gpu.wgsl_language_features().length(), 2)
  fake_set_mode("__mbWgslMode", "empty")
  assert_eq(gpu.wgsl_language_features().length(), 0)
  fake_set_mode("__mbWgslMode", "ok")
  // device with descriptor carrying a queue label; a second descriptor case
  // without label goes through the None branch.
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "d1",
      required_features: @gpu.GpuFeatures::empty(),
      required_limits: Some(@gpu.GpuLimits::default()),
      default_queue_label: None,
    },
    on_done=fn(d) { device_ref.val = d },
  )
  let device = device_ref.val.unwrap()
  let dev_info = device.adapter_info()
  assert_eq(dev_info.vendor, "dev-vendor")
  assert_true(dev_info.subgroup_min_size is None)
  assert_true(dev_info.is_fallback_adapter)
  // device lost: ok / invalid reason fallback / rejection
  let lost_info : Ref[@gpu.DeviceLostInfo?] = { val: None, }
  device.lost(on_done=fn(i) { lost_info.val = Some(i) })
  assert_eq(lost_info.val.unwrap().reason, @gpu.DeviceLostReason::Destroyed)
  assert_eq(lost_info.val.unwrap().message, "lost ok")
  fake_set_mode("__mbLostMode", "badreason")
  let lost_bad : Ref[@gpu.DeviceLostInfo?] = { val: None, }
  device.lost(on_done=fn(i) { lost_bad.val = Some(i) })
  assert_eq(lost_bad.val.unwrap().reason, @gpu.DeviceLostReason::Unknown)
  fake_set_mode("__mbLostMode", "reject")
  let lost_rej : Ref[@gpu.DeviceLostInfo?] = { val: None, }
  device.lost(on_done=fn(i) { lost_rej.val = Some(i) })
  assert_eq(lost_rej.val.unwrap().message, "lost rejected")
  fake_set_mode("__mbLostMode", "ok")
  // uncaptured handler registration + JS uncapturederror event
  let handler_errors : Array[@gpu.GpuError] = []
  device.on_uncaptured_error(fn(e) { handler_errors.push(e) })
  fake_emit_uncaptured("GPUValidationError", "from event")
  assert_eq(handler_errors.length(), 1)
  assert_eq(handler_errors[0].kind, @gpu.GpuErrorKind::Validation)
  // Error scopes match by filter, not merely by stack position. A validation
  // error skips the inner out-of-memory scope and is captured by the outer
  // validation scope.
  device.push_error_scope(@gpu.ErrorFilter::Validation)
  device.push_error_scope(@gpu.ErrorFilter::OutOfMemory)
  fake_set_mode("__mbCreateMode", "throw")
  fake_set_mode("__mbCreateErrorName", "GPUValidationError")
  let failed_buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  assert_eq(handler_errors.length(), 1)
  let inner_scope_empty : Ref[Bool] = { val: false, }
  device.pop_error_scope(on_done=fn(e) { inner_scope_empty.val = e is None })
  assert_true(inner_scope_empty.val)
  let outer_scope_error : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(e) { outer_scope_error.val = e })
  assert_eq(outer_scope_error.val.unwrap().kind, @gpu.GpuErrorKind::Validation)
  assert_eq(outer_scope_error.val.unwrap().message, "buffer creation failed")
  // The other two filter kinds capture their corresponding errors.
  device.push_error_scope(@gpu.ErrorFilter::OutOfMemory)
  fake_set_mode("__mbCreateErrorName", "GPUOutOfMemoryError")
  let _oom_buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  let _oom_buffer_second = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  let oom_scope : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(e) { oom_scope.val = e })
  assert_eq(oom_scope.val.unwrap().kind, @gpu.GpuErrorKind::OutOfMemory)
  device.push_error_scope(@gpu.ErrorFilter::Internal)
  fake_set_mode("__mbCreateErrorName", "GPUInternalError")
  let _internal_buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  let internal_scope : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(e) { internal_scope.val = e })
  assert_eq(internal_scope.val.unwrap().kind, @gpu.GpuErrorKind::Internal)
  // With no local scope error, a native error object is mapped.
  fake_set_mode("__mbPopMode", "native")
  let native_result : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(e) { native_result.val = e })
  assert_eq(native_result.val.unwrap().kind, @gpu.GpuErrorKind::Validation)
  assert_eq(native_result.val.unwrap().message, "native scope error")
  fake_set_mode("__mbPopMode", "ok")
  let none_result : Ref[Bool] = { val: false, }
  device.pop_error_scope(on_done=fn(e) { none_result.val = e is None })
  assert_true(none_result.val)
  // a further pop exercises the empty-stack branch
  let none_again : Ref[Bool] = { val: false, }
  device.pop_error_scope(on_done=fn(e) { none_again.val = e is None })
  assert_true(none_again.val)
  // rejected pop promise maps to on_error
  fake_set_mode("__mbPopMode", "reject")
  let pop_rejected : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(_) {  }, on_error=fn(e) {
    pop_rejected.val = Some(e)
  })
  assert_eq(pop_rejected.val.unwrap().message, "pop rejected")
  // synchronous throw from popErrorScope maps to on_error too
  fake_set_mode("__mbPopMode", "throw")
  let pop_sync : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(_) {  }, on_error=fn(e) {
    pop_sync.val = Some(e)
  })
  assert_eq(pop_sync.val.unwrap().message, "pop sync failed")
  fake_set_mode("__mbPopMode", "ok")
  // no active scope + handler registered: sync create error goes to handler;
  // the failed creation yields an invalid (0) handle.
  let before = handler_errors.length()
  fake_set_mode("__mbCreateErrorName", "Error")
  let failed_buffer2 = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  assert_eq(handler_errors.length(), before + 1)
  assert_eq(handler_errors[before].message, "buffer creation failed")
  assert_eq(failed_buffer2.map_state(), @gpu.BufferMapState::Unmapped)
  let _ = failed_buffer
  fake_set_mode("__mbCreateMode", "null")
  let null_buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  assert_eq(null_buffer.map_state(), @gpu.BufferMapState::Unmapped)
  fake_set_mode("__mbCreateMode", "ok")
  // property getter exception is captured and routed to the handler
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(32L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  fake_set_mode("__mbBufferStateMode", "throw")
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Unmapped)
  assert_eq(handler_errors.last().unwrap().message, "mapState boom")
  fake_set_mode("__mbBufferStateMode", "mapped")
  // sync throw inside async mapAsync maps through the promise bridge
  fake_set_mode("__mbMapMode", "throw")
  let map_sync_err : Ref[@gpu.GpuError?] = { val: None, }
  let map_ok : Ref[Bool] = { val: false, }
  buffer.map_async_read(on_done=fn() { map_ok.val = true }, on_error=fn(e) {
    map_sync_err.val = Some(e)
  })
  assert_false(map_ok.val)
  assert_eq(map_sync_err.val.unwrap().message, "map sync failed")
  fake_set_mode("__mbMapMode", "resolve")
  // getMappedRange exception is captured and dispatched
  let before_mapped = handler_errors.length()
  fake_set_mode("__mbMappedRangeMode", "throw")
  let empty = buffer.get_mapped_range()
  assert_eq(empty.length(), 0)
  assert_eq(handler_errors.length(), before_mapped + 1)
  assert_eq(handler_errors[before_mapped].message, "buffer not mapped")
  fake_set_mode("__mbMappedRangeMode", "ok")
  // second device without handler covers the drop path and the None scope path
  let device2_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(on_done=fn(d) { device2_ref.val = d })
  let device2 = device2_ref.val.unwrap()
  let pop_none : Ref[Bool] = { val: false, }
  device2.pop_error_scope(on_done=fn(e) { pop_none.val = e is None })
  assert_true(pop_none.val)
  fake_set_mode("__mbCreateMode", "throw")
  let _dropped = device2.create_buffer(
    @gpu.BufferDescriptor::new(8L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  fake_set_mode("__mbCreateMode", "ok")
  // adapter request synchronous exception goes through on_error
  fake_set_mode("__mbAdapterMode", "throw")
  let adapter_sync_err : Ref[@gpu.GpuError?] = { val: None, }
  gpu.request_adapter(on_done=fn(_) {  }, on_error=fn(e) {
    adapter_sync_err.val = Some(e)
  })
  assert_eq(adapter_sync_err.val.unwrap().message, "adapter sync failed")
  fake_set_mode("__mbAdapterMode", "adapter")
  // Replacing a handler removes the previous JS listener instead of stacking
  // another callback on the device.
  let replacement_errors : Array[@gpu.GpuError] = []
  device.on_uncaptured_error(fn(e) { replacement_errors.push(e) })
  let before_replace = handler_errors.length()
  fake_emit_uncaptured("GPUValidationError", "replacement")
  assert_eq(handler_errors.length(), before_replace)
  assert_eq(replacement_errors.length(), 1)
  device.destroy()
  fake_emit_uncaptured("GPUValidationError", "after destroy")
  assert_eq(replacement_errors.length(), 1)
  fake_clear_navigator()
}

///|
test "js backend full operation surface" {
  fake_install()
  assert_true(@js.canvas_context(fake_throw_canvas()) is None)
  let gpu = @js.navigator_gpu().unwrap()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  loose_adapter(gpu, adapter_ref)
  let adapter = adapter_ref.val.unwrap()
  let dev1 : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "d1",
      required_features: @gpu.GpuFeatures::empty(),
      required_limits: Some(@gpu.GpuLimits::default()),
      default_queue_label: Some("main-queue"),
    },
    on_done=fn(d) { dev1.val = d },
  )
  let device = dev1.val.unwrap()
  let dev2 : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "d2",
      required_features: @gpu.GpuFeatures::empty(),
      required_limits: Some(@gpu.GpuLimits::default()),
      default_queue_label: None,
    },
    on_done=fn(d) { dev2.val = d },
  )
  let device2 = dev2.val.unwrap()
  assert_true(device2.id != device.id)
  // layout / shader / sampler
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([]),
  )
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)], immediate_size=16),
  )
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("@vertex fn vs() {}", label="hinted", compilation_hints=[
      @gpu.ShaderModuleCompilationHint::{ entry_point: "vs", layout: Some(pl), },
      @gpu.ShaderModuleCompilationHint::{ entry_point: "fs", layout: None, },
    ]),
  )
  let sampler = device.create_sampler(
    descriptor=@gpu.SamplerDescriptor::default(),
  )
  assert_false(sampler.id == 0)
  // texture fields and getters (valid + fallback)
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 3),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_SRC,
      mip_level_count=2,
      texture_binding_view_dimension=@gpu.TextureViewDimension::D2DArray,
    ),
  )
  assert_eq(texture.width(), 4)
  assert_eq(texture.height(), 3)
  assert_eq(texture.depth_or_array_layers(), 1)
  assert_eq(texture.mip_level_count(), 2)
  assert_eq(texture.sample_count(), 1)
  assert_eq(texture.dimension(), @gpu.TextureDimension::D2D)
  assert_eq(texture.format(), @gpu.TextureFormat::Rgba8Unorm)
  assert_eq(
    texture.usage(),
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_SRC,
  )
  assert_eq(
    texture.texture_binding_view_dimension(),
    Some(@gpu.TextureViewDimension::D2DArray),
  )
  let plain_texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  assert_true(plain_texture.texture_binding_view_dimension() is None)
  fake_set_mode("__mbTextureFieldMode", "bad")
  let bad_texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  assert_eq(bad_texture.dimension(), @gpu.TextureDimension::D2D)
  assert_eq(bad_texture.format(), @gpu.TextureFormat::Rgba8Unorm)
  assert_eq(
    bad_texture.texture_binding_view_dimension(),
    Some(@gpu.TextureViewDimension::D2D),
  )
  fake_set_mode("__mbTextureFieldMode", "ok")
  // buffer getters (valid + fallback)
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      32L,
      @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  assert_eq(buffer.size(), 32L)
  assert_eq(
    buffer.usage(),
    @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
  )
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Mapped)
  fake_set_mode("__mbBufferStateMode", "weird")
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Unmapped)
  fake_set_mode("__mbBufferStateMode", "mapped")
  // query set getters (valid + fallback)
  let qs = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "q",
    type_: @gpu.QueryType::Timestamp,
    count: 3,
  })
  assert_eq(qs.type_(), @gpu.QueryType::Timestamp)
  assert_eq(qs.count(), 3)
  fake_set_mode("__mbQueryMode", "bad")
  let qs_bad = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "qb",
    type_: @gpu.QueryType::Occlusion,
    count: 1,
  })
  assert_eq(qs_bad.type_(), @gpu.QueryType::Timestamp)
  fake_set_mode("__mbQueryMode", "ok")
  // render / compute pipelines and bind group layouts
  let rp_desc = @gpu.RenderPipelineDescriptor::{
    label: "rp",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      buffers: [],
      constants: [@gpu.ConstantEntry::{ key: "scale", value: 2.0, }],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  }
  let rp = device.create_render_pipeline(rp_desc)
  let cp_desc = @gpu.ComputePipelineDescriptor::{
    label: "cp",
    layout: Some(pl),
    shader_module: shader,
    entry_point: Some("cs"),
    constants: [@gpu.ConstantEntry::{ key: "gain", value: 0.5, }],
  }
  let cp = device.create_compute_pipeline(cp_desc)
  let rp_layout = rp.get_bind_group_layout(0)
  let cp_layout = cp.get_bind_group_layout(1)
  assert_false(rp_layout.id == 0)
  assert_false(cp_layout.id == 0)
  // async pipelines: resolve, null, reject, synchronous throw
  let rp_async : Ref[@gpu.RenderPipeline?] = { val: None, }
  device.create_render_pipeline_async(rp_desc, on_done=fn(p) {
    rp_async.val = p
  })
  let cp_async : Ref[@gpu.ComputePipeline?] = { val: None, }
  device.create_compute_pipeline_async(cp_desc, on_done=fn(p) {
    cp_async.val = p
  })
  let async_layout = rp_async.val.unwrap().get_bind_group_layout(0)
  assert_false(async_layout.id == 0)
  assert_true(cp_async.val is Some(_))
  fake_set_mode("__mbPipeAsyncMode", "null")
  let rp_null : Ref[Bool] = { val: false, }
  device.create_render_pipeline_async(rp_desc, on_done=fn(p) {
    rp_null.val = p is None
  })
  assert_true(rp_null.val)
  let cp_null : Ref[Bool] = { val: false, }
  device.create_compute_pipeline_async(cp_desc, on_done=fn(p) {
    cp_null.val = p is None
  })
  assert_true(cp_null.val)
  fake_set_mode("__mbPipeAsyncMode", "reject")
  let rp_rej : Ref[@gpu.GpuError?] = { val: None, }
  device.create_render_pipeline_async(rp_desc, on_done=fn(_) {  }, on_error=fn(
    e,
  ) {
    rp_rej.val = Some(e)
  })
  assert_eq(rp_rej.val.unwrap().message, "async pipeline failed")
  let cp_rej : Ref[@gpu.GpuError?] = { val: None, }
  device.create_compute_pipeline_async(cp_desc, on_done=fn(_) {  }, on_error=fn(
    e,
  ) {
    cp_rej.val = Some(e)
  })
  assert_eq(cp_rej.val.unwrap().message, "async pipeline failed")
  fake_set_mode("__mbPipeAsyncMode", "throw")
  let async_throw : Ref[@gpu.GpuError?] = { val: None, }
  device.create_render_pipeline_async(rp_desc, on_done=fn(_) {  }, on_error=fn(
    e,
  ) {
    async_throw.val = Some(e)
  })
  assert_eq(async_throw.val.unwrap().message, "async pipeline sync failed")
  fake_set_mode("__mbPipeAsyncMode", "ok")
  // external textures + bind group external resource + copy
  let ext_source = @js.external_image(fake_external_image())
  let ext1 = device.import_external_texture(@gpu.ExternalTextureDescriptor::{
    label: "ext1",
    source: ext_source,
    color_space: Some(@gpu.ColorSpace::Srgb),
  })
  let ext2 = device.import_external_texture(@gpu.ExternalTextureDescriptor::{
    label: "ext2",
    source: ext_source,
    color_space: None,
  })
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg-ext",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::ExternalTexture(ext1),
      },
    ],
  })
  let queue = device.queue()
  queue.copy_external_image_to_texture(
    @gpu.CopyExternalImageSourceInfo::{
      source: ext_source,
      origin: Some(@gpu.Origin2D::new(x=1, y=2)),
      flip_y: false,
    },
    @gpu.CopyExternalImageDestInfo::{
      texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
      color_space: Some(@gpu.ColorSpace::DisplayP3),
      premultiplied_alpha: true,
    },
    @gpu.Extent3D::new(1, 1),
  )
  queue.copy_external_image_to_texture(
    @gpu.CopyExternalImageSourceInfo::{
      source: ext_source,
      origin: None,
      flip_y: true,
    },
    @gpu.CopyExternalImageDestInfo::{
      texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
      color_space: None,
      premultiplied_alpha: false,
    },
    @gpu.Extent3D::new(1, 1),
  )
  // render bundle encoder full surface
  let be = device.create_render_bundle_encoder(
    @gpu.RenderBundleEncoderDescriptor::new(
      [Some(@gpu.TextureFormat::Rgba8Unorm)],
      label="bundle",
      depth_stencil_format=Some(@gpu.TextureFormat::Depth24Plus),
      sample_count=1,
      depth_read_only=true,
      stencil_read_only=false,
    ),
  )
  be.set_pipeline(rp)
  be.set_bind_group(0, Some(bg), dynamic_offsets=[0, 8])
  be.set_bind_group(1, None)
  be.set_bind_group(
    2,
    Some(bg),
    dynamic_offsets=[0, 16, 32],
    dynamic_offsets_data_start=1L,
    dynamic_offsets_data_length=1,
  )
  be.set_immediates(0, b"\x01\x02")
  be.set_immediates(0, b"\x01\x02", data_offset=1L, data_size=1L)
  be.set_index_buffer(buffer, @gpu.IndexFormat::Uint16)
  be.set_index_buffer(buffer, @gpu.IndexFormat::Uint32, offset=4L, size=8L)
  be.set_vertex_buffer(0, Some(buffer))
  be.set_vertex_buffer(2, None)
  be.set_vertex_buffer(1, Some(buffer), offset=8L, size=16L)
  be.draw(3)
  be.draw(6, instance_count=2, first_vertex=1, first_instance=2)
  be.draw_indexed(6)
  be.draw_indexed(
    6,
    instance_count=1,
    first_index=0,
    base_vertex=0,
    first_instance=0,
  )
  be.draw_indirect(buffer, 16L)
  be.draw_indexed_indirect(buffer, 24L)
  be.push_debug_group("bg")
  be.insert_debug_marker("bm")
  be.pop_debug_group()
  let bundle = be.finish(descriptor=@gpu.RenderBundleDescriptor::{
    label: "bundle",
  })
  let be2 = device.create_render_bundle_encoder(
    @gpu.RenderBundleEncoderDescriptor::new([]),
  )
  let _bundle2 = be2.finish()
  // render pass extras + commands
  let view = texture.create_view()
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "extras",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view,
        resolve_target: None,
        clear_value: @gpu.Color::new(0.1, 0.2, 0.3),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: Some(0),
      }),
    ],
    depth_stencil_attachment: None,
    occlusion_query_set: Some(qs),
    timestamp_writes: Some(@gpu.PassTimestampWrites::{
      query_set: qs,
      beginning_of_pass_write_index: Some(0),
      end_of_pass_write_index: None,
    }),
    max_draw_count: Some(100L),
  })
  pass.set_bind_group(
    0,
    Some(bg),
    dynamic_offsets=[0, 16, 32, 64],
    dynamic_offsets_data_start=1L,
    dynamic_offsets_data_length=2,
  )
  pass.set_blend_constant(@gpu.Color::new(0.1, 0.2, 0.3, a=0.4))
  pass.set_stencil_reference(7)
  pass.begin_occlusion_query(0)
  pass.end_occlusion_query()
  pass.execute_bundles([bundle])
  pass.draw_indirect(buffer, 16L)
  pass.draw_indexed_indirect(buffer, 24L)
  pass.set_immediates(0, b"\x05")
  pass.set_immediates(0, b"\x05\x06", data_offset=1L, data_size=1L)
  pass.push_debug_group("pg")
  pass.insert_debug_marker("pm")
  pass.pop_debug_group()
  pass.end()
  pass.release()
  let cpass = encoder.begin_compute_pass(descriptor=@gpu.ComputePassDescriptor::{
    label: "compute-extras",
    timestamp_writes: Some(@gpu.PassTimestampWrites::{
      query_set: qs,
      beginning_of_pass_write_index: None,
      end_of_pass_write_index: Some(1),
    }),
  })
  cpass.set_bind_group(
    0,
    Some(bg),
    dynamic_offsets=[0, 16],
    dynamic_offsets_data_start=0L,
    dynamic_offsets_data_length=2,
  )
  cpass.dispatch_workgroups_indirect(buffer, 16L)
  cpass.set_immediates(0, b"\x06")
  cpass.set_immediates(0, b"\x06\x07", data_offset=1L, data_size=1L)
  cpass.push_debug_group("cg")
  cpass.insert_debug_marker("cm")
  cpass.pop_debug_group()
  cpass.end()
  cpass.release()
  encoder.resolve_query_set(qs, 0, 2, buffer, 8L)
  encoder.push_debug_group("eg")
  encoder.insert_debug_marker("em")
  encoder.pop_debug_group()
  let command_buffer = encoder.finish()
  queue.submit([command_buffer])
  // surface: config readback, defaults, bad config fallback, textures
  let surface = @js.canvas_context(fake_canvas()).unwrap()
  assert_true(surface.get_configuration() is None)
  surface.configure(
    @gpu.SurfaceConfiguration::new(
      device,
      @gpu.TextureFormat::Bgra8Unorm,
      view_formats=[@gpu.TextureFormat::Rgba8Unorm],
      color_space=@gpu.ColorSpace::DisplayP3,
      tone_mapping=@gpu.CanvasToneMappingMode::Extended,
    ),
  )
  let cfg = surface.get_configuration().unwrap()
  assert_eq(cfg.format, @gpu.TextureFormat::Bgra8Unorm)
  assert_eq(cfg.usage, @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT)
  assert_eq(cfg.alpha_mode, @gpu.CanvasAlphaMode::Premultiplied)
  assert_eq(cfg.view_formats.length(), 1)
  assert_eq(cfg.color_space, Some(@gpu.ColorSpace::DisplayP3))
  assert_eq(cfg.tone_mapping, Some(@gpu.CanvasToneMappingMode::Extended))
  surface.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Rgba8Unorm),
  )
  let cfg_default = surface.get_configuration().unwrap()
  assert_eq(cfg_default.color_space, Some(@gpu.ColorSpace::Srgb))
  assert_true(cfg_default.tone_mapping is None)
  assert_eq(cfg_default.view_formats.length(), 0)
  fake_set_mode("__mbConfigMode", "bad")
  let cfg_bad = surface.get_configuration().unwrap()
  assert_eq(cfg_bad.format, @gpu.TextureFormat::Bgra8Unorm)
  assert_eq(cfg_bad.alpha_mode, @gpu.CanvasAlphaMode::Premultiplied)
  assert_eq(cfg_bad.color_space, Some(@gpu.ColorSpace::Srgb))
  assert_eq(cfg_bad.view_formats.length(), 1)
  assert_eq(cfg_bad.view_formats[0], @gpu.TextureFormat::Rgba8Unorm)
  assert_true(cfg_bad.tone_mapping is None)
  // an unconfigured surface also reads back through the fallback config path
  let surface_unconfigured = @js.canvas_context(fake_canvas()).unwrap()
  let cfg_unconf = surface_unconfigured.get_configuration().unwrap()
  assert_eq(cfg_unconf.format, @gpu.TextureFormat::Bgra8Unorm)
  fake_set_mode("__mbConfigMode", "ok")
  let tex_a = surface.get_current_texture()
  let tex_b = surface.get_current_texture()
  assert_false(tex_a.id != 0 && tex_b.id != 0 && tex_a.id == tex_b.id)
  surface.release()
  surface_unconfigured.release()
  let invalid_texture = surface_unconfigured.get_current_texture()
  assert_eq(invalid_texture.id, 0)
  let surface_unconfig = @js.canvas_context(fake_canvas()).unwrap()
  surface_unconfig.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Bgra8Unorm),
  )
  surface_unconfig.unconfigure()
  surface_unconfig.release()
  // device teardown cleans owned resources and per-device surfaces
  let surface_e = @js.canvas_context(fake_canvas()).unwrap()
  let surface_f = @js.canvas_context(fake_canvas()).unwrap()
  surface_e.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Bgra8Unorm),
  )
  surface_f.configure(
    @gpu.SurfaceConfiguration::new(device2, @gpu.TextureFormat::Bgra8Unorm),
  )
  device.destroy()
  device2.destroy()
  // unused-but-important handles are exercised via releases
  ext_source.release()
  ext1.release()
  ext2.release()
  bundle.release()
  bg.release()
  rp_layout.release()
  cp_layout.release()
  pl.release()
  bgl.release()
  shader.release()
  sampler.release()
  buffer.destroy()
  texture.destroy()
  qs.destroy()
  qs_bad.destroy()
  bad_texture.destroy()
  rp.release()
  cp.release()
  be.release()
  be2.release()
  let log = fake_calls()
  assert_true(log.contains("createShaderModule:18:hinted:hints2:layout"))
  assert_true(log.contains("createPipelineLayout:1:16"))
  assert_true(log.contains("createSampler:clamp-to-edge:1:u"))
  assert_true(log.contains("createComputePipeline:cs:top-u"))
  assert_true(log.contains("rp.getBindGroupLayout:0"))
  assert_true(log.contains("cp.getBindGroupLayout:1"))
  assert_true(log.contains("rpa.getBindGroupLayout:0"))
  assert_true(log.contains("createRenderPipelineAsync:rp"))
  assert_true(log.contains("createComputePipelineAsync:cp"))
  assert_true(log.contains("importExternalTexture:ext1:external-image:srgb"))
  assert_true(log.contains("createBindGroup:1:external-texture"))
  assert_true(
    log.contains("copyExternalImageToTexture:external-image:1,2:false"),
  )
  assert_true(
    log.contains("copyExternalImageToTexture:external-image:no-origin:true"),
  )
  assert_true(
    log.contains(
      "createRenderBundleEncoder:bundle:1:nulls-0:depth24plus:1:true:false",
    ),
  )
  assert_true(log.contains("bundle.setImmediates:0:2:offset-u:size-u"))
  assert_true(log.contains("bundle.setImmediates:0:2:offset-1:size-1"))
  assert_true(log.contains("bundle.draw:6"))
  assert_true(log.contains("bundle.setVertexBuffer:2:null"))
  assert_true(log.contains("bundle.finish:bundle"))
  assert_true(log.contains("bundle.finish:u"))
  assert_true(log.contains("beginRenderPass:1:nodepth:clear:oq:ts:100"))
  assert_true(log.contains("pass.setBindGroup:0:g:u32:4:start-1:length-2"))
  assert_true(log.contains("compute.setBindGroup:0:g:u32:2:start-0:length-2"))
  assert_true(log.contains("bundle.setBindGroup:2:g:u32:3:start-1:length-1"))
  assert_true(log.contains("pass.setBlendConstant:0.1,0.2,0.3,0.4"))
  assert_true(log.contains("pass.setStencilReference:7"))
  assert_true(log.contains("pass.beginOcclusionQuery:0"))
  assert_true(log.contains("pass.endOcclusionQuery"))
  assert_true(log.contains("pass.executeBundles:1"))
  assert_true(log.contains("pass.drawIndirect:16"))
  assert_true(log.contains("pass.drawIndexedIndirect:24"))
  assert_true(log.contains("pass.setImmediates:0:1:offset-u:size-u"))
  assert_true(log.contains("pass.setImmediates:0:2:offset-1:size-1"))
  assert_true(log.contains("pass.pushDebugGroup:pg"))
  assert_true(log.contains("pass.insertDebugMarker:pm"))
  assert_true(log.contains("pass.popDebugGroup"))
  assert_true(log.contains("beginComputePass:compute-extras:ts"))
  assert_true(log.contains("compute.dispatchWorkgroupsIndirect:16"))
  assert_true(log.contains("compute.setImmediates:0:1:offset-u:size-u"))
  assert_true(log.contains("compute.setImmediates:0:2:offset-1:size-1"))
  assert_true(log.contains("compute.pushDebugGroup:cg"))
  assert_true(log.contains("compute.insertDebugMarker:cm"))
  assert_true(log.contains("compute.popDebugGroup"))
  assert_true(log.contains("resolveQuerySet:0:2:8"))
  assert_true(log.contains("encoder.pushDebugGroup:eg"))
  assert_true(log.contains("encoder.insertDebugMarker:em"))
  assert_true(log.contains("encoder.popDebugGroup"))
  assert_true(
    log.contains(
      "configure:bgra8unorm:premultiplied:16:vf1:display-p3:extended",
    ),
  )
  assert_true(log.contains("getConfiguration"))
  assert_true(log.contains("device.destroy"))
  fake_clear_navigator()
}

///|
fn loose_adapter(gpu : @gpu.Gpu, out : Ref[@gpu.Adapter?]) -> Unit {
  gpu.request_adapter(on_done=fn(a) { out.val = a })
}

///|
extern "js" fn last_rp_u32_fields() -> String =
  #|() => {
  #|  const d = globalThis.__lastRpDesc;
  #|  if (!d) return 'none';
  #|  return d.depthStencil.stencilReadMask + ',' + d.depthStencil.stencilWriteMask + ',' + d.multisample.mask + ':' + (typeof d.depthStencil.stencilReadMask);
  #|}

///|
test "unsigned u32 descriptor fields reach WebGPU without Int32 sign extension" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter_ref.val.unwrap().request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("wgsl"),
  )
  let _ = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "u32-masks",
    layout: None,
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: None,
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: Some(
      @gpu.DepthStencilState::new(
        @gpu.TextureFormat::Depth24Plus,
        depth_write_enabled=true,
        depth_compare=@gpu.CompareFunction::GreaterEqual,
      ),
    ),
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  })
  assert_eq(last_rp_u32_fields(), "4294967295,4294967295,4294967295:number")
}

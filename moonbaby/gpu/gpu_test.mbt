// Node-side tests: a fake `navigator.gpu` records every call. The fake
// promises call their handlers synchronously so the whole clear/readback
// flow runs inside the test block.

///|
extern "js" fn fake_install() -> Unit =
  #|() => {
  #|  const calls = [];
  #|  globalThis.__mbCalls = calls;
  #|  globalThis.__mbAdapterMode = 'adapter';
  #|  globalThis.__mbDeviceMode = 'device';
  #|  globalThis.__mbMapMode = 'resolve';
  #|  const resolveWith = (v) => ({ then(cb, _errCb) { cb(v); }, catch(_cb) {} });
  #|  const rejectWith = (e) => ({ then(_cb, errCb) { if (errCb) errCb(e); }, catch(cb) { cb(e); } });
  #|  const fakeDevice = {
  #|    createCommandEncoder() {
  #|      calls.push('createCommandEncoder');
  #|      return {
  #|        beginRenderPass(desc) {
  #|          const c = desc.colorAttachments[0];
  #|          calls.push('beginRenderPass:' + c.clearValue.r + ',' + c.clearValue.g + ',' + c.clearValue.b + ',' + c.clearValue.a + ':' + c.loadOp + ':' + c.storeOp);
  #|          return { end() { calls.push('pass.end'); } };
  #|        },
  #|        copyTextureToBuffer(_src, dst, size) {
  #|          calls.push('copyTextureToBuffer:' + dst.bytesPerRow + ':' + size.width + 'x' + size.height);
  #|        },
  #|        finish() { calls.push('finish'); return 'command-buffer'; },
  #|      };
  #|    },
  #|    createTexture(desc) {
  #|      calls.push('createTexture:' + desc.size.width + 'x' + desc.size.height + ':' + desc.format + ':' + desc.usage);
  #|      return { createView() { calls.push('texture.createView'); return 'tex-view'; } };
  #|    },
  #|    createBuffer(desc) {
  #|      calls.push('createBuffer:' + desc.size + ':' + desc.usage);
  #|      return {
  #|        mapAsync(mode) {
  #|          calls.push('mapAsync:' + mode);
  #|          if (globalThis.__mbMapMode === 'reject') return rejectWith('map failed');
  #|          return resolveWith(undefined);
  #|        },
  #|        getMappedRange() {
  #|          calls.push('getMappedRange');
  #|          return new Uint8Array([51, 102, 153, 255, 0, 0, 0, 0]).buffer;
  #|        },
  #|        unmap() { calls.push('unmap'); },
  #|      };
  #|    },
  #|    queue: { submit(buf) { calls.push('submit:' + buf); } },
  #|  };
  #|  const fakeAdapter = {
  #|    requestDevice() {
  #|      calls.push('requestDevice');
  #|      const m = globalThis.__mbDeviceMode;
  #|      if (m === 'null') { return resolveWith(null); }
  #|      if (m === 'reject') { return rejectWith('device failed'); }
  #|      return resolveWith(fakeDevice);
  #|    },
  #|  };
  #|  const fakeGpu = {
  #|    getPreferredCanvasFormat() { calls.push('getPreferredCanvasFormat'); return 'bgra8unorm'; },
  #|    requestAdapter() {
  #|      calls.push('requestAdapter');
  #|      const m = globalThis.__mbAdapterMode;
  #|      if (m === 'null') { return resolveWith(null); }
  #|      if (m === 'reject') { return rejectWith('adapter failed'); }
  #|      return resolveWith(fakeAdapter);
  #|    },
  #|  };
  #|  const fakeCtx = {
  #|    configure(d) { calls.push('configure:' + d.format + ':' + d.alphaMode); },
  #|    getCurrentTexture() { calls.push('getCurrentTexture'); return { createView() { calls.push('canvas.createView'); return 'canvas-view'; } }; },
  #|  };
  #|  globalThis.__mbCanvas = { getContext(kind) { calls.push('getContext:' + kind); return fakeCtx; } };
  #|  globalThis.__mbNullCanvas = { getContext(kind) { calls.push('nullCanvas.getContext:' + kind); return null; } };
  #|  Object.defineProperty(globalThis, 'navigator', { value: { gpu: fakeGpu }, configurable: true });
  #|}

///|
extern "js" fn fake_clear_navigator() -> Unit = "() => { Object.defineProperty(globalThis, 'navigator', { value: {}, configurable: true }); }"

///|
extern "js" fn fake_canvas() -> @js.JsValue = "() => globalThis.__mbCanvas"

///|
extern "js" fn fake_null_canvas() -> @js.JsValue = "() => globalThis.__mbNullCanvas"

///|
extern "js" fn fake_calls() -> String = "() => globalThis.__mbCalls.join('|')"

///|
extern "js" fn fake_set_adapter_mode(mode : String) -> Unit = "(m) => { globalThis.__mbAdapterMode = m; }"

///|
extern "js" fn fake_set_device_mode(mode : String) -> Unit = "(m) => { globalThis.__mbDeviceMode = m; }"

///|
extern "js" fn fake_set_map_mode(mode : String) -> Unit = "(m) => { globalThis.__mbMapMode = m; }"

///|
test "navigator_gpu is None without WebGPU" {
  fake_clear_navigator()
  assert_true(@gpu.navigator_gpu() is None)
}

///|
test "canvas clear flow with a fake GPU" {
  fake_install()
  let gpu = @gpu.navigator_gpu().unwrap()
  assert_eq(gpu.preferred_canvas_format(), "bgra8unorm")
  assert_true(@gpu.canvas_context(fake_null_canvas()) is None)
  let ctx = @gpu.canvas_context(fake_canvas()).unwrap()
  let done : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(adapter) {
    let adapter = adapter.unwrap()
    adapter.request_device(on_done=fn(device) {
      let device = device.unwrap()
      ctx.configure(device, gpu.preferred_canvas_format())
      let view = ctx.current_texture_view()
      let encoder = device.create_command_encoder()
      let pass = encoder.begin_clear_pass(view, 0.2, 0.4, 0.6, 1.0)
      pass.end()
      device.queue().submit(encoder.finish())
      done.val = true
    })
  })
  assert_true(done.val)
  let log = fake_calls()
  assert_true(log.contains("getContext:webgpu"))
  assert_true(log.contains("requestAdapter"))
  assert_true(log.contains("requestDevice"))
  assert_true(log.contains("getPreferredCanvasFormat"))
  assert_true(log.contains("configure:bgra8unorm:premultiplied"))
  assert_true(log.contains("getCurrentTexture"))
  assert_true(log.contains("canvas.createView"))
  assert_true(log.contains("beginRenderPass:0.2,0.4,0.6,1:clear:store"))
  assert_true(log.contains("pass.end"))
  assert_true(log.contains("submit:command-buffer"))
  fake_clear_navigator()
}

///|
test "texture readback flow with a fake GPU" {
  fake_install()
  let gpu = @gpu.navigator_gpu().unwrap()
  let pixels : Ref[(Int32, Int32, Int32, Int32)] = { val: (0, 0, 0, 0), }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) {
      let device = device.unwrap()
      let texture = device.create_texture(
        1,
        1,
        "rgba8unorm",
        @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
      )
      let buffer = device.create_buffer(
        256,
        @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
      )
      let encoder = device.create_command_encoder()
      let pass = encoder.begin_clear_pass(
        texture.create_view(),
        0.2,
        0.4,
        0.6,
        1.0,
      )
      pass.end()
      encoder.copy_texture_to_buffer(texture, buffer, 256, 1, 1)
      device.queue().submit(encoder.finish())
      buffer.map_async_read(fn() {
        let bytes = buffer.mapped_bytes()
        pixels.val = (
          bytes[0].to_int(),
          bytes[1].to_int(),
          bytes[2].to_int(),
          bytes[3].to_int(),
        )
        buffer.unmap()
      })
    })
  })
  assert_eq(pixels.val, (51, 102, 153, 255))
  let log = fake_calls()
  assert_true(log.contains("createTexture:1x1:rgba8unorm:17"))
  assert_true(log.contains("texture.createView"))
  assert_true(log.contains("createBuffer:256:9"))
  assert_true(log.contains("copyTextureToBuffer:256:1x1"))
  assert_true(log.contains("mapAsync:1"))
  assert_true(log.contains("getMappedRange"))
  assert_true(log.contains("unmap"))
  fake_clear_navigator()
}

///|
test "null adapter, null device and rejection callbacks" {
  fake_install()
  let gpu = @gpu.navigator_gpu().unwrap()
  // null adapter
  fake_set_adapter_mode("null")
  let saw_none : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(adapter) { saw_none.val = adapter is None })
  assert_true(saw_none.val)
  // rejected adapter
  fake_set_adapter_mode("reject")
  let adapter_error : Ref[String] = { val: "", }
  let adapter_resolved : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(_) { adapter_resolved.val = true }, on_error=fn(
    e,
  ) {
    adapter_error.val = @js.JsValue::as_string(e)
  })
  assert_eq(adapter_error.val, "adapter failed")
  assert_false(adapter_resolved.val)
  // null device
  fake_set_adapter_mode("adapter")
  fake_set_device_mode("null")
  let device_none : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) { device_none.val = device is None })
  })
  assert_true(device_none.val)
  // rejected device
  fake_set_device_mode("reject")
  let device_error : Ref[String] = { val: "", }
  let device_resolved : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(_) { device_resolved.val = true }, on_error=fn(
      e,
    ) {
      device_error.val = @js.JsValue::as_string(e)
    })
  })
  assert_eq(device_error.val, "device failed")
  assert_false(device_resolved.val)
  fake_clear_navigator()
}

///|
test "mapAsync rejection calls on_error and not on_done" {
  fake_install()
  fake_set_map_mode("reject")
  let gpu = @gpu.navigator_gpu().unwrap()
  let mapped : Ref[Bool] = { val: false, }
  let map_error : Ref[String] = { val: "", }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) {
      let buffer = device
        .unwrap()
        .create_buffer(
          256,
          @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
        )
      buffer.map_async_read(fn() { mapped.val = true }, on_error=fn(e) {
        map_error.val = @js.JsValue::as_string(e)
      })
    })
  })
  assert_false(mapped.val)
  assert_eq(map_error.val, "map failed")
  fake_clear_navigator()
}

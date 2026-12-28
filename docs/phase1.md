# Modern Pipeline Foundation & Observability

## Objective
Establish a complete, debuggable vertical slice using **C++20, Vulkan 1.4 (`vk::raii`), Slang, Meson, and RenderDoc**, culminating in a first-person camera visualizing world-space ray directions on a fullscreen triangle.

> **Explicitly Out of Scope:** Ocean math, Gerstner waves, sand terrain, water shading, and physics. Do not add any rendering features beyond ray-direction visualization.

---

## 1. Deliverables (Single-Step Milestones)
Implement and verify these steps strictly one turn at a time:

1. **Build System & Toolchain Skeleton (`meson.build`)**
   - Initialize Meson WrapDB dependencies (`subprojects/glfw.wrap`, `subprojects/glm.wrap`, `subprojects/vulkan-memory-allocator.wrap`) configured for static linking, and add `.gitignore` rules for `build/`, `subprojects/*/`, and `subprojects/packagecache/`.
   - Configure C++20, Ninja backend, `warning_level=3`, and precompiled header (PCH) for `vulkan/vulkan_raii.hpp`.
   - Set global `cpp_args`: `-DVULKAN_HPP_NO_STRUCT_CONSTRUCTORS`, `-DGLM_FORCE_DEPTH_ZERO_TO_ONE`, `-DGLM_FORCE_RADIANS`, plus Windows-conditional `-DNOMINMAX`, `-DWIN32_LEAN_AND_MEAN`, and MSVC `/utf-8`.
   - Add Meson `custom_target` invoking `slangc` (`-target spirv -profile spirv_1_6 -emit-spirv-directly -fvk-use-scalar-layout -I shaders -g2 -O0` in debug) with `-depfile` dependency tracking, placing compiled `.spv` files alongside the executable's `shaders/` directory.
   - Add root `vk_layer_settings.txt` enabling Synchronization Validation (`validate_sync = true`).
2. **Vulkan 1.4 Core & Hard Validation Gate**
   - Initialize `vk::raii::Instance`, `VK_EXT_debug_utils` messenger, `PhysicalDevice`, `Device` (enabling Vulkan 1.4 core features: `dynamicRendering`, `synchronization2`, `scalarBlockLayout`), Graphics/Present `Queue`, and Swapchain.
   - Initialize VMA inside a minimal RAII wrapper to lock in member destruction order early (`device.waitIdle()` -> resources -> VMA -> `Device`).
   - Wire the Debug Messenger callback to increment an atomic counter on any `Warning` or `Error`, forcing `EXIT_FAILURE` on shutdown if non-zero.
   - Name all created Vulkan objects (`Queue`, `Swapchain` images/views, `Pipeline`) via `setDebugUtilsObjectNameEXT`.
3. **Frames-in-Flight Loop & Dynamic Rendering**
   - Implement the render loop with `MAX_FRAMES_IN_FLIGHT = 2` using `cmd.pipelineBarrier2`, `cmd.beginRendering`/`endRendering`, and `queue.submit2`.
   - Wrap the main render pass in colored `beginDebugUtilsLabelEXT` / `endDebugUtilsLabelEXT` markers.
   - Support CLI argument `--frames N` (render `N` frames and exit cleanly) for automated smoke testing.
4. **Modular Slang Fullscreen Triangle & Push Constants**
   - Split shaders into at least two files (e.g., `shaders/camera.slang` module imported by `shaders/fullscreen.slang`) to prove Slang module compilation and `depfile` tracking work.
   - Load compiled `.spv` files relative to the executable directory (cross-platform Win11/Linux helper) so packaged builds work from any working directory.
   - Render a vertex-less fullscreen triangle (3 vertices via `SV_VertexID`, no vertex buffer).
   - Pass camera state (`position`, basis vectors or inverse view-projection, `fov`, `aspect`, `time`) via Vulkan 1.4 Push Constants (Scalar Block Layout).
   - Output normalized world-space ray direction as RGB (`rayDir * 0.5 + 0.5`) to visually confirm coordinate conventions.
5. **First-Person & Third-Person Camera (`class Camera`) + Pure Math/Layout Tests**
   - Implement a `Camera` class (following `CLAUDE.md` C++20 class layout, `m_`-prefixed members, Doxygen comments, no in-body comments, internal math in radians, right-handed Y-up) supporting runtime mode toggling (e.g., `C` or `Tab`):
     - **First-Person (Free-Look):** `WASD` + `Q`/`E` movement and mouse-look (yaw/pitch with pitch clamping below $\pm\frac{\pi}{2}$) scaled by frame delta time.
     - **Third-Person (Orbit):** Orbits around a focus target (defaulting to `(0, 0, 0)` in Phase 1, designed to later follow the buoyancy sphere in Phase 4). Mouse movement controls azimuth/elevation (clamped to prevent gimbal lock), scroll wheel adjusts orbit distance (clamped to `[minDistance, maxDistance]`), and `WASD` pans the focus target.
     - **Seamless Mode Switching:** Switching between modes preserves a consistent view direction and valid orthonormal basis (`right`, `up`, `forward`).
   - Add unit tests in `tests/` verifying:
     - Compile-time `static_assert` on `sizeof` and `offsetof` for the Push Constant struct.
     - **First-Person sanity:** Default orientation center ray points `-Z`, right is `+X`, up is `+Y`, and Vulkan Y-down clip space is properly compensated.
     - **Third-Person orbit invariants:** Camera `position` maintains exact `distance` from `target`, `forward` always points toward `target`, elevation/distance clamping holds, and mode switching produces unit-length orthogonal basis vectors.

---

## 2. CPU-GPU Synchronization Acceptance Criteria
Before Phase 1 is considered complete, the renderer and `docs/architecture.md` must match this exact synchronization model:

- **Frames-in-Flight (`MAX_FRAMES_IN_FLIGHT = 2`):**
  - Per-frame resources: `CommandPool`/`CommandBuffer`, `imageAvailableSemaphore`, `inFlightFence` (created signaled).
  - Per-swapchain-image resources: `renderFinishedSemaphore` (indexed by acquired `imageIndex` to prevent swapchain semaphore-reuse validation errors).
- **Per-Frame Execution Order:**
  1. CPU waits on `inFlightFence` (ensures GPU finished using this frame slot's command buffer).
  2. `acquireNextImage` signals `imageAvailableSemaphore` when the swapchain image is ready.
  3. Reset `inFlightFence` and record command buffer.
  4. `queue.submit2`:
     - Wait: `imageAvailableSemaphore` at `ColorAttachmentOutput`.
     - Signal: `renderFinishedSemaphore[imageIndex]` at `ColorAttachmentOutput`.
     - Signal: `inFlightFence`.
  5. `presentKHR`: waits on `renderFinishedSemaphore[imageIndex]`.
- **Image Layout Transitions (`cmd.pipelineBarrier2`):**
  - **Pre-render:** `Undefined` -> `ColorAttachmentOptimal` (`TopOfPipe` / `None` -> `ColorAttachmentOutput` / `ColorAttachmentWrite`).
  - **Post-render:** `ColorAttachmentOptimal` -> `PresentSrcKHR` (`ColorAttachmentOutput` / `ColorAttachmentWrite` -> `BottomOfPipe` / `None`).
- **Architecture Doc Sync:** `docs/architecture.md` contains a Mermaid sequence/flow diagram documenting this 1-frame CPU-GPU lifecycle.

---

## 3. Automated Verification Gate
Every milestone must pass all three commands:
- [ ] `meson compile -C build` succeeds with zero warnings; editing `shaders/camera.slang` automatically triggers recompilation of `shaders/fullscreen.slang`.
- [ ] `meson test -C build` passes all struct layout and camera math tests.
- [ ] `./build/ocean --frames 5` exits with code `0` and **zero** Validation Layer / Synchronization Validation messages.

---

## 4. RenderDoc Inspection Checklist (Manual Sign-Off)
Capture one frame of `./build/ocean` in RenderDoc and verify all items before moving to Phase 2:

- [ ] **Event Browser & Labels:** Colored debug region wraps the main pass; `vkCmdPipelineBarrier2` and `vkCmdBeginRendering` are visible (zero legacy `vkCmdBeginRenderPass` calls).
- [ ] **Object Naming:** Swapchain Images, ImageViews, Pipeline, and Queue show readable custom names instead of raw hex handles.
- [ ] **Image Layouts:** Confirm swapchain image transitions cleanly from `UNDEFINED` -> `COLOR_ATTACHMENT_OPTIMAL` -> `PRESENT_SRC_KHR`.
- [ ] **Push Constants (Scalar Layout):** Inspect *Pipeline State -> Push Constants*; confirm camera position, direction vectors, and `time` match CPU values with exact byte alignment.
- [ ] **Slang Source Stepping:** Right-click a pixel in *Texture Viewer -> Debug Pixel*; confirm RenderDoc steps through original `.slang` source lines and local variables (e.g., `rayDir`) are readable (not `optimized out`).
- [ ] **Coordinate Verification:** Looking forward (`-Z`), up (`+Y`), and right (`+X`) produces the expected RGB ray-direction colors, proving right-handed Y-up world space and Vulkan Y-down clip space compensation are correct.

---

## 5. Learning & Writing Outputs
- **Repo (`docs/architecture.md`):** Mermaid diagram of the CPU-GPU synchronization flow.
- **Notion:** Annotated breakdown of `Fence` vs. `Semaphore` vs. `pipelineBarrier2`, plus RenderDoc screenshots from Section 4.
- **Medium #1 Draft:** *"Modern Vulkan 1.4 + Slang + C++20 + Meson Setup & Debugging with RenderDoc"*.

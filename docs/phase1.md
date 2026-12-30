# Modern Pipeline Foundation & Observability

## Objective
Establish a complete, debuggable vertical slice using **C++20, Vulkan 1.4 (`vk::raii`), Slang, Meson, and RenderDoc**, culminating in a first-person camera visualizing world-space ray directions on a fullscreen triangle.

> **Explicitly Out of Scope:** Ocean math, Gerstner waves, sand terrain, water shading, and physics. Do not add any rendering features beyond ray-direction visualization.

---

## 1. Deliverables (Steps)
Implement and verify these steps strictly one turn at a time.

1. **Build System & Toolchain Skeleton**
   - Initialize Meson WrapDB dependencies (`subprojects/glfw.wrap`, `subprojects/glm.wrap`, `subprojects/vulkan-memory-allocator.wrap`) configured for static linking, and add `.gitignore` rules for `build/`, `subprojects/*/`, and `subprojects/packagecache/`.
   - Isolate `#define VMA_IMPLEMENTATION` inside a dedicated `src/vma_impl.cpp` translation unit to keep warning suppression strictly scoped.
   - Configure C++20, Ninja backend, `warning_level=3`, and precompiled header (PCH) for `vulkan/vulkan_raii.hpp`.
   - Set global `cpp_args`: `-DVULKAN_HPP_NO_STRUCT_CONSTRUCTORS`, `-DGLM_FORCE_DEPTH_ZERO_TO_ONE`, `-DGLM_FORCE_RADIANS`, plus Windows-conditional `-DNOMINMAX`, `-DWIN32_LEAN_AND_MEAN`, and MSVC `/utf-8`.
   - Add Meson `custom_target` invoking `slangc` (`-target spirv -profile spirv_1_6 -emit-spirv-directly -fvk-use-scalar-layout -I shaders -g2 -O0` in debug) with `-depfile` dependency tracking, placing compiled `.spv` files alongside the executable's `shaders/` directory.
   - Add root `vk_layer_settings.txt` enabling Synchronization Validation (`validate_sync = true`), and configure Meson to copy it into `build/` so validation settings stay active whether launched from the repo root or from RenderDoc.
   - Include a minimal compilable `src/main.cpp` stub and a dummy `.slang` shader to verify C++ compilation and `slangc` `depfile` tracking end-to-end.

2. **Window, Surface, Vulkan 1.4 Context & VMA**
   - Initialize GLFW, create the window, and enable `glfwGetRequiredInstanceExtensions()` when creating `vk::raii::Instance` and the `VK_EXT_debug_utils` messenger.
   - Create `vk::raii::SurfaceKHR` (converting to raw C handles strictly at the GLFW boundary) before selecting the `PhysicalDevice` so queue family presentation support (`getSurfaceSupportKHR`) can be verified cleanly.
   - Select `PhysicalDevice` and create `Device` (enabling `VK_KHR_swapchain` plus Vulkan 1.4 core features: `dynamicRendering`, `synchronization2`, `scalarBlockLayout`) and the Graphics/Present `Queue`.
   - Initialize VMA inside a minimal RAII wrapper to lock in strict reverse-destruction order early (`device.waitIdle()` -> GPU resources -> VMA -> `Device` -> `SurfaceKHR` -> `Instance`). Confirm WrapDB provides VMA 3.2+ for Vulkan 1.4 compatibility, and explicitly populate `VmaVulkanFunctions` (`vkGetInstanceProcAddr` / `vkGetDeviceProcAddr`) from `vk::raii`'s dynamic dispatcher.
   - Wire the Debug Messenger callback to increment an atomic counter on any `Warning` or `Error`, forcing `EXIT_FAILURE` on shutdown if non-zero.

3. **Swapchain, Resize Handling & Debug Object Naming**
   - Create the Swapchain (preferring `vk::Format::eB8G8R8A8Srgb` or `eR8G8B8A8Srgb` with `vk::ColorSpaceKHR::eSrgbNonlinear`) and Swapchain `ImageView`s with clean teardown/recreation support. Handle window minimization by blocking on `glfwWaitEvents()` whenever `glfwGetFramebufferSize` reports `0x0` before recreating the swapchain.
   - Add a helper for `setDebugUtilsObjectNameEXT` and assign readable custom names to all created Vulkan objects (`Queue`, `Swapchain` images/views, and later `Pipeline`).

4. **Frames-in-Flight Loop & Dynamic Rendering**
   - Implement the render loop with `MAX_FRAMES_IN_FLIGHT = 2` using `cmd.pipelineBarrier2`, `cmd.beginRendering`/`endRendering` (clearing the swapchain image to a solid color first; no graphics pipeline yet), and `queue.submit2`.
   - Wrap the main render pass in colored `beginDebugUtilsLabelEXT` / `endDebugUtilsLabelEXT` markers.
   - Support CLI argument `--frames N` (render `N` frames and exit cleanly) to activate the automated smoke test gate.

5. **Modular Slang Fullscreen Triangle & Push Constants**
   - Split shaders into at least two files (`shaders/camera.slang` module imported by `shaders/fullscreen.slang`) to prove Slang module compilation and `depfile` incremental rebuilds.
   - Compile `shaders/fullscreen.slang` into a single `.spv` containing both vertex and fragment `[shader(...)]` entry points (supported natively by `-emit-spirv-directly`).
   - Load compiled `.spv` files relative to the executable directory (cross-platform Windows 11 / Linux helper) so packaged builds work from any working directory.
   - Create the Graphics Pipeline (Dynamic Rendering, no vertex buffer) and render a vertex-less fullscreen triangle (3 vertices via `SV_VertexID`).
   - Pass a **hardcoded static camera** state (`position`, orthonormal basis vectors, `fov`, `aspect`, `time`) via Vulkan 1.4 Push Constants (Scalar Block Layout) — do NOT wire interactive input in this step.
   - Output normalized world-space ray direction as RGB (`rayDir * 0.5 + 0.5`) to visually confirm coordinate conventions.

6. **First-Person Camera Math & Pure Unit Tests**
   - Implement a pure CPU `class Camera` (no GLFW/Vulkan coupling; following `CLAUDE.md` C++20 class layout, `m_`-prefixed members, Doxygen comments, no in-body comments, internal math in radians, right-handed Y-up):
     - Free-look movement (`WASD` + `Q`/`E` local/world axes) and mouse-look (yaw/pitch with pitch clamping below $\pm\frac{\pi}{2}$) scaled by frame delta time.
     - Exposes Push Constant camera payload matching Slang's scalar layout.
   - Add unit tests in `tests/` verifying:
     - Compile-time `static_assert` on `sizeof` and `offsetof` for the Push Constant struct.
     - **Coordinate & Ray Sanity:** Default orientation center ray points `-Z`, right is `+X`, up is `+Y`, basis vectors remain unit-length and orthogonal after yaw/pitch updates, pitch clamping holds, and Vulkan Y-down clip space is properly compensated.

7. **GLFW Input Wiring, Architecture Docs & RenderDoc Sign-Off**
   - Wire GLFW keyboard/mouse polling and frame delta time into `class Camera`, replacing the hardcoded static camera Push Constants from Step 5.
   - Document the 1-frame CPU-GPU lifecycle in `docs/architecture.md` using a Mermaid diagram matching Section 2.
   - Complete the manual RenderDoc inspection checklist in Section 4.

---

## 2. CPU-GPU Synchronization Acceptance Criteria
Before Phase 1 is considered complete, the renderer and `docs/architecture.md` must match this exact synchronization model:

- **Frames-in-Flight (`MAX_FRAMES_IN_FLIGHT = 2`):**
  - Per-frame resources: `CommandPool`/`CommandBuffer`, `imageAvailableSemaphore`, `inFlightFence` (created signaled).
  - Per-swapchain-image resources: `renderFinishedSemaphore` (indexed by acquired `imageIndex` to prevent swapchain semaphore-reuse validation errors).
- **Per-Frame Execution Order:**
  1. CPU waits on `inFlightFence` (ensures GPU finished using this frame slot's command buffer).
  2. `acquireNextImage` signals `imageAvailableSemaphore` when the swapchain image is ready. If it returns `VK_ERROR_OUT_OF_DATE_KHR`, call `device.waitIdle()`, recreate the swapchain, and return early **before** resetting `inFlightFence` (prevents deadlocks on resize).
  3. Reset `inFlightFence` and record command buffer.
  4. `queue.submit2`:
     - Wait: `imageAvailableSemaphore` at `ColorAttachmentOutput`.
     - Signal: `renderFinishedSemaphore[imageIndex]` at `AllCommands` (ensures the post-render layout transition completes before presentation).
     - Signal: `inFlightFence`.
  5. `presentKHR`: waits on `renderFinishedSemaphore[imageIndex]`.
- **Image Layout Transitions (`cmd.pipelineBarrier2`):**
  - **Pre-render:** `Undefined` -> `ColorAttachmentOptimal` (`ColorAttachmentOutput` / `None` -> `ColorAttachmentOutput` / `ColorAttachmentWrite`) — `srcStageMask` matches `imageAvailableSemaphore` wait stage to chain the acquire dependency cleanly.
  - **Post-render:** `ColorAttachmentOptimal` -> `PresentSrcKHR` (`ColorAttachmentOutput` / `ColorAttachmentWrite` -> `None` / `None`) — downstream synchronization is handed off to the `AllCommands` signal of `renderFinishedSemaphore[imageIndex]`.
- **Architecture Doc Sync:** `docs/architecture.md` contains a Mermaid sequence/flow diagram documenting this 1-frame CPU-GPU lifecycle.

---

## 3. Automated Verification Gate
Every step PR must pass all applicable commands before merging into `dev` (and `dev` merges into `main` once Phase 1 is complete):
- [ ] `meson compile -C build` succeeds with zero warnings; editing `shaders/camera.slang` automatically triggers recompilation of `shaders/fullscreen.slang` (from Step 5 onward).
- [ ] `meson test -C build` passes all struct layout and camera math tests (from Step 6 onward).
- [ ] `./build/ocean --frames 5` exits with code `0` and **zero** Validation Layer / Synchronization Validation messages (from Step 4 onward).

---

## 4. RenderDoc Inspection Checklist (Manual Sign-Off)
Capture one frame of `./build/ocean` in RenderDoc (with Working Directory set to the repo root or `build/` containing `vk_layer_settings.txt`) and verify all items before moving to Phase 2:

- [ ] **Event Browser & Labels:** Colored debug region wraps the main pass; `vkCmdPipelineBarrier2` and `vkCmdBeginRendering` are visible (zero legacy `vkCmdBeginRenderPass` calls).
- [ ] **Object Naming:** Swapchain Images, ImageViews, Pipeline, and Queue show readable custom names instead of raw hex handles.
- [ ] **Image Layouts:** Confirm swapchain image transitions cleanly from `UNDEFINED` -> `COLOR_ATTACHMENT_OPTIMAL` -> `PRESENT_SRC_KHR`.
- [ ] **Push Constants (Scalar Layout):** Inspect *Pipeline State -> Push Constants*; confirm camera position, direction vectors, and `time` match CPU values with exact byte alignment.
- [ ] **Slang Source Stepping:** Right-click a pixel in *Texture Viewer -> Debug Pixel*; confirm RenderDoc steps through original `.slang` source lines and local variables (e.g., `rayDir`) are readable (not `optimized out`). If RenderDoc cannot resolve imported `.slang` module paths with `-g2`, switch debug flags to `-g3` to embed source directly in SPIR-V.
- [ ] **Coordinate Verification:** Looking forward (`-Z`), up (`+Y`), and right (`+X`) produces the expected RGB ray-direction colors, proving right-handed Y-up world space and Vulkan Y-down clip space compensation are correct. *(Note: with an `SRGB` swapchain, `0.5` linear appears brighter on screen due to hardware sRGB encoding, while RenderDoc's pixel float inspector shows linear values.)*

---

## 5. Learning & Writing Outputs
- **Repo (`docs/architecture.md`):** Mermaid diagram of the CPU-GPU synchronization flow.
- **Notion:** Annotated breakdown of `Fence` vs. `Semaphore` vs. `pipelineBarrier2`, plus RenderDoc screenshots from Section 4.
- **Medium #1 Draft:** *"Modern Vulkan 1.4 + Slang + C++20 + Meson Setup & Debugging with RenderDoc"*.

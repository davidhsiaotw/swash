## Directory Structure
- `src/` — C++20 source code (Vulkan 1.4 renderer, camera, CPU physics).
- `shaders/` — Slang source code (`.slang` modules, tracked in Git).
- `subprojects/` — Meson WrapDB dependency manifests (`*.wrap` tracked in Git; downloaded source folders and `packagecache/` gitignored).
- `tests/` — Lightweight pure math/physics unit tests (e.g., derivative checks, buoyancy stability).
- `assets/` — Runtime static assets only (textures, noise maps, fonts; omit until needed).
- `docs/` — Active phase goal file (updated at the start of each phase) and system / CPU-GPU architecture diagrams written in **Mermaid** inside `.md` files (e.g., `docs/architecture.md`).
- `research/` — Graphics algorithm & math reference notes.
- `analysis/` — RenderDoc debugging logs & architectural deep dives (store screenshots in `analysis/assets/`).
- `build/` — Meson build artifacts, including compiled `.spv` shaders (gitignored).

## Tech Stack & Build Commands
- **Language & Build:** C++20, Meson + Ninja (`meson.build`), cross-platform targeting **Windows 11 (MSVC/Clang)** and **Linux (GCC/Clang)**.
  - Use Meson's built-in `warning_level=3` (avoid hardcoding GCC-only warning flags) and use a precompiled header (PCH) for `vulkan/vulkan_raii.hpp`.
  - Define `-DVULKAN_HPP_NO_STRUCT_CONSTRUCTORS`, `-DGLM_FORCE_DEPTH_ZERO_TO_ONE`, and `-DGLM_FORCE_RADIANS` globally via Meson `cpp_args` (never ad-hoc `#define` inside headers).
  - On Windows (`host_machine.system() == 'windows'`), also define `-DNOMINMAX` and `-DWIN32_LEAN_AND_MEAN`; on MSVC, add `/utf-8`.
- **Graphics API:** Vulkan 1.4 via `vulkan/vulkan_raii.hpp` (`vk::raii`). System Vulkan SDK provides headers, Validation Layers, and `slangc`.
- **Shaders:** Slang (`.slang`), compiled to SPIR-V 1.6 via `slangc` directly inside Meson (`custom_target` using `-I shaders` and Meson's `depfile` parameter with `slangc -depfile` for automatic module dependency tracking).
- **Dependencies (Meson WrapDB):** Manage `glfw`, `glm`, and `vulkan-memory-allocator` via `subprojects/*.wrap` (`meson wrap install ...`), preferring static subproject linking so release artifacts have zero third-party `.dll`/`.so` dependencies beyond the system Vulkan driver.
- **Portable Asset/Shader Paths:** Resolve runtime `.spv` shader paths relative to the executable's directory (via `GetModuleFileNameW` on Windows and `/proc/self/exe` on Linux), never hardcoded relative to the current working directory.
- **Build, Test & Verify Commands:**
  - Configure: `meson setup build`
  - Compile (C++ and Slang shaders): `meson compile -C build`
  - Unit tests (math/physics): `meson test -C build`
  - Smoke test (must exit 0 with zero validation errors/warnings): `./build/ocean --frames 5` (or `.\build\ocean.exe --frames 5` on Windows)

## Vulkan 1.4 & C++20 Engineering Rules
- **Modern C++20 Style:**
  - **Initialization & Types:** Prefer `{}` for explicit-type variables and member defaults (`float m_time{};`); use `=` for `auto`/structured bindings/simple loop counters, and `()` for container size constructors. Prefer `std::format`, `std::string_view`/`std::span` for non-owning views, `std::ssize()` for signed index math, and `PascalCase` for type aliases.
  - **Structs vs. Classes:** Use `struct` for plain public data (no access specifiers). Use `class` for invariants with `m_`-prefixed private data members, `explicit` single-argument constructors, and meaningful behavioral methods instead of boilerplate getters/setters.
  - **Class Layout:** Order sections `public` → `protected` → `private`, and within sections: types/aliases → static constants → factories → constructors/assignment/destructor → methods → data members (keeping Vulkan/VMA data members in strict reverse-destruction order).
- **Comments & Documentation:**
  - **No comments inside function bodies** — keep functions focused and self-documenting through clear naming.
  - **Avoid unnecessary line breaks in comments:** Keep brief descriptions on a single line (e.g., `/// @brief ...` or `/** @brief ... */`) and do not arbitrarily wrap short comments across multiple lines. Only use multi-line Doxygen blocks (`/** ... */` with `@brief`, `@param`, `@return`) when documenting non-trivial parameters, return values, or preconditions.
  - **Slang:** Document public functions, structs, and entry points with concise `///` Markdown doc comments above their declarations, keeping them single-line whenever possible.
- **Vulkan API Style:**
  - Use **`vulkan/vulkan_raii.hpp` (`vk::raii`)** exclusively, with C++20 designated initializers (e.g., `vk::BufferCreateInfo{ .size = ..., .usage = ... }`).
  - Convert to raw C handles explicitly via `static_cast<Vk...>(*handle)` **ONLY** at the GLFW and VMA boundaries. Do NOT mix raw C Vulkan calls into renderer logic.
- **Vulkan 1.4 Core Features (Required):**
  - Use **Dynamic Rendering** (`cmd.beginRendering(...)` / `cmd.endRendering()`).
  - Use **Synchronization2** (`cmd.pipelineBarrier2(...)`, `queue.submit2(...)`).
  - Use **Push Descriptors** where appropriate, and leverage Vulkan 1.4's expanded Push Constants (up to 256 bytes) for per-frame camera/time data.
  - Enable **`scalarBlockLayout`** on the logical device and compile all Slang shaders with `-fvk-use-scalar-layout`.
- **Strictly Forbidden (Legacy Vulkan):** Do NOT use `vk::raii::RenderPass`, `vk::raii::Framebuffer`, or legacy `cmd.pipelineBarrier(...)`.
- **Memory & Lifetime:**
  - Use **VMA** for all GPU buffer and image allocations; wrap VMA allocations in minimal RAII structs. Never write a custom GPU allocator.
  - No raw `new`/`delete`. Declare class members in strict dependency order so C++ reverse-order destruction guarantees all GPU resources and VMA allocations are destroyed before `vmaDestroyAllocator` and `vk::raii::Device` (with `device.waitIdle()` before teardown).
- **CPU/GPU Struct Layout (Scalar Block Layout):**
  - Rely on natural C++ scalar layout matching Slang's `-fvk-use-scalar-layout` (no artificial `std140`/`std430` `alignas(16)` padding needed for `glm::vec3`).
  - Every struct shared between C++20 and Slang MUST include compile-time `static_assert(sizeof(...) == ...)` and `offsetof(...)` checks verifying its exact byte layout.
- **Error Handling:** Let `vk::raii` throw `vk::SystemError` on Vulkan failures; wrap C-boundary calls (VMA/GLFW) in a `VK_CHECK(...)` macro logging file, line, and stringified `VkResult`.

## Unit Testing Rules (Math & Physics Only)
- **Scope:** Write lightweight tests in `tests/` ONLY for pure CPU-side math and physics logic:
  - **Analytic vs. Numeric Derivatives:** Verify Gerstner wave analytic partial derivatives against finite differences (tolerance < `1e-4`).
  - **Physics Stability:** Verify sphere buoyancy converges to expected equilibrium depth without `NaN` or divergence.
  - **Memory Layout:** Enforce CPU/GPU struct sizes and offsets at compile time via `static_assert`.
- **No GPU Rendering Tests:** Do NOT write unit tests for Vulkan pipelines or pixel output. GPU correctness is verified via Validation Layers, `--frames 5` smoke tests, and RenderDoc.

## Coordinate System & Math Conventions
- **World Space:** Right-handed, **Y-up** (`+X` right, `+Y` up, `-Z` forward).
- **Vulkan Clip Space:** Y-down, depth range `[0, 1]`. Document clearly if Reversed-Z is enabled.
- **Units:** Meters (m) for distance/height, seconds (s) for time, **radians** for all internal C++, GLM, and shader math (convert to/from degrees only at UI, config, or logging boundaries).
- **Shader Modularity:** Organize Slang code in `shaders/` using `module` and `import` rather than monolithic files.

## RenderDoc & Observability Contract
- **Validation Layers & Hard Gate:**
  - Always enable `VK_LAYER_KHRONOS_validation` with **Synchronization Validation** (`validate_sync = true`, configured via `VK_EXT_layer_settings` or a root `vk_layer_settings.txt`) in debug builds.
  - The `VK_EXT_debug_utils` messenger callback MUST increment an atomic counter on any `Warning` or `Error`. On shutdown, if the counter is non-zero, the program MUST return `EXIT_FAILURE` so `--frames 5` fails automatically. **Zero errors and zero warnings** is a hard gate for every change.
- **Debug Naming:** Name every `Buffer`, `Image`, `ImageView`, `Pipeline`, and `Queue` via `VK_EXT_debug_utils` (`setDebugUtilsObjectNameEXT`).
- **Debug Labels:** Wrap every rendering pass and compute dispatch in `beginDebugUtilsLabelEXT` / `endDebugUtilsLabelEXT` with distinct colors.
- **Slang Debug Info:**
  - Debug builds: `slangc -target spirv -profile spirv_1_6 -emit-spirv-directly -fvk-use-scalar-layout -I shaders -g2 -O0` (keeps local variables visible for RenderDoc step-through debugging).
  - Release builds: swap `-O0` for `-O3`.

## Git Workflow & Commit Conventions
- **Branching Strategy (Conventional Branch):**
  - **Long-lived branches:** `main` (stable/release-ready) and `dev` (active integration). Never commit work-in-progress directly to `main`.
  - **Short-lived branches:** Branch from `dev` (except `hotfix/` from `main`) using `<type>/<description>`:
    - `feat/` — new features or milestones
    - `fix/` — bug fixes
    - `hotfix/` — urgent fixes targeting `main`
    - `release/` — release preparation (e.g., `release/v1.0.0`)
    - `chore/` — maintenance, build config, dependencies, or docs
  - **Naming Rules:** Use concise, lowercase alphanumeric characters and single hyphens (`-`) only (dots `.` allowed only for version numbers in `release/`). No spaces, special characters, or leading/trailing/consecutive hyphens.
- **Commit Message Format (Conventional Commits):**
  - **Header:** `type(scope): subject` in imperative mood, concise, with no trailing period (types: `feat`, `fix`, `docs`, `refactor`, `test`, `build`, `perf`, `chore`).
  - **Body:** Separate from the header with a blank line. Explain **what** changed and **why** (contrasting previous vs. new behavior when relevant).
    - Keep sentences short and clear; separate distinct points with blank lines.
    - Use bullet points instead of long, run-on sentences when listing multiple items.
  - **Trailers:** Place at the bottom after a blank line for issue references (`Refs: #123`), co-authors, and DCO sign-off (`git commit -s`).

## AI Collaboration Workflow
- **Single-Step Changes:** Implement one focused feature or fix per turn. Do not refactor unrelated files.
- **Explain Sync First:** Before writing code that introduces a new buffer, image, layout transition, or pass, briefly explain (3–5 bullets) the CPU-GPU data flow, image layouts, and pipeline barriers. Wait for approval if the architecture changes.
- **Verify Before Reporting Done:** Always run `meson compile -C build`, `meson test -C build` (when tests exist), and `./build/ocean --frames 5` after code changes. Never report success if compilation, tests, or validation fail.
- **Keep Architecture Docs Synced:** Before adding or changing passes, queues, or major buffers, consult the Mermaid diagrams in `docs/`. Update them whenever the CPU-GPU data flow or render pipeline changes.

## Knowledge Base Conventions
- **`research/` (Graphics Algorithms & Math):**
  - Before implementing a new graphics/physics algorithm, check `research/` to align variable names with the documented math.
  - Required format:
    1. **Title**
    2. **Abstract**
    3. **Core Formulas** (LaTeX)
    4. **Concept Explanation**
    5. **References**
- **`analysis/` (Deep Dives & Debugging Logs):**
  - Store screenshots in `analysis/assets/` and link via relative paths.
  - After resolving a non-trivial Validation Layer error, synchronization bug, or visual artifact via RenderDoc, draft a note in `analysis/` (leave screenshot placeholders for the user).
  - Required format:
    1. **Title**
    2. **Summary** (concept or error)
    3. **Problem** (screenshots / code snippets / validation logs)
    4. **Solution** (include when applicable)

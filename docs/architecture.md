# Architecture

## Build Pipeline

Meson drives two independent graphs: Slang shaders compiled by `slangc` (with `-depfile` so edits to imported modules rebuild their entry modules), and the C++20 executable built with a precompiled `vulkan_raii.hpp` header. The system Vulkan SDK (`$VULKAN_SDK`, 1.4) provides headers, the loader, validation layers, and `slangc`; GLFW, GLM, and VMA are Meson WrapDB subprojects (`subprojects/*.wrap`) linked statically, so the only third-party runtime dependency is the Vulkan loader. Compiled `.spv` files land in `build/shaders/`, next to the executable.

```mermaid
flowchart LR
    subgraph Shaders["shaders/ (Slang)"]
        cam["camera.slang<br/>(module)"]
        fs["fullscreen.slang<br/>(entry module)"]
        cam -- import --> fs
    end

    subgraph SlangC["slangc custom_target"]
        sc["-target spirv -profile spirv_1_6<br/>-fvk-use-scalar-layout -g2 -O0/-O3"]
        dep["fullscreen.spv.d<br/>(depfile)"]
    end

    fs --> sc
    sc --> spv["build/shaders/fullscreen.spv"]
    sc --> dep
    dep -. "ninja rebuilds on<br/>camera.slang change" .-> sc

    subgraph Cpp["src/ (C++20)"]
        pch["pch/vk_pch.hpp<br/>vulkan_raii.hpp"]
        main["main.cpp"]
        vma["vma_impl.cpp<br/>(VMA_IMPLEMENTATION)"]
    end

    sdk["Vulkan SDK ($VULKAN_SDK)<br/>headers + loader + slangc"] --> Cpp
    sdk --> sc
    pch --> gch["vk_pch.hpp.gch"]
    gch --> main
    gch --> vma
    main --> exe["build/ocean"]
    vma --> exe
    wrap["WrapDB subprojects (static)<br/>glfw 3.4 · glm 1.0.3 · VMA 3.3.0"] --> Cpp
    wrap --> exe
```

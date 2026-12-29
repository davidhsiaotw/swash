project('swash', 'cpp',
  version: '0.1.0',
  meson_version: '>=1.3',
  default_options: [
    'cpp_std=c++20',
    'warning_level=3',
    'werror=true',
    'buildtype=debug',
    'b_ndebug=if-release',
    'default_library=static',
    'force_fallback_for=glfw3,glm,VulkanMemoryAllocator',
  ],
)

fs = import('fs')
cpp = meson.get_compiler('cpp')
is_windows = host_machine.system() == 'windows'

# Global defines: keep them here (never ad-hoc in headers) so the PCH stays consistent.
add_project_arguments(
  '-DVULKAN_HPP_NO_STRUCT_CONSTRUCTORS',
  '-DGLM_FORCE_DEPTH_ZERO_TO_ONE',
  '-DGLM_FORCE_RADIANS',
  language: 'cpp',
)
if is_windows
  add_project_arguments('-DNOMINMAX', '-DWIN32_LEAN_AND_MEAN', language: 'cpp')
endif
if cpp.get_argument_syntax() == 'msvc'
  add_project_arguments('/utf-8', language: 'cpp')
endif

# ---------------------------------------------------------------------------
# Vulkan 1.4 from the system Vulkan SDK (headers + loader; layers and slangc
# come from the same SDK at runtime / build time).
# ---------------------------------------------------------------------------
vulkan_sdk = get_option('vulkan_sdk')
if vulkan_sdk == ''
  python = import('python').find_installation()
  vulkan_sdk = run_command(python, '-c', 'import os; print(os.environ.get("VULKAN_SDK", ""))',
    check: true).stdout().strip()
endif
if vulkan_sdk == '' or not fs.is_dir(vulkan_sdk / 'include' / 'vulkan')
  error('Vulkan SDK not found: set VULKAN_SDK or -Dvulkan_sdk=<sdk root> (got "@0@")'.format(vulkan_sdk))
endif

vulkan_lib_dirs = [vulkan_sdk / 'lib' / 'VulkanLoader' / 'lib', vulkan_sdk / 'lib', vulkan_sdk / 'Lib']
vulkan_lib = cpp.find_library(is_windows ? 'vulkan-1' : 'vulkan', dirs: vulkan_lib_dirs)
vulkan_dep = declare_dependency(
  include_directories: include_directories(vulkan_sdk / 'include', is_system: true),
  dependencies: vulkan_lib,
)
if not cpp.has_header_symbol('vulkan/vulkan_core.h', 'VK_API_VERSION_1_4', dependencies: vulkan_dep)
  error('Vulkan headers in @0@ do not provide VK_API_VERSION_1_4'.format(vulkan_sdk))
endif
message('Vulkan SDK: ' + vulkan_sdk)

# ---------------------------------------------------------------------------
# Third-party libraries from WrapDB (subprojects/*.wrap), linked statically.
# Their headers are marked system so they never trip our -Werror gate.
# ---------------------------------------------------------------------------
subproject_options = ['default_library=static', 'warning_level=0', 'werror=false']
glfw_options = host_machine.system() == 'linux' ? ['display-api=x11,wayland'] : []
glfw_dep = dependency('glfw3', default_options: subproject_options + glfw_options)
glm_dep = dependency('glm', default_options: subproject_options).as_system()
vma_dep = dependency('VulkanMemoryAllocator', default_options: subproject_options).as_system()

# ---------------------------------------------------------------------------
# Slang -> SPIR-V 1.6, emitted into build/shaders/ next to the executable.
# ---------------------------------------------------------------------------
slangc = find_program('slangc')
slang_args = [
  '-target', 'spirv',
  '-profile', 'spirv_1_6',
  '-emit-spirv-directly',
  '-fvk-use-scalar-layout',
  '-I', meson.current_source_dir() / 'shaders',
  '-g2',
]
if get_option('debug') and get_option('optimization') == '0'
  slang_args += '-O0'
else
  slang_args += '-O3'
endif
subdir('shaders')

# ---------------------------------------------------------------------------
# Application
# ---------------------------------------------------------------------------
executable('ocean',
  'src/main.cpp',
  'src/vma_impl.cpp',
  cpp_pch: 'src/pch/vk_pch.hpp',
  # Meson's GCC PCH emits `-include vk_pch.hpp` with only the .gch in ocean.p/.
  # GCC finds the .gch first (-Iocean.p precedes this dir); clangd cannot read a
  # GCC .gch, so it falls through to the real header here instead.
  include_directories: include_directories('src/pch'),
  dependencies: [vulkan_dep, glfw_dep, glm_dep, vma_dep],
  build_rpath: is_windows ? '' : vulkan_lib_dirs[0],
)

# The loader reads vk_layer_settings.txt from the working directory; a copy in build/ keeps sync validation on when launched from build/ (e.g. RenderDoc).
fs.copyfile('vk_layer_settings.txt')

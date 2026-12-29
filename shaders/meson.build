# Slang entry modules -> build/shaders/<name>.spv (next to the executable).
# Only entry modules get targets; imported modules (e.g. camera.slang) are
# tracked through slangc's depfile.
shader_entry_modules = ['fullscreen']
shader_targets = []
foreach name : shader_entry_modules
  shader_targets += custom_target(name + '_spv',
    input: name + '.slang',
    output: name + '.spv',
    depfile: name + '.spv.d',
    command: [slangc, '@INPUT@', slang_args, '-o', '@OUTPUT@', '-depfile', '@DEPFILE@'],
    build_by_default: true,
  )
endforeach

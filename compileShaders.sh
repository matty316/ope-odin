slangc shaders/shader.slang -target spirv -profile spirv_1_5 -matrix-layout-column-major -o shaders/shader.spv
slangc shaders/skybox.slang -target spirv -profile spirv_1_5 -matrix-layout-column-major -o shaders/skybox.spv
slangc shaders/shadow.slang -target spirv -profile spirv_1_6 -fvk-use-entrypoint-name -o shaders/shadow.spv
slangc shaders/point_shadow.slang -target spirv -profile spirv_1_6 -fvk-use-entrypoint-name -o shaders/point_shadow.spv
slangc shaders/bloom.slang -target spirv -profile spirv_1_6 -fvk-use-entrypoint-name -o shaders/bloom.spv
slangc shaders/text.slang -target spirv -profile spirv_1_6 -fvk-use-entrypoint-name -o shaders/text.spv

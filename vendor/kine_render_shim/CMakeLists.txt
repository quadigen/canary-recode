cmake_minimum_required(VERSION 3.15...3.31)
project(kine_render_shim VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

option(KINE_BUILD_SHARED "Build kine_render_shim as a shared library (.dll/.so)" OFF)

set(BUILD_SHARED_LIBS ${KINE_BUILD_SHARED})

include(FetchContent)

      
FetchContent_Declare(
    SDL3
    GIT_REPOSITORY https://github.com/libsdl-org/SDL.git
    GIT_TAG release-3.4.20
    GIT_SHALLOW TRUE
)

if(ANDROID)
    set(SDL_SHARED ON CACHE BOOL "" FORCE)
elseif(UNIX)
                                                                               
                                                                         
    set(SDL_SHARED ON CACHE BOOL "" FORCE)
else()
    set(SDL_SHARED ${KINE_BUILD_SHARED} CACHE BOOL "" FORCE)
endif()
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TESTS OFF CACHE BOOL "" FORCE)
set(SDL_EXAMPLES OFF CACHE BOOL "" FORCE)

FetchContent_MakeAvailable(SDL3)

if(ANDROID AND TARGET SDL3::SDL3-shared)
    set(KINE_SDL3_TARGET SDL3::SDL3-shared)
elseif(ANDROID AND TARGET SDL3-shared)
    set(KINE_SDL3_TARGET SDL3-shared)
elseif(NOT KINE_BUILD_SHARED AND TARGET SDL3::SDL3-static)
    set(KINE_SDL3_TARGET SDL3::SDL3-static)
elseif(NOT KINE_BUILD_SHARED AND TARGET SDL3-static)
    set(KINE_SDL3_TARGET SDL3-static)
elseif(TARGET SDL3::SDL3)
    set(KINE_SDL3_TARGET SDL3::SDL3)
elseif(TARGET SDL3::SDL3-shared)
    set(KINE_SDL3_TARGET SDL3::SDL3-shared)
elseif(TARGET SDL3-shared)
    set(KINE_SDL3_TARGET SDL3-shared)
else()
    message(FATAL_ERROR "SDL3 target was not created by FetchContent")
endif()

if(KINE_BUILD_SHARED AND TARGET SDL3-shared AND TARGET SDL3_Headers)
    install(TARGETS SDL3-shared SDL3_Headers EXPORT sdl3-targets)
endif()
                                                                
                
                                                                
add_library(${PROJECT_NAME}
    src/kine_render_shim.c
)

target_include_directories(${PROJECT_NAME}
    PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
)

target_link_libraries(${PROJECT_NAME}
    PRIVATE
        ${KINE_SDL3_TARGET}
)

                                                                        
                                                                       
target_compile_definitions(${PROJECT_NAME}
    PRIVATE
        KINE_BUILD_EXPORTS
    PUBLIC
        $<$<BOOL:${KINE_BUILD_SHARED}>:KINE_BUILD_SHARED>
)

set_target_properties(${PROJECT_NAME} PROPERTIES
    C_VISIBILITY_PRESET hidden
    RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
    ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
)

                                                                
                                                    
                                                                
                                                                          
                                                                        
                                                   
                                                                              
                                                 
 
                                                                     
 
                                                                        
                                                     
option(KINE_WITH_FILAMENT "Build the Filament integration (kine_filament_shim)" ON)
option(KINE_WITH_ASSIMP "Use Assimp for Kine_Filament_CreateMeshFromPath" ON)
option(KINE_FILAMENT_VULKAN_READBACK "Allow slow Vulkan readPixels compatibility path for debugging" OFF)
set(KINE_FILAMENT_BACKEND "VULKAN" CACHE STRING "Filament backend: VULKAN or OPENGL")
set_property(CACHE KINE_FILAMENT_BACKEND PROPERTY STRINGS VULKAN OPENGL)

if(KINE_WITH_FILAMENT)
    string(TOUPPER "${KINE_FILAMENT_BACKEND}" KINE_FILAMENT_BACKEND_UPPER)
    if(NOT KINE_FILAMENT_BACKEND_UPPER STREQUAL "VULKAN" AND NOT KINE_FILAMENT_BACKEND_UPPER STREQUAL "OPENGL")
        message(FATAL_ERROR "KINE_FILAMENT_BACKEND must be VULKAN or OPENGL")
    endif()
    if(KINE_FILAMENT_BACKEND_UPPER STREQUAL "VULKAN")
        # Dual-API packages so OpenGL-engine contexts created at runtime
        # (Kine_Filament_CreateForSDLWindowGL) can load the same materials.
        set(KINE_MATC_BACKEND "vulkan,opengl")
        find_package(Vulkan REQUIRED)
    else()
        set(KINE_MATC_BACKEND "opengl")
    endif()

    set(FILAMENT_VERSION "1.81.0")
                                                                                      
    if(NOT DEFINED FILAMENT_DIR OR FILAMENT_DIR MATCHES "/filament_prebuilt-src(/[^/]+)?$")
        include(FetchContent)
        if(WIN32)
            set(FILAMENT_OS "windows")
        elseif(APPLE)
            set(FILAMENT_OS "mac")
        elseif(CMAKE_SYSTEM_NAME STREQUAL "FreeBSD")
            message(FATAL_ERROR
                "Kinemium does not have an official FreeBSD Filament SDK. "
                "Build Filament for FreeBSD separately and pass -DFILAMENT_DIR=<sdk-root>; "
                "refusing to download the incompatible Linux SDK."
            )
        else()
            if(CMAKE_SYSTEM_PROCESSOR MATCHES "arm64|aarch64|ARM64")
                set(FILAMENT_OS "arm-linux")
            else()
                set(FILAMENT_OS "linux")
            endif()
        endif()

        set(FILAMENT_URL "https://github.com/google/filament/releases/download/v${FILAMENT_VERSION}/filament-v${FILAMENT_VERSION}-${FILAMENT_OS}.tgz")
        message(STATUS "FILAMENT_DIR not defined. Fetching prebuilt Filament ${FILAMENT_VERSION} from ${FILAMENT_URL}...")
        
        FetchContent_Declare(
            filament_prebuilt
            URL ${FILAMENT_URL}
        )
        FetchContent_MakeAvailable(filament_prebuilt)

                                                                            
                                                                             
                                                                             
        set(_filament_sdk_root "${filament_prebuilt_SOURCE_DIR}")
        if(NOT EXISTS "${_filament_sdk_root}/include/filament/Engine.h")
            file(GLOB _filament_engine_headers
                LIST_DIRECTORIES FALSE
                "${filament_prebuilt_SOURCE_DIR}/*/include/filament/Engine.h"
            )
            list(LENGTH _filament_engine_headers _filament_header_count)
            if(_filament_header_count EQUAL 1)
                list(GET _filament_engine_headers 0 _filament_engine_header)
                get_filename_component(_filament_include_dir "${_filament_engine_header}" DIRECTORY)
                get_filename_component(_filament_include_dir "${_filament_include_dir}" DIRECTORY)
                get_filename_component(_filament_sdk_root "${_filament_include_dir}" DIRECTORY)
            else()
                message(FATAL_ERROR
                    "Could not locate the Filament SDK root under ${filament_prebuilt_SOURCE_DIR}"
                )
            endif()
        endif()

        set(FILAMENT_DIR "${_filament_sdk_root}" CACHE PATH "Filament SDK root" FORCE)
        message(STATUS "Using Filament SDK at ${FILAMENT_DIR}")
    endif()

    if(NOT DEFINED FILAMENT_LIB_ARCH)
        if(WIN32)
            include("${CMAKE_CURRENT_LIST_DIR}/../../cmake/kine_windows_arch.cmake")
            kine_detect_windows_target_arch(KINE_WINDOWS_TARGET_ARCH)
            if(KINE_WINDOWS_TARGET_ARCH STREQUAL "arm64")
                set(FILAMENT_LIB_ARCH "arm64")
            else()
                set(FILAMENT_LIB_ARCH "x86_64")
            endif()
        elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64|ARM64)$")
            set(FILAMENT_LIB_ARCH "arm64")
        else()
            set(FILAMENT_LIB_ARCH "x86_64")
        endif()
    endif()

    if(WIN32 AND NOT IS_DIRECTORY "${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH}")
        message(FATAL_ERROR
            "The selected Windows Filament SDK does not contain libraries for '${FILAMENT_LIB_ARCH}': "
            "${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH}. "
            "Provide or build a Filament SDK matching the Windows target architecture."
        )
    endif()

                                                                        
                                                                        
                                                             
                                                                        
    set(FILAMENT_HOST_TOOLS_DIR "${FILAMENT_DIR}/bin" CACHE PATH "Host Filament tools directory")
    if(CMAKE_HOST_WIN32)
        set(KINE_HOST_EXECUTABLE_SUFFIX ".exe")
    else()
        set(KINE_HOST_EXECUTABLE_SUFFIX "")
    endif()
    set(MATC_EXE    "${FILAMENT_HOST_TOOLS_DIR}/matc${KINE_HOST_EXECUTABLE_SUFFIX}")
    set(RESGEN_EXE  "${FILAMENT_HOST_TOOLS_DIR}/resgen${KINE_HOST_EXECUTABLE_SUFFIX}")
                                                         
    if(ANDROID OR EMSCRIPTEN)
        set(KINE_MATC_PLATFORM "mobile")
    else()
        set(KINE_MATC_PLATFORM "desktop")
    endif()

    set(MAT_GEN_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")
    file(MAKE_DIRECTORY ${MAT_GEN_DIR})
    set(KINE_GPU_CLOUD_NOISE_AVAILABLE OFF)
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND KINE_FILAMENT_BACKEND_UPPER STREQUAL "VULKAN")
        find_package(Python3 QUIET COMPONENTS Interpreter)
        find_program(KINE_GLSLANG_VALIDATOR glslangValidator)
        find_program(KINE_SPIRV_VALIDATOR spirv-val)
        if(Python3_Interpreter_FOUND AND KINE_GLSLANG_VALIDATOR AND KINE_SPIRV_VALIDATOR)
            set(KINE_GPU_CLOUD_NOISE_AVAILABLE ON)
            set(KINE_GPU_CLOUD_NOISE_HEADER "${MAT_GEN_DIR}/kine_cloud_noise_spirv.h")
            set(KINE_GPU_CLOUD_NOISE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../tools/filament-runtime")
            add_custom_command(
                OUTPUT "${KINE_GPU_CLOUD_NOISE_HEADER}"
                COMMAND "${Python3_EXECUTABLE}" "${KINE_GPU_CLOUD_NOISE_DIR}/embed_cloud_noise.py"
                    --output "${KINE_GPU_CLOUD_NOISE_HEADER}"
                    --shader-dir "${KINE_GPU_CLOUD_NOISE_DIR}"
                    --include-dir "${CMAKE_CURRENT_SOURCE_DIR}/src"
                    --compiler "${KINE_GLSLANG_VALIDATOR}" --validator "${KINE_SPIRV_VALIDATOR}"
                DEPENDS "${KINE_GPU_CLOUD_NOISE_DIR}/embed_cloud_noise.py"
                    "${KINE_GPU_CLOUD_NOISE_DIR}/cloud_noise_shape.comp"
                    "${KINE_GPU_CLOUD_NOISE_DIR}/cloud_noise_detail.comp"
                    "${KINE_GPU_CLOUD_NOISE_DIR}/cloud_noise_curl.comp"
                    "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud_noise.glsl"
                VERBATIM
            )
        else()
            message(STATUS "Native Vulkan cloud noise shaders unavailable: CPU cloud noise fallback will be used")
        endif()
    endif()

    function(kine_add_material NAME)
        set(_src "${CMAKE_CURRENT_SOURCE_DIR}/src/${NAME}.mat")
        if(EXISTS "${MAT_GEN_DIR}/${NAME}.mat")
            set(_src "${MAT_GEN_DIR}/${NAME}.mat")
        endif()
        set(_bin "${CMAKE_CURRENT_BINARY_DIR}/${NAME}.filamat")
        set(_cpp "${MAT_GEN_DIR}/${NAME}_package.c")
        set(_h   "${MAT_GEN_DIR}/${NAME}_package.h")

        # KINE_MATC_BACKEND may list several APIs ("vulkan,opengl");
        # matc takes one -a flag per API.
        set(_matc_apis "")
        string(REPLACE "," ";" _matc_backend_list "${KINE_MATC_BACKEND}")
        foreach(_api IN LISTS _matc_backend_list)
            list(APPEND _matc_apis -a ${_api})
        endforeach()
        add_custom_command(
            OUTPUT  ${_bin}
            COMMAND ${MATC_EXE} ${_matc_apis} -p ${KINE_MATC_PLATFORM} -o ${_bin} ${_src}
            DEPENDS ${_src} ${ARGN} "${MATC_EXE}"
            COMMENT "Compiling Filament material: ${NAME}.mat"
        )

        add_custom_command(
            OUTPUT  ${_cpp} ${_h}
            COMMAND ${RESGEN_EXE} -c -p ${NAME}_package -x ${MAT_GEN_DIR} ${_bin}
            DEPENDS ${_bin} "${RESGEN_EXE}"
            COMMENT "Generating material package: ${NAME}_package"
        )

        set(${NAME}_GEN_CPP ${_cpp} PARENT_SCOPE)
        set(${NAME}_GEN_H   ${_h}   PARENT_SCOPE)
    endfunction()

    foreach(NAME kine_default kine_neon)
        set(_source "${CMAKE_CURRENT_SOURCE_DIR}/src/${NAME}.mat")
        set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_source}")
        file(READ "${_source}" _opaque)
        string(REPLACE "shadingModel :" "blending : fade,\n    depthWrite : false,\n    shadingModel :" _fade "${_opaque}")
        string(REPLACE "    blending : opaque,\n" "" _fade "${_fade}")
        string(REPLACE "    blending : add,\n" "" _fade "${_fade}")
        file(CONFIGURE OUTPUT "${MAT_GEN_DIR}/${NAME}_fade.mat" CONTENT "${_fade}" @ONLY)
        kine_add_material(${NAME}_fade)
    endforeach()
    kine_add_material(kine_default)
    kine_add_material(kine_glass)
    kine_add_material(kine_neon)
    kine_add_material(kine_water "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_water_waves.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_water_wicked.glsl")
    kine_add_material(kine_forcefield)
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
        "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud.mat")
    file(READ "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud.mat" _kine_cloud_source)
    file(CONFIGURE OUTPUT "${MAT_GEN_DIR}/kine_cloud.mat" CONTENT "${_kine_cloud_source}" @ONLY)
    configure_file("${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud_phase.glsl" "${MAT_GEN_DIR}/kine_cloud_phase.glsl" COPYONLY)
    configure_file("${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud_volume.glsl" "${MAT_GEN_DIR}/kine_cloud_volume.glsl" COPYONLY)
    kine_add_material(kine_cloud "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud_phase.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cloud_volume.glsl")
    kine_add_material(kine_cloud_composite)
    kine_add_material(kine_ssgi "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_screen_lighting.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_sun_occlusion.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_epipolar.glsl")
    kine_add_material(kine_screen_lighting "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_screen_lighting.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_sun_occlusion.glsl")
    kine_add_material(kine_epipolar "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_sun_occlusion.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_epipolar.glsl")
    kine_add_material(kine_night_sky)
    kine_add_material(kine_rain "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cover.glsl")
    kine_add_material(kine_snow "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_cover.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_snow_field.glsl")
    kine_add_material(kine_rain_cover)
    kine_add_material(kine_decal)
    kine_add_material(kine_outline)
    kine_add_material(kine_gizmo)
    kine_add_material(kine_particle "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_soft.glsl")
    kine_add_material(kine_particle_fx "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_soft.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_fx.glsl")
    kine_add_material(kine_particle_lit "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_soft.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_fx.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_lit.glsl")
    kine_add_material(kine_particle_distort "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_soft.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_particle_fx.glsl" "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_scene_color.glsl")
    kine_add_material(kine_distortion "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_scene_color.glsl")
    kine_add_material(kine_mirror)
    kine_add_material(kine_terrain "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_terrain_lights.glsl")
    kine_add_material(kine_terrain_detail "${CMAKE_CURRENT_SOURCE_DIR}/src/kine_terrain_lights.glsl")
    kine_add_material(kine_terrain_raymarch)
                                                                              
                                                                                
                                                                 
    kine_add_material(kine_hl_outline)
    kine_add_material(kine_hl_outline_top)
    kine_add_material(kine_hl_fill)
    kine_add_material(kine_hl_fill_top)
                                                                         
                                                                           
                                                               
    kine_add_material(kine_viewport)
    kine_add_material(kine_viewport_clear)
    kine_add_material(kine_outline_mask)
    kine_add_material(kine_outline_composite)

                                                                        
    set(KINE_ASSIMP_TARGET "")
    if(KINE_WITH_ASSIMP)
        find_package(assimp CONFIG QUIET)
        if(NOT TARGET assimp::assimp)
            set(ASSIMP_BUILD_TESTS OFF CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_ASSIMP_TOOLS OFF CACHE BOOL "" FORCE)
            set(ASSIMP_INSTALL OFF CACHE BOOL "" FORCE)
            set(ASSIMP_WARNINGS_AS_ERRORS OFF CACHE BOOL "" FORCE)

                                                                              
                                                                              
            if(MSVC OR CMAKE_C_COMPILER_LAUNCHER OR CMAKE_CXX_COMPILER_LAUNCHER)
                set(ASSIMP_BUILD_USE_CCACHE OFF CACHE BOOL "" FORCE)
            endif()
            if(MSVC)
                                                                           
                                                                          
                set(ASSIMP_INSTALL_PDB OFF CACHE BOOL "" FORCE)
            endif()
            if(APPLE)
                find_package(ZLIB REQUIRED)
                set(ASSIMP_BUILD_ZLIB OFF CACHE BOOL "" FORCE)
            else()
                set(ASSIMP_BUILD_ZLIB ON CACHE BOOL "Build a PIC zlib instead of selecting a non-PIC system archive" FORCE)
            endif()
            set(ASSIMP_BUILD_ALL_IMPORTERS_BY_DEFAULT OFF CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_ALL_EXPORTERS_BY_DEFAULT OFF CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_3MF_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_BLEND_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_COLLADA_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_FBX_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_GLTF_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_OBJ_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_PLY_IMPORTER ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_STL_IMPORTER ON CACHE BOOL "" FORCE)
            foreach(_kine_mesh_format IN ITEMS
                    3DS AC AMF ASE B3D COB DXF IQM LWO MD2 MD3 MD5 MDL MS3D NFF OFF OPENGEX SMD X X3D)
                set(ASSIMP_BUILD_${_kine_mesh_format}_IMPORTER ON CACHE BOOL "" FORCE)
            endforeach()
            set(ASSIMP_BUILD_DRACO ON CACHE BOOL "" FORCE)
            set(ASSIMP_BUILD_DRACO_STATIC ON CACHE BOOL "" FORCE)
            if(EMSCRIPTEN AND NOT EXISTS "$ENV{EMSCRIPTEN}")
                set(ENV{EMSCRIPTEN} "${EMSCRIPTEN_ROOT_PATH}")
            endif()
            FetchContent_Declare(
                assimp
                GIT_REPOSITORY https://github.com/assimp/assimp.git
                GIT_TAG v6.0.6
                GIT_SHALLOW TRUE
            )
            FetchContent_MakeAvailable(assimp)
            if(NOT MSVC AND TARGET assimp)
                # poly2tri's shapes.h uses std::ostream without including
                # <ostream>; newer libc++ (Emscripten) no longer provides it
                # transitively.
                target_compile_options(assimp PRIVATE "SHELL:$<$<COMPILE_LANGUAGE:CXX>:-include ostream>")
            endif()
            if(TARGET assimp)
                include(cmake/bundle_draco.cmake)
                kine_bundle_draco(assimp "${assimp_SOURCE_DIR}/contrib/draco")
            endif()
            if(MSVC AND TARGET assimp)
                                                                          
                                                      
                target_compile_options(assimp PRIVATE "$<$<CONFIG:Release>:/Z7>")
            endif()
        endif()

        if(TARGET assimp::assimp)
            set(KINE_ASSIMP_TARGET assimp::assimp)
        elseif(TARGET assimp)
            set(KINE_ASSIMP_TARGET assimp)
        endif()
    endif()

    add_library(kine_filament_shim
        src/kine_filament_shim.cpp
        src/kine_image_basis.cpp
        src/kine_image_codec.cpp
        src/kine_image_common.cpp
        src/kine_image_dds.cpp
        src/kine_image_exr.cpp
        src/kine_image_ktx.cpp
        src/kine_image_simple.cpp
        src/kine_image_surface.cpp
        src/kine_image_webp.cpp
        $<$<BOOL:${KINE_ASSIMP_TARGET}>:src/kine_mesh_import.cpp>
        $<$<BOOL:${EMSCRIPTEN}>:src/kine_memory_files.cpp>
        ${kine_default_GEN_CPP}
        ${kine_default_fade_GEN_CPP}
        ${kine_neon_fade_GEN_CPP}
        ${kine_glass_GEN_CPP}
        ${kine_neon_GEN_CPP}
        ${kine_water_GEN_CPP}
        ${kine_forcefield_GEN_CPP}
        ${kine_cloud_GEN_CPP}
        ${kine_cloud_composite_GEN_CPP}
        ${kine_ssgi_GEN_CPP}
        ${kine_night_sky_GEN_CPP}
        ${kine_rain_GEN_CPP}
        ${kine_snow_GEN_CPP}
        ${kine_rain_cover_GEN_CPP}
        ${kine_epipolar_GEN_CPP}
        ${kine_screen_lighting_GEN_CPP}
        ${kine_decal_GEN_CPP}
        ${kine_outline_GEN_CPP}
        ${kine_gizmo_GEN_CPP}
        ${kine_particle_GEN_CPP}
        ${kine_particle_fx_GEN_CPP}
        ${kine_particle_lit_GEN_CPP}
        ${kine_particle_distort_GEN_CPP}
        ${kine_distortion_GEN_CPP}
        ${kine_mirror_GEN_CPP}
        ${kine_terrain_GEN_CPP}
        ${kine_terrain_detail_GEN_CPP}
        ${kine_terrain_raymarch_GEN_CPP}
        ${kine_hl_outline_GEN_CPP}
        ${kine_hl_outline_top_GEN_CPP}
        ${kine_hl_fill_GEN_CPP}
        ${kine_hl_fill_top_GEN_CPP}
        ${kine_viewport_GEN_CPP}
        ${kine_viewport_clear_GEN_CPP}
        ${kine_outline_mask_GEN_CPP}
        ${kine_outline_composite_GEN_CPP}
    )

    if(KINE_GPU_CLOUD_NOISE_AVAILABLE)
        target_sources(kine_filament_shim PRIVATE "${KINE_GPU_CLOUD_NOISE_HEADER}")
    endif()
    target_include_directories(kine_filament_shim
        PUBLIC
            $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
        PRIVATE
            ${CMAKE_CURRENT_SOURCE_DIR}/..
            ${CMAKE_CURRENT_SOURCE_DIR}/../kine_vulkan_compositor/include
            ${CMAKE_CURRENT_SOURCE_DIR}/third_party
            ${Vulkan_INCLUDE_DIRS}
            ${CMAKE_BINARY_DIR}/kine_skia/skia-src/third_party/externals/vulkan-headers/include
            ${FILAMENT_DIR}/include
            ${MAT_GEN_DIR}
    )

    target_compile_definitions(kine_filament_shim
        PRIVATE
            $<$<STREQUAL:${KINE_FILAMENT_BACKEND_UPPER},VULKAN>:KINE_FILAMENT_USE_VULKAN=1>
            $<$<BOOL:${KINE_FILAMENT_VULKAN_READBACK}>:KINE_FILAMENT_ENABLE_VULKAN_READBACK=1>
            $<$<BOOL:${KINE_ASSIMP_TARGET}>:KINE_WITH_ASSIMP=1>
            $<$<BOOL:${KINE_GPU_CLOUD_NOISE_AVAILABLE}>:KINE_GPU_CLOUD_NOISE_AVAILABLE=1>
    )

    if(WIN32)
                                                                                
        target_link_directories(kine_filament_shim PUBLIC
            $<$<CONFIG:Debug>:${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH}/mtd>
            $<$<NOT:$<CONFIG:Debug>>:${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH}/mt>
        )
    else()
        target_link_directories(kine_filament_shim PUBLIC ${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH})
    endif()

                                                                         
                                                                         
                                                                         
                                                                             
                                                                              
    set(KINE_FILAMENT_CORE_LIBS
        filament-iblprefilter
        filamat
        filament
        backend
        bluevk
        filabridge
        filaflat
        utils
        geometry
        smol-v
        zstd
        uberarchive
        shaders
    )
    if(NOT ANDROID)
        list(PREPEND KINE_FILAMENT_CORE_LIBS matp bluegl)
    endif()
    file(GLOB_RECURSE _kine_dawn_archives LIST_DIRECTORIES FALSE
        "${FILAMENT_DIR}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}webgpu_dawn${CMAKE_STATIC_LIBRARY_SUFFIX}")
    if(_kine_dawn_archives)
        list(APPEND KINE_FILAMENT_CORE_LIBS webgpu_dawn)
    endif()
    if(UNIX AND NOT APPLE AND NOT EMSCRIPTEN)
        list(JOIN KINE_FILAMENT_CORE_LIBS "," KINE_FILAMENT_CORE_LIBS_GROUP)

        target_link_libraries(kine_filament_shim PUBLIC
            "$<LINK_GROUP:RESCAN,${KINE_FILAMENT_CORE_LIBS_GROUP}>"
        )
    else()
        target_link_libraries(kine_filament_shim PUBLIC
            ${KINE_FILAMENT_CORE_LIBS}
        )
    endif()

    if(WIN32)
        target_link_libraries(kine_filament_shim
            PRIVATE
                ${KINE_SDL3_TARGET}
                ${KINE_ASSIMP_TARGET}
                gdi32 user32 opengl32 shlwapi
        )
    elseif(EMSCRIPTEN)
                                                                    
                             
        target_link_libraries(kine_filament_shim PRIVATE SDL3::Headers ${KINE_ASSIMP_TARGET})
    elseif(ANDROID)
        target_link_libraries(kine_filament_shim
            PRIVATE
                ${KINE_SDL3_TARGET}
                ${KINE_ASSIMP_TARGET}
                android log EGL GLESv3 vulkan dl
        )
    elseif(APPLE)
        target_link_libraries(kine_filament_shim
            PRIVATE
                ${KINE_SDL3_TARGET}
                ${KINE_ASSIMP_TARGET}
                "-framework Cocoa"
                "-framework OpenGL"
                "-framework CoreVideo"
                "-framework IOKit"
                "-framework QuartzCore"
                "-framework Metal"
                "-framework MetalKit"
        )
    else()
        target_link_libraries(kine_filament_shim
            PRIVATE
                ${KINE_SDL3_TARGET}
                ${KINE_ASSIMP_TARGET}
                GL X11 ${CMAKE_DL_LIBS} Threads::Threads
        )
    endif()

    target_compile_features(kine_filament_shim PRIVATE cxx_std_20)

    if(UNIX AND NOT APPLE AND NOT ANDROID)
                                                                          
                                                                         
                                                                       
        target_compile_options(kine_filament_shim PRIVATE -stdlib=libc++)
        if(TARGET assimp)
            target_compile_options(assimp PRIVATE -stdlib=libc++)
        endif()
    endif()

    if(MSVC)
        target_compile_options(kine_filament_shim PRIVATE /GR-)
    else()
        target_compile_options(kine_filament_shim PRIVATE -fno-rtti)
    endif()

    target_compile_definitions(kine_filament_shim
        PRIVATE
            KINE_BUILD_EXPORTS
        PUBLIC
            $<$<BOOL:${KINE_BUILD_SHARED}>:KINE_BUILD_SHARED>
    )

    set_target_properties(kine_filament_shim PROPERTIES
        C_VISIBILITY_PRESET hidden
        CXX_VISIBILITY_PRESET hidden
        RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
        LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
        ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
    )

                                                                       
                                                                        
                                                         
    option(KINE_BUILD_FILAMENT_EXAMPLE "Build the standalone kine_filament_shim example executable" OFF)

    if(KINE_BUILD_FILAMENT_EXAMPLE)
        add_executable(kine_filament_example
            examples/standalone_c/main.c
        )

        target_link_libraries(kine_filament_example
            PRIVATE
                ${KINE_SDL3_TARGET}
                kine_filament_shim
        )

        set_target_properties(kine_filament_example PROPERTIES
            RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
        )
    endif()
endif()

                                                                       
if(KINE_WITH_FILAMENT AND KINE_FILAMENT_BACKEND_UPPER STREQUAL "VULKAN")
    add_executable(kine_frame_budget_smoke EXCLUDE_FROM_ALL test/frame_budget_smoke.cpp)
    target_compile_features(kine_frame_budget_smoke PRIVATE cxx_std_17)
    add_executable(kine_viewport_smoke EXCLUDE_FROM_ALL test/viewport_gpu_smoke.cpp)
    add_executable(kine_wicked_renderer_smoke EXCLUDE_FROM_ALL test/wicked_renderer_smoke.cpp)
    target_include_directories(kine_wicked_renderer_smoke PRIVATE ${FILAMENT_DIR}/include)
    target_link_libraries(kine_wicked_renderer_smoke PRIVATE kine_filament_shim ${KINE_SDL3_TARGET})
    add_executable(kine_visual_effects_smoke EXCLUDE_FROM_ALL test/visual_effects_smoke.cpp)
    target_include_directories(kine_visual_effects_smoke PRIVATE ${FILAMENT_DIR}/include)
    target_link_libraries(kine_visual_effects_smoke PRIVATE kine_filament_shim ${KINE_SDL3_TARGET})
    target_compile_features(kine_visual_effects_smoke PRIVATE cxx_std_20)
    target_include_directories(kine_viewport_smoke PRIVATE ${FILAMENT_DIR}/include ../kine_vulkan_compositor/include ../kine_skia/include)
    target_link_libraries(kine_viewport_smoke PRIVATE kine_filament_shim ${KINE_SDL3_TARGET})
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
                                                                                 
                                                                               
        find_library(KINE_VIEWPORT_LIBCXX NAMES c++)
        find_library(KINE_VIEWPORT_LIBCXXABI NAMES c++abi)
        find_library(KINE_VIEWPORT_FONTCONFIG NAMES fontconfig)
        if(KINE_VIEWPORT_LIBCXX AND KINE_VIEWPORT_LIBCXXABI AND KINE_VIEWPORT_FONTCONFIG)
            target_link_libraries(kine_viewport_smoke PRIVATE
                "-Wl,--no-as-needed" "${KINE_VIEWPORT_LIBCXX}"
                "${KINE_VIEWPORT_LIBCXXABI}" "${KINE_VIEWPORT_FONTCONFIG}" "-Wl,--as-needed")
            target_link_libraries(kine_wicked_renderer_smoke PRIVATE
                "-Wl,--no-as-needed" "${KINE_VIEWPORT_LIBCXX}"
                "${KINE_VIEWPORT_LIBCXXABI}" "${KINE_VIEWPORT_FONTCONFIG}" "-Wl,--as-needed")
            target_link_libraries(kine_visual_effects_smoke PRIVATE
                "-Wl,--no-as-needed" "${KINE_VIEWPORT_LIBCXX}"
                "${KINE_VIEWPORT_LIBCXXABI}" "${KINE_VIEWPORT_FONTCONFIG}" "-Wl,--as-needed")
        endif()
    endif()
    target_compile_features(kine_viewport_smoke PRIVATE cxx_std_20)

                                                                         
                                                                                 
    add_executable(kine_cloud_benchmark EXCLUDE_FROM_ALL test/cloud_gpu_benchmark.cpp)
    target_include_directories(kine_cloud_benchmark PRIVATE
        ${FILAMENT_DIR}/include ../kine_vulkan_compositor/include ../kine_skia/include)
    target_link_libraries(kine_cloud_benchmark PRIVATE kine_filament_shim ${KINE_SDL3_TARGET})
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND KINE_VIEWPORT_LIBCXX
       AND KINE_VIEWPORT_LIBCXXABI AND KINE_VIEWPORT_FONTCONFIG)
        target_link_libraries(kine_cloud_benchmark PRIVATE
            "-Wl,--no-as-needed" "${KINE_VIEWPORT_LIBCXX}"
            "${KINE_VIEWPORT_LIBCXXABI}" "${KINE_VIEWPORT_FONTCONFIG}" "-Wl,--as-needed")
    endif()
    target_compile_features(kine_cloud_benchmark PRIVATE cxx_std_20)
endif()

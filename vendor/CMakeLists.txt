cmake_minimum_required(VERSION 3.25)

project(Kinemium
    VERSION 0.1.0
    DESCRIPTION "KinemiumEngineLibs"
    LANGUAGES C CXX
)

if(APPLE)
    enable_language(OBJC)
    enable_language(OBJCXX)
endif()

include(FetchContent)

if(UNIX AND NOT APPLE AND NOT ANDROID)
    find_package(Threads REQUIRED)
endif()

if(WIN32)
    include("${CMAKE_CURRENT_LIST_DIR}/../cmake/kine_windows_arch.cmake")
    kine_detect_windows_target_arch(KINE_WINDOWS_TARGET_ARCH)
    if(NOT DEFINED FILAMENT_LIB_ARCH)
        if(KINE_WINDOWS_TARGET_ARCH STREQUAL "arm64")
            set(FILAMENT_LIB_ARCH "arm64")
        else()
            set(FILAMENT_LIB_ARCH "x86_64")
        endif()
    endif()
endif()

                                                                     
                                                                             
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(BUILD_TESTING OFF CACHE BOOL "Do not build third-party test targets" FORCE)
set(CMAKE_POSITION_INDEPENDENT_CODE ON CACHE BOOL "" FORCE)
if(WIN32)
    set(CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS OFF CACHE BOOL "" FORCE)
endif()
if(MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>" CACHE STRING "" FORCE)
endif()

set(KINE_WITH_FILAMENT ON CACHE BOOL "" FORCE)
set(KINE_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(KINE_SKIA_BUILD_SHARED OFF CACHE BOOL "Build Skia as a static library" FORCE)
set(KINE_FILAMENT_BACKEND VULKAN CACHE STRING "Use the unified Vulkan compositor path for Filament and Skia" FORCE)
set(KINE_FILAMENT_VULKAN_READBACK ON CACHE BOOL "Enable offscreen Filament ViewportFrame readback" FORCE)
add_subdirectory(kine_render_shim)
add_subdirectory(kine_skia)
add_subdirectory(kine_servo)
add_subdirectory(kine_vulkan_compositor)
add_subdirectory(kine_gl_compositor)

option(KINE_WITH_OPENXR "Build initial OpenXR native integration and probe" OFF)
if(KINE_WITH_OPENXR)
    add_subdirectory(kine_openxr)
endif()

if(TARGET kine_filament_shim AND TARGET kine_vulkan_compositor)
    target_link_libraries(kine_filament_shim PUBLIC kine_vulkan_compositor)
endif()

      
set(LUAU_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_WEB OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(LUAU_STATIC_CRT ON CACHE BOOL "" FORCE)
set(LUAU_WERROR OFF CACHE BOOL "" FORCE)

                                                
set(LUAU_EXTERN_C ON CACHE BOOL "" FORCE)

add_subdirectory(luau)

          
set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
set(MANIFOLD_DEBUG OFF CACHE BOOL "" FORCE)
set(MANIFOLD_ASSERT OFF CACHE BOOL "" FORCE)
set(MANIFOLD_TIMING OFF CACHE BOOL "" FORCE)
set(MANIFOLD_STRICT OFF CACHE BOOL "" FORCE)
set(MANIFOLD_NO_IOSTREAM OFF CACHE BOOL "" FORCE)
set(MANIFOLD_DOWNLOADS ON CACHE BOOL "" FORCE)
                                                                             
                                                                             
set(MANIFOLD_PAR OFF CACHE BOOL "" FORCE)
set(MANIFOLD_OPTIMIZED ON CACHE BOOL "" FORCE)
set(MANIFOLD_TEST OFF CACHE BOOL "" FORCE)
set(MANIFOLD_PYBIND OFF CACHE BOOL "" FORCE)
set(MANIFOLD_CBIND ON CACHE BOOL "" FORCE)
set(MANIFOLD_USE_BUILTIN_TBB OFF CACHE BOOL "" FORCE)
set(MANIFOLD_USE_BUILTIN_NANOBIND OFF CACHE BOOL "" FORCE)
set(TRACY_ENABLE OFF CACHE BOOL "" FORCE)
set(TRACY_MEMORY_USAGE OFF CACHE BOOL "" FORCE)
set(MANIFOLD_FUZZ OFF CACHE BOOL "" FORCE)
set(ASSIMP_ENABLE OFF CACHE BOOL "" FORCE)
add_subdirectory(manifold)

       
set(TRACY_ENABLE ON CACHE BOOL "Enable Tracy profiler" FORCE)
set(TRACY_ON_DEMAND ON CACHE BOOL "Only profile while Tracy is connected" FORCE)
set(TRACY_STATIC ON CACHE BOOL "Build Tracy statically" FORCE)
set(TRACY_LTO OFF CACHE BOOL "" FORCE)
if(KINE_MSVC_DISABLE_COMPILER_CACHE OR CMAKE_C_COMPILER_LAUNCHER OR CMAKE_CXX_COMPILER_LAUNCHER)
                                                                            
    set(NO_CCACHE ON CACHE BOOL "Use the parent compiler launcher" FORCE)
endif()

                                                                              
                                                                                
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tracy/CMakeLists.txt")
    FetchContent_Declare(
        tracy
        SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/tracy"
    )
else()
    FetchContent_Declare(
        tracy
        GIT_REPOSITORY https://github.com/wolfpld/tracy.git
        GIT_TAG v0.15.0
        GIT_SHALLOW TRUE
        GIT_PROGRESS TRUE
    )
endif()

FetchContent_MakeAvailable(tracy)

                                                                         
                                                                     
find_package(GameNetworkingSockets CONFIG QUIET)
if(NOT TARGET GameNetworkingSockets::shared AND NOT TARGET GameNetworkingSockets::static)
    set(BUILD_STATIC_LIB OFF CACHE BOOL "Do not duplicate the GNS runtime" FORCE)
    set(BUILD_SHARED_LIB ON CACHE BOOL "Build GNS as a distributable shared library" FORCE)
    set(BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
    set(BUILD_TESTS OFF CACHE BOOL "" FORCE)
    FetchContent_Declare(kine_gns
        GIT_REPOSITORY https://github.com/ValveSoftware/GameNetworkingSockets.git
        GIT_TAG v1.6.1
        GIT_SHALLOW TRUE)
    FetchContent_MakeAvailable(kine_gns)
endif()
                                                                      
if(TARGET GameNetworkingSockets AND NOT GameNetworkingSockets_FOUND)
    set_target_properties(GameNetworkingSockets PROPERTIES
        LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
        ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")
endif()
add_subdirectory(kine_networking)

              
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/kine_jolt")
    add_subdirectory(kine_jolt)
endif()

                         
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/kine_recast")
    add_subdirectory(kine_recast)
endif()

                                                                       
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/kinemium_libs.c" "void kinemium_libs_anchor(void) {}\n")

           
set(ZSTD_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_STATIC ON CACHE BOOL "" FORCE)

add_subdirectory(zstd)

         
add_subdirectory(miniz)

                                      
include("${CMAKE_CURRENT_LIST_DIR}/../cmake/rocksdb.cmake")

         
add_subdirectory(webview)

      
add_subdirectory(libyaml)

                                                                           
                                                                         
option(KINE_WITH_CRASHPAD "Link Crashpad crash reporting into Kinemium" ON)
set(KINE_CRASHPAD_ARCHIVES)
if(KINE_WITH_CRASHPAD AND NOT ANDROID AND NOT EMSCRIPTEN AND
   (WIN32 OR APPLE OR CMAKE_SYSTEM_NAME STREQUAL "Linux"))
    add_subdirectory(kine_crashpad)
endif()

                                                              
if(NOT ANDROID AND NOT EMSCRIPTEN AND
   (WIN32 OR CMAKE_SYSTEM_NAME STREQUAL "Linux" OR CMAKE_SYSTEM_NAME STREQUAL "FreeBSD"))
    add_subdirectory(kine_shader_compiler)
endif()

add_library(KinemiumLibs STATIC EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_BINARY_DIR}/kinemium_libs.c"
)
target_compile_features(KinemiumLibs PRIVATE cxx_std_20)

if(MSVC)
    get_filename_component(KINE_MSVC_COMPILER_DIR "${CMAKE_CXX_COMPILER}" DIRECTORY)
    get_filename_component(KINE_MSVC_INCLUDE_DIR "${KINE_MSVC_COMPILER_DIR}/../../../include" ABSOLUTE)
    get_filename_component(KINE_MSVC_LIBRARY_DIR "${KINE_MSVC_COMPILER_DIR}/../../../lib/${KINE_WINDOWS_TARGET_ARCH}" ABSOLUTE)
    target_include_directories(KinemiumLibs PRIVATE "${KINE_MSVC_INCLUDE_DIR}")

    file(GLOB KINE_WINDOWS_UCRT_DIRS "C:/Program Files (x86)/Windows Kits/10/Include/*/ucrt")
    list(SORT KINE_WINDOWS_UCRT_DIRS ORDER DESCENDING)
    list(LENGTH KINE_WINDOWS_UCRT_DIRS KINE_WINDOWS_UCRT_DIR_COUNT)
    if(KINE_WINDOWS_UCRT_DIR_COUNT EQUAL 0)
        message(FATAL_ERROR "Windows SDK UCRT headers were not found")
    endif()
    list(GET KINE_WINDOWS_UCRT_DIRS 0 KINE_WINDOWS_UCRT_DIR)
    target_include_directories(KinemiumLibs PRIVATE "${KINE_WINDOWS_UCRT_DIR}")

    file(GLOB KINE_WINDOWS_LIBRARY_ROOTS "C:/Program Files (x86)/Windows Kits/10/Lib/*")
    list(SORT KINE_WINDOWS_LIBRARY_ROOTS ORDER DESCENDING)
    list(LENGTH KINE_WINDOWS_LIBRARY_ROOTS KINE_WINDOWS_LIBRARY_ROOT_COUNT)
    if(KINE_WINDOWS_LIBRARY_ROOT_COUNT EQUAL 0)
        message(FATAL_ERROR "Windows SDK library directory was not found")
    endif()
    list(GET KINE_WINDOWS_LIBRARY_ROOTS 0 KINE_WINDOWS_LIBRARY_ROOT)
    target_link_directories(KinemiumLibs PRIVATE
        "${KINE_MSVC_LIBRARY_DIR}"
        "${KINE_WINDOWS_LIBRARY_ROOT}/ucrt/${KINE_WINDOWS_TARGET_ARCH}"
        "${KINE_WINDOWS_LIBRARY_ROOT}/um/${KINE_WINDOWS_TARGET_ARCH}"
    )
endif()

set_target_properties(KinemiumLibs PROPERTIES
    OUTPUT_NAME "KinemiumLibs"
    PREFIX ""
    RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
    ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
)

                                                                           
                                                                           
                                                                      
function(kine_add_odin_library_alias ALIAS_NAME SOURCE_FILE)
    set(_alias_path "${CMAKE_BINARY_DIR}/lib/${ALIAS_NAME}${CMAKE_STATIC_LIBRARY_SUFFIX}")
    add_custom_command(
        OUTPUT "${_alias_path}"
        COMMAND ${CMAKE_COMMAND} -E rm -f "${_alias_path}"
                                                                         
                                                                             
                                                                  
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SOURCE_FILE}" "${_alias_path}"
        DEPENDS "${SOURCE_FILE}"
        COMMENT "Generating Odin native library: ${ALIAS_NAME}${CMAKE_STATIC_LIBRARY_SUFFIX}"
        VERBATIM
    )
    set(KINE_ODIN_LIBRARY_OUTPUTS
        ${KINE_ODIN_LIBRARY_OUTPUTS} "${_alias_path}"
        PARENT_SCOPE)
endfunction()

kine_add_odin_library_alias(kine_filament "$<TARGET_FILE:kine_filament_shim>")
kine_add_odin_library_alias(kine_skia "$<TARGET_FILE:kine_skia>")
kine_add_odin_library_alias(kine_vk "$<TARGET_FILE:kine_vulkan_compositor>")
kine_add_odin_library_alias(kine_gl "$<TARGET_FILE:kine_gl_compositor>")
kine_add_odin_library_alias(kine_networking "$<TARGET_FILE:kine_networking>")
kine_add_odin_library_alias(kine_jolt "$<TARGET_FILE:JoltWrapper>")
kine_add_odin_library_alias(kine_jolt_core "$<TARGET_FILE:Jolt>")
if(TARGET RecastWrapper)
    kine_add_odin_library_alias(kine_recast "$<TARGET_FILE:RecastWrapper>")
    kine_add_odin_library_alias(kine_recast_core "$<TARGET_FILE:Recast>")
    kine_add_odin_library_alias(kine_detour "$<TARGET_FILE:Detour>")
endif()
kine_add_odin_library_alias(kine_assimp "$<TARGET_FILE:assimp>")
if(TARGET kine_crashpad)
    kine_add_odin_library_alias(kine_crashpad "$<TARGET_FILE:kine_crashpad>")
endif()
add_library(kine_csg STATIC kine_csg/csg.cpp)
target_compile_features(kine_csg PRIVATE cxx_std_20)
target_link_libraries(kine_csg PRIVATE manifold assimp)
kine_add_odin_library_alias(kine_csg "$<TARGET_FILE:kine_csg>")
kine_add_odin_library_alias(kine_manifold "$<TARGET_FILE:manifold>")
if(TARGET rocksdb)
    kine_add_odin_library_alias(kine_rocksdb "$<TARGET_FILE:rocksdb>")
endif()
if(TARGET zlibstatic)
    kine_add_odin_library_alias(kine_zlib "$<TARGET_FILE:zlibstatic>")
endif()
if(TARGET SDL3::SDL3-static)
    kine_add_odin_library_alias(kine_sdl3 "$<TARGET_FILE:SDL3::SDL3-static>")
elseif(TARGET SDL3-static)
    kine_add_odin_library_alias(kine_sdl3 "$<TARGET_FILE:SDL3-static>")
endif()

foreach(_skia_target IN ITEMS
        kine_skia_skiacore
        kine_skia_svg
        kine_skia_skshaper
        kine_skia_skunicode_core
        kine_skia_skunicode_icu)
    kine_add_odin_library_alias("${_skia_target}" "$<TARGET_FILE:${_skia_target}>")
endforeach()

                                                               
set(KINE_COMPONENT_TARGETS
    kine_html
    kine_shader_compiler
              
    kine_render_shim
    kine_filament_shim
    matp
    filamat
    filament
    backend
    bluegl
    bluevk
    filabridge
    filaflat
    utils
    geometry
    smol-v
    libzstd_static
    rocksdb
    yaml
    miniz
    webview_core_static
    uberarchive
    shaders

                                                                          
                                                                              
                                                                              
                                                                         
                                 
    kine_vulkan_compositor

                        
    JoltWrapper
    Jolt
    kine_csg
    manifold
    assimp
    zlibstatic

                                                                               
                                                                       
    RecastWrapper
    Recast
    Detour

                                                                            
    ${KINE_CRASHPAD_ARCHIVES}

                                                                              
                                                                              
)

set(KINE_COMPONENT_TARGET_FILES)
set(KINE_COMPONENT_TARGET_DEPENDENCIES)
foreach(_dep IN LISTS KINE_COMPONENT_TARGETS)
    if(TARGET ${_dep})
        target_link_libraries(KinemiumLibs PUBLIC ${_dep})
        list(APPEND KINE_COMPONENT_TARGET_FILES "$<TARGET_FILE:${_dep}>")
        get_target_property(_dep_imported ${_dep} IMPORTED)
        if(_dep_imported)
            list(APPEND KINE_COMPONENT_TARGET_DEPENDENCIES "$<TARGET_FILE:${_dep}>")
        else()
            list(APPEND KINE_COMPONENT_TARGET_DEPENDENCIES "${_dep}")
        endif()
    endif()
endforeach()



                                                                              
                                                                         
                                                                        
set(KINE_FILAMENT_ARCHIVE_NAMES
    filament-iblprefilter
    matp filamat filament backend bluegl bluevk filabridge filaflat utils
    geometry smol-v zstd uberarchive shaders
)
if(WIN32)
    if(NOT FILAMENT_LIB_ARCH)
        set(FILAMENT_LIB_ARCH "x86_64")
    endif()
    if(CMAKE_BUILD_TYPE STREQUAL "Debug")
        set(KINE_FILAMENT_CRT_DIR "mtd")
    else()
        set(KINE_FILAMENT_CRT_DIR "mt")
    endif()
    set(KINE_FILAMENT_ARCHIVE_DIR "${FILAMENT_DIR}/lib/${FILAMENT_LIB_ARCH}/${KINE_FILAMENT_CRT_DIR}")
else()
                                                                         
                                                                              
                                                                             
    set(KINE_FILAMENT_ARCHIVE_DIR "${FILAMENT_DIR}/lib")
endif()
file(GLOB_RECURSE _kine_dawn_archives LIST_DIRECTORIES FALSE
    "${KINE_FILAMENT_ARCHIVE_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}webgpu_dawn${CMAKE_STATIC_LIBRARY_SUFFIX}")
if(_kine_dawn_archives)
    list(APPEND KINE_FILAMENT_ARCHIVE_NAMES webgpu_dawn)
endif()
foreach(_filament_archive IN LISTS KINE_FILAMENT_ARCHIVE_NAMES)
    if(WIN32)
        find_library(_filament_archive_path
            NAMES "${_filament_archive}"
            PATHS "${KINE_FILAMENT_ARCHIVE_DIR}"
            NO_DEFAULT_PATH
            NO_CACHE
            REQUIRED
        )
    else()
        set(_filament_archive_name
            "${CMAKE_STATIC_LIBRARY_PREFIX}${_filament_archive}${CMAKE_STATIC_LIBRARY_SUFFIX}"
        )
        file(GLOB_RECURSE _filament_archive_candidates
            LIST_DIRECTORIES FALSE
            "${KINE_FILAMENT_ARCHIVE_DIR}/${_filament_archive_name}"
        )
        list(LENGTH _filament_archive_candidates _filament_archive_count)
        if(NOT _filament_archive_count EQUAL 1)
            message(FATAL_ERROR
                "Expected exactly one ${_filament_archive_name} below "
                "${KINE_FILAMENT_ARCHIVE_DIR}; found ${_filament_archive_count}: "
                "${_filament_archive_candidates}"
            )
        endif()
        list(GET _filament_archive_candidates 0 _filament_archive_path)
    endif()
    list(APPEND KINE_COMPONENT_TARGET_FILES "${_filament_archive_path}")
    list(APPEND KINE_COMPONENT_TARGET_DEPENDENCIES "${_filament_archive_path}")
    kine_add_odin_library_alias("kine_filament_${_filament_archive}" "${_filament_archive_path}")
    unset(_filament_archive_path)
    unset(_filament_archive_candidates)
    unset(_filament_archive_name)
endforeach()

                                                                                
                                                                              
                                                                              
                                                     
                                                                            
                                                                   
foreach(_skia_dep IN ITEMS
        kine_skia
        kine_skia_skiacore
        kine_skia_svg
        kine_skia_skshaper
        kine_skia_skunicode_core
        kine_skia_skunicode_icu
        kine_gl_compositor)
    if(TARGET ${_skia_dep})
        target_link_libraries(KinemiumLibs PUBLIC ${_skia_dep})
        list(APPEND KINE_COMPONENT_TARGET_FILES "$<TARGET_FILE:${_skia_dep}>")
        list(APPEND KINE_COMPONENT_TARGET_DEPENDENCIES "${_skia_dep}")
    endif()
endforeach()

if(WIN32 AND Vulkan_LIBRARY)
    list(APPEND KINE_COMPONENT_TARGET_FILES "${Vulkan_LIBRARY}")
    list(APPEND KINE_COMPONENT_TARGET_DEPENDENCIES "${Vulkan_LIBRARY}")
    kine_add_odin_library_alias(kine_vulkan_loader "${Vulkan_LIBRARY}")
endif()

add_custom_target(KinemiumOdinAliases ALL
    DEPENDS ${KINE_ODIN_LIBRARY_OUTPUTS}
)

                                                                              
                                                                      
                                                                             
set(KINE_COMPONENT_STAMP "${CMAKE_CURRENT_BINARY_DIR}/kinemium_component_inputs.stamp")
add_custom_command(
    OUTPUT "${KINE_COMPONENT_STAMP}"
    COMMAND ${CMAKE_COMMAND} -E touch "${KINE_COMPONENT_STAMP}"
    DEPENDS ${KINE_COMPONENT_TARGET_DEPENDENCIES}
    COMMENT "Refreshing aggregate native library dependencies"
    VERBATIM
)
set_source_files_properties(
    "${CMAKE_CURRENT_BINARY_DIR}/kinemium_libs.c"
    PROPERTIES OBJECT_DEPENDS "${KINE_COMPONENT_STAMP}"
)

if(WIN32)
    target_link_libraries(KinemiumLibs PRIVATE
        user32 gdi32 ole32 shell32 opengl32 advapi32 imm32 setupapi version winmm delayimp
    )
elseif(APPLE)
    target_link_libraries(KinemiumLibs PRIVATE
        "-framework AppKit"
        "-framework Cocoa"
        "-framework CoreFoundation"
        "-framework CoreGraphics"
        "-framework CoreServices"
        "-framework CoreText"
        "-framework CoreVideo"
        "-framework IOKit"
        "-framework Metal"
        "-framework MetalKit"
        "-framework OpenGL"
        "-framework QuartzCore"
        "-framework UniformTypeIdentifiers"
    )
else()
    target_link_libraries(KinemiumLibs PRIVATE
        GL
        X11
        ${CMAKE_DL_LIBS}
        Threads::Threads
        m
    )
endif()

                                                                          
if(MSVC)
                                                                        
                                                                             
                                                                           
    set(_kine_msvc_bundle "$<TARGET_FILE:libzstd_static>;$<TARGET_FILE:miniz>;$<TARGET_FILE:yaml>")
    if(TARGET kine_shader_compiler)
        list(APPEND _kine_msvc_bundle "$<TARGET_FILE:kine_shader_compiler>")
    endif()
    set_target_properties(KinemiumLibs PROPERTIES
        STATIC_LIBRARY_OPTIONS "${_kine_msvc_bundle}"
    )
elseif(APPLE)
    set(_kine_bundle_archive "$<TARGET_FILE:KinemiumLibs>.bundle")
    set(_kine_libtool_cmd
        libtool -static -o "${_kine_bundle_archive}"
        "$<TARGET_FILE:KinemiumLibs>"
        ${KINE_COMPONENT_TARGET_FILES}
    )
    add_custom_command(TARGET KinemiumLibs POST_BUILD
        COMMAND ${_kine_libtool_cmd}
        COMMAND ${CMAKE_COMMAND} -E rename
            "${_kine_bundle_archive}"
            "$<TARGET_FILE:KinemiumLibs>"
        COMMENT "Bundling component static libraries into KinemiumLibs.a via libtool"
        COMMAND_EXPAND_LISTS
        VERBATIM
    )
else()
                                                                           
                                                                         
                                                                          
                                                                            
    set(_kine_anchor_archive "$<TARGET_FILE:KinemiumLibs>.anchor")
    set(_kine_linker_script "${CMAKE_CURRENT_BINARY_DIR}/KinemiumLibs.ld")
    set(_kine_linker_content "GROUP (\n  ${_kine_anchor_archive}\n")
    foreach(_component_file IN LISTS KINE_COMPONENT_TARGET_FILES)
        string(APPEND _kine_linker_content "  ${_component_file}\n")
    endforeach()
    string(APPEND _kine_linker_content ")\n")
    if(KINE_HTML_NATIVE_LIBS)
        string(APPEND _kine_linker_content "INPUT (${KINE_HTML_NATIVE_LIBS})\n")
    endif()
    file(GENERATE OUTPUT "${_kine_linker_script}" CONTENT "${_kine_linker_content}")
    add_custom_command(TARGET KinemiumLibs POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "$<TARGET_FILE:KinemiumLibs>" "${_kine_anchor_archive}"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_kine_linker_script}" "$<TARGET_FILE:KinemiumLibs>"
        COMMENT "Generating KinemiumLibs.a GNU ld archive group"
        VERBATIM
    )
endif()

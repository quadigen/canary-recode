cmake_minimum_required(VERSION 3.25)

project(kine_skia VERSION 0.1.0 LANGUAGES CXX)

include(ExternalProject)

option(KINE_SKIA_PREBUILT "Use downloaded Skia release libraries and their feature definitions" OFF)

                                                                               
         
                                                                               

option(
    KINE_BUILD_SHARED
    "Build Kinemium native wrappers as shared libraries"
    OFF
)

option(
    KINE_SKIA_BUILD_SHARED
    "Build the Skia wrapper as an isolated shared library"
    OFF
)

option(
    KINE_SKIA_AUTO_DOWNLOAD
    "Download and build Skia automatically when KINE_SKIA_DIR is not set"
    ON
)

option(
    KINE_SKIA_UPDATE_DISCONNECTED
    "Do not update the downloaded Skia checkout during normal builds"
    ON
)

set(
    KINE_SKIA_BACKEND
    "VULKAN"
    CACHE STRING
    "Skia build backend: VULKAN, OPENGL or RASTER"
)

set_property(
    CACHE KINE_SKIA_BACKEND
    PROPERTY STRINGS
        VULKAN
        OPENGL
        RASTER
)

option(
    KINE_SKIA_DUAL_BACKEND
    "Also compile Skia's OpenGL Ganesh backend in VULKAN builds"
    ON
)

set(
    KINE_SKIA_GIT_TAG
    "12610b69511d842ef7c55c859a4d7e88f5c3efbe"
    CACHE STRING
    "Skia git tag, branch, or commit to download"
)

set(
    KINE_SKIA_BUILD_NAME
    "Kinemium"
    CACHE STRING
    "Skia GN output directory name under out/"
)

set(
    KINE_SKIA_LIBRARY
    ""
    CACHE FILEPATH
    "Path to an already built Skia core library"
)

set(
    KINE_SKIA_SVG_LIBRARY
    ""
    CACHE FILEPATH
    "Path to an already built Skia SVG library"
)

set(
    KINE_SKIA_SKSHAPER_LIBRARY
    ""
    CACHE FILEPATH
    "Path to an already built Skia SkShaper library"
)

set(
    KINE_SKIA_SKUNICODE_CORE_LIBRARY
    ""
    CACHE FILEPATH
    "Path to an already built Skia Unicode core library"
)

set(
    KINE_SKIA_SKUNICODE_ICU_LIBRARY
    ""
    CACHE FILEPATH
    "Path to an already built Skia Unicode ICU library"
)

set(
    KINE_SKIA_DIR
    ""
    CACHE PATH
    "Path to an existing Skia checkout"
)

set(
    KINE_SKIA_INCLUDE_DIR
    ""
    CACHE PATH
    "Path to Skia headers"
)

                                                                               
         
                                                                               

string(
    TOUPPER
    "${KINE_SKIA_BACKEND}"
    KINE_SKIA_BACKEND_UPPER
)

if(
    NOT KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN"
    AND
    NOT KINE_SKIA_BACKEND_UPPER STREQUAL "OPENGL"
    AND
    NOT KINE_SKIA_BACKEND_UPPER STREQUAL "RASTER"
)
    message(
        FATAL_ERROR
        "KINE_SKIA_BACKEND must be VULKAN, OPENGL or RASTER"
    )
endif()

                                                                               
                                         
                                                                               

set(KINE_SKIA_PREBUILT_LIBRARY_PROVIDED OFF)

if(KINE_SKIA_LIBRARY)
    set(KINE_SKIA_PREBUILT_LIBRARY_PROVIDED ON)
endif()

                                                                               
         
                                                                               

if(KINE_SKIA_BUILD_SHARED)
    set(KINE_SKIA_LIBRARY_TYPE SHARED)
else()
    set(KINE_SKIA_LIBRARY_TYPE STATIC)
endif()

add_library(
    kine_skia
    ${KINE_SKIA_LIBRARY_TYPE}

    src/kine_skia.cpp
)

                                                                              
                                                                             
                                                                        
set_target_properties(kine_skia PROPERTIES OUTPUT_NAME "kine_skia_component")

target_compile_features(
    kine_skia
    PRIVATE
        cxx_std_20
)

target_compile_definitions(kine_skia
    PUBLIC
        $<$<NOT:$<BOOL:${KINE_SKIA_BUILD_SHARED}>>:KINE_SKIA_STATIC>
)

target_include_directories(
    kine_skia

    PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
)

target_compile_definitions(
    kine_skia

    PRIVATE
        KINE_SKIA_BUILD_EXPORTS

    PUBLIC
        $<$<BOOL:${KINE_SKIA_BUILD_SHARED}>:KINE_BUILD_SHARED>
)

set_target_properties(
    kine_skia

    PROPERTIES
        PREFIX ""

        CXX_VISIBILITY_PRESET hidden
        VISIBILITY_INLINES_HIDDEN ON

        RUNTIME_OUTPUT_DIRECTORY
            "${CMAKE_BINARY_DIR}/bin"

        LIBRARY_OUTPUT_DIRECTORY
            "${CMAKE_BINARY_DIR}/bin"

        ARCHIVE_OUTPUT_DIRECTORY
            "${CMAKE_BINARY_DIR}/lib"
)

if(MSVC)
    set_property(
        TARGET kine_skia

        PROPERTY
            MSVC_RUNTIME_LIBRARY
            "MultiThreaded$<$<CONFIG:Debug>:Debug>"
    )
endif()

                                                                               
            
                                                                               

if(KINE_SKIA_DIR)
    set(
        KINE_SKIA_SOURCE_DIR
        "${KINE_SKIA_DIR}"
    )
else()
    set(
        KINE_SKIA_SOURCE_DIR
        "${CMAKE_CURRENT_BINARY_DIR}/skia-src"
    )
endif()

file(
    MAKE_DIRECTORY
    "${KINE_SKIA_SOURCE_DIR}"
)

if(
    KINE_SKIA_PREBUILT_LIBRARY_PROVIDED
    AND
    NOT KINE_SKIA_DIR
    AND
    NOT KINE_SKIA_INCLUDE_DIR
)
    message(
        FATAL_ERROR
        "KINE_SKIA_INCLUDE_DIR must be set when using "
        "KINE_SKIA_LIBRARY without KINE_SKIA_DIR"
    )
endif()

if(NOT KINE_SKIA_INCLUDE_DIR)
    set(
        KINE_SKIA_INCLUDE_DIR
        "${KINE_SKIA_SOURCE_DIR}"
    )
endif()

                                                                               
                           
                                                                               

if(KINE_SKIA_PREBUILT_LIBRARY_PROVIDED)
    get_filename_component(
        KINE_SKIA_OUTPUT_DIR
        "${KINE_SKIA_LIBRARY}"
        DIRECTORY
    )
else()
    set(
        KINE_SKIA_OUTPUT_DIR
        "${KINE_SKIA_SOURCE_DIR}/out/${KINE_SKIA_BUILD_NAME}"
    )
endif()

if(NOT KINE_SKIA_LIBRARY)
    set(
        KINE_SKIA_LIBRARY
        "${KINE_SKIA_OUTPUT_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}skia${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
endif()

if(NOT KINE_SKIA_SVG_LIBRARY)
    set(
        KINE_SKIA_SVG_LIBRARY
        "${KINE_SKIA_OUTPUT_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}svg${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
endif()

if(NOT KINE_SKIA_SKSHAPER_LIBRARY)
    set(
        KINE_SKIA_SKSHAPER_LIBRARY
        "${KINE_SKIA_OUTPUT_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}skshaper${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
endif()

if(NOT KINE_SKIA_SKUNICODE_CORE_LIBRARY)
    set(
        KINE_SKIA_SKUNICODE_CORE_LIBRARY
        "${KINE_SKIA_OUTPUT_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}skunicode_core${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
endif()

if(NOT KINE_SKIA_SKUNICODE_ICU_LIBRARY)
    set(
        KINE_SKIA_SKUNICODE_ICU_LIBRARY
        "${KINE_SKIA_OUTPUT_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}skunicode_icu${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
endif()

                                                                               
                         
                                                                               

if(KINE_SKIA_PREBUILT)
    if(NOT KINE_SKIA_PREBUILT_LIBRARY_PROVIDED)
        message(FATAL_ERROR "A Skia prebuilt requires KINE_SKIA_LIBRARY; run tools/fetch_skia.py")
    endif()
    target_compile_definitions(kine_skia PRIVATE ${KINE_SKIA_PREBUILT_DEFINITIONS})
endif()

function(kine_skia_import_library target_name library_path)
    add_library(
        ${target_name}
        STATIC
        IMPORTED
        GLOBAL
    )

    set_target_properties(
        ${target_name}

        PROPERTIES
            IMPORTED_LOCATION
                "${library_path}"

            INTERFACE_INCLUDE_DIRECTORIES
                "${KINE_SKIA_INCLUDE_DIR}"
    )
endfunction()

kine_skia_import_library(
    kine_skia_skiacore
    "${KINE_SKIA_LIBRARY}"
)

kine_skia_import_library(
    kine_skia_svg
    "${KINE_SKIA_SVG_LIBRARY}"
)

kine_skia_import_library(
    kine_skia_skshaper
    "${KINE_SKIA_SKSHAPER_LIBRARY}"
)

kine_skia_import_library(
    kine_skia_skunicode_core
    "${KINE_SKIA_SKUNICODE_CORE_LIBRARY}"
)

kine_skia_import_library(
    kine_skia_skunicode_icu
    "${KINE_SKIA_SKUNICODE_ICU_LIBRARY}"
)

                                                                               
        
                                                                               

if(KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN")
    find_package(
        Vulkan
        QUIET
    )

    if(NOT Vulkan_FOUND)
        message(
            WARNING
            "Vulkan SDK was not found by CMake. "
            "Skia's vendored Vulkan headers will still be used when possible, "
            "but the final linker may require Vulkan_LIBRARY."
        )
    endif()
endif()

                                                                               
                     
                                                                               

if(
    NOT KINE_SKIA_DIR
    AND
    NOT KINE_SKIA_PREBUILT_LIBRARY_PROVIDED
)
    if(NOT KINE_SKIA_AUTO_DOWNLOAD)
        message(
            FATAL_ERROR
            "KINE_SKIA_DIR or KINE_SKIA_LIBRARY must be set when "
            "KINE_SKIA_AUTO_DOWNLOAD is OFF"
        )
    endif()

    find_package(
        Python3
        REQUIRED
        COMPONENTS Interpreter
    )

                                                                               
                      
                                                                               

    set(
        KINE_SKIA_GN_ARGS

        "is_debug=false"
        "is_official_build=false"
        "is_component_build=false"

                
        "skia_enable_ganesh=true"

             
        "skia_enable_svg=true"
        "skia_use_expat=true"
        "skia_use_system_expat=false"

                          
        "skia_enable_skshaper=true"

        "skia_use_harfbuzz=true"
        "skia_use_system_harfbuzz=false"

        "skia_use_icu=true"
        "skia_use_system_icu=false"

               
        "skia_use_freetype=true"
        "skia_use_system_freetype2=false"

                    
        "skia_use_dng_sdk=false"
    )

                                                                               
                 
                                                                               

    if(KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN")
        if(KINE_SKIA_DUAL_BACKEND)
            set(_kine_skia_use_gl "true")
        else()
            set(_kine_skia_use_gl "false")
        endif()
        list(
            APPEND
            KINE_SKIA_GN_ARGS

            "skia_use_vulkan=true"
            "skia_use_gl=${_kine_skia_use_gl}"
        )
    elseif(KINE_SKIA_BACKEND_UPPER STREQUAL "OPENGL")
        list(
            APPEND
            KINE_SKIA_GN_ARGS

            "skia_use_vulkan=false"
            "skia_use_gl=true"
        )
    else()
        list(
            APPEND
            KINE_SKIA_GN_ARGS

            "skia_use_vulkan=false"
            "skia_use_gl=false"
        )
    endif()

                                                                               
               
                                                                               

    if(WIN32)
        list(
            APPEND
            KINE_SKIA_GN_ARGS

            "extra_cflags=[\"/MT\"]"
            "extra_cflags_cc=[\"/MT\"]"
        )
    else()
        list(
            APPEND
            KINE_SKIA_GN_ARGS

            "extra_cflags=[\"-fPIC\"]"
            "extra_cflags_cc=[\"-fPIC\"]"
        )
    endif()

    list(
        JOIN
        KINE_SKIA_GN_ARGS
        " "
        KINE_SKIA_GN_ARGS_STRING
    )

                                                                               
           
                                                                               

    find_program(
        KINE_SKIA_NINJA
        NAMES
            ninja
            ninja-build
    )

    if(KINE_SKIA_NINJA)
        set(
            KINE_SKIA_NINJA_COMMAND
            "${KINE_SKIA_NINJA}"
        )

        set(
            KINE_SKIA_FETCH_NINJA_COMMAND
            ""
        )
    else()
        set(
            KINE_SKIA_NINJA_COMMAND
            "<SOURCE_DIR>/third_party/ninja/ninja${CMAKE_EXECUTABLE_SUFFIX}"
        )

        set(
            KINE_SKIA_FETCH_NINJA_COMMAND

            COMMAND
                "${Python3_EXECUTABLE}"
                "bin/fetch-ninja"
        )
    endif()

                                                                               
                     
                                                                               

    ExternalProject_Add(
        kine_skia_external

        GIT_REPOSITORY
            "https://skia.googlesource.com/skia.git"

        GIT_TAG
            "${KINE_SKIA_GIT_TAG}"

        GIT_SHALLOW
            FALSE

        UPDATE_DISCONNECTED
            "${KINE_SKIA_UPDATE_DISCONNECTED}"

        SOURCE_DIR
            "${KINE_SKIA_SOURCE_DIR}"

        BUILD_IN_SOURCE
            TRUE

        CONFIGURE_COMMAND
            git config core.longpaths true

                                                                 
                                                                        
                                                                              
            COMMAND
                "${Python3_EXECUTABLE}"
                -c
                "import re,pathlib; p=pathlib.Path('DEPS'); t=p.read_text(encoding='utf-8'); t=re.sub(r\"[ \\t]*'third_party/externals/dawn'[^,\\n]*,?\\n\",\"\",t); p.write_text(t,encoding='utf-8'); print('Patched DEPS: dawn removed')"

            COMMAND
                "${CMAKE_COMMAND}"
                -E env

                "GIT_SYNC_DEPS_SKIP_EMSDK=1"
                "GIT_CONFIG_COUNT=1"
                "GIT_CONFIG_KEY_0=core.longpaths"
                "GIT_CONFIG_VALUE_0=true"

                "${Python3_EXECUTABLE}"
                "tools/git-sync-deps"

            ${KINE_SKIA_FETCH_NINJA_COMMAND}

            COMMAND
                "<SOURCE_DIR>/bin/gn${CMAKE_EXECUTABLE_SUFFIX}"
                "gen"
                "out/${KINE_SKIA_BUILD_NAME}"
                "--args=${KINE_SKIA_GN_ARGS_STRING}"

                                                               
         
                                         
        BUILD_COMMAND
            "${KINE_SKIA_NINJA_COMMAND}"
            "-C"
            "out/${KINE_SKIA_BUILD_NAME}"
            "skia"
            "svg"
            "skshaper"
            "skunicode_core"
            "skunicode_icu"

        INSTALL_COMMAND
            ""

        BUILD_BYPRODUCTS
            "${KINE_SKIA_LIBRARY}"
            "${KINE_SKIA_SVG_LIBRARY}"
            "${KINE_SKIA_SKSHAPER_LIBRARY}"
            "${KINE_SKIA_SKUNICODE_CORE_LIBRARY}"
            "${KINE_SKIA_SKUNICODE_ICU_LIBRARY}"
    )

    add_dependencies(
        kine_skia_skiacore
        kine_skia_external
    )

    add_dependencies(
        kine_skia_svg
        kine_skia_external
    )

    add_dependencies(
        kine_skia_skshaper
        kine_skia_external
    )

    add_dependencies(
        kine_skia_skunicode_core
        kine_skia_external
    )

    add_dependencies(
        kine_skia_skunicode_icu
        kine_skia_external
    )

    add_dependencies(
        kine_skia
        kine_skia_external
    )
endif()

                                                                               
         
                                                                               

target_include_directories(
    kine_skia

    PRIVATE
        "${KINE_SKIA_INCLUDE_DIR}"
)

if(KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN")
    target_include_directories(
        kine_skia

        PRIVATE
            "${KINE_SKIA_SOURCE_DIR}/third_party/externals/vulkan-headers/include"
    )
endif()

                                                                               
              
 
                                                                   
                                                                               
 
                                   
 
       
                
                        
                            
                     
                                                                               

target_link_libraries(
    kine_skia

    PRIVATE
        kine_skia_svg
        kine_skia_skshaper
        kine_skia_skunicode_icu
        kine_skia_skunicode_core
        kine_skia_skiacore
)

                                                                               
        
                                                                               

if(KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN")
    target_compile_definitions(
        kine_skia

        PRIVATE
            KINE_SKIA_BUILD_VULKAN=1
    )

    if(KINE_SKIA_DUAL_BACKEND)
        target_compile_definitions(
            kine_skia

            PRIVATE
                KINE_SKIA_BUILD_GL=1
        )
    endif()

    if(Vulkan_FOUND)
        target_link_libraries(
            kine_skia

            PRIVATE
                Vulkan::Vulkan
        )
    endif()
elseif(KINE_SKIA_BACKEND_UPPER STREQUAL "OPENGL")
    target_compile_definitions(
        kine_skia

        PRIVATE
            KINE_SKIA_BUILD_GL=1
    )
endif()

                                                                               
                    
                                                                               

if(WIN32)
    if(KINE_SKIA_PREBUILT)
        target_link_libraries(kine_skia PRIVATE d3d12 d3dcompiler)
    endif()
    target_link_libraries(
        kine_skia

        PRIVATE
            user32
            gdi32
            ole32
            shell32
            advapi32
    )

    if(KINE_SKIA_BACKEND_UPPER STREQUAL "OPENGL")
        target_link_libraries(
            kine_skia

            PRIVATE
                opengl32
        )
    endif()

elseif(APPLE)
    target_link_libraries(
        kine_skia

        PRIVATE
            "-framework CoreFoundation"
            "-framework CoreGraphics"
            "-framework CoreText"
            "-framework CoreServices"
    )

elseif(ANDROID)
    target_link_libraries(
        kine_skia

        PRIVATE
            dl
            m
    )

    if(KINE_SKIA_BACKEND_UPPER STREQUAL "OPENGL")
        target_link_libraries(
            kine_skia

            PRIVATE
                EGL
                GLESv3
        )
    elseif(KINE_SKIA_BACKEND_UPPER STREQUAL "VULKAN")
        target_link_libraries(
            kine_skia

            PRIVATE
                vulkan
        )
    endif()

else()
    target_link_libraries(
        kine_skia

        PRIVATE
            Threads::Threads
            ${CMAKE_DL_LIBS}
            m
    )
endif()


                                                                             
add_executable(
    kine_skia_rtl_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/../../tests/skia_rtl_smoke.cpp"
)
target_link_libraries(kine_skia_rtl_smoke PRIVATE kine_skia)
if(UNIX AND NOT APPLE AND NOT ANDROID)
    target_link_libraries(kine_skia_rtl_smoke PRIVATE GL)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(KINE_FONTCONFIG QUIET IMPORTED_TARGET fontconfig)
        if(TARGET PkgConfig::KINE_FONTCONFIG)
            target_link_libraries(kine_skia_rtl_smoke PRIVATE PkgConfig::KINE_FONTCONFIG)
        endif()
    endif()
endif()
set_target_properties(
    kine_skia_rtl_smoke
    PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_BINARY_DIR}/bin>"
)

add_executable(
    kine_skia_squircle_clip_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/../../tests/skia_squircle_clip_smoke.cpp"
)
target_link_libraries(kine_skia_squircle_clip_smoke PRIVATE kine_skia)
if(UNIX AND NOT APPLE AND NOT ANDROID)
    target_link_libraries(kine_skia_squircle_clip_smoke PRIVATE GL)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(KINE_FONTCONFIG QUIET IMPORTED_TARGET fontconfig)
        if(TARGET PkgConfig::KINE_FONTCONFIG)
            target_link_libraries(kine_skia_squircle_clip_smoke PRIVATE PkgConfig::KINE_FONTCONFIG)
        endif()
    endif()
endif()
set_target_properties(
    kine_skia_squircle_clip_smoke
    PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_BINARY_DIR}/bin>"
)

add_executable(
    kine_skia_picture_cache_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/../../tests/skia_picture_cache_smoke.cpp"
)
target_link_libraries(kine_skia_picture_cache_smoke PRIVATE kine_skia)
if(UNIX AND NOT APPLE AND NOT ANDROID)
    target_link_libraries(kine_skia_picture_cache_smoke PRIVATE GL)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(KINE_FONTCONFIG QUIET IMPORTED_TARGET fontconfig)
        if(TARGET PkgConfig::KINE_FONTCONFIG)
            target_link_libraries(kine_skia_picture_cache_smoke PRIVATE PkgConfig::KINE_FONTCONFIG)
        endif()
    endif()
endif()
set_target_properties(
    kine_skia_picture_cache_smoke
    PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_BINARY_DIR}/bin>"
)

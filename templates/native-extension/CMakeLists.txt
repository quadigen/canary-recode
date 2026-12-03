cmake_minimum_required(VERSION 3.18)
project(kinemium_extension_template LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

# When this template lives inside the Kinemium repository, this default points
# to the repository root. Pass -DKINEMIUM_SDK_ROOT=... when using it elsewhere.
set(
    KINEMIUM_SDK_ROOT
    "${CMAKE_CURRENT_LIST_DIR}/../.."
    CACHE PATH
    "Kinemium SDK root (the directory containing include/)"
)

find_path(
    KINEMIUM_INCLUDE_DIR
    NAMES kinemium.h kinemium_plugin.h
    HINTS "${KINEMIUM_SDK_ROOT}/include"
)

if(NOT KINEMIUM_INCLUDE_DIR)
    message(FATAL_ERROR
        "Kinemium headers were not found. Set KINEMIUM_SDK_ROOT to the "
        "Kinemium SDK root (the directory containing include/)."
    )
endif()

add_library(kinemium_extension_template SHARED src/extension.c)
target_include_directories(
    kinemium_extension_template
    PRIVATE "${KINEMIUM_INCLUDE_DIR}"
)

set(KINEMIUM_EXTENSION_OUTPUT_DIR "${CMAKE_CURRENT_BINARY_DIR}/native")
set_target_properties(kinemium_extension_template PROPERTIES
    OUTPUT_NAME "kinemium_extension_template"
    LIBRARY_OUTPUT_DIRECTORY "${KINEMIUM_EXTENSION_OUTPUT_DIR}"
    RUNTIME_OUTPUT_DIRECTORY "${KINEMIUM_EXTENSION_OUTPUT_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY "${KINEMIUM_EXTENSION_OUTPUT_DIR}"
)

if(WIN32)
    # Windows resolves Kinemium SDK imports against the SDK import library.
    set(KINEMIUM_LIBRARY "" CACHE FILEPATH "Path to the Kinemium SDK import library")
    if(NOT KINEMIUM_LIBRARY)
        find_library(
            KINEMIUM_LIBRARY
            NAMES kinemium
            HINTS
                "${KINEMIUM_SDK_ROOT}/lib"
                "${KINEMIUM_SDK_ROOT}/build"
                "${KINEMIUM_SDK_ROOT}/dist/kinemium/lib"
        )
    endif()

    if(NOT KINEMIUM_LIBRARY)
        message(FATAL_ERROR
            "The Windows extension needs the Kinemium SDK import library. "
            "Set -DKINEMIUM_LIBRARY=<path-to-kinemium.lib>."
        )
    endif()

    target_link_libraries(kinemium_extension_template PRIVATE "${KINEMIUM_LIBRARY}")
    set_target_properties(kinemium_extension_template PROPERTIES PREFIX "" SUFFIX ".dll")
elseif(APPLE)
    # Resolve Kinemium API symbols from the running Kinemium process.
    target_link_options(kinemium_extension_template PRIVATE
        "LINKER:-undefined,dynamic_lookup"
    )
    set_target_properties(kinemium_extension_template PROPERTIES SUFFIX ".dylib")
else()
    # On Linux, the host executable exports the Kinemium_* SDK symbols.
    set_target_properties(kinemium_extension_template PROPERTIES SUFFIX ".so")
endif()

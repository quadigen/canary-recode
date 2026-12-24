cmake_minimum_required(VERSION 3.18)
project(kinemium_sdk_example LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(KINEMIUM_SDK_ROOT "${CMAKE_CURRENT_LIST_DIR}/../.." CACHE PATH "Kinemium SDK root")
if(NOT EXISTS "${KINEMIUM_SDK_ROOT}/include/kinemium.h")
    set(KINEMIUM_SDK_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." CACHE PATH "Kinemium SDK root" FORCE)
endif()

find_path(KINEMIUM_INCLUDE_DIR
    NAMES kinemium.h
    HINTS "${KINEMIUM_SDK_ROOT}/include"
    REQUIRED
)

option(KINEMIUM_USE_STATIC "Link the examples against the static Kinemium archive" OFF)
if(KINEMIUM_USE_STATIC)
    find_package(Kinemium CONFIG REQUIRED
        PATHS "${KINEMIUM_SDK_ROOT}/lib/cmake/Kinemium"
        NO_DEFAULT_PATH
    )
    set(KINEMIUM_LIBRARY Kinemium::Static)
else()
    find_library(KINEMIUM_LIBRARY
        NAMES kinemium
        HINTS "${KINEMIUM_SDK_ROOT}/lib" "${KINEMIUM_SDK_ROOT}/build" "${KINEMIUM_SDK_ROOT}/dist/kinemium/lib"
    )
endif()

find_package(SDL3 QUIET CONFIG)

if(KINEMIUM_LIBRARY AND SDL3_FOUND AND NOT KINEMIUM_USE_STATIC)
add_executable(kinemium_sdk_example main.c)
target_include_directories(kinemium_sdk_example PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_example PRIVATE "${KINEMIUM_LIBRARY}" SDL3::SDL3)
endif()

if(KINEMIUM_LIBRARY)
add_executable(kinemium_sdk_headless headless.c)
target_include_directories(kinemium_sdk_headless PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_headless PRIVATE "${KINEMIUM_LIBRARY}")

if(UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_headless PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()

if(NOT KINEMIUM_USE_STATIC)
add_executable(kinemium_sdk_native_gui native_gui_demo.c)
target_include_directories(kinemium_sdk_native_gui PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_native_gui PRIVATE "${KINEMIUM_LIBRARY}")
if(UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_native_gui PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()

add_executable(kinemium_sdk_framebuffer framebuffer.c)
target_include_directories(kinemium_sdk_framebuffer PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_framebuffer PRIVATE "${KINEMIUM_LIBRARY}")
if(UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_framebuffer PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()

add_executable(kinemium_sdk_framebuffer_formats framebuffer_formats.c)
target_include_directories(kinemium_sdk_framebuffer_formats PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_framebuffer_formats PRIVATE "${KINEMIUM_LIBRARY}")
if(UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_framebuffer_formats PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()

add_executable(kinemium_sdk_aerodynamics aerodynamics.c)
target_include_directories(kinemium_sdk_aerodynamics PRIVATE "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_sdk_aerodynamics PRIVATE "${KINEMIUM_LIBRARY}")
if(UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_aerodynamics PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()
endif()
endif()

if(TARGET kinemium_sdk_example AND UNIX AND NOT APPLE)
    target_link_options(kinemium_sdk_example PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
endif()

option(KINEMIUM_BUILD_WINDOWED_EXAMPLE "Build the SDL3 windowed SDK example" ON)
if(KINEMIUM_BUILD_WINDOWED_EXAMPLE)
    if(KINEMIUM_LIBRARY AND SDL3_FOUND AND NOT KINEMIUM_USE_STATIC)
        add_executable(kinemium_sdk_windowed windowed.c)
        target_include_directories(kinemium_sdk_windowed PRIVATE "${KINEMIUM_INCLUDE_DIR}")
        target_link_libraries(kinemium_sdk_windowed PRIVATE "${KINEMIUM_LIBRARY}" SDL3::SDL3)
        if(UNIX AND NOT APPLE)
            target_link_options(kinemium_sdk_windowed PRIVATE "-Wl,-rpath,$ORIGIN/../lib")
        endif()
    else()
        message(STATUS "SDL3 not found; skipping the windowed SDK example")
    endif()
endif()

if(APPLE)
    foreach(_target kinemium_sdk_example kinemium_sdk_headless kinemium_sdk_native_gui
            kinemium_sdk_framebuffer kinemium_sdk_framebuffer_formats
            kinemium_sdk_aerodynamics kinemium_sdk_windowed)
        if(TARGET ${_target})
            target_link_options(${_target} PRIVATE "LINKER:-rpath,@loader_path/../lib")
        endif()
    endforeach()
endif()

# Runtime loader builds have NO link-time dependency on libkinemium.
set(KINEMIUM_RUNTIME_LOADER_SRC "${CMAKE_CURRENT_LIST_DIR}/../../src/kinemium_runtime.c")
if(NOT EXISTS "${KINEMIUM_RUNTIME_LOADER_SRC}")
    set(KINEMIUM_RUNTIME_LOADER_SRC "${CMAKE_CURRENT_LIST_DIR}/kinemium_runtime.c")
endif()
add_library(kinemium_runtime_loader STATIC "${KINEMIUM_RUNTIME_LOADER_SRC}")
target_include_directories(kinemium_runtime_loader PUBLIC "${KINEMIUM_INCLUDE_DIR}")
target_link_libraries(kinemium_runtime_loader PUBLIC "${CMAKE_DL_LIBS}")

add_executable(kinemium_sdk_dynamic dynamic.c)
target_link_libraries(kinemium_sdk_dynamic PRIVATE kinemium_runtime_loader)

add_executable(kinemium_sdk_gpu_compute gpu_compute.c)
target_link_libraries(kinemium_sdk_gpu_compute PRIVATE kinemium_runtime_loader)

if(SDL3_FOUND)
    add_executable(kinemium_sdk_dynamic_windowed dynamic_windowed.c)
    target_link_libraries(kinemium_sdk_dynamic_windowed PRIVATE kinemium_runtime_loader SDL3::SDL3)
endif()

add_library(kinemium_native_game SHARED native_game.c)
target_include_directories(kinemium_native_game PRIVATE "${KINEMIUM_INCLUDE_DIR}")

add_library(kinemium_class_gui STATIC class_gui.c)
target_include_directories(kinemium_class_gui PUBLIC "${KINEMIUM_INCLUDE_DIR}")

# NativePluginLoader extension. The package.py script combines the platform
# outputs with native_gui/extension.json into a Marketplace-ready ZIP.
add_library(kinemium_sdk_native_gui_plugin SHARED
    native_gui/extension.c
    "${KINEMIUM_INCLUDE_DIR}/kinemium_plugin_host.c"
)
target_include_directories(kinemium_sdk_native_gui_plugin PRIVATE "${KINEMIUM_INCLUDE_DIR}")

if(APPLE)
    # Resolve the Kinemium C ABI from the running engine, not a second SDK copy.
    target_link_options(kinemium_sdk_native_gui_plugin PRIVATE "LINKER:-undefined,dynamic_lookup")
endif()

if(WIN32)
    set(KINEMIUM_NATIVE_GUI_PLUGIN_PREFIX "")
    set(KINEMIUM_NATIVE_GUI_PLUGIN_SUFFIX ".dll")
elseif(APPLE)
    set(KINEMIUM_NATIVE_GUI_PLUGIN_PREFIX "lib")
    set(KINEMIUM_NATIVE_GUI_PLUGIN_SUFFIX ".dylib")
else()
    set(KINEMIUM_NATIVE_GUI_PLUGIN_PREFIX "lib")
    set(KINEMIUM_NATIVE_GUI_PLUGIN_SUFFIX ".so")
endif()

set(KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR "${CMAKE_CURRENT_BINARY_DIR}/native")
set_target_properties(kinemium_sdk_native_gui_plugin PROPERTIES
    PREFIX "${KINEMIUM_NATIVE_GUI_PLUGIN_PREFIX}"
    SUFFIX "${KINEMIUM_NATIVE_GUI_PLUGIN_SUFFIX}"
    OUTPUT_NAME "kinemium_sdk_native_gui_plugin"
    RUNTIME_OUTPUT_DIRECTORY "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
    LIBRARY_OUTPUT_DIRECTORY "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
)

foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    string(TOUPPER "${config}" config_upper)
    set_target_properties(kinemium_sdk_native_gui_plugin PROPERTIES
        "RUNTIME_OUTPUT_DIRECTORY_${config_upper}" "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
        "LIBRARY_OUTPUT_DIRECTORY_${config_upper}" "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
        "ARCHIVE_OUTPUT_DIRECTORY_${config_upper}" "${KINEMIUM_NATIVE_GUI_PLUGIN_OUTPUT_DIR}"
    )
endforeach()

if(WIN32)
    file(GLOB KINEMIUM_SDK_RUNTIME_DLLS "${KINEMIUM_SDK_ROOT}/bin/*.dll")
    set(_KinemiumRuntimeTargets
        kinemium_sdk_example
        kinemium_sdk_headless
        kinemium_sdk_native_gui
        kinemium_sdk_framebuffer
        kinemium_sdk_framebuffer_formats
        kinemium_sdk_aerodynamics
        kinemium_sdk_windowed
        kinemium_sdk_dynamic
        kinemium_sdk_gpu_compute
        kinemium_sdk_dynamic_windowed
        kinemium_sdk_native_gui_plugin
    )
    foreach(_target IN LISTS _KinemiumRuntimeTargets)
        if(TARGET ${_target})
            foreach(_dll IN LISTS KINEMIUM_SDK_RUNTIME_DLLS)
                add_custom_command(TARGET ${_target} POST_BUILD
                    COMMAND ${CMAKE_COMMAND} -E copy_if_different
                        "${_dll}" "$<TARGET_FILE_DIR:${_target}>"
                    VERBATIM
                )
            endforeach()
        endif()
    endforeach()
endif()

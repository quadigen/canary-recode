cmake_minimum_required(VERSION 3.25)
project(KinemiumNativePluginLoaderFixture LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

get_filename_component(KINEMIUM_REPO_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(KINEMIUM_INCLUDE_DIR "${KINEMIUM_REPO_ROOT}/include")

add_library(native_plugin_loader_fixture SHARED
    "${CMAKE_CURRENT_LIST_DIR}/../native_plugin_loader_fixture.c"
)
target_include_directories(native_plugin_loader_fixture PRIVATE "${KINEMIUM_INCLUDE_DIR}")
set_target_properties(native_plugin_loader_fixture PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/out"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/out"
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/out"
)

foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    string(TOUPPER "${config}" config_upper)
    set_target_properties(native_plugin_loader_fixture PROPERTIES
        "RUNTIME_OUTPUT_DIRECTORY_${config_upper}" "${CMAKE_BINARY_DIR}/out"
        "LIBRARY_OUTPUT_DIRECTORY_${config_upper}" "${CMAKE_BINARY_DIR}/out"
        "ARCHIVE_OUTPUT_DIRECTORY_${config_upper}" "${CMAKE_BINARY_DIR}/out"
    )
endforeach()

if(WIN32)
    find_library(KINEMIUM_IMPORT_LIBRARY
        NAMES kinemium
        HINTS "${KINEMIUM_REPO_ROOT}/build" "${KINEMIUM_REPO_ROOT}/lib"
    )
    if(NOT KINEMIUM_IMPORT_LIBRARY)
        message(FATAL_ERROR "The native plugin fixture requires the Kinemium SDK import library on Windows")
    endif()
    target_link_libraries(native_plugin_loader_fixture PRIVATE "${KINEMIUM_IMPORT_LIBRARY}")
elseif(APPLE)
    target_link_options(native_plugin_loader_fixture PRIVATE "LINKER:-undefined,dynamic_lookup")
endif()

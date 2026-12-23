option(KINE_WITH_SERVO "Build the Servo HTML renderer used by HTMLRenderer and the Monaco code editor" ON)
option(KINE_REQUIRE_SERVO "Fail configuration instead of building the HTML stub when Servo cannot be built" OFF)
set(KINE_SERVO_JOBS "4" CACHE STRING "Parallel cargo jobs used to build the Servo HTML backend")
set(KINE_SERVO_PROFILE "release" CACHE STRING "Cargo profile used for the Servo HTML backend: release or dev-fast")
set_property(CACHE KINE_SERVO_PROFILE PROPERTY STRINGS release dev-fast)

set(KINE_HTML_NATIVE_LIBS "" PARENT_SCOPE)

set(_kine_servo_supported OFF)
if(KINE_WITH_SERVO AND NOT ANDROID AND NOT IOS AND NOT EMSCRIPTEN AND
   NOT CMAKE_SYSTEM_NAME MATCHES "iOS|tvOS|watchOS")
    find_program(KINE_CARGO_EXECUTABLE cargo HINTS "$ENV{HOME}/.cargo/bin" "$ENV{USERPROFILE}/.cargo/bin")
    if(KINE_CARGO_EXECUTABLE)
        set(_kine_servo_supported ON)
    else()
        message(WARNING "Kinemium: cargo not found; HTMLRenderer and the Monaco editor will be unavailable")
    endif()
endif()

if(NOT _kine_servo_supported AND KINE_REQUIRE_SERVO)
    message(FATAL_ERROR "Kinemium: KINE_REQUIRE_SERVO is ON but the Servo HTML backend cannot be built here (cargo found: ${KINE_CARGO_EXECUTABLE})")
endif()
if(NOT _kine_servo_supported)
    add_library(kine_html STATIC src/kine_html_stub.c)
    target_include_directories(kine_html PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
    set_target_properties(kine_html PROPERTIES
        OUTPUT_NAME "kine_html"
        ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")
    message(STATUS "Kinemium: Servo HTML backend disabled; building stub")
    return()
endif()

set(_kine_servo_target_dir "${CMAKE_BINARY_DIR}/kine_servo-target")
if(KINE_SERVO_PROFILE STREQUAL "dev-fast")
    set(_kine_servo_profile_dir "dev-fast")
else()
    set(_kine_servo_profile_dir "release")
endif()
if(WIN32)
    set(_kine_servo_crate_type cdylib)
    set(_kine_servo_built "${_kine_servo_target_dir}/${_kine_servo_profile_dir}/kine_servo.dll.lib")
    set(_kine_servo_archive "${CMAKE_BINARY_DIR}/lib/kine_html.lib")
    set(_kine_servo_runtime "${CMAKE_BINARY_DIR}/lib/kine_servo.dll")
    set(_kine_servo_copy_runtime
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_kine_servo_target_dir}/${_kine_servo_profile_dir}/kine_servo.dll"
            "${_kine_servo_runtime}"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_kine_servo_runtime}"
            "${CMAKE_CURRENT_SOURCE_DIR}/../../build/kine_servo.dll")
else()
    set(_kine_servo_crate_type staticlib)
    set(_kine_servo_runtime)
    set(_kine_servo_copy_runtime)
    set(_kine_servo_built "${_kine_servo_target_dir}/${_kine_servo_profile_dir}/libkine_servo.a")
    set(_kine_servo_archive "${CMAKE_BINARY_DIR}/lib/libkine_html.a")
endif()
file(GLOB _kine_servo_sources CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/*.rs")

add_custom_command(
    OUTPUT "${_kine_servo_archive}" ${_kine_servo_runtime}
    COMMAND ${CMAKE_COMMAND} -E env AWS_LC_SYS_USE_SYSTEM=0
        "${KINE_CARGO_EXECUTABLE}" rustc --profile ${KINE_SERVO_PROFILE} --lib --locked
        --crate-type ${_kine_servo_crate_type}
        --manifest-path "${CMAKE_CURRENT_SOURCE_DIR}/Cargo.toml"
        --target-dir "${_kine_servo_target_dir}"
        -j ${KINE_SERVO_JOBS}
    COMMAND ${CMAKE_COMMAND} -E copy_if_different "${_kine_servo_built}" "${_kine_servo_archive}"
    ${_kine_servo_copy_runtime}
    DEPENDS ${_kine_servo_sources}
        "${CMAKE_CURRENT_SOURCE_DIR}/Cargo.toml"
        "${CMAKE_CURRENT_SOURCE_DIR}/Cargo.lock"
        "${CMAKE_CURRENT_SOURCE_DIR}/.cargo/config.toml"
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    COMMENT "Building Servo HTML backend (cargo ${KINE_SERVO_PROFILE}, ${KINE_SERVO_JOBS} jobs)"
    USES_TERMINAL
    VERBATIM)
add_custom_target(kine_servo_build DEPENDS "${_kine_servo_archive}")

add_library(kine_html STATIC IMPORTED GLOBAL)
set_target_properties(kine_html PROPERTIES
    IMPORTED_LOCATION "${_kine_servo_archive}"
    INTERFACE_INCLUDE_DIRECTORIES "${CMAKE_CURRENT_SOURCE_DIR}/include")
add_dependencies(kine_html kine_servo_build)

if(UNIX AND NOT APPLE)
    set_property(TARGET kine_html PROPERTY INTERFACE_LINK_LIBRARIES "fontconfig;freetype;z;util;rt;dl;pthread;m;gcc_s")
    set(KINE_HTML_NATIVE_LIBS "-lfontconfig -lfreetype -lz -lutil -lrt -lgcc_s" PARENT_SCOPE)
endif()
message(STATUS "Kinemium: Servo HTML backend (${_kine_servo_crate_type}) linked from ${_kine_servo_archive}")

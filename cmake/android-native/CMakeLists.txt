cmake_minimum_required(VERSION 3.25)
set(CMAKE_CXX_SCAN_FOR_MODULES OFF CACHE BOOL "Disable C++ module scanning for cross builds" FORCE)
set(CMAKE_CXX_MODULE_STD OFF)
project(KinemiumAndroidNative LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(BUILD_TESTING OFF CACHE BOOL "Do not build third-party test targets" FORCE)

if(NOT FILAMENT_DIR OR NOT KINE_SKIA_DIR OR NOT FILAMENT_HOST_TOOLS_DIR)
    message(FATAL_ERROR "FILAMENT_DIR, KINE_SKIA_DIR, and FILAMENT_HOST_TOOLS_DIR are required")
endif()

set(KINE_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(KINE_WITH_FILAMENT ON CACHE BOOL "" FORCE)
set(KINE_WITH_ASSIMP ON CACHE BOOL "" FORCE)
set(KINE_FILAMENT_BACKEND OPENGL CACHE STRING "" FORCE)
set(KINE_FILAMENT_VULKAN_READBACK OFF CACHE BOOL "" FORCE)
set(FILAMENT_LIB_ARCH arm64-v8a CACHE STRING "")
set(KINE_SKIA_AUTO_DOWNLOAD OFF CACHE BOOL "" FORCE)
set(KINE_SKIA_BACKEND OPENGL CACHE STRING "" FORCE)
set(KINE_SKIA_BUILD_NAME KinemiumAndroid CACHE STRING "")
set(KINE_SKIA_LIBRARY "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/libskia.a" CACHE FILEPATH "" FORCE)
set(KINE_SKIA_SVG_LIBRARY "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/libsvg.a" CACHE FILEPATH "" FORCE)
set(KINE_SKIA_SKSHAPER_LIBRARY "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/libskshaper.a" CACHE FILEPATH "" FORCE)
set(KINE_SKIA_SKUNICODE_CORE_LIBRARY "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/libskunicode_core.a" CACHE FILEPATH "" FORCE)
set(KINE_SKIA_SKUNICODE_ICU_LIBRARY "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/libskunicode_icu.a" CACHE FILEPATH "" FORCE)

set(SDL_SHARED ON CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TESTS OFF CACHE BOOL "" FORCE)
set(SDL_EXAMPLES OFF CACHE BOOL "" FORCE)

add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_render_shim" kine_render_shim)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_skia" kine_skia)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_gl_compositor" kine_gl_compositor)
target_link_libraries(kine_filament_shim PUBLIC kine_gl_compositor)

set(LUAU_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_WEB OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(LUAU_EXTERN_C ON CACHE BOOL "" FORCE)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/luau" luau)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_luau" kine_luau)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_jolt" kine_jolt)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_recast" kine_recast)

set(ZSTD_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_STATIC ON CACHE BOOL "" FORCE)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/zstd" zstd)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/miniz" miniz)
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/libyaml" libyaml)
include("${CMAKE_CURRENT_LIST_DIR}/../rocksdb.cmake")

file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/kinemium_libs.c" "void kinemium_libs_anchor(void) {}\n")
add_library(KinemiumLibs STATIC "${CMAKE_CURRENT_BINARY_DIR}/kinemium_libs.c")
target_link_libraries(KinemiumLibs PUBLIC libzstd_static miniz yaml)
set_target_properties(KinemiumLibs PROPERTIES ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

set_target_properties(kine_render_shim kine_filament_shim kine_skia kine_gl_compositor
    kine_luau JoltWrapper Jolt RecastWrapper PROPERTIES
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
)

                                                                             
                                                                               
set(KINE_ODIN_OBJECT_DIR "${CMAKE_CURRENT_LIST_DIR}/../../build/android" CACHE PATH "Directory containing Odin Android objects")
set(KINE_ANDROID_JNI_DIR "${CMAKE_CURRENT_LIST_DIR}/../../build/android-jni/arm64-v8a" CACHE PATH "APK JNI output directory")
set(KINE_ANDROID_VENDOR_DIR "${CMAKE_CURRENT_LIST_DIR}/../../build/android-vendor" CACHE PATH "NDK-built Odin vendor archives")
set(KINE_ANDROID_BOX2D_LIBRARY "${CMAKE_CURRENT_LIST_DIR}/../../build/android-box2d/src/libbox2d.a" CACHE FILEPATH "Android Box2D archive")
set(KINE_ANDROID_VCPKG_DIR "${CMAKE_CURRENT_LIST_DIR}/../../build/vcpkg-installed/arm64-android" CACHE PATH "vcpkg Android dependency prefix")
if(NOT IS_DIRECTORY "${KINE_ANDROID_VCPKG_DIR}")
    message(FATAL_ERROR
        "Android vcpkg triplet root does not exist: ${KINE_ANDROID_VCPKG_DIR}. "
        "Run tools/build_android.ps1 -PrepareOnly with the matching vcpkg install root.")
endif()

list(PREPEND CMAKE_PREFIX_PATH "${KINE_ANDROID_VCPKG_DIR}")

                                                                       
                                                                           
                                                                              
                                                         
set(_KINE_GNS_CONFIG_FILE "")
set(_KINE_GNS_CONFIG_DIRS
    "${KINE_ANDROID_VCPKG_DIR}/share/gamenetworkingsockets"
    "${KINE_ANDROID_VCPKG_DIR}/share/GameNetworkingSockets"
    "${KINE_ANDROID_VCPKG_DIR}/lib/cmake/GameNetworkingSockets"
    "${KINE_ANDROID_VCPKG_DIR}/lib/cmake/gamenetworkingsockets")
foreach(_KINE_GNS_DIR IN LISTS _KINE_GNS_CONFIG_DIRS)
    foreach(_KINE_GNS_NAME IN ITEMS GameNetworkingSocketsConfig.cmake gamenetworkingsockets-config.cmake)
        if(EXISTS "${_KINE_GNS_DIR}/${_KINE_GNS_NAME}")
            set(_KINE_GNS_CONFIG_FILE "${_KINE_GNS_DIR}/${_KINE_GNS_NAME}")
            break()
        endif()
    endforeach()
    if(_KINE_GNS_CONFIG_FILE)
        break()
    endif()
endforeach()

                                                                              
if(NOT _KINE_GNS_CONFIG_FILE)
    file(GLOB_RECURSE _KINE_GNS_CONFIG_CANDIDATES LIST_DIRECTORIES FALSE
        "${KINE_ANDROID_VCPKG_DIR}/*GameNetworkingSocketsConfig.cmake"
        "${KINE_ANDROID_VCPKG_DIR}/*gamenetworkingsockets-config.cmake")
    if(_KINE_GNS_CONFIG_CANDIDATES)
        list(GET _KINE_GNS_CONFIG_CANDIDATES 0 _KINE_GNS_CONFIG_FILE)
    endif()
endif()

if(NOT _KINE_GNS_CONFIG_FILE)
    message(FATAL_ERROR
        "GameNetworkingSockets was requested for Android but its CMake config "
        "was not found under ${KINE_ANDROID_VCPKG_DIR}. Expected "
        "GameNetworkingSocketsConfig.cmake from the vcpkg gamenetworkingsockets port.")
endif()
get_filename_component(GameNetworkingSockets_DIR "${_KINE_GNS_CONFIG_FILE}" DIRECTORY)
set(GameNetworkingSockets_DIR "${GameNetworkingSockets_DIR}" CACHE PATH "Android GameNetworkingSockets package config" FORCE)
message(STATUS "Android GameNetworkingSockets config: ${_KINE_GNS_CONFIG_FILE}")

                                                                           
                                                                            
                                                                               
                                                                            
                                                                        
set(Protobuf_DIR "${KINE_ANDROID_VCPKG_DIR}/share/protobuf" CACHE PATH
    "Protobuf CMake package for the current Android vcpkg triplet" FORCE)
                                                                      
                                                                            
                                                                             
set(absl_DIR "${KINE_ANDROID_VCPKG_DIR}/share/absl" CACHE PATH
    "Abseil CMake package for the current Android vcpkg triplet" FORCE)
set(utf8_range_DIR "${KINE_ANDROID_VCPKG_DIR}/share/utf8_range" CACHE PATH
    "utf8_range CMake package for the current Android vcpkg triplet" FORCE)
if(NOT KINE_ANDROID_PROTOC_EXECUTABLE OR NOT EXISTS "${KINE_ANDROID_PROTOC_EXECUTABLE}")
    message(FATAL_ERROR
        "A runnable host protoc.exe is required for this Android cross-build. "
        "Install protobuf for the vcpkg host triplet and pass KINE_ANDROID_PROTOC_EXECUTABLE.")
endif()
set(Protobuf_PROTOC_EXECUTABLE "${KINE_ANDROID_PROTOC_EXECUTABLE}" CACHE FILEPATH
    "Host protoc executable used while linking Android Protobuf targets" FORCE)
if(NOT EXISTS "${Protobuf_DIR}/protobuf-config.cmake"
   AND NOT EXISTS "${Protobuf_DIR}/ProtobufConfig.cmake")
    message(FATAL_ERROR
        "The Android vcpkg Protobuf CMake package was not found under ${Protobuf_DIR}. "
        "Ensure the protobuf port was installed for the current Android ABI."
    )
endif()

                                                                        
                                                                               
                                                                              
set(OPENSSL_ROOT_DIR "${KINE_ANDROID_VCPKG_DIR}" CACHE PATH
    "OpenSSL root for the current Android vcpkg triplet" FORCE)
set(OPENSSL_USE_STATIC_LIBS TRUE CACHE BOOL
    "Use the Android vcpkg static OpenSSL libraries" FORCE)
set(OPENSSL_INCLUDE_DIR "${KINE_ANDROID_VCPKG_DIR}/include" CACHE PATH
    "Android vcpkg OpenSSL headers" FORCE)
set(OPENSSL_CRYPTO_LIBRARY "${KINE_ANDROID_VCPKG_DIR}/lib/libcrypto.a" CACHE FILEPATH
    "Android vcpkg libcrypto archive" FORCE)
set(OPENSSL_SSL_LIBRARY "${KINE_ANDROID_VCPKG_DIR}/lib/libssl.a" CACHE FILEPATH
    "Android vcpkg libssl archive" FORCE)
if(NOT EXISTS "${OPENSSL_INCLUDE_DIR}/openssl/ssl.h"
   OR NOT EXISTS "${OPENSSL_CRYPTO_LIBRARY}"
   OR NOT EXISTS "${OPENSSL_SSL_LIBRARY}")
    message(FATAL_ERROR
        "The Android vcpkg OpenSSL headers/libraries are incomplete under ${KINE_ANDROID_VCPKG_DIR}. "
        "Ensure openssl was installed for the current Android ABI."
    )
endif()

                                                                               
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_crashpad" kine_crashpad)

set(_KINE_PREVIOUS_FIND_PACKAGE_PREFER_CONFIG "${CMAKE_FIND_PACKAGE_PREFER_CONFIG}")
set(CMAKE_FIND_PACKAGE_PREFER_CONFIG TRUE)
                                                                      
find_package(absl CONFIG REQUIRED)
find_package(utf8_range CONFIG REQUIRED)
find_package(Protobuf CONFIG REQUIRED)
find_package(OpenSSL REQUIRED)
find_package(GameNetworkingSockets CONFIG REQUIRED)
set(CMAKE_FIND_PACKAGE_PREFER_CONFIG "${_KINE_PREVIOUS_FIND_PACKAGE_PREFER_CONFIG}")
unset(_KINE_PREVIOUS_FIND_PACKAGE_PREFER_CONFIG)
add_library(kine_networking STATIC
    "${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_networking/steam_sockets.cpp"
    "${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_networking/kine_tls.cpp"
    "${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_networking/kine_webrtc.cpp")
target_compile_features(kine_networking PRIVATE cxx_std_20)
target_include_directories(kine_networking PRIVATE "${KINE_ANDROID_VCPKG_DIR}/include")
if(TARGET GameNetworkingSockets::static)
    target_link_libraries(kine_networking PUBLIC GameNetworkingSockets::static)
elseif(TARGET GameNetworkingSockets::shared)
    target_link_libraries(kine_networking PUBLIC GameNetworkingSockets::shared)
else()
    message(FATAL_ERROR "GameNetworkingSockets library target not found for Android")
endif()
set_target_properties(kine_networking PROPERTIES
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")


file(GLOB KINE_ODIN_OBJECTS CONFIGURE_DEPENDS "${KINE_ODIN_OBJECT_DIR}/kinemium-*.o" "${KINE_ODIN_OBJECT_DIR}/kinemium.o")
message(STATUS "Kinemium Android Odin objects (${KINE_ODIN_OBJECT_DIR}): ${KINE_ODIN_OBJECTS}")
if(KINE_ODIN_OBJECTS)
    set_source_files_properties(${KINE_ODIN_OBJECTS} PROPERTIES EXTERNAL_OBJECT TRUE GENERATED TRUE)
    if(KINE_SKIA_PREBUILT)
        set(KINE_SKIA_ANDROID_ARCHIVES kine_skia_skiacore kine_skia_svg
            kine_skia_skshaper kine_skia_skunicode_core kine_skia_skunicode_icu)
    else()
        file(GLOB KINE_SKIA_ANDROID_ARCHIVES "${KINE_SKIA_DIR}/out/${KINE_SKIA_BUILD_NAME}/*.a")
        list(FILTER KINE_SKIA_ANDROID_ARCHIVES EXCLUDE REGEX "/liballocator_shim\\.a$")
        list(FILTER KINE_SKIA_ANDROID_ARCHIVES EXCLUDE REGEX "/libwebp_sse41\\.a$")
    endif()

    set(KINE_ANDROID_LINK_LIBS
        kine_filament_shim
        kine_gl_compositor
        kine_skia
        JoltWrapper
        Jolt
                                                                              
                                                                                
                                                                               
                                  
        RecastWrapper
        kine_luau
        Luau.CodeGen
        Luau.Compiler
        Luau.VM
        Luau.Ast
        Luau.Bytecode
        Luau.Common
        KinemiumLibs
        kine_networking
        ${KINE_CRASHPAD_ARCHIVES}
        rocksdb
        libzstd_static
        miniz
        yaml
        ${KINE_SKIA_ANDROID_ARCHIVES}
        SDL3::SDL3-shared
        "${KINE_ANDROID_VENDOR_DIR}/miniaudio.a"
        "${KINE_ANDROID_VENDOR_DIR}/stb_image.a"
        "${KINE_ANDROID_VENDOR_DIR}/stb_image_resize2.a"
        "${KINE_ANDROID_VENDOR_DIR}/stb_image_write.a"
        "${KINE_ANDROID_BOX2D_LIBRARY}"
        "${KINE_ANDROID_VCPKG_DIR}/lib/libcurl.a"
        "${KINE_ANDROID_VCPKG_DIR}/lib/libssl.a"
        "${KINE_ANDROID_VCPKG_DIR}/lib/libcrypto.a"
        "${KINE_ANDROID_VCPKG_DIR}/lib/libz.a"
    )
    list(JOIN KINE_ANDROID_LINK_LIBS "," KINE_ANDROID_LINK_GROUP)

    add_library(kinemium_android SHARED
        ${KINE_ODIN_OBJECTS}
        "${CMAKE_CURRENT_LIST_DIR}/android_jni.cpp"
        "${CMAKE_CURRENT_LIST_DIR}/bionic_pthread_cancel.cpp"
        "${CMAKE_CURRENT_LIST_DIR}/bionic_errno_shim.c"
    )
    set_target_properties(kinemium_android PROPERTIES
        OUTPUT_NAME main
        LIBRARY_OUTPUT_DIRECTORY "${KINE_ANDROID_JNI_DIR}"
    )
    target_link_libraries(kinemium_android PRIVATE
        "$<LINK_GROUP:RESCAN,${KINE_ANDROID_LINK_GROUP}>"
        android log EGL GLESv3 vulkan dl aaudio OpenSLES m
    )
    target_link_options(kinemium_android PRIVATE "LINKER:--no-undefined")
                                                                           
                                                           
    add_dependencies(kinemium_android kine_crashpad_trampoline)
    add_custom_command(TARGET kinemium_android POST_BUILD
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_BINARY_DIR}/symbols"
        COMMAND "${CMAKE_COMMAND}" -E copy
            "$<TARGET_FILE:kinemium_android>"
            "${CMAKE_BINARY_DIR}/symbols/libmain.so"
        COMMAND "${CMAKE_STRIP}" --strip-unneeded
            "$<TARGET_FILE:kinemium_android>"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different
            "$<TARGET_FILE:SDL3-shared>"
            "${KINE_ANDROID_JNI_DIR}/libSDL3.so"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different
            "$<TARGET_FILE:kine_crashpad_trampoline>"
            "${KINE_ANDROID_JNI_DIR}/libcrashpad_handler_trampoline.so"
    )
endif()

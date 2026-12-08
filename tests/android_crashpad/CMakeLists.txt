                                                                             
                                                                             
                                             
cmake_minimum_required(VERSION 3.22)
project(KinemiumAndroidCrashSmoke LANGUAGES C CXX)

set(KINE_ANDROID_OPENSSL_DIR "" CACHE PATH "Android OpenSSL install (include/, lib/libssl.a, lib/libcrypto.a)")
set(KINE_ODIN_OBJECT_DIR "" CACHE PATH "Odin objects built from tests/android_crashpad/odin")
set(KINE_ANDROID_JNI_DIR "" CACHE PATH "Output directory for the packaged libraries")

                                                                            
                        
set(ENV{PKG_CONFIG_LIBDIR} "${KINE_ANDROID_OPENSSL_DIR}/lib/pkgconfig")
set(ENV{PKG_CONFIG_PATH} "")
set(OPENSSL_ROOT_DIR "${KINE_ANDROID_OPENSSL_DIR}" CACHE PATH "" FORCE)
set(OPENSSL_USE_STATIC_LIBS TRUE CACHE BOOL "" FORCE)
set(OPENSSL_INCLUDE_DIR "${KINE_ANDROID_OPENSSL_DIR}/include" CACHE PATH "" FORCE)
set(OPENSSL_CRYPTO_LIBRARY "${KINE_ANDROID_OPENSSL_DIR}/lib/libcrypto.a" CACHE FILEPATH "" FORCE)
set(OPENSSL_SSL_LIBRARY "${KINE_ANDROID_OPENSSL_DIR}/lib/libssl.a" CACHE FILEPATH "" FORCE)
find_package(OpenSSL REQUIRED)

add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_crashpad" kine_crashpad)

file(GLOB KINE_ODIN_OBJECTS "${KINE_ODIN_OBJECT_DIR}/*.o")
set_source_files_properties(${KINE_ODIN_OBJECTS} PROPERTIES EXTERNAL_OBJECT TRUE GENERATED TRUE)
add_library(crash_smoke SHARED jni.cpp ${KINE_ODIN_OBJECTS})
set_target_properties(crash_smoke PROPERTIES
    OUTPUT_NAME main
    LIBRARY_OUTPUT_DIRECTORY "${KINE_ANDROID_JNI_DIR}"
)
list(JOIN KINE_CRASHPAD_ARCHIVES "," _crashpad_group)
target_link_libraries(crash_smoke PRIVATE
    "$<LINK_GROUP:RESCAN,${_crashpad_group}>"
    OpenSSL::SSL OpenSSL::Crypto android log dl m
)
target_link_options(crash_smoke PRIVATE "LINKER:--no-undefined")
add_custom_command(TARGET crash_smoke POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
        "$<TARGET_FILE:kine_crashpad_trampoline>"
        "${KINE_ANDROID_JNI_DIR}/libcrashpad_handler_trampoline.so"
)
add_dependencies(crash_smoke kine_crashpad_trampoline)

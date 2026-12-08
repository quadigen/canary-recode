                                                                
 
                                                                             
                                                               
                                                                            
                                                                           

include(FetchContent)

set(CRASHPAD_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
set(CRASHPAD_ENABLE_INSTALL_DEV OFF CACHE BOOL "" FORCE)
set(CRASHPAD_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(CRASHPAD_ENABLE_STACKTRACE OFF CACHE BOOL "" FORCE)

set(KINE_CRASHPAD_SENTRY_NATIVE_VERSION "0.17.7")
set(KINE_CRASHPAD_SENTRY_NATIVE_SHA256
    "abd241373670bcdc35d8ecf8e557dd1555eb38e1e65e3925fdbe36265b9438bf")

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../crashpad/CMakeLists.txt")
    set(KINE_CRASHPAD_SOURCE_SUBDIR "")
    FetchContent_Declare(kine_crashpad_src
        SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../crashpad"
    )
else()
    set(KINE_CRASHPAD_SOURCE_SUBDIR "/external/crashpad")
    FetchContent_Declare(kine_crashpad_src
        URL "https://github.com/getsentry/sentry-native/releases/download/${KINE_CRASHPAD_SENTRY_NATIVE_VERSION}/sentry-native.zip"
        URL_HASH "SHA256=${KINE_CRASHPAD_SENTRY_NATIVE_SHA256}"
        DOWNLOAD_EXTRACT_TIMESTAMP TRUE
        SOURCE_SUBDIR external/crashpad
    )
endif()
FetchContent_MakeAvailable(kine_crashpad_src)

                                                                     
execute_process(
    COMMAND "${CMAKE_COMMAND}"
        "-DCRASHPAD_SOURCE_DIR=${kine_crashpad_src_SOURCE_DIR}${KINE_CRASHPAD_SOURCE_SUBDIR}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/privacy_patch.cmake"
    RESULT_VARIABLE _kine_crashpad_patch_result
)
if(NOT _kine_crashpad_patch_result EQUAL 0)
    message(FATAL_ERROR "Crashpad privacy patch failed")
endif()
execute_process(
    COMMAND "${CMAKE_COMMAND}"
        "-DCRASHPAD_SOURCE_DIR=${kine_crashpad_src_SOURCE_DIR}${KINE_CRASHPAD_SOURCE_SUBDIR}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/android_patch.cmake"
    RESULT_VARIABLE _kine_crashpad_patch_result
)
if(NOT _kine_crashpad_patch_result EQUAL 0)
    message(FATAL_ERROR "Crashpad Android patch failed")
endif()

                                                                               
                                                                          
if(TARGET crashpad_handler)
    set_target_properties(crashpad_handler PROPERTIES EXCLUDE_FROM_ALL TRUE)
endif()

add_library(kine_crashpad STATIC src/kine_crashpad.cpp)
target_compile_features(kine_crashpad PRIVATE cxx_std_17)
target_include_directories(kine_crashpad PUBLIC include)
target_link_libraries(kine_crashpad PUBLIC crashpad_client crashpad_handler_lib)

if(ANDROID)
                                                                          
                                                                            
                                                             
                                                                         
                                                                         
    add_executable(kine_crashpad_trampoline
        "${kine_crashpad_src_SOURCE_DIR}${KINE_CRASHPAD_SOURCE_SUBDIR}/handler/linux/handler_trampoline.cc")
    target_include_directories(kine_crashpad_trampoline PRIVATE
        "${kine_crashpad_src_SOURCE_DIR}${KINE_CRASHPAD_SOURCE_SUBDIR}")
    target_link_libraries(kine_crashpad_trampoline PRIVATE mini_chromium log dl)
    set_target_properties(kine_crashpad_trampoline PROPERTIES
        OUTPUT_NAME "libcrashpad_handler_trampoline.so"
        SUFFIX ""
    )
endif()

                                                                              
                                                                        
                      
set(KINE_CRASHPAD_ARCHIVE_TARGETS
    kine_crashpad
    crashpad_handler_lib
    crashpad_client
    crashpad_snapshot
    crashpad_minidump
    crashpad_util
    crashpad_tools
    crashpad_compat
    crashpad_mpack
    crashpad_zlib
    crashpad_getopt
    mini_chromium
)
set(_kine_crashpad_archives)
foreach(_target IN LISTS KINE_CRASHPAD_ARCHIVE_TARGETS)
    if(TARGET ${_target})
        get_target_property(_type ${_target} TYPE)
        if(_type STREQUAL "STATIC_LIBRARY")
            list(APPEND _kine_crashpad_archives ${_target})
        endif()
    endif()
endforeach()
set(KINE_CRASHPAD_ARCHIVES ${_kine_crashpad_archives} PARENT_SCOPE)

if(MSVC)
                                                                        
                                                   
    set(_kine_crashpad_bundle)
    foreach(_target IN LISTS _kine_crashpad_archives)
        if(NOT _target STREQUAL "kine_crashpad")
            list(APPEND _kine_crashpad_bundle "$<TARGET_FILE:${_target}>")
            add_dependencies(kine_crashpad ${_target})
        endif()
    endforeach()
    set_target_properties(kine_crashpad PROPERTIES
        STATIC_LIBRARY_OPTIONS "${_kine_crashpad_bundle}"
    )
endif()

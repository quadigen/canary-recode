get_filename_component(_KinemiumSDKRoot "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(Kinemium_VERSION "2.7.0")

if(NOT TARGET Kinemium::Headers)
    add_library(Kinemium::Headers INTERFACE IMPORTED)
    set_target_properties(Kinemium::Headers PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${_KinemiumSDKRoot}/include"
    )
endif()

if(NOT TARGET Kinemium::SDK)
    add_library(Kinemium::SDK SHARED IMPORTED)
    if(WIN32)
        set(_KinemiumImportLibrary "${_KinemiumSDKRoot}/lib/kinemium.lib")
        if(NOT EXISTS "${_KinemiumImportLibrary}" AND EXISTS "${_KinemiumSDKRoot}/lib/libkinemium.dll.a")
            set(_KinemiumImportLibrary "${_KinemiumSDKRoot}/lib/libkinemium.dll.a")
        endif()
        set_target_properties(Kinemium::SDK PROPERTIES
            IMPORTED_LOCATION "${_KinemiumSDKRoot}/bin/kinemium.dll"
            IMPORTED_IMPLIB "${_KinemiumImportLibrary}"
            INTERFACE_LINK_LIBRARIES Kinemium::Headers
        )
    elseif(APPLE)
        set_target_properties(Kinemium::SDK PROPERTIES
            IMPORTED_LOCATION "${_KinemiumSDKRoot}/lib/libkinemium.dylib"
            INTERFACE_LINK_LIBRARIES Kinemium::Headers
        )
    else()
        set_target_properties(Kinemium::SDK PROPERTIES
            IMPORTED_LOCATION "${_KinemiumSDKRoot}/lib/libkinemium.so"
            INTERFACE_LINK_LIBRARIES Kinemium::Headers
        )
    endif()
endif()

if(NOT TARGET Kinemium::Static)
    add_library(Kinemium::Static STATIC IMPORTED)
    if(WIN32)
        set(_KinemiumStaticLibrary "${_KinemiumSDKRoot}/lib/kinemium_static.lib")
    else()
        set(_KinemiumStaticLibrary "${_KinemiumSDKRoot}/lib/libkinemium_static.a")
    endif()
    set_target_properties(Kinemium::Static PROPERTIES
        IMPORTED_LOCATION "${_KinemiumStaticLibrary}"
        INTERFACE_INCLUDE_DIRECTORIES "${_KinemiumSDKRoot}/include"
        INTERFACE_COMPILE_DEFINITIONS KINEMIUM_STATIC
    )
endif()

if(NOT TARGET Kinemium::GameNetworkingSockets)
    add_library(Kinemium::GameNetworkingSockets SHARED IMPORTED)
    if(WIN32)
        set(_KinemiumGNSLibrary "${_KinemiumSDKRoot}/bin/GameNetworkingSockets.dll")
        set(_KinemiumGNSImportLibrary "${_KinemiumSDKRoot}/lib/GameNetworkingSockets.lib")
    elseif(APPLE)
        set(_KinemiumGNSLibrary "${_KinemiumSDKRoot}/lib/libGameNetworkingSockets.dylib")
    else()
        set(_KinemiumGNSLibrary "${_KinemiumSDKRoot}/lib/libGameNetworkingSockets.so")
    endif()
    if(WIN32)
        set_target_properties(Kinemium::GameNetworkingSockets PROPERTIES
            IMPORTED_LOCATION "${_KinemiumGNSLibrary}"
            IMPORTED_IMPLIB "${_KinemiumGNSImportLibrary}"
        )
    else()
        set_target_properties(Kinemium::GameNetworkingSockets PROPERTIES
            IMPORTED_LOCATION "${_KinemiumGNSLibrary}"
        )
    endif()
endif()

include("${CMAKE_CURRENT_LIST_DIR}/KinemiumStaticDependencies.cmake" OPTIONAL)

if(UNIX AND NOT APPLE)
    set_property(TARGET Kinemium::Static APPEND PROPERTY INTERFACE_LINK_OPTIONS
        "-Wl,-rpath,${_KinemiumSDKRoot}/lib"
    )
endif()

set(Kinemium_FOUND TRUE)

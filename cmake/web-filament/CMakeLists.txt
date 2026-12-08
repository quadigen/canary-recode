                                                                     
 
                                                                           
                                                                           
                                                                     
cmake_minimum_required(VERSION 3.25)

set(CMAKE_CXX_SCAN_FOR_MODULES OFF CACHE BOOL "Disable C++ module scanning for cross builds" FORCE)
project(KinemiumWebFilament LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
                                                                           
                                                       
string(APPEND CMAKE_CXX_FLAGS " -fexceptions")

set(KINE_WITH_FILAMENT ON CACHE BOOL "" FORCE)
set(KINE_WITH_ASSIMP ON CACHE BOOL "" FORCE)
set(KINE_FILAMENT_BACKEND OPENGL CACHE STRING "" FORCE)
set(KINE_FILAMENT_VULKAN_READBACK OFF CACHE BOOL "" FORCE)
set(FILAMENT_LIB_ARCH wasm32 CACHE STRING "" FORCE)
set(ASSIMP_BUILD_ZLIB ON CACHE BOOL "" FORCE)
set(ASSIMP_NO_EXPORT ON CACHE BOOL "" FORCE)

add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/../../vendor/kine_render_shim" kine_render_shim)

set_target_properties(kine_filament_shim PROPERTIES
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib"
)

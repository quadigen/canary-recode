# Resolve the target architecture selected by the Windows toolchain.
#
# Returns one of: x64, arm64.
# Prefer the generator/toolchain target over the host processor so this also
# works when an x64 host cross-compiles with the MSVC ARM64 toolset.
function(kine_detect_windows_target_arch output_variable)
    if(NOT WIN32)
        message(FATAL_ERROR "kine_detect_windows_target_arch is only valid for Windows targets")
    endif()

    set(_kine_arch_candidate "")
    if(CMAKE_VS_PLATFORM_NAME)
        set(_kine_arch_candidate "${CMAKE_VS_PLATFORM_NAME}")
    elseif(CMAKE_GENERATOR_PLATFORM)
        set(_kine_arch_candidate "${CMAKE_GENERATOR_PLATFORM}")
    elseif(DEFINED ENV{VSCMD_ARG_TGT_ARCH})
        # Visual Studio Developer Shell exposes the selected target here,
        # including Ninja builds driven by an x64-hosted ARM64 cross compiler.
        set(_kine_arch_candidate "$ENV{VSCMD_ARG_TGT_ARCH}")
    elseif(MSVC_CXX_ARCHITECTURE_ID)
        set(_kine_arch_candidate "${MSVC_CXX_ARCHITECTURE_ID}")
    elseif(CMAKE_CXX_COMPILER_ARCHITECTURE_ID)
        set(_kine_arch_candidate "${CMAKE_CXX_COMPILER_ARCHITECTURE_ID}")
    elseif(CMAKE_SYSTEM_PROCESSOR)
        set(_kine_arch_candidate "${CMAKE_SYSTEM_PROCESSOR}")
    endif()

    string(TOLOWER "${_kine_arch_candidate}" _kine_arch_candidate)
    if(_kine_arch_candidate MATCHES "^(arm64|aarch64)$")
        set(_kine_windows_arch "arm64")
    elseif(_kine_arch_candidate MATCHES "^(x64|amd64|x86_64)$")
        set(_kine_windows_arch "x64")
    else()
        message(FATAL_ERROR
            "Cannot determine a supported Windows target architecture "
            "from '${_kine_arch_candidate}'. Select an x64 or ARM64 MSVC toolchain."
        )
    endif()

    set(${output_variable} "${_kine_windows_arch}" PARENT_SCOPE)
endfunction()

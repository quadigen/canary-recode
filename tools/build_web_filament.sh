#!/usr/bin/env bash
                                                       
                                                                       
 
                                                                    
                                                                                
                                                                 
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo"

version=1.81.0
cache="${KINE_FILAMENT_WEB_CACHE:-$HOME/.cache/kinemium-filament-web}"
desktop_sdk="${KINE_FILAMENT_HOST_SDK:-$repo/vendor/build/_deps/filament_prebuilt-src}"
jobs="${KINE_WEB_JOBS:-$(nproc)}"

                                                                             
                                                                   
exe=""
native_path() { printf '%s' "$1"; }
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    exe=".exe"
    native_path() { cygpath -m "$1"; }
    export MSYS=winsymlinks:native
    # Filament wraps a found ccache in POSIX launch scripts, which ninja cannot execute on Windows.
    export CCACHE_DISABLE=1
    ;;
esac

                                                                            
                                                                            
if [[ ! -x "$desktop_sdk/bin/matc$exe" || ! -f "$desktop_sdk/include/filament/Engine.h" ]]; then
  case "$(uname -s)-$(uname -m)" in
    MINGW*|MSYS*|CYGWIN*) host_os=windows ;;
    Darwin-*) host_os=mac ;;
    *-aarch64|*-arm64) host_os=arm-linux ;;
    *) host_os=linux ;;
  esac
  desktop_sdk="$cache/host-sdk-$version-$host_os"
  if [[ ! -x "$desktop_sdk/bin/matc$exe" ]]; then
    url="https://github.com/google/filament/releases/download/v$version/filament-v$version-$host_os.tgz"
    echo "Downloading the Filament $version host SDK from $url"
    rm -rf "$desktop_sdk.tmp" && mkdir -p "$desktop_sdk.tmp"
    curl -fsSL "$url" | tar -xz -C "$desktop_sdk.tmp"
                                                                                
    root="$desktop_sdk.tmp"
    [[ -f "$root/include/filament/Engine.h" ]] || root="$(dirname "$(dirname "$(dirname "$(find "$desktop_sdk.tmp" -path '*/include/filament/Engine.h' -print -quit)")")")"
    rm -rf "$desktop_sdk" && mv "$root" "$desktop_sdk"
    rm -rf "$desktop_sdk.tmp"
  fi
  [[ -x "$desktop_sdk/bin/matc$exe" ]] || { echo "No usable Filament $version host SDK at $desktop_sdk" >&2; exit 1; }
fi

                                                      
source_dir="${KINE_FILAMENT_SOURCE:-$cache/source}"
if [[ ! -f "$source_dir/filament/include/filament/Engine.h" ]]; then
  git clone --depth 1 --branch "v$version" https://github.com/google/filament.git "$source_dir"
fi

                                                                           
                                                         
overlay="$cache/src"
mkdir -p "$overlay" "$cache/import"
for entry in "$source_dir"/*; do
  name="$(basename "$entry")"
  [[ "$name" == CMakeLists.txt || "$name" == web ]] && continue
  ln -sfn "$entry" "$overlay/$name"
done
sed -e 's#add_subdirectory(web/filament-js)##' -e 's#add_subdirectory(web/examples)##' \
    -e 's#add_subdirectory(${FILAMENT}/samples EXCLUDE_FROM_ALL)##' \
    -e 's#if(DEFINED ENV{MSYSTEM})#if(FALSE)#' \
    -e 's#^if (CCACHE_PROGRAM)$#if (CCACHE_PROGRAM AND NOT "$ENV{CCACHE_DISABLE}")#' \
    "$source_dir/CMakeLists.txt" > "$overlay/CMakeLists.txt"
                                                                     
{
  echo 'if(NOT TARGET matc)'
  for tool in matc cmgen filamesh mipgen resgen uberz glslminifier; do
    echo "add_executable($tool IMPORTED)"
    echo "set_target_properties($tool PROPERTIES IMPORTED_LOCATION_RELEASE \"$(native_path "$desktop_sdk/bin/$tool$exe")\" IMPORTED_CONFIGURATIONS RELEASE)"
  done
  echo 'endif()'
} > "$cache/import/ImportExecutables-Release.cmake"
ln -sfn "$cache/import" "$overlay/kine-import"

filament_libs=(filament backend utils filabridge filaflat geometry filament-iblprefilter ibl-lite smol-v zstd uberarchive shaders meshoptimizer mikktspace)
emcmake cmake -S "$overlay" -B "$cache/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DWASM=1 \
  -DIMPORT_EXECUTABLES_DIR=kine-import -DFILAMENT_SKIP_SAMPLES=ON -DFILAMENT_SUPPORTS_WEBGPU=OFF >/dev/null
cmake --build "$cache/build" --parallel "$jobs" --target "${filament_libs[@]}"

                                                                                
sdk="$cache/sdk"
mkdir -p "$sdk/lib/wasm32"
ln -sfn "$desktop_sdk/include" "$sdk/include"
ln -sfn "$desktop_sdk/bin" "$sdk/bin"
archives=()
for name in "${filament_libs[@]}"; do
  archive="$(find "$cache/build" -name "lib$name.a" -print -quit)"
  [[ -n "$archive" ]] || { echo "Filament build did not produce lib$name.a" >&2; exit 1; }
  cp "$archive" "$sdk/lib/wasm32/"
  archives+=("$sdk/lib/wasm32/lib$name.a")
done

native="$repo/build/web-filament"
cmake_args=()
for dep in sdl3 assimp; do
  path="$repo/vendor/build/_deps/$dep-src"
  [[ -d "$path" ]] && cmake_args+=("-DFETCHCONTENT_SOURCE_DIR_${dep^^}=$(native_path "$path")")
done
emcmake cmake -S "$repo/cmake/web-filament" -B "$native" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DFILAMENT_DIR="$(native_path "$sdk")" -DFILAMENT_HOST_TOOLS_DIR="$(native_path "$desktop_sdk/bin")" "${cmake_args[@]}" >/dev/null
cmake --build "$native" --parallel "$jobs" --target kine_filament_shim assimp

lib="$repo/build/web-native/lib"
mkdir -p "$lib"
emcc -c "$repo/cmake/web-filament/web_glue.c" -o "$native/web_glue.o"
assimp_libs=("$(find "$native" -name 'libassimp.a' -print -quit)")
zlib="$(find "$native" -name 'libzlibstatic.a' -print -quit)"
[[ -z "$zlib" ]] || assimp_libs+=("$zlib")
emcc -r -Wl,--whole-archive "$native/lib/libkine_filament_shim.a" -Wl,--no-whole-archive \
  "$native/web_glue.o" "${assimp_libs[@]}" "${archives[@]}" -o "$lib/kine_filament_web.o"
echo "KINEMIUM_WEB_FILAMENT_PASSED $lib/kine_filament_web.o"

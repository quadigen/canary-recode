# Kinemium native extension template

A minimal C11 starter for a **NativePluginLoader extension**. It is not a
`--game-library` module and does not require a custom engine build.

The sample logs when the extension starts and stops. Use it as the base for
your own native SDK functionality.

## Project layout

```text
native-extension/
├── CMakeLists.txt
├── README.md
├── extension.json
├── package.py
└── src/
    └── extension.c
```

## Requirements

- Kinemium SDK headers (`include/kinemium.h` and `include/kinemium_plugin.h`)
- CMake 3.18 or newer
- A C11 compiler for the target platform
- Python 3 for packaging

## Configure and build

From this directory, configure CMake. Point `KINEMIUM_SDK_ROOT` at the Kinemium
SDK root: the directory containing `include/`.

```sh
cmake -S . -B build -DKINEMIUM_SDK_ROOT=/path/to/Kinemium
cmake --build build --config Release
```

The current platform library is written to `build/native/`:

| Platform | Output |
|---|---|
| Windows | `kinemium_extension_template.dll` |
| macOS | `libkinemium_extension_template.dylib` |
| Linux | `libkinemium_extension_template.so` |

On Windows, also provide the Kinemium SDK import library when CMake cannot find
it automatically:

```sh
cmake -S . -B build -DKINEMIUM_SDK_ROOT=C:/SDK/Kinemium -DKINEMIUM_LIBRARY=C:/SDK/Kinemium/lib/kinemium.lib
```

Build each desktop platform binary with its native toolchain. A single
platform build does not produce binaries for the other operating systems.

## Package the extension

After building Windows, macOS, and Linux versions, create the Marketplace-ready
ZIP:

```sh
python package.py \
  --windows path/to/kinemium_extension_template.dll \
  --macos path/to/libkinemium_extension_template.dylib \
  --linux path/to/libkinemium_extension_template.so \
  --output dist/hello-kinemium-extension.zip
```

The archive contains `extension.json` at its root and native libraries at
the exact paths declared in its `libraries` object.

For a local development build containing only your current platform, use:

```sh
python package.py --allow-missing-platforms
```

That produces an **incomplete development archive**. Do not publish it as a
cross-platform Marketplace release.

## Customize it

1. Change `id`, `name`, `version`, `description`, and `author` in
   `extension.json`. The ID must be unique and use safe characters:
   letters, numbers, dots, underscores, hyphens, or plus signs.
2. Keep the library paths in `extension.json` synchronized with the paths
   written into the ZIP.
3. Implement your startup, per-frame update, and shutdown callbacks in
   `src/extension.c`.
4. Export `Kinemium_PluginEntry` and return a static
   `Kinemium_PluginDesc` using the ABI macros in `kinemium_plugin.h`.
5. Add every custom class registered with `Kinemium_RegisterClass` to the
   manifest `classes` array. Kinemium uses this list to include only the
   extensions whose classes a game actually references when exporting or
   starting a playtest. Keep it empty for extensions that provide no custom
   classes; those extensions are included as runtime dependencies.
6. Add any SDK APIs you use to the implementation, and release resources and
   unregister callbacks/classes in the stop callback before the library unloads.

The callbacks execute synchronously on the engine thread. Keep them short,
avoid re-entering the native loader from a callback, and do not retain pointers
to temporary data.

## Install and test

Copy the ZIP into the extensions directory returned by:

```lua
game:GetService("NativePluginLoader"):GetExtensionDirectory()
```

Then open **Plugins → Native Plugins**, review the extension, and explicitly
load it for the current session.

**Security:** native extensions execute inside the Kinemium process with the
user's operating-system permissions. They are not protected by the Luau
sandbox. Only install and load binaries you trust.

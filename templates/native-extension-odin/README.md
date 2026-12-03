# Kinemium native extension template (Odin)

A starter project for writing **NativePluginLoader extensions in Odin** while
using Kinemium's stable C SDK ABI through Odin's FFI.

This is a native extension, not a `--game-library` module. The plugin entry
point and lifecycle callbacks use the C calling convention, and the sample
calls `Kinemium_Log` through an Odin `foreign` declaration.

## Layout

```text
native-extension-odin/
├── README.md
├── extension.json
├── build.py
├── package.py
└── src/
    └── extension.odin
```

## Requirements

- Odin compiler (the project uses standard Odin shared-library support)
- Kinemium SDK ABI headers for reference:
  - `include/kinemium.h`
  - `include/kinemium_plugin.h`
- Python 3 for packaging

The Odin source declares only the C ABI types and functions it uses. You do not
need to compile or link the C headers into Odin.

## Build

On Linux:

```sh
python3 build.py
```

On Windows, provide the Kinemium SDK import library:

```powershell
py build.py --kinemium-library C:/SDK/Kinemium/lib/kinemium.lib
```

On macOS:

```sh
python3 build.py
```

The build output is written to `build/native/`:

| Platform | Output |
|---|---|
| Windows | `kinemium_odin_extension_template.dll` |
| macOS | `libkinemium_odin_extension_template.dylib` |
| Linux | `libkinemium_odin_extension_template.so` |

To request an Odin cross-compilation target, pass `--target` and provide
appropriate target tooling and SDK libraries. A cross-compile does not create
the other operating-system binaries automatically.

## How the FFI works

The plugin descriptor mirrors `Kinemium_PluginDesc` from
`include/kinemium_plugin.h`:

- `u32` fields match the C `uint32_t` fields.
- `cstring` matches the C `const char *`.
- `proc "c"` fields match C function pointers.
- The entry point is exported with `@(export)` and `proc "c"`.

The SDK call is declared with Odin's FFI:

```odin
foreign _ {
    @(link_name = "Kinemium_Log")
    kinemium_log :: proc "c" (
        context: rawptr,
        level: i32,
        message: cstring,
    ) -> bool ---
}
```

On Linux, the unresolved SDK symbol is resolved from the Kinemium host process
when it loads the extension. On macOS, the build adds dynamic symbol lookup.
On Windows, the linker needs the Kinemium SDK import library; supply it with
`--kinemium-library`.

When adding SDK functions, copy the exact C signature from the current SDK
header and map its types carefully. Do not assume Odin's `string`, `int`,
`bool`, or default calling convention are interchangeable with every C type.

## Package for Marketplace

Build Windows, macOS, and Linux binaries on their respective toolchains, then
package them together:

```sh
python3 package.py \
  --windows path/to/kinemium_odin_extension_template.dll \
  --macos path/to/libkinemium_odin_extension_template.dylib \
  --linux path/to/libkinemium_odin_extension_template.so \
  --output dist/hello-kinemium-odin-extension.zip
```

For local testing with only the current platform binary:

```sh
python3 package.py --allow-missing-platforms
```

That ZIP is development-only and should not be published as a cross-platform
Marketplace release.

Add every class registered with `Kinemium_RegisterClass` to the manifest
`classes` array. The editor uses this metadata to bundle only plugins whose
classes are referenced by the game. Leave it empty for extensions that do not
provide custom classes; those remain included as runtime dependencies.

## Install and test

Place the ZIP in the directory returned by:

```lua
game:GetService("NativePluginLoader"):GetExtensionDirectory()
```

Open **Plugins → Native Plugins**, review the extension, then explicitly load
it for the current session.

## Important runtime rules

- Callbacks run synchronously on Kinemium's engine thread.
- Keep `update` short; do not block the engine thread.
- Do not call back into `NativePluginLoader` from a plugin callback.
- Unregister any class callbacks and release resources in `stop` before unload.
- Native extensions execute inside the Kinemium process with the user's OS
  permissions. They are not sandboxed by Luau security capabilities.

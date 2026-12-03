# Native GUI marketplace example

This example is a **NativePluginLoader extension**, not a `--game-library`
module. It exports `Kinemium_PluginEntry`, registers `NativeMeter`, and creates
a small Luau UI so the loaded native renderer can be tested from the editor.

## Extension archive layout

The marketplace artifact is a ZIP with `extension.json` at its root:

```text
kinemium-native-gui-example.zip
├── extension.json
└── native/
    ├── kinemium_sdk_native_gui_plugin.dll
    ├── libkinemium_sdk_native_gui_plugin.dylib
    └── libkinemium_sdk_native_gui_plugin.so
```

The manifest paths are fixed and must match the archive entries exactly.

## Build

From the repository root, build the current platform binary:

```sh
cmake -S examples/kinemium_sdk -B build/sdk-example
cmake --build build/sdk-example --target kinemium_sdk_native_gui_plugin
```

CMake writes the current platform library to `build/sdk-example/native/`.

Build the Windows, macOS, and Linux variants on their respective toolchains, then
assemble the Marketplace ZIP by passing all three files to the packager:

```sh
python3 examples/kinemium_sdk/native_gui/package.py \
  --output build/kinemium-native-gui-example.zip \
  --windows path/to/kinemium_sdk_native_gui_plugin.dll \
  --macos path/to/libkinemium_sdk_native_gui_plugin.dylib \
  --linux path/to/libkinemium_sdk_native_gui_plugin.so
```

The packager fails if any platform binary is missing. For local testing on only
the current platform, add `--allow-missing-platforms`; it will print a warning
for each missing desktop binary. Do not upload that incomplete ZIP as a
cross-platform Marketplace release.

Install the ZIP in the directory returned by
`game:GetService("NativePluginLoader"):GetExtensionDirectory()`, or use the
editor's **Plugins → Native Plugins** panel to review and load it. Only load
native binaries you trust: native plugins execute in-process with the user's
OS permissions.

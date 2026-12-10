# Kinemium Roblox Porter extension

Native Kinemium extension with a GUI panel that runs the repository's `tools/porter.py`
converter in a separate process.

## Features

- Input Roblox file, output `.kine` path, and porter script path fields.
- Optional Roblox asset downloading and embedding script image/sound literals.
- Background conversion and completion/failure status without blocking the engine thread.

The current porter supports `.rbxl` and `.rbxm` file inputs. It also scans directories
for those extensions.

## Requirements

- Kinemium with NativePluginLoader support.
- Python 3 on PATH (`python3` on Linux/macOS, `python` on Windows).
- This repository's `tools/porter.py` and its Python dependencies.
- Roblox credentials in `ROBLOX_API_KEY` or `ROBLOSECURITY` when asset delivery requires
  authentication. The extension does not collect or store credentials.

## Build

From the repository root:

```sh
cmake -S tools/roblox-porter-extension -B build/roblox-porter-extension
cmake --build build/roblox-porter-extension --config Release
```

On Windows, make the Kinemium SDK import library available or pass
`-DKINEMIUM_LIBRARY=C:/path/to/kinemium.lib`.

## Install and use

Package the platform library using the paths in `extension.json`, then place the ZIP in the
directory returned by `game:GetService("NativePluginLoader"):GetExtensionDirectory()`.
Open **Plugins → Native Plugins**, review the extension, and load it for the session.

In the Roblox Porter panel, enter absolute paths to the Roblox source, output `.kine` file,
and this checkout's `tools/porter.py`. Select options and click **Convert to Kinemium**.

This initial version uses path text boxes rather than an OS file picker. Native extensions
execute in-process with the user's OS permissions; only load binaries you trust.

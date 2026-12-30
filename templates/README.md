# Kinemium extension templates

Choose a starter based on the implementation language:

| Template | Language | Build system |
|---|---|---|
| [native-extension](native-extension/) | C11 | CMake |
| [native-extension-odin](native-extension-odin/) | Odin | Odin compiler |
| [native-language](native-language/) | C11, adds a scripting language | CMake |

All templates implement the NativePluginLoader C ABI and produce an
extension ZIP with a root-level `extension.json`.

Native extensions are trusted in-process code. They are not sandboxed by Luau.

# C# extension

Adds C# as a scripting language. See the [C# guide](../../docs/content/docs/guides/csharp.mdx) for how to use it.

| Folder | What it holds |
| --- | --- |
| `native` | Small C library that starts .NET inside the engine |
| `managed/Kinemium.Api` | What scripts use. `Generated.cs` is made by `just csharp-bindings` |
| `managed/Kinemium.Host` | Runs scripts and modules, and downloads NuGet packages |
| `managed/Kinemium.Compiler` | Compiles, checks and completes code. Only shipped with the editor |

- `just csharp-extension` builds the ZIP for your system. It needs the .NET 10 SDK, CMake and a C compiler.
- `just test-csharp` runs the tests on Linux.
- For a ZIP that covers several systems, build `native` on each one and pass the results to `build.py --library PLATFORM=PATH`.

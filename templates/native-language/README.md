# Kinemium script language template

A C11 starter for a native extension that adds a scripting language. The sample
language is called **Tiny**. It has its own parser, task scheduler, engine
bindings and `require`, all in `src/tiny.c`.

## Build and package

```sh
cmake -S . -B build -DKINEMIUM_SDK_ROOT=/path/to/Kinemium
cmake --build build --config Release
python3 package.py
```

Install the ZIP the same way as any other native extension. Then set a script's
`Language` to `Tiny`:

```text
let part = workspace.Baseplate
set part.Transparency = 0.5
func added child
  print("added", child.Name)
end
workspace.ChildAdded:Connect(added)
wait 1
print("one second later")
```

## Statements

| Statement | Meaning |
| --- | --- |
| `let name = value` | Create or change a variable |
| `set object.Property = value` | Write a property or table field |
| `func name a b` … `end` | Define a function |
| `return value` | Return from a function or a module |
| `wait seconds` | Pause this task |
| `await name = function, arguments` | Call a function that may wait, and keep its result |
| `require("./Module")` | Load a module written in any language |

Values can be text, numbers, `true`, `false`, `nil`, variables and engine
globals. `+ - * /` run from left to right without precedence.

## Make it your own

Change the name in `extension.json` and in `plugin_start`; both must match.
Give the extension its own `id`. The API is described in the *Script languages*
page of the Native SDK documentation.

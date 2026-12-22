package main

import "core:fmt"
import "core:os"

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("HTMLRenderer service smoke test failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	source := `
local renderer = game:GetService("HTMLRenderer")
assert(renderer ~= nil)
assert(renderer.ClassName == "HTMLRenderer")
assert(type(renderer.IsSupported) == "boolean")
assert(type(renderer.Available) == "boolean")
assert(type(renderer.CreateView) == "function")
assert(type(renderer.DestroyView) == "function")
assert(type(renderer.LoadHTML) == "function")
assert(type(renderer.LoadURL) == "function")
assert(type(renderer.Resize) == "function")
assert(type(renderer.ExecuteJavaScript) == "function")
assert(type(renderer.RenderView) == "function")
assert(type(renderer.GetText) == "function")
assert(type(renderer.SetText) == "function")
assert(type(renderer.Focus) == "function")
assert(type(renderer.Blur) == "function")
assert(type(renderer.MouseMove) == "function")
assert(type(renderer.MouseDown) == "function")
assert(type(renderer.MouseUp) == "function")
assert(type(renderer.Scroll) == "function")
assert(type(renderer.KeyDown) == "function")
assert(type(renderer.KeyUp) == "function")
assert(type(renderer.TextInput) == "function")

if renderer.IsSupported then
    local view = renderer:CreateView(320, 180)
    assert(type(view) == "number" and view > 0)

    local html = [=[
        <!doctype html>
        <html><head><title>HTMLRenderer smoke</title></head>
        <body><textarea id="text"></textarea>
        <script>
            window.__kineGetText = () => document.getElementById("text").value;
            window.__kineSetText = value => document.getElementById("text").value = value;
        </script></body></html>
    ]=]
    assert(renderer:LoadHTML(view, html, "file:///__kine_renderer_smoke.html"))
    assert(renderer:SetText(view, "HTMLRenderer service passed"))
    for _ = 1, 30 do
        assert(renderer:RenderView(view))
    end
    assert(renderer:GetText(view) == "HTMLRenderer service passed")
    assert(renderer:ExecuteJavaScript(view, "1 + 2") == "3")
    assert(renderer:Resize(view, 640, 360))
    assert(renderer:Focus(view))
    assert(renderer:Blur(view))
    assert(renderer:DestroyView(view))
    assert(not renderer:DestroyView(view))
else
    assert(renderer:CreateView(320, 180) == 0)
end
`

	run_script(&script_vm, source, "html_renderer_service")
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)

	fmt.println("HTML_RENDERER_SERVICE_SMOKE_PASSED")
	os.exit(0)
}

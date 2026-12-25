package main

import classes "../src/engine/classes"
import platform "../src/engine/platform"
import rt "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(state: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(state, source, "textbox_capture_focus")
	assert(ok, err)
}

press :: proc(env: ^rt.Environment, state: ^vm.VM, code: platform.Scancode) {
	event: platform.Event
	event.type = .KEY_DOWN
	event.key.scancode = code
	rt.Environment_SetEvent(env, state, event)
	event.type = .KEY_UP
	rt.Environment_SetEvent(env, state, event)
	for _ in 0 ..< 3 {rt.Environment_Update_Step(env, state, 1.0 / 60.0)}
}

main :: proc() {
	state := vm.New()
	env: rt.Environment
	rt.Environment_Init(&env, &state, nil, .Client)
	run(
		&state,
		`
chat = game:GetService("TextChatService")
box = Instance.new("TextBox")
box.ClearTextOnFocus = false
box.Text = "x"
box.FocusLost:Connect(function(enter)
    if enter then
        task.defer(function() box:CaptureFocus() end)
        box.Text = ""
    end
end)
game:GetService("UserInputService").InputBegan:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.F2 then
        for _, name in {"ChatWindowConfiguration", "ChatInputBarConfiguration", "ChannelTabsConfiguration"} do
            assert(chat[name].Enabled == true)
            chat[name].Enabled = false
        end
        box:CaptureFocus()
        box.Text = ""
    elseif input.KeyCode == Enum.KeyCode.F3 then
        error("signal probe")
    end
end)
game:GetService("ContextActionService"):BindAction("probe", function() error("action probe") end, false, Enum.KeyCode.F4)
`,
	)
	press(&env, &state, .F2)
	run(
		&state,
		`
assert(box:IsFocused() and box.Text == "", "open did not focus")
assert(chat.ChatWindowConfiguration.Enabled == false and chat.ChatWindowConfiguration == chat.ChatWindowConfiguration)
assert(chat.ChatWindowConfiguration.ClassName == "ChatWindowConfiguration")
box.Text = "help"
`,
	)
	press(&env, &state, .RETURN)
	run(&state, `assert(box:IsFocused() and box.Text == "", "submit did not refocus")`)
	log := cast(^services.LogService)services.Ensure_Service(&env.services, "LogService")
	assert(log.error_count == 0)
	press(&env, &state, .F3)
	assert(log.error_count == 1, "signal error was not logged")
	press(&env, &state, .F4)
	assert(log.error_count == 3, "context action error was not logged")
	run(&state, `chat.ChatWindowConfiguration:Destroy() assert(chat.ChatWindowConfiguration.Enabled == true)`)
	run(&state, `game:GetService("LogService").MessageOut:Connect(function() error("listener probe") end)`)
	press(&env, &state, .F3)
	assert(log.error_count == 4, "failing log listener was not contained")
	object := services.Ensure_Service(&env.services, "TextChatService")
	assert(classes.Is_A(object, "TextChatService"))
	vm.Close(&state)
	rt.Environment_Destroy(&env)
	fmt.println("TEXTBOX_CAPTURE_FOCUS_SMOKE_PASSED")
}

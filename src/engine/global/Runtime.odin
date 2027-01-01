package globals

import classes "../classes"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:time"

RUNTIME_NAME :: "kinemium"
RUNTIME_VERSION_DISPLAY := string(#config(RUNTIME_VERSION_DISPLAY, "1.19.5-dev"))
RUNTIME_URL := string(#config(RUNTIME_URL, "https://github.com/quadigen/canary-recode"))

RUNTIME_UPDATE_URL := string(
	#config(
		RUNTIME_UPDATE_URL,
		"https://api.github.com/repos/quadigen/canary-recode/releases/latest",
	),
)

RUNTIME_SEMANTIC_ENABLED := bool(#config(RUNTIME_SEMANTIC_ENABLED, true))
RUNTIME_SEMANTIC_MAJOR := int(#config(RUNTIME_SEMANTIC_MAJOR, 1))
RUNTIME_SEMANTIC_MINOR := int(#config(RUNTIME_SEMANTIC_MINOR, 19))
RUNTIME_SEMANTIC_PATCH := int(#config(RUNTIME_SEMANTIC_PATCH, 5))
RUNTIME_SEMANTIC_PRERELEASE := string(#config(RUNTIME_SEMANTIC_PRERELEASE, "dev"))
RUNTIME_SEMANTIC_BUILD := string(#config(RUNTIME_SEMANTIC_BUILD, ""))

RUNTIME_GIT_ENABLED := bool(#config(RUNTIME_GIT_ENABLED, false))
RUNTIME_GIT_URL := string(#config(RUNTIME_GIT_URL, "https://github.com/quadigen/canary-recode"))
RUNTIME_GIT_COMMIT := string(#config(RUNTIME_GIT_COMMIT, ""))
RUNTIME_GIT_BRANCH := string(#config(RUNTIME_GIT_BRANCH, ""))

LUAU_INFO_ENABLED :: false
LUAU_VERSION_DISPLAY :: ""
LUAU_VERSION_MAJOR :: 0
LUAU_VERSION_MINOR :: 0
LUAU_URL :: "https://github.com/luau-lang/luau"

runtime_set_optional_string :: proc(L: ^vm.State, table_index: int, name: string, value: string) {
	if len(value) == 0 {
		return
	}

	vm.PushString(L, value)
	vm.SetField(L, table_index, name)
}


runtime_push_semantic_version :: proc(L: ^vm.State) {
	vm.NewTable(L, 0, 5)

	vm.PushNumber(L, f64(RUNTIME_SEMANTIC_MAJOR))
	vm.SetField(L, -2, "major")

	vm.PushNumber(L, f64(RUNTIME_SEMANTIC_MINOR))
	vm.SetField(L, -2, "minor")

	vm.PushNumber(L, f64(RUNTIME_SEMANTIC_PATCH))
	vm.SetField(L, -2, "patch")

	runtime_set_optional_string(L, -2, "prerelease", RUNTIME_SEMANTIC_PRERELEASE)
	runtime_set_optional_string(L, -2, "build", RUNTIME_SEMANTIC_BUILD)

	vm.SetReadOnly(L, -1)
}

runtime_push_git_version :: proc(L: ^vm.State) {
	vm.NewTable(L, 0, 3)

	runtime_set_optional_string(L, -2, "url", RUNTIME_GIT_URL)

	vm.PushString(L, RUNTIME_GIT_COMMIT)
	vm.SetField(L, -2, "commit")

	runtime_set_optional_string(L, -2, "branch", RUNTIME_GIT_BRANCH)

	vm.SetReadOnly(L, -1)
}

runtime_push_version :: proc(L: ^vm.State) {
	vm.NewTable(L, 0, 3)

	vm.PushString(L, RUNTIME_VERSION_DISPLAY)
	vm.SetField(L, -2, "display")

	if RUNTIME_SEMANTIC_ENABLED {
		runtime_push_semantic_version(L)
		vm.SetField(L, -2, "semantic")
	}

	if RUNTIME_GIT_ENABLED {
		assert(
			len(RUNTIME_GIT_COMMIT) > 0,
			"RUNTIME_GIT_COMMIT must be set when RUNTIME_GIT_ENABLED is true",
		)

		runtime_push_git_version(L)
		vm.SetField(L, -2, "git")
	}

	vm.SetReadOnly(L, -1)
}

runtime_install_runtime_global :: proc(vm_state: ^vm.VM) {
	assert(vm_state != nil)
	assert(vm_state.L != nil)

	L := vm_state.L

	vm.NewTable(L, 0, 4)

	vm.PushString(L, RUNTIME_NAME)
	vm.SetField(L, -2, "name")

	runtime_push_version(L)
	vm.SetField(L, -2, "version")

	runtime_set_optional_string(L, -2, "url", RUNTIME_URL)

	vm.SetReadOnly(L, -1)
	vm.SetGlobalFromStack(vm_state, "_RUNTIME")
}


runtime_install_luau_global :: proc(vm_state: ^vm.VM) {
	if !LUAU_INFO_ENABLED {
		return
	}

	assert(vm_state != nil)
	assert(vm_state.L != nil)
	assert(
		len(LUAU_VERSION_DISPLAY) > 0,
		"LUAU_VERSION_DISPLAY must be set when LUAU_INFO_ENABLED is true",
	)

	L := vm_state.L

	vm.NewTable(L, 0, 2)
	vm.NewTable(L, 0, 3)

	vm.PushString(L, LUAU_VERSION_DISPLAY)
	vm.SetField(L, -2, "display")

	vm.PushNumber(L, f64(LUAU_VERSION_MAJOR))
	vm.SetField(L, -2, "major")

	vm.PushNumber(L, f64(LUAU_VERSION_MINOR))
	vm.SetField(L, -2, "minor")

	vm.SetReadOnly(L, -1)
	vm.SetField(L, -2, "version")

	runtime_set_optional_string(L, -2, "url", LUAU_URL)

	vm.SetReadOnly(L, -1)
	vm.SetGlobalFromStack(vm_state, "_LUAU")
}


runtime_global_tick :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushNumber(L, f64(time.to_unix_nanoseconds(time.now())) / 1e9)
	return 1
}

runtime_global_time :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushNumber(L, f64(time.to_unix_nanoseconds(time.now())) / 1e9)
	return 1
}

runtime_global_collectgarbage :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	option := "collect"
	if vm.StackTop(L) >= 1 {
		option = vm.ArgString(L, 1)
	}
	if option == "count" {
		vm.PushNumber(L, f64(0))
		return 1
	}
	if option == "collect" {
		vm.PushNumber(L, f64(0))
		return 1
	}
	vm.PushNil(L)
	return 1
}

runtime_global_settings :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.NewTable(L, 0, 1)
	if vm.GetGlobal(L, "Studio") != .Nil {
		vm.SetField(L, -2, "Studio")
	} else {
		vm.Pop(L)
	}
	return 1
}


runtime_user_feature_enabled :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushBoolean(L, false)
	return 1
}

runtime_user_settings :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.NewTable(L, 0, 2)
	vm.NewTable(L, 0, 2)
	if vm.GetGlobal(L, "Enum") == .Table {
		if vm.GetField(L, -1, "ControlMode") != .Nil {
			_ = vm.GetField(L, -1, "Classic")
			vm.SetField(L, -4, "ControlMode")
		}
		vm.Pop(L)
		if vm.GetField(L, -1, "ComputerMovementMode") != .Nil {
			_ = vm.GetField(L, -1, "KeyboardMouse")
			vm.SetField(L, -4, "ComputerMovementMode")
		}
		vm.Pop(L)
	}
	vm.Pop(L)
	vm.SetField(L, -2, "GameSettings")
	vm.PushFunction(L, "IsUserFeatureEnabled", runtime_user_feature_enabled, 0)
	vm.SetField(L, -2, "IsUserFeatureEnabled")
	return 1
}

runtime_install_time_global :: proc(vm_state: ^vm.VM) {
	assert(vm_state != nil)
	assert(vm_state.L != nil)

	L := vm_state.L

	vm.PushFunction(L, "UserSettings", runtime_user_settings, 0)
	vm.SetGlobalFromStack(vm_state, "UserSettings")

	vm.PushFunction(L, "tick", runtime_global_tick, 0)
	vm.SetGlobalFromStack(vm_state, "tick")

	vm.PushFunction(L, "time", runtime_global_time, 0)
	vm.SetGlobalFromStack(vm_state, "time")

	top := vm.StackTop(L)
	_ = luauh.luaopen_os(L)
	vm.SetStackTop(L, top)
	_ = vm.GetGlobal(L, "os")
	vm.PushFunction(L, "clock", runtime_global_tick, 0)
	vm.SetField(L, -2, "clock")
	vm.SetReadOnly(L, -1)
	vm.SetGlobalFromStack(vm_state, "os")

	vm.NewTable(L, 0, 0)
	vm.SetGlobalFromStack(vm_state, "shared")

	vm.PushFunction(L, "collectgarbage", runtime_global_collectgarbage, 0)
	vm.SetGlobalFromStack(vm_state, "collectgarbage")
}

Install_Runtime_Globals :: proc(vm_state: ^vm.VM) {
	runtime_install_runtime_global(vm_state)
	runtime_install_luau_global(vm_state)
	runtime_install_time_global(vm_state)
	vm.PushFunction(vm_state.L, "version", runtime_global_version, 0)
	vm.SetGlobalFromStack(vm_state, "version")
}

runtime_global_version :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushString(L, RUNTIME_VERSION_DISPLAY)
	return 1
}

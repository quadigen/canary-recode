package services

// wire:service global="SoundService"

import audio "../audio"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"


SoundService_Class := classes.Class_Info {
	name   = "SoundService",
	parent = &Service_Class,
}

SoundService :: struct {
	using service:             Service,
	call_count:                i64,
	distance_factor:           f64,
	doppler_scale:             f64,
	respect_filtering_enabled: bool,
}

SoundService_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(SoundService)
	service.service = Service_Init(&SoundService_Class, "SoundService", data_model)
	service.distance_factor = 3.33
	service.doppler_scale = 1
	service.respect_filtering_enabled = true
	classes.audio_listener = {}
	classes.audio_rolloff_scale = 1
	classes.Audio_Set_Ambient_Reverb(.NoReverb)

	return &service.object
}

sound_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^SoundService)object
	switch key {
	case "PlayLocalSound", "SetListener", "GetListener":
		vm.PushUserdataMethod(L, key)
	case "AmbientReverb":
		_ = enums.Push_Item_By_Value(L, en, "ReverbType", i64(classes.audio_ambient_reverb))
	case "DistanceFactor":
		vm.PushNumber(L, service.distance_factor)
	case "DopplerScale":
		vm.PushNumber(L, service.doppler_scale)
	case "RolloffScale":
		vm.PushNumber(L, classes.audio_rolloff_scale)
	case "RespectFilteringEnabled":
		vm.PushBoolean(L, service.respect_filtering_enabled)
	case:
		return false
	}
	return true
}

sound_service_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^SoundService)object
	switch key {
	case "AmbientReverb":
		item := enums.Arg_Item(L, value_index, en, "ReverbType")
		classes.Audio_Set_Ambient_Reverb(enums.ReverbType(item.value))
	case "DistanceFactor":
		service.distance_factor = max(vm.ArgNumber(L, value_index), 0)
	case "DopplerScale":
		service.doppler_scale = max(vm.ArgNumber(L, value_index), 0)
	case "RolloffScale":
		classes.audio_rolloff_scale = max(vm.ArgNumber(L, value_index), 0)
	case "RespectFilteringEnabled":
		service.respect_filtering_enabled = vm.ArgBoolean(L, value_index)
	case:
		return false
	}
	classes.Object_Fire_Property_Changed(object, key, L)
	return true
}

sound_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "PlayLocalSound":
		target := classes.Object_From_Argument(L, 2)
		if target == nil || !classes.Is_A(target, "Sound") {
			return vm.RaiseError(L, "PlayLocalSound expects a Sound"), true
		}
		_ = classes.Sound_Play(cast(^classes.Sound)target)
		return 0, true
	case "SetListener":
		item := enums.Arg_Item(L, 2, en, "ListenerType")
		kind := enums.ListenerType(item.value)
		listener := classes.Audio_Listener_State {
			kind = kind,
		}
		switch kind {
		case .Camera:
		case .CFrame:
			listener.cframe = datatypes.Arg_CFrame(L, 3, dt)
		case .ObjectPosition, .ObjectCFrame:
			target := classes.Object_From_Argument(L, 3)
			if target == nil {
				return vm.RaiseError(
						L,
						"SetListener expects an Instance for ObjectPosition and ObjectCFrame",
					),
					true
			}
			listener.object = target
		}
		classes.audio_listener = listener
		return 0, true
	case "GetListener":
		listener := classes.audio_listener
		_ = enums.Push_Item_By_Value(L, en, "ListenerType", i64(listener.kind))
		switch listener.kind {
		case .Camera:
			vm.PushNil(L)
		case .CFrame:
			datatypes.Push_CFrame(L, dt, listener.cframe)
		case .ObjectPosition, .ObjectCFrame:
			classes.Push_Object(L, listener.object)
		}
		return 2, true
	}
	return 0, false
}

SoundService_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^SoundService)object)
}

Register_SoundService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&SoundService_Class,
		SoundService_construct,
		SoundService_destroy,
		creatable = false,
		get = sound_service_get,
		set = sound_service_set,
		namecall = sound_service_namecall,
		properties = []string {
			"AmbientReverb",
			"DistanceFactor",
			"DopplerScale",
			"RespectFilteringEnabled",
			"RolloffScale",
		},
		methods = []string{"GetListener", "PlayLocalSound", "SetListener"},
	)
}

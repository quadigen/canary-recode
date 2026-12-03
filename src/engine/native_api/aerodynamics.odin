package native_api

import classes "../classes"
import enums "../enum"
import services "../services"
import vm "../vm"
import odin_runtime "base:runtime"

aerodynamics_object :: proc(ctx: ^Context) -> ^classes.Object {
    if ctx == nil || !ctx.active || ctx.classes == nil || ctx.services == nil ||
       ctx.script_vm == nil || ctx.script_vm.L == nil {
        sdk_error(ctx, "Aerodynamics service requires an active Kinemium context")
        return nil
    }
    descriptor := services.Find_Service(ctx.services, "Aerodynamics")
    if descriptor == nil {
        sdk_error(ctx, "Aerodynamics service is unavailable")
        return nil
    }
    object := services.Ensure_Service(ctx.services, descriptor.name)
    if object == nil {
        sdk_error(ctx, "could not initialize Aerodynamics service")
        return nil
    }
    return object
}

aerodynamics_expected_enum :: proc(property: string) -> string {
    switch property {
    case "Atmosphere": return "AerodynamicsAtmosphere"
    case "Mode": return "AerodynamicsMode"
    case "NormalAxis": return "AerodynamicsNormalAxis"
    }
    return ""
}

aerodynamics_boolean_property :: proc(property: string) -> bool {
    switch property {
    case "Enabled", "WakeSleeping": return true
    }
    return false
}

aerodynamics_number_property :: proc(property: string) -> bool {
    switch property {
    case "Density", "WaterDensity", "MetersPerUnit", "ReferenceHeight",
         "DensityScaleHeight", "GustFrequency", "GustWavelength",
         "MinSpeed", "MaxSpeed", "ThinRatio", "MinimumDimension",
         "MaxForce", "MaxTorque", "DragCoefficient", "ProfileDrag",
         "LiftMultiplier", "StallAngle", "Efficiency", "MaxLift",
         "AreaMultiplier", "IncidenceAngle", "WaveDrag", "SoundSpeed":
        return true
    }
    return false
}

aerodynamics_vector_property :: proc(property: string) -> bool {
    switch property {
    case "Wind", "WindShear", "Gust", "DirectionalDrag", "PressureOffset":
        return true
    }
    return false
}

@(export)
Kinemium_AerodynamicsGetBoolean :: proc "c" (
    ctx: ^Context,
    property: cstring,
    output: ^bool,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || output == nil || !aerodynamics_boolean_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics boolean setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    L := ctx.script_vm.L
    top := vm.StackTop(L)
    defer vm.SetStackTop(L, top)
    if !sdk_property_get(ctx, object, string(property)) {return false}
    if !vm.IsBoolean(L, -1) {
        sdk_error(ctx, "Aerodynamics setting is not a boolean")
        return false
    }
    output^ = vm.ArgBoolean(L, -1)
    sdk_clear_error(ctx)
    return true
}

@(export)
Kinemium_AerodynamicsSetBoolean :: proc "c" (
    ctx: ^Context,
    property: cstring,
    value: bool,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || !aerodynamics_boolean_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics boolean setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    return sdk_property_set(ctx, object, string(property), .Boolean, boolean = value)
}

@(export)
Kinemium_AerodynamicsGetNumber :: proc "c" (
    ctx: ^Context,
    property: cstring,
    output: ^f64,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || output == nil || !aerodynamics_number_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics numeric setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    L := ctx.script_vm.L
    top := vm.StackTop(L)
    defer vm.SetStackTop(L, top)
    if !sdk_property_get(ctx, object, string(property)) {return false}
    if vm.TypeOf(L, -1) != .Number && vm.TypeOf(L, -1) != .Integer {
        sdk_error(ctx, "Aerodynamics setting is not numeric")
        return false
    }
    value, ok := vm.ToNumber(L, -1)
    if !ok {return false}
    output^ = value
    sdk_clear_error(ctx)
    return true
}

@(export)
Kinemium_AerodynamicsSetNumber :: proc "c" (
    ctx: ^Context,
    property: cstring,
    value: f64,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || !aerodynamics_number_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics numeric setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    return sdk_property_set(ctx, object, string(property), .Number, number = value)
}

@(export)
Kinemium_AerodynamicsGetVector3 :: proc "c" (
    ctx: ^Context,
    property: cstring,
    output: ^SDK_Vector3,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || output == nil || !aerodynamics_vector_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics Vector3 setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    L := ctx.script_vm.L
    top := vm.StackTop(L)
    defer vm.SetStackTop(L, top)
    if !sdk_property_get(ctx, object, string(property)) {return false}
    if vm.TypeOf(L, -1) != .Vector {
        sdk_error(ctx, "Aerodynamics setting is not a Vector3")
        return false
    }
    x, y, z := vm.ArgVector3(L, -1)
    output^ = SDK_Vector3{x, y, z}
    sdk_clear_error(ctx)
    return true
}

@(export)
Kinemium_AerodynamicsSetVector3 :: proc "c" (
    ctx: ^Context,
    property: cstring,
    value: SDK_Vector3,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || !aerodynamics_vector_property(string(property)) {
        sdk_error(ctx, "unknown Aerodynamics Vector3 setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    return sdk_property_set(ctx, object, string(property), .Vector3, vector = value)
}

@(export)
Kinemium_AerodynamicsGetEnum :: proc "c" (
    ctx: ^Context,
    property: cstring,
    output: ^i32,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil || output == nil {
        sdk_error(ctx, "invalid Aerodynamics enum setting request")
        return false
    }
    enum_name := aerodynamics_expected_enum(string(property))
    if enum_name == "" {
        sdk_error(ctx, "unknown Aerodynamics enum setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    L := ctx.script_vm.L
    top := vm.StackTop(L)
    defer vm.SetStackTop(L, top)
    if !sdk_property_get(ctx, object, string(property)) {return false}
    binding := vm.UserdataBindingOf(L, -1)
    if binding == nil || binding.name != "EnumItem" {
        sdk_error(ctx, "Aerodynamics setting is not an EnumItem")
        return false
    }
    item := cast(^enums.Enum_Item)vm.UserdataValue(L, -1)
    if item == nil || item.enum_type == nil || item.enum_type.name != enum_name {
        sdk_error(ctx, "Aerodynamics setting has an unexpected enum type")
        return false
    }
    output^ = i32(item.value)
    sdk_clear_error(ctx)
    return true
}

@(export)
Kinemium_AerodynamicsSetEnum :: proc "c" (
    ctx: ^Context,
    property: cstring,
    value: i32,
) -> bool {
    context = odin_runtime.default_context()
    if property == nil {
        sdk_error(ctx, "invalid Aerodynamics enum setting request")
        return false
    }
    enum_name := aerodynamics_expected_enum(string(property))
    if enum_name == "" {
        sdk_error(ctx, "unknown Aerodynamics enum setting")
        return false
    }
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    L := ctx.script_vm.L
    top := vm.StackTop(L)
    defer vm.SetStackTop(L, top)
    if !property_exists(ctx, object, string(property)) {
        sdk_error(ctx, "unknown Aerodynamics service property")
        return false
    }
    if !vm.CheckStack(L, 16) {
        sdk_error(ctx, "insufficient Luau stack space to set Aerodynamics enum")
        return false
    }
    vm.PushFunction(L, "Kinemium_SetAerodynamicsEnum", sdk_setter)
    classes.Push_Object(L, object)
    vm.PushString(L, string(property))
    if !enums.Push_Item_By_Value(L, ctx.classes.enums, enum_name, i64(value)) {
        sdk_error(ctx, "invalid value for Aerodynamics enum setting")
        return false
    }
    ok, err := vm.ProtectedCall(L, 3, 0)
    if !ok {
        sdk_error(ctx, err)
        delete(err)
        return false
    }
    sdk_clear_error(ctx)
    return true
}

@(export)
Kinemium_AerodynamicsResetToDefaults :: proc "c" (ctx: ^Context) -> bool {
    context = odin_runtime.default_context()
    object := aerodynamics_object(ctx)
    if object == nil {return false}
    services.Aerodynamics_ResetToDefaults(cast(^services.Aerodynamics)object)
    sdk_clear_error(ctx)
    return true
}

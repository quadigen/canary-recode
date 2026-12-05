#+build !js
package services

import classes "../classes"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

Plugin_Setting_Definition :: struct {
    plugin_id: string,
    plugin_name: string,
    key: string,
    label: string,
    description: string,
    kind: string,
    default_value: Studio_Setting,
    minimum: f64,
    maximum: f64,
    step: f64,
    has_minimum: bool,
    has_maximum: bool,
    has_step: bool,
    options: [dynamic]string,
}

plugin_setting_definition_clear :: proc(definition: ^Plugin_Setting_Definition) {
    if definition == nil {return}
    delete(definition.plugin_id)
    delete(definition.plugin_name)
    delete(definition.key)
    delete(definition.label)
    delete(definition.description)
    delete(definition.kind)
    studio_setting_clear(definition.default_value)
    for option in definition.options {delete(option)}
    delete(definition.options)
    definition^ = {}
}

plugin_free_setting_definitions :: proc(service: ^Plugin) {
    if service == nil {return}
    for key, &definition in service.setting_definitions {
        delete(key)
        plugin_setting_definition_clear(&definition)
    }
    delete(service.setting_definitions)
    service.setting_definitions = nil
}

plugin_free_setting_signals :: proc(service: ^Plugin) {
    if service == nil {return}
    for key, signal in service.setting_changed {
        signals.Destroy(signal)
        delete(key)
    }
    delete(service.setting_changed)
    service.setting_changed = nil
}

plugin_setting_scope :: proc(service: ^Plugin, L: ^vm.State) -> (string, string) {
    if service == nil || service.data_model == nil || service.data_model.registry == nil {
        return "", ""
    }
    registry := service.data_model.registry.classes
    caller := classes.Require_Current_Script(registry, L)
    common := classes.Script_Common_Of(caller)
    if common != nil && common.plugin_id != "" && common.plugin_security {
        return common.plugin_id, common.plugin_name
    }
    if plugin_id := vm.ThreadPluginContext(L); plugin_id != "" {
        return plugin_id, ""
    }
    return "", ""
}

plugin_setting_storage_key :: proc(plugin_id, key: string) -> string {
    if plugin_id == "" {return strings.clone(key)}
    return fmt.aprintf("%s::%s", plugin_id, key, allocator = context.allocator)
}

plugin_setting_signal :: proc(service: ^Plugin, plugin_id: string, create: bool) -> ^signals.Signal {
    if service == nil {return nil}
    scope := plugin_id
    if scope == "" {scope = "legacy"}
    if signal, exists := service.setting_changed[scope]; exists {
        return signal
    }
    if !create || service.data_model == nil || service.data_model.registry == nil ||
       service.data_model.registry.signal_registry == nil {
        return nil
    }
    signal := signals.Create(service.data_model.registry.signal_registry)
    service.setting_changed[strings.clone(scope)] = signal
    return signal
}

plugin_fire_setting_changed :: proc(
    service: ^Plugin,
    L: ^vm.State,
    plugin_id, key: string,
    value: Studio_Setting,
    removed := false,
) {
    signal := plugin_setting_signal(service, plugin_id, true)
    if signal == nil || L == nil {return}
    vm.PushString(L, key)
    if removed {
        vm.PushNil(L)
    } else {
        studio_push_setting(L, value)
    }
    signals.Fire(L, signal, 2)
    vm.Pop(L, 2)
}

plugin_setting_safe_key :: proc(key: string) -> bool {
    if len(key) == 0 || len(key) > 64 {return false}
    for character in key {
        if !((character >= 'a' && character <= 'z') ||
             (character >= 'A' && character <= 'Z') ||
             (character >= '0' && character <= '9') ||
             character == '_' || character == '-' || character == '.') {
            return false
        }
    }
    return true
}

plugin_setting_read_string_field :: proc(
    L: ^vm.State,
    table_index: int,
    primary, alternate: string,
    fallback: string,
) -> string {
    kind := vm.GetField(L, table_index, primary)
    if kind == .Nil && alternate != "" {
        vm.Pop(L)
        kind = vm.GetField(L, table_index, alternate)
    }
    defer vm.Pop(L)
    if kind == .String {return strings.clone(vm.ArgString(L, -1))}
    return strings.clone(fallback)
}

plugin_setting_read_number_field :: proc(
    L: ^vm.State,
    table_index: int,
    primary, alternate: string,
) -> (f64, bool, bool) {
    kind := vm.GetField(L, table_index, primary)
    if kind == .Nil && alternate != "" {
        vm.Pop(L)
        kind = vm.GetField(L, table_index, alternate)
    }
    defer vm.Pop(L)
    if kind == .Nil {return 0, false, true}
    if kind != .Number && kind != .Integer {return 0, false, false}
    number := vm.ArgNumber(L, -1)
    if math.is_nan(number) || math.is_inf(number) {return 0, false, false}
    return number, true, true
}

plugin_setting_read_default :: proc(
    L: ^vm.State,
    table_index: int,
) -> (Studio_Setting, bool, string) {
    kind := vm.GetField(L, table_index, "Default")
    if kind == .Nil {
        vm.Pop(L)
        kind = vm.GetField(L, table_index, "default")
    }
    defer vm.Pop(L)
    #partial switch kind {
    case .Boolean:
        return Studio_Setting{kind = .Boolean, boolean = vm.ArgBoolean(L, -1)}, true, ""
    case .Number, .Integer:
        return Studio_Setting{kind = .Number, number = vm.ArgNumber(L, -1)}, true, ""
    case .String:
        value := vm.ArgString(L, -1)
        if len(value) > 4096 {
            return {}, false, "string defaults cannot exceed 4096 bytes"
        }
        return Studio_Setting{kind = .String, string_val = strings.clone(value)}, true, ""
    }
    return {}, false, "Default must be a boolean, number, or string"
}

plugin_setting_definition_fail :: proc(
    definition: ^Plugin_Setting_Definition,
    message: string,
) -> (Plugin_Setting_Definition, bool, string) {
    plugin_setting_definition_clear(definition)
    return {}, false, strings.clone(message)
}

plugin_setting_parse_definition :: proc(
    L: ^vm.State,
    plugin_id, plugin_name, key: string,
    table_index: int,
) -> (Plugin_Setting_Definition, bool, string) {
    if !vm.IsTable(L, table_index) {
        return {}, false, "setting definition must be a table"
    }
    definition := Plugin_Setting_Definition{
        plugin_id = strings.clone(plugin_id),
        plugin_name = strings.clone(plugin_name),
        key = strings.clone(key),
    }
    definition.label = plugin_setting_read_string_field(L, table_index, "Label", "label", key)
    definition.description = plugin_setting_read_string_field(L, table_index, "Description", "description", "")
    definition.kind = plugin_setting_read_string_field(L, table_index, "Type", "type", "")
    if definition.label == "" || len(definition.label) > 128 {
        return plugin_setting_definition_fail(&definition, "Label must contain 1 to 128 characters")
    }
    if len(definition.description) > 512 {
        return plugin_setting_definition_fail(&definition, "Description cannot exceed 512 characters")
    }

    default_value, default_ok, default_error := plugin_setting_read_default(L, table_index)
    if !default_ok {
        plugin_setting_definition_clear(&definition)
        return {}, false, default_error
    }
    definition.default_value = default_value
    if definition.kind == "" {
        switch default_value.kind {
        case .Boolean: definition.kind = strings.clone("boolean")
        case .Number: definition.kind = strings.clone("number")
        case .String: definition.kind = strings.clone("string")
        }
    } else {
        lowered := strings.to_lower(definition.kind, context.allocator)
        delete(definition.kind)
        definition.kind = lowered
    }
    if definition.kind == "enum" {
        delete(definition.kind)
        definition.kind = strings.clone("select")
    }

    expected_kind := Studio_Setting_Kind{}
    switch definition.kind {
    case "boolean": expected_kind = .Boolean
    case "number": expected_kind = .Number
    case "string", "select": expected_kind = .String
    case:
        return plugin_setting_definition_fail(&definition, "Type must be boolean, number, string, or select")
    }
    if definition.default_value.kind != expected_kind {
        return plugin_setting_definition_fail(&definition, "Default does not match the declared Type")
    }

    minimum, has_minimum, minimum_ok := plugin_setting_read_number_field(L, table_index, "Min", "min")
    maximum, has_maximum, maximum_ok := plugin_setting_read_number_field(L, table_index, "Max", "max")
    step, has_step, step_ok := plugin_setting_read_number_field(L, table_index, "Step", "step")
    if !minimum_ok || !maximum_ok || !step_ok {
        return plugin_setting_definition_fail(&definition, "Min, Max, and Step must be numbers")
    }
    definition.minimum = minimum
    definition.maximum = maximum
    definition.step = step
    definition.has_minimum = has_minimum
    definition.has_maximum = has_maximum
    definition.has_step = has_step
    if definition.kind != "number" && (has_minimum || has_maximum || has_step) {
        return plugin_setting_definition_fail(&definition, "Min, Max, and Step are only valid for number settings")
    }
    if has_minimum && has_maximum && maximum < minimum {
        return plugin_setting_definition_fail(&definition, "Max must be greater than or equal to Min")
    }
    if has_step && step <= 0 {
        return plugin_setting_definition_fail(&definition, "Step must be greater than zero")
    }
    if definition.kind == "number" {
        value := definition.default_value.number
        if (has_minimum && value < minimum) || (has_maximum && value > maximum) {
            return plugin_setting_definition_fail(&definition, "Default is outside the declared numeric range")
        }
        if has_step {
            base := f64(0)
            if has_minimum {base = minimum}
            units := (value - base) / step
            nearest := f64(i64(units + 0.5))
            difference := units - nearest
            if difference < 0 {difference = -difference}
            if difference > 0.000001 {
                return plugin_setting_definition_fail(&definition, "Default does not match the declared Step")
            }
        }
    }

    if definition.kind == "select" {
        kind := vm.GetField(L, table_index, "Options")
        if kind == .Nil {
            vm.Pop(L)
            kind = vm.GetField(L, table_index, "options")
        }
        if kind != .Table {
            vm.Pop(L)
            return plugin_setting_definition_fail(&definition, "select settings require an Options array")
        }
        option_count := vm.RawLen(L, -1)
        if option_count == 0 || option_count > 32 {
            vm.Pop(L)
            return plugin_setting_definition_fail(&definition, "Options must contain between 1 and 32 strings")
        }
        for index in 1 ..= option_count {
            option_kind := vm.RawGetIndex(L, -1, index)
            if option_kind != .String {
                vm.Pop(L, 2)
                return plugin_setting_definition_fail(&definition, "every Options entry must be a string")
            }
            option := vm.ArgString(L, -1)
            if option == "" || len(option) > 128 {
                vm.Pop(L, 2)
                return plugin_setting_definition_fail(&definition, "option strings must contain 1 to 128 characters")
            }
            duplicate := false
            for existing in definition.options {
                if existing == option {duplicate = true; break}
            }
            if duplicate {
                vm.Pop(L, 2)
                return plugin_setting_definition_fail(&definition, "Options cannot contain duplicate values")
            }
            append(&definition.options, strings.clone(option))
            vm.Pop(L)
        }
        vm.Pop(L)
        found_default := false
        for option in definition.options {
            if option == definition.default_value.string_val {found_default = true; break}
        }
        if !found_default {
            return plugin_setting_definition_fail(&definition, "Default must be one of the declared Options")
        }
    } else {
        kind := vm.GetField(L, table_index, "Options")
        if kind == .Nil {
            vm.Pop(L)
            kind = vm.GetField(L, table_index, "options")
        }
        if kind != .Nil {
            vm.Pop(L)
            return plugin_setting_definition_fail(&definition, "Options are only valid for select settings")
        }
        vm.Pop(L)
    }
    return definition, true, ""
}

plugin_setting_definition_get :: proc(
    service: ^Plugin,
    plugin_id, key: string,
) -> (Plugin_Setting_Definition, bool) {
    if service == nil {return {}, false}
    storage_key := plugin_setting_storage_key(plugin_id, key)
    defer delete(storage_key)
    definition, exists := service.setting_definitions[storage_key]
    return definition, exists
}

plugin_setting_migrate_legacy :: proc(
    service: ^Plugin,
    plugin_id, key: string,
) -> bool {
    if service == nil || plugin_id == "" || key == "" {return false}
    scoped_key := plugin_setting_storage_key(plugin_id, key)
    defer delete(scoped_key)
    if _, exists := service.settings[scoped_key]; exists {return false}
    legacy, exists := service.settings[key]
    if !exists {return false}
    service.settings[strings.clone(scoped_key)] = legacy
    delete_key(&service.settings, key)
    return true
}

plugin_setting_value_matches_definition :: proc(
    value: Studio_Setting,
    definition: Plugin_Setting_Definition,
) -> bool {
    expected_kind := Studio_Setting_Kind{}
    switch definition.kind {
    case "boolean": expected_kind = .Boolean
    case "number": expected_kind = .Number
    case "string", "select": expected_kind = .String
    case: return false
    }
    if value.kind != expected_kind {return false}
    if definition.kind == "number" {
        number := value.number
        if math.is_nan(number) || math.is_inf(number) {return false}
        if (definition.has_minimum && number < definition.minimum) ||
           (definition.has_maximum && number > definition.maximum) {
            return false
        }
        if definition.has_step {
            base := f64(0)
            if definition.has_minimum {base = definition.minimum}
            units := (number - base) / definition.step
            nearest := f64(i64(units + 0.5))
            difference := units - nearest
            if difference < 0 {difference = -difference}
            if difference > 0.000001 {return false}
        }
    }
    if definition.kind == "select" {
        found := false
        for option in definition.options {
            if option == value.string_val {found = true; break}
        }
        if !found {return false}
    }
    return true
}

plugin_setting_register :: proc(
    service: ^Plugin,
    L: ^vm.State,
    plugin_id, plugin_name, key: string,
    definition_index: int,
) -> (bool, string) {
    if service == nil || plugin_id == "" || !plugin_setting_safe_key(key) {
        return false, strings.clone("RegisterSetting is only available to a loaded Luau plugin and requires a valid setting key")
    }
    definition, valid, error := plugin_setting_parse_definition(
        L,
        plugin_id,
        plugin_name,
        key,
        definition_index,
    )
    if !valid {return false, error}
    _ = plugin_setting_migrate_legacy(service, plugin_id, key)
    storage_key := plugin_setting_storage_key(plugin_id, key)
    if _, exists := service.setting_definitions[storage_key]; exists {
        previous := service.setting_definitions[storage_key]
        plugin_setting_definition_clear(&previous)
        service.setting_definitions[storage_key] = definition
    } else {
        service.setting_definitions[strings.clone(storage_key)] = definition
    }
    delete(storage_key)
    storage_key = plugin_setting_storage_key(plugin_id, key)
    if stored, exists := service.settings[storage_key]; exists &&
       !plugin_setting_value_matches_definition(stored, definition) {
        plugin_remove_setting(service, storage_key)
        plugin_save_settings(service)
    }
    delete(storage_key)
    return true, ""
}

plugin_setting_parse_value :: proc(
    L: ^vm.State,
    value_index: int,
    definition: Plugin_Setting_Definition,
    has_definition: bool,
) -> (Studio_Setting, bool, string) {
    kind := vm.TypeOf(L, value_index)
    value: Studio_Setting
    #partial switch kind {
    case .Boolean:
        value = Studio_Setting{kind = .Boolean, boolean = vm.ArgBoolean(L, value_index)}
    case .Number, .Integer:
        value = Studio_Setting{kind = .Number, number = vm.ArgNumber(L, value_index)}
    case .String:
        text := vm.ArgString(L, value_index)
        if len(text) > 4096 {
            return {}, false, "string values cannot exceed 4096 bytes"
        }
        value = Studio_Setting{kind = .String, string_val = strings.clone(text)}
    case:
        return {}, false, "setting values must be boolean, number, or string"
    }
    if value.kind == .Number && (math.is_nan(value.number) || math.is_inf(value.number)) {
        studio_setting_clear(value)
        return {}, false, "setting number must be finite"
    }
    if !has_definition {return value, true, ""}
    expected_kind := Studio_Setting_Kind{}
    switch definition.kind {
    case "boolean": expected_kind = .Boolean
    case "number": expected_kind = .Number
    case "string", "select": expected_kind = .String
    }
    if value.kind != expected_kind {
        studio_setting_clear(value)
        return {}, false, "setting value does not match its declared Type"
    }
    if definition.kind == "number" {
        number := value.number
        if math.is_nan(number) || math.is_inf(number) {
            studio_setting_clear(value)
            return {}, false, "setting number must be finite"
        }
        if (definition.has_minimum && number < definition.minimum) ||
           (definition.has_maximum && number > definition.maximum) {
            return {}, false, "setting value is outside its declared numeric range"
        }
        if definition.has_step {
            base := f64(0)
            if definition.has_minimum {base = definition.minimum}
            units := (number - base) / definition.step
            nearest := f64(i64(units + 0.5))
            difference := units - nearest
            if difference < 0 {difference = -difference}
            if difference > 0.000001 {
                return {}, false, "setting value does not match its declared Step"
            }
        }
    }
    if definition.kind == "select" {
        found := false
        for option in definition.options {
            if option == value.string_val {found = true; break}
        }
        if !found {
            studio_setting_clear(value)
            return {}, false, "setting value must be one of the declared Options"
        }
    }
    return value, true, ""
}

plugin_setting_store_value :: proc(
    service: ^Plugin,
    L: ^vm.State,
    plugin_id, key: string,
    value_index: int,
    require_definition: bool,
) -> (bool, string) {
    if service == nil || !plugin_setting_safe_key(key) {
        return false, strings.clone("invalid plugin setting key")
    }
    definition, has_definition := plugin_setting_definition_get(service, plugin_id, key)
    if require_definition && !has_definition {
        return false, strings.clone("plugin has not registered this setting")
    }
    if vm.IsNoneOrNil(L, value_index) {
        storage_key := plugin_setting_storage_key(plugin_id, key)
        plugin_remove_setting(service, storage_key)
        plugin_save_settings(service)
        plugin_fire_setting_changed(service, L, plugin_id, key, {}, true)
        return true, ""
    }
    value, valid, error := plugin_setting_parse_value(L, value_index, definition, has_definition)
    if !valid {return false, error}
    storage_key := plugin_setting_storage_key(plugin_id, key)
    if existing, exists := service.settings[storage_key]; exists {
        studio_setting_clear(existing)
        service.settings[storage_key] = value
        delete(storage_key)
    } else {
        service.settings[strings.clone(storage_key)] = value
        delete(storage_key)
    }
    plugin_save_settings(service)
    plugin_fire_setting_changed(service, L, plugin_id, key, value)
    return true, ""
}

plugin_get_registered_setting :: proc(
    service: ^Plugin,
    L: ^vm.State,
    plugin_id, key: string,
) -> bool {
    if service == nil {
        vm.PushNil(L)
        return false
    }
    definition, exists := plugin_setting_definition_get(service, plugin_id, key)
    if !exists {
        vm.PushNil(L)
        return false
    }
    storage_key := plugin_setting_storage_key(plugin_id, key)
    defer delete(storage_key)
    if setting, has_value := service.settings[storage_key]; has_value {
        studio_push_setting(L, setting)
    } else {
        studio_push_setting(L, definition.default_value)
    }
    return true
}

plugin_get_registered_settings :: proc(service: ^Plugin, L: ^vm.State) {
    if service == nil {
        vm.NewTable(L, 0, 0)
        return
    }
    vm.NewTable(L, len(service.setting_definitions), 0)
    output_index := 0
    for _, definition in service.setting_definitions {
        output_index += 1
        vm.NewTable(L, 0, 12)
        vm.PushString(L, definition.plugin_id)
        vm.SetField(L, -2, "PluginId")
        vm.PushString(L, definition.plugin_name)
        vm.SetField(L, -2, "PluginName")
        vm.PushString(L, definition.key)
        vm.SetField(L, -2, "Key")
        vm.PushString(L, definition.label)
        vm.SetField(L, -2, "Label")
        vm.PushString(L, definition.description)
        vm.SetField(L, -2, "Description")
        vm.PushString(L, definition.kind)
        vm.SetField(L, -2, "Type")
        studio_push_setting(L, definition.default_value)
        vm.SetField(L, -2, "Default")
        storage_key := plugin_setting_storage_key(definition.plugin_id, definition.key)
        if current, exists := service.settings[storage_key]; exists {
            studio_push_setting(L, current)
        } else {
            studio_push_setting(L, definition.default_value)
        }
        delete(storage_key)
        vm.SetField(L, -2, "Value")
        if definition.has_minimum {vm.PushNumber(L, definition.minimum)} else {vm.PushNil(L)}
        vm.SetField(L, -2, "Min")
        if definition.has_maximum {vm.PushNumber(L, definition.maximum)} else {vm.PushNil(L)}
        vm.SetField(L, -2, "Max")
        if definition.has_step {vm.PushNumber(L, definition.step)} else {vm.PushNil(L)}
        vm.SetField(L, -2, "Step")
        vm.PushBoolean(L, definition.has_minimum)
        vm.SetField(L, -2, "HasMin")
        vm.PushBoolean(L, definition.has_maximum)
        vm.SetField(L, -2, "HasMax")
        vm.PushBoolean(L, definition.has_step)
        vm.SetField(L, -2, "HasStep")
        vm.NewTable(L, len(definition.options), 0)
        for option, option_index in definition.options {
            vm.PushString(L, option)
            vm.RawSetIndex(L, -2, option_index + 1)
        }
        vm.SetField(L, -2, "Options")
        vm.RawSetIndex(L, -2, output_index)
    }
}

plugin_get_scoped_settings :: proc(service: ^Plugin, L: ^vm.State, plugin_id: string) {
    if service == nil {
        vm.NewTable(L, 0, 0)
        return
    }
    vm.NewTable(L, 0, len(service.settings) + len(service.setting_definitions))
    prefix := ""
    if plugin_id != "" {prefix = fmt.aprintf("%s::", plugin_id, allocator = context.allocator)}
    defer if prefix != "" {delete(prefix)}
    for storage_key, setting in service.settings {
        setting_key := storage_key
        if plugin_id != "" {
            if !strings.has_prefix(storage_key, prefix) {continue}
            setting_key = storage_key[len(prefix):]
        } else if strings.contains(storage_key, "::") {
            continue
        }
        studio_push_setting(L, setting)
        vm.SetField(L, -2, setting_key)
    }
    for _, definition in service.setting_definitions {
        if definition.plugin_id != plugin_id {continue}
        storage_key := plugin_setting_storage_key(plugin_id, definition.key)
        _, exists := service.settings[storage_key]
        delete(storage_key)
        if !exists {
            studio_push_setting(L, definition.default_value)
            vm.SetField(L, -2, definition.key)
        }
    }
}

package services

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

REPLICATION_TAG_DATATYPE :: u8(26)
REPLICATION_FILTER_LIMIT :: 1024

Replication_Datatype :: enum u8 {
	None,
	Axes,
	BrickColor,
	DateTime,
	Enum,
	Faces,
	NumberRange,
	NumberSequenceKeypoint,
	ColorSequenceKeypoint,
	PhysicalProperties,
	PathWaypoint,
	Region3,
	RaycastParams,
	Ray,
	TweenInfo,
	Vector2int16,
	Vector3int16,
}

replication_datatype_of :: proc(binding: ^vm.Userdata_Binding) -> Replication_Datatype {
	if binding == nil {return .None}
	if binding.tag == enums.ENUM_TAG {return .Enum}
	switch binding.name {
	case "Axes":
		return .Axes
	case "BrickColor":
		return .BrickColor
	case "DateTime":
		return .DateTime
	case "Faces":
		return .Faces
	case "NumberRange":
		return .NumberRange
	case "NumberSequenceKeypoint":
		return .NumberSequenceKeypoint
	case "ColorSequenceKeypoint":
		return .ColorSequenceKeypoint
	case "PhysicalProperties":
		return .PhysicalProperties
	case "PathWaypoint":
		return .PathWaypoint
	case "Region3":
		return .Region3
	case "RaycastParams":
		return .RaycastParams
	case "Ray":
		return .Ray
	case "TweenInfo":
		return .TweenInfo
	case "Vector2int16":
		return .Vector2int16
	case "Vector3int16":
		return .Vector3int16
	}
	return .None
}

replication_put_vector3 :: proc(bytes: ^[dynamic]u8, value: datatypes.Vector3) {
	replication_put_f64(bytes, value.x)
	replication_put_f64(bytes, value.y)
	replication_put_f64(bytes, value.z)
}

replication_read_vector3 :: proc(reader: ^Replication_Reader) -> datatypes.Vector3 {
	x := replication_read_f64(reader)
	y := replication_read_f64(reader)
	z := replication_read_f64(reader)
	return {x, y, z}
}

replication_put_flags :: proc(bytes: ^[dynamic]u8, flags: ..bool) {
	value: u8
	for flag, index in flags {if flag {value |= 1 << u8(index)}}
	append(bytes, value)
}

replication_put_filter :: proc(
	bytes: ^[dynamic]u8,
	references: []datatypes.Raycast_Instance_Reference,
	connection: ^Replication_Peer,
) -> bool {
	if len(references) > REPLICATION_FILTER_LIMIT {return false}
	replication_put_u32(bytes, u32(len(references)))
	for reference in references {
		object := cast(^classes.Object)reference.object
		id: u32
		if object != nil && !object.destroyed {id = object.network_id}
		if id != 0 && connection != nil && connection.known[id] == 0 {id = 0}
		replication_put_u32(bytes, id)
	}
	return true
}

replication_read_filter :: proc(
	L: ^vm.State,
	reader: ^Replication_Reader,
	service: ^ReplicatorService,
	references: ^[dynamic]datatypes.Raycast_Instance_Reference,
) {
	count := replication_read_u32(reader)
	if !reader.valid ||
	   count > REPLICATION_FILTER_LIMIT ||
	   int(count) * 4 > len(reader.data) - reader.offset {
		reader.valid = false
		return
	}
	for _ in 0 ..< count {
		object := replication_entity_object(service, replication_read_u32(reader))
		if object == nil || object.destroyed {continue}
		classes.Push_Object(L, object)
		append(
			references,
			datatypes.Raycast_Instance_Reference{object = object, lua_ref = vm.RetainValue(L)},
		)
		vm.Pop(L)
	}
}

replication_encode_datatype :: proc(
	L: ^vm.State,
	index: int,
	binding: ^vm.Userdata_Binding,
	bytes: ^[dynamic]u8,
	connection: ^Replication_Peer,
) -> bool {
	kind := replication_datatype_of(binding)
	value := vm.UserdataValue(L, index)
	if kind == .None || value == nil {return false}
	append(bytes, REPLICATION_TAG_DATATYPE, u8(kind))
	switch kind {
	case .None:
		return false
	case .Axes:
		v := cast(^datatypes.Axes)value
		replication_put_flags(bytes, v.X, v.Y, v.Z)
	case .BrickColor:
		replication_put_i32(bytes, (cast(^datatypes.BrickColor)value).number)
	case .DateTime:
		replication_put_f64(bytes, (cast(^datatypes.DateTime)value).UnixTimestampMillis)
	case .Enum:
		replication_put_string(bytes, (cast(^enums.Enum_Type)value).name)
	case .Faces:
		v := cast(^datatypes.Faces)value
		replication_put_flags(bytes, v.Top, v.Bottom, v.Left, v.Right, v.Front, v.Back)
	case .NumberRange:
		v := cast(^datatypes.NumberRange)value
		replication_put_f32(bytes, v.Min)
		replication_put_f32(bytes, v.Max)
	case .NumberSequenceKeypoint:
		v := cast(^datatypes.NumberSequenceKeypoint)value
		replication_put_f32(bytes, v.Time)
		replication_put_f32(bytes, v.Value)
		replication_put_f32(bytes, v.Envelope)
	case .ColorSequenceKeypoint:
		v := cast(^datatypes.ColorSequenceKeypoint)value
		replication_put_f32(bytes, v.Time)
		replication_put_f32(bytes, v.Value.R)
		replication_put_f32(bytes, v.Value.G)
		replication_put_f32(bytes, v.Value.B)
	case .PhysicalProperties:
		v := cast(^datatypes.PhysicalProperties)value
		replication_put_f32(bytes, v.Density)
		replication_put_f32(bytes, v.Friction)
		replication_put_f32(bytes, v.Elasticity)
		replication_put_f32(bytes, v.FrictionWeight)
		replication_put_f32(bytes, v.ElasticityWeight)
	case .PathWaypoint:
		v := cast(^datatypes.PathWaypoint)value
		replication_put_vector3(bytes, v.Position)
		replication_put_i32(bytes, i32(v.Action))
		replication_put_string(bytes, v.Label)
	case .Region3:
		v := cast(^datatypes.Region3)value
		replication_put_vector3(bytes, v.Min)
		replication_put_vector3(bytes, v.Max)
	case .Ray:
		v := cast(^datatypes.Ray)value
		replication_put_vector3(bytes, v.Origin)
		replication_put_vector3(bytes, v.Direction)
	case .RaycastParams:
		v := cast(^datatypes.RaycastParams)value
		replication_put_flags(
			bytes,
			v.IgnoreWater,
			v.RespectCanCollide,
			v.BruteForceAllSlow,
			v.LegacyFilterSet,
			v.ExcludeFilterSet,
			v.IncludeFilterSet,
		)
		replication_put_i32(bytes, i32(v.FilterType))
		replication_put_string(bytes, v.CollisionGroup)
		return(
			replication_put_filter(bytes, v.FilterDescendantsInstances[:], connection) &&
			replication_put_filter(bytes, v.ExcludeInstances[:], connection) &&
			replication_put_filter(bytes, v.IncludeInstances[:], connection) \
		)
	case .TweenInfo:
		v := cast(^datatypes.TweenInfo)value
		replication_put_f32(bytes, v.Time)
		replication_put_i32(bytes, i32(v.EasingStyle))
		replication_put_i32(bytes, i32(v.EasingDirection))
		replication_put_i32(bytes, v.RepeatCount)
		replication_put_flags(bytes, v.Reverses)
		replication_put_f32(bytes, v.DelayTime)
	case .Vector2int16:
		v := cast(^datatypes.Vector2int16)value
		replication_put_u16(bytes, transmute(u16)v.X)
		replication_put_u16(bytes, transmute(u16)v.Y)
	case .Vector3int16:
		v := cast(^datatypes.Vector3int16)value
		replication_put_u16(bytes, transmute(u16)v.X)
		replication_put_u16(bytes, transmute(u16)v.Y)
		replication_put_u16(bytes, transmute(u16)v.Z)
	}
	return true
}

replication_enum_known :: proc(registry: ^datatypes.Registry, name: string, value: i32) -> bool {
	return enums.Enum_Item_By_Value(registry.enums, name, i64(value)) != nil
}

replication_finite :: proc(values: ..f32) -> bool {
	for value in values {if math.is_nan(value) || math.is_inf(value) {return false}}
	return true
}

replication_decode_datatype :: proc(
	L: ^vm.State,
	reader: ^Replication_Reader,
	registry: ^datatypes.Registry,
	service: ^ReplicatorService,
) {
	top := vm.StackTop(L)
	defer if !reader.valid {
		vm.SetStackTop(L, top)
		vm.PushNil(L)
	}
	kind := replication_read_u8(reader)
	if registry == nil || registry.enums == nil || kind > u8(max(Replication_Datatype)) {
		reader.valid = false
	}
	if !reader.valid {return}
	switch Replication_Datatype(kind) {
	case .None:
		reader.valid = false
	case .Axes:
		flags := replication_read_u8(reader)
		datatypes.Push_Axes(L, registry, {X = flags & 1 != 0, Y = flags & 2 != 0, Z = flags & 4 != 0})
	case .BrickColor:
		datatypes.Push_BrickColor(
			L,
			registry,
			datatypes.BrickColor_From_Number(replication_read_i32(reader)),
		)
	case .DateTime:
		millis := replication_read_f64(reader)
		if math.is_nan(millis) || math.is_inf(millis) {reader.valid = false; return}
		datatypes.Push_DateTime(L, registry, {UnixTimestampMillis = millis})
	case .Enum:
		if !enums.Push_Type_By_Name(L, registry.enums, replication_read_string(reader)) {
			reader.valid = false
		}
	case .Faces:
		flags := replication_read_u8(reader)
		datatypes.Push_Faces(
			L,
			registry,
			{
				Top = flags & 1 != 0,
				Bottom = flags & 2 != 0,
				Left = flags & 4 != 0,
				Right = flags & 8 != 0,
				Front = flags & 16 != 0,
				Back = flags & 32 != 0,
			},
		)
	case .NumberRange:
		low := replication_read_f32(reader)
		high := replication_read_f32(reader)
		value, ok := datatypes.NumberRange_New2(low, high)
		if !ok {reader.valid = false; return}
		datatypes.Push_NumberRange(L, registry, value)
	case .NumberSequenceKeypoint:
		time := replication_read_f32(reader)
		value := replication_read_f32(reader)
		envelope := replication_read_f32(reader)
		if !replication_finite(time, value, envelope) {reader.valid = false; return}
		datatypes.Push_NumberSequenceKeypoint(
			L,
			registry,
			{Time = time, Value = value, Envelope = envelope},
		)
	case .ColorSequenceKeypoint:
		time := replication_read_f32(reader)
		r := replication_read_f32(reader)
		g := replication_read_f32(reader)
		b := replication_read_f32(reader)
		if !replication_finite(time, r, g, b) {reader.valid = false; return}
		datatypes.Push_ColorSequenceKeypoint(L, registry, {Time = time, Value = {R = r, G = g, B = b}})
	case .PhysicalProperties:
		density := replication_read_f32(reader)
		friction := replication_read_f32(reader)
		elasticity := replication_read_f32(reader)
		friction_weight := replication_read_f32(reader)
		elasticity_weight := replication_read_f32(reader)
		value := datatypes.PhysicalProperties_New(
			density,
			friction,
			elasticity,
			friction_weight,
			elasticity_weight,
		)
		if !datatypes.PhysicalProperties_IsValid(value) {reader.valid = false; return}
		datatypes.Push_PhysicalProperties(L, registry, value)
	case .PathWaypoint:
		position := replication_read_vector3(reader)
		action := replication_read_i32(reader)
		label := replication_read_string(reader)
		if !reader.valid || !replication_enum_known(registry, "PathWaypointAction", action) {
			reader.valid = false
			return
		}
		datatypes.Push_PathWaypoint(
			L,
			registry,
			{Position = position, Action = enums.PathWaypointAction(action), Label = label},
		)
	case .Region3:
		low := replication_read_vector3(reader)
		high := replication_read_vector3(reader)
		datatypes.Push_Region3(L, registry, {Min = low, Max = high})
	case .Ray:
		origin := replication_read_vector3(reader)
		direction := replication_read_vector3(reader)
		datatypes.Push_Ray(L, registry, {Origin = origin, Direction = direction})
	case .RaycastParams:
		flags := replication_read_u8(reader)
		filter := replication_read_i32(reader)
		group := replication_read_string(reader)
		if !reader.valid || !replication_enum_known(registry, "RaycastFilterType", filter) {
			reader.valid = false
			return
		}
		params := datatypes.RaycastParams {
			IgnoreWater       = flags & 1 != 0,
			RespectCanCollide = flags & 2 != 0,
			BruteForceAllSlow = flags & 4 != 0,
			LegacyFilterSet   = flags & 8 != 0,
			ExcludeFilterSet  = flags & 16 != 0,
			IncludeFilterSet  = flags & 32 != 0,
			FilterType        = enums.RaycastFilterType(filter),
			CollisionGroup    = group,
		}
		defer {
			delete(params.FilterDescendantsInstances)
			delete(params.ExcludeInstances)
			delete(params.IncludeInstances)
		}
		replication_read_filter(L, reader, service, &params.FilterDescendantsInstances)
		replication_read_filter(L, reader, service, &params.ExcludeInstances)
		replication_read_filter(L, reader, service, &params.IncludeInstances)
		datatypes.Push_RaycastParams(L, registry, params)
	case .TweenInfo:
		time := replication_read_f32(reader)
		style := replication_read_i32(reader)
		direction := replication_read_i32(reader)
		repeats := replication_read_i32(reader)
		reverses := replication_read_u8(reader) & 1 != 0
		delay := replication_read_f32(reader)
		if !reader.valid ||
		   !replication_finite(time, delay) ||
		   !replication_enum_known(registry, "EasingStyle", style) ||
		   !replication_enum_known(registry, "EasingDirection", direction) {
			reader.valid = false
			return
		}
		datatypes.Push_TweenInfo(
			L,
			registry,
			{
				Time = time,
				EasingStyle = enums.EasingStyle(style),
				EasingDirection = enums.EasingDirection(direction),
				RepeatCount = repeats,
				Reverses = reverses,
				DelayTime = delay,
			},
		)
	case .Vector2int16:
		x := transmute(i16)replication_read_u16(reader)
		y := transmute(i16)replication_read_u16(reader)
		datatypes.Push_Vector2int16(L, registry, {X = x, Y = y})
	case .Vector3int16:
		x := transmute(i16)replication_read_u16(reader)
		y := transmute(i16)replication_read_u16(reader)
		z := transmute(i16)replication_read_u16(reader)
		datatypes.Push_Vector3int16(L, registry, {X = x, Y = y, Z = z})
	}
}

remote_encode_problem :: proc(L: ^vm.State, first, last: int) -> string {
	if last - first + 1 > REMOTE_MAX_ARGS {
		return fmt.tprintf("there are more than %d arguments", REMOTE_MAX_ARGS)
	}
	for index in first ..= last {
		if problem := remote_value_problem(L, index, 0); problem != "" {
			return fmt.tprintf("argument %d %s", index - first + 1, problem)
		}
	}
	return "the arguments are larger than 1 MiB"
}

remote_value_problem :: proc(L: ^vm.State, index, depth: int) -> string {
	if depth > 8 {return "has tables nested more than 8 levels deep"}
	#partial switch vm.TypeOf(L, index) {
	case .Nil, .None, .Boolean, .Number, .Integer, .String, .Buffer, .Vector:
		return ""
	case .Table:
		if !vm.CheckStack(L, 8) {return "is nested too deeply"}
		table_index := index < 0 ? vm.StackTop(L) + index + 1 : index
		top := vm.StackTop(L)
		defer vm.SetStackTop(L, top)
		count := 0
		vm.PushNil(L)
		for vm.Next(L, table_index) {
			count += 1
			if count > 256 {return "has a table with more than 256 entries"}
			#partial switch vm.TypeOf(L, -2) {
			case .String:
			case .Number, .Integer:
				key := vm.ArgNumber(L, -2)
				if !(key >= 1 && key <= 65535) || f64(i64(key)) != key {
					return "has a table with a number key that is not a whole number from 1 to 65535"
				}
			case:
				return fmt.tprintf("has a table with a %s key", vm.TypeName(L, -2))
			}
			if problem := remote_value_problem(L, vm.StackTop(L), depth + 1); problem != "" {
				return problem
			}
			vm.Pop(L)
		}
		return ""
	case .Userdata:
		binding := vm.UserdataBindingOf(L, index)
		if binding == nil {return "is a userdata value, which cannot be sent"}
		if binding.name == "Instance" {
			object := cast(^classes.Object)vm.UserdataValue(L, index)
			if object == nil || object.destroyed {return "is a destroyed Instance"}
			if object.network_id == 0 && object.class != &Player_Class {
				return fmt.tprintf(
					"is the Instance %s, which is not replicated to the other side",
					classes.Get_Full_Name(object),
				)
			}
			return ""
		}
		if replication_datatype_of(binding) != .None || binding.tag == enums.ENUM_ITEM_TAG {return ""}
		switch binding.name {
		case "Color3",
		     "CFrame",
		     "UDim",
		     "UDim2",
		     "Vector2",
		     "Rect",
		     "ColorSequence",
		     "NumberSequence",
		     "Spline",
		     "Font",
		     "InstanceHandle":
			return ""
		}
		return fmt.tprintf("is a %s, which cannot be sent", strings.clone(binding.name, context.temp_allocator))
	}
	return fmt.tprintf("is a %s, which cannot be sent", vm.TypeName(L, index))
}

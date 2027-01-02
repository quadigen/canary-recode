package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import "core:math"
import "core:slice"
import "core:strings"

// Plays KeyframeSequences on models built from separate parts. Each pose sets the Transform of the
// Motor6D whose Part1 has the pose's name. Fades, weights and priorities follow the skinned mesh
// animator in kine_animation_track_impl.inc, and this one also runs where nothing is rendered.

JOINT_WEIGHT_EPSILON :: f32(0.000001)
ANIMATION_MARKER_START :: f32(0.00001)

Joint_Key :: struct {
	time:      f32,
	cframe:    datatypes.CFrame,
	style:     enums.PoseEasingStyle,
	direction: enums.PoseEasingDirection,
}

Joint_Channel :: struct {
	name:   string,
	keys:   [dynamic]Joint_Key,
	joints: [dynamic]int,
}

Joint_Event :: struct {
	time:      f32,
	name:      string,
	parameter: string,
	marker:    bool,
}

Joint_Playback :: struct {
	channels:       [dynamic]Joint_Channel,
	events:         [dynamic]Joint_Event,
	emitted:        [dynamic]int,
	duration:       f32,
	priority:       i32,
	looped:         bool,
	playing:        bool,
	stopping:       bool,
	position:       f32,
	speed:          f32,
	weight:         f32,
	weight_target:  f32,
	fade_from:      f32,
	fade_duration:  f32,
	fade_elapsed:   f32,
	stopped_events: int,
	ended_events:   int,
	loop_events:    int,
}

Animated_Joint :: struct {
	motor:  ^Motor6D,
	driven: bool,
}

Joint_Pose :: struct {
	position: datatypes.Vector3,
	rotation: [4]f64,
	first:    [4]f64,
	weight:   f64,
}

Joint_Rig :: struct {
	root:      ^Object,
	joints:    [dynamic]Animated_Joint,
	structure: u64,
	revision:  u64,
	built:     bool,
	manual:    bool,
}

joint_playback_destroy :: proc(p: ^Joint_Playback) {
	if p == nil {return}
	for channel in p.channels {
		delete(channel.name)
		delete(channel.keys)
		delete(channel.joints)
	}
	for event in p.events {
		delete(event.name)
		delete(event.parameter)
	}
	delete(p.channels)
	delete(p.events)
	delete(p.emitted)
	free(p)
}

// The model an animator belongs to, or the outermost part when there is no model.
Animation_Joint_Root :: proc(a: ^Animator) -> ^Object {
	if a == nil || a.object.destroyed {return nil}
	registry := a.object.signal_registry
	node := a.object.parent
	if Animation_Is_Live(registry, "MeshPart", a.mesh_part) {
		node = a.mesh_part
	} else if node != nil && Is_A_Class(node, &AnimationController_Class) {
		controller := cast(^AnimationController)node
		if Animation_Is_Live(registry, "MeshPart", controller.mesh_part) {
			node = controller.mesh_part
		}
	}
	part: ^Object
	for ; node != nil; node = node.parent {
		if node.destroyed || Is_A(node, "Workspace") {break}
		if Is_A_Class(node, &Model_Class) {return node}
		if Is_A_Class(node, &Part_Class) {part = node}
	}
	return part
}

joint_rig_collect :: proc(rig: ^Joint_Rig, root: ^Object) {
	for child in root.children {
		if child == nil || child.destroyed {continue}
		if child.class == &Motor6D_Class {
			motor := cast(^Motor6D)child
			if motor.enabled &&
			   motor.part0 != nil &&
			   motor.part1 != nil &&
			   motor.part0 != motor.part1 &&
			   !motor.part0.destroyed &&
			   !motor.part1.destroyed {
				append(&rig.joints, Animated_Joint{motor = motor})
			}
		}
		joint_rig_collect(rig, child)
	}
}

// Puts a motor that left the rig back at rest, unless it is gone.
joint_let_go :: proc(a: ^Animator, motor: ^Motor6D) {
	if Animation_Is_Live(a.object.signal_registry, "Motor6D", motor) {
		motor.transform = datatypes.CFrame_Identity
		Render_3D_Mark_Dirty()
	}
}

// Finds the model's motors again after its tree or a joint has changed.
Animation_Joints_Refresh :: proc(a: ^Animator) -> bool {
	rig := &a.rig
	root := Animation_Joint_Root(a)
	structure := Hierarchy_Structure_Epoch()
	if rig.built &&
	   rig.root == root &&
	   rig.structure == structure &&
	   rig.revision == Joint_Revision {return len(rig.joints) > 0}

	previous := make([]Animated_Joint, len(rig.joints), context.temp_allocator)
	copy(previous, rig.joints[:])
	clear(&rig.joints)
	rig.root = root
	rig.structure = structure
	rig.revision = Joint_Revision
	rig.built = true
	if root != nil {joint_rig_collect(rig, root)}
	for old in previous {
		if !old.driven {continue}
		kept := false
		for &joint in rig.joints {
			if old.motor == joint.motor {
				joint.driven = true
				kept = true
				break
			}
		}
		if !kept {joint_let_go(a, old.motor)}
	}
	for track in a.tracks {
		if track == nil || track.joints == nil {continue}
		for &channel in track.joints.channels {
			clear(&channel.joints)
			for joint, index in rig.joints {
				if joint.motor.part1.name == channel.name {append(&channel.joints, index)}
			}
		}
	}
	return len(rig.joints) > 0
}

joint_playback_add_pose :: proc(p: ^Joint_Playback, time: f32, object: ^Object) {
	if object == nil || object.destroyed || !Is_A_Class(object, &Pose_Class) {return}
	pose := cast(^Pose)object
	if joint_valid_cframe(pose.cframe) {
		channel: ^Joint_Channel
		for &item in p.channels {
			if item.name == object.name {channel = &item; break}
		}
		if channel == nil {
			append(&p.channels, Joint_Channel{name = strings.clone(object.name)})
			channel = &p.channels[len(p.channels) - 1]
		}
		weight := f64(clamp(pose.weight, 0, 1))
		frame := pose.cframe
		if weight < 1 {
			frame = datatypes.CFrame_Lerp(datatypes.CFrame_Identity, frame, weight)
		}
		append(
			&channel.keys,
			Joint_Key{time, frame, pose.easing_style, pose.easing_direction},
		)
	}
	for child in object.children {joint_playback_add_pose(p, time, child)}
}

Joint_Playback_Compile :: proc(sequence: ^Object) -> ^Joint_Playback {
	p := new(Joint_Playback)
	p.duration = 0.001
	p.speed = 1
	count := 0
	for child in sequence.children {
		if child == nil || child.destroyed || !Is_A_Class(child, &Keyframe_Class) {continue}
		count += 1
		key := cast(^Keyframe)child
		p.duration = max(p.duration, key.time)
		append(&p.events, Joint_Event{time = key.time, name = strings.clone(child.name)})
		for item in child.children {
			if item == nil || item.destroyed {continue}
			if Is_A_Class(item, &KeyframeMarker_Class) {
				append(
					&p.events,
					Joint_Event {
						max(key.time, ANIMATION_MARKER_START),
						strings.clone(item.name),
						strings.clone((cast(^KeyframeMarker)item).value),
						true,
					},
				)
			} else {
				joint_playback_add_pose(p, key.time, item)
			}
		}
	}
	if count == 0 {
		joint_playback_destroy(p)
		return nil
	}
	for channel in p.channels {
		slice.stable_sort_by(channel.keys[:], proc(a, b: Joint_Key) -> bool {
			return a.time < b.time
		})
	}
	slice.stable_sort_by(p.events[:], proc(a, b: Joint_Event) -> bool {return a.time < b.time})
	return p
}

// Whether the sequence moves any joint of the animator's model.
Animation_Joints_Match :: proc(a: ^Animator, sequence: ^Object) -> bool {
	if !Animation_Joints_Refresh(a) {return false}
	matches :: proc(rig: ^Joint_Rig, object: ^Object) -> bool {
		if object == nil || object.destroyed {return false}
		if Is_A_Class(object, &Pose_Class) {
			for joint in rig.joints {
				if joint.motor.part1.name == object.name {return true}
			}
		}
		for child in object.children {
			if matches(rig, child) {return true}
		}
		return false
	}
	return matches(&a.rig, sequence)
}

Animation_Pose_Ease :: proc(
	alpha: f64,
	style: enums.PoseEasingStyle,
	direction: enums.PoseEasingDirection,
) -> f64 {
	curve: enums.EasingStyle
	switch style {
	case .Linear:
		return alpha
	case .Constant:
		return alpha < 1 ? 0 : 1
	case .Elastic:
		curve = .Elastic
	case .Cubic, .CubicV2:
		curve = .Cubic
	case .Bounce:
		curve = .Bounce
	}
	return datatypes.Ease_Value(alpha, i64(curve), i64(direction))
}

joint_key_between :: proc(from, to: Joint_Key, time: f32) -> datatypes.CFrame {
	span := f64(to.time) - f64(from.time)
	if span <= 0 {return to.cframe}
	alpha := (f64(time) - f64(from.time)) / span
	return datatypes.CFrame_Lerp(
		from.cframe,
		to.cframe,
		Animation_Pose_Ease(alpha, from.style, from.direction),
	)
}

joint_channel_sample :: proc(channel: Joint_Channel, time: f32) -> datatypes.CFrame {
	keys := channel.keys[:]
	low, high := 0, len(keys)
	for low < high {
		middle := (low + high) / 2
		if keys[middle].time <= time {low = middle + 1} else {high = middle}
	}
	if low == 0 {return keys[0].cframe}
	if low == len(keys) {return keys[low - 1].cframe}
	return joint_key_between(keys[low - 1], keys[low], time)
}

Joint_Playback_Fade :: proc(p: ^Joint_Playback, weight, seconds: f32) {
	p.fade_from = p.weight
	p.weight_target = max(weight, 0)
	p.fade_duration = max(seconds, 0)
	p.fade_elapsed = 0
	if p.fade_duration <= 0 {p.weight = p.weight_target}
}

joint_finite :: proc(values: ..f32) -> bool {
	for value in values {
		if math.is_nan(value) || math.is_inf(value) {return false}
	}
	return true
}

Joint_Playback_Play :: proc(p: ^Joint_Playback, fade, weight, speed: f32) -> bool {
	if !joint_finite(fade, weight, speed) || fade < 0 || weight < 0 {return false}
	p.playing = true
	p.stopping = false
	p.position = speed < 0 ? p.duration : 0
	clear(&p.emitted)
	p.speed = speed
	p.weight = 0
	Joint_Playback_Fade(p, weight, fade)
	return true
}

Joint_Playback_Stop :: proc(p: ^Joint_Playback, fade: f32) {
	if !p.playing || !joint_finite(fade) || fade < 0 {return}
	p.playing = false
	p.stopping = true
	p.stopped_events += 1
	Joint_Playback_Fade(p, 0, fade)
	if fade <= 0 {
		p.stopping = false
		p.ended_events += 1
	}
}

joint_playback_emit :: proc(p: ^Joint_Playback, from, to: f32, forward: bool) {
	for event, index in p.events {
		if (forward && event.time > from && event.time <= to) ||
		   (!forward && event.time >= to && event.time < from) {
			if len(p.emitted) >= 1024 {ordered_remove(&p.emitted, 0)}
			append(&p.emitted, index)
		}
	}
}

joint_playback_advance :: proc(p: ^Joint_Playback, delta_time: f32) {
	if p.playing && p.speed != 0 && delta_time > 0 {
		duration := f64(p.duration)
		next := f64(p.position) + f64(delta_time) * f64(p.speed)
		forward := p.speed > 0
		outside := next >= duration || next < 0
		if !outside {
			joint_playback_emit(p, p.position, f32(next), forward)
			p.position = f32(next)
		} else if p.looped {
			cycles := math.floor(next / duration)
			position := f32(next - cycles * duration)
			laps := int(min(abs(cycles), 1 << 20))
			p.loop_events += laps
			start, end := f32(-0.00001), p.duration
			if !forward {start, end = p.duration, 0}
			joint_playback_emit(p, p.position, end, forward)
			for _ in 1 ..< min(laps, 33) {joint_playback_emit(p, start, end, forward)}
			joint_playback_emit(p, start, position, forward)
			p.position = position
		} else {
			end := forward ? p.duration : 0
			joint_playback_emit(p, p.position, end, forward)
			p.position = end
			p.playing = false
			p.stopping = true
			p.stopped_events += 1
			Joint_Playback_Fade(p, 0, 0.1)
		}
	}
	if p.fade_duration > 0 && p.fade_elapsed < p.fade_duration {
		p.fade_elapsed = min(p.fade_duration, p.fade_elapsed + delta_time)
		p.weight = math.lerp(p.fade_from, p.weight_target, p.fade_elapsed / p.fade_duration)
	}
	if p.stopping && p.weight <= JOINT_WEIGHT_EPSILON && p.weight_target <= 0 {
		p.weight = 0
		p.stopping = false
		p.ended_events += 1
	}
}

joint_pose_add :: proc(pose: ^Joint_Pose, frame: datatypes.CFrame, weight: f64) {
	q := datatypes.cframe_quat_from_cframe(frame)
	rotation := [4]f64{q.x, q.y, q.z, q.w}
	if pose.weight == 0 {pose.first = rotation}
	dot :=
		rotation.x * pose.first.x +
		rotation.y * pose.first.y +
		rotation.z * pose.first.z +
		rotation.w * pose.first.w
	if dot < 0 {rotation = -rotation}
	pose.rotation += rotation * weight
	pose.position.x += frame.x * weight
	pose.position.y += frame.y * weight
	pose.position.z += frame.z * weight
	pose.weight += weight
}

// Puts the blended pose of every active track on the motors.
Animation_Joints_Apply :: proc(a: ^Animator) {
	rig := &a.rig
	if !Animation_Joints_Refresh(a) {return}
	count := len(rig.joints)
	frames := make([]datatypes.CFrame, count, context.temp_allocator)
	active := make([]bool, count, context.temp_allocator)
	poses := make([]Joint_Pose, count, context.temp_allocator)
	for &frame in frames {frame = datatypes.CFrame_Identity}
	for priority in i32(0) ..= 6 {
		slice.zero(poses)
		used := false
		for track in a.tracks {
			if track == nil || track.object.destroyed || track.joints == nil {continue}
			p := track.joints
			if !(p.playing || p.stopping) || p.priority != priority {continue}
			for channel in p.channels {
				if len(channel.joints) == 0 {continue}
				for index in channel.joints {active[index] = true}
				if p.weight <= JOINT_WEIGHT_EPSILON {continue}
				used = true
				frame := joint_channel_sample(channel, p.position)
				for index in channel.joints {joint_pose_add(&poses[index], frame, f64(p.weight))}
			}
		}
		if !used {continue}
		for pose, index in poses {
			if pose.weight <= 0 {continue}
			average := datatypes.CFrame_New_Quaternion(
				pose.position.x / pose.weight,
				pose.position.y / pose.weight,
				pose.position.z / pose.weight,
				pose.rotation.x,
				pose.rotation.y,
				pose.rotation.z,
				pose.rotation.w,
			)
			frames[index] = datatypes.CFrame_Lerp(frames[index], average, min(pose.weight, 1))
		}
	}
	for &joint, index in rig.joints {
		// A motor that no track moves belongs to the game's scripts.
		if !active[index] && !joint.driven {continue}
		joint.driven = active[index]
		if joint.motor.transform != frames[index] {
			joint.motor.transform = frames[index]
			Render_3D_Mark_Dirty()
		}
	}
}

Animation_Joints_Step :: proc(a: ^Animator, delta_time: f32) {
	any := false
	for track in a.tracks {
		if track == nil || track.object.destroyed || track.joints == nil {continue}
		any = true
		joint_playback_advance(track.joints, delta_time)
	}
	if any || len(a.rig.joints) > 0 {Animation_Joints_Apply(a)}
}

Animation_Joints_Release :: proc(a: ^Animator) {
	rig := &a.rig
	for joint in rig.joints {
		if joint.driven {joint_let_go(a, joint.motor)}
	}
	delete(rig.joints)
	rig^ = {}
}

// Whether the clip belongs to the skeleton of the animator's skinned mesh.
Animation_Sequence_Moves_Bones :: proc(a: ^Animator, sequence: ^Object) -> bool {
	mesh := Animation_Resolve_Mesh(a)
	if mesh == nil || mesh.native_mesh == nil {return false}
	moves :: proc(mesh: ^kineffi.KineFilamentMesh, object: ^Object) -> bool {
		if object == nil || object.destroyed {return false}
		if Is_A_Class(object, &Pose_Class) &&
		   Animation_MeshPart_Find_Bone(mesh, object.name) >= 0 {return true}
		for child in object.children {
			if moves(mesh, child) {return true}
		}
		return false
	}
	return moves(mesh.native_mesh, sequence)
}

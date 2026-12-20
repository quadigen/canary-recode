package classes

Render_Static_State :: struct {
	epoch:   u64,
	invalid: bool,
	dirty:   [dynamic]^Part,
}

Render_Static_Part_Changed :: proc(part: ^Part) {
	if part == nil {return}
	registry := part.signal_registry
	if registry == nil {return}
	state := &registry.render_static
	if state.epoch == 0 || part.render_epoch != state.epoch || part.render_queued == state.epoch {
		return
	}
	part.render_queued = state.epoch
	append(&state.dirty, part)
}

Render_Static_Invalidate :: proc(registry: ^Registry) {
	if registry != nil {registry.render_static.invalid = true}
}

render_static_is_renderable :: proc(object: ^Object) -> bool {
	return(
		Is_A_Class(object, &Part_Class) ||
		Is_A_Class(object, &Cloth_Class) ||
		Is_A_Class(object, &SoftBody_Class) ||
		Is_A_Class(object, &Beam_Class) ||
		Is_A_Class(object, &Trail_Class) ||
		Is_A_Class(object, &RopeConstraint_Class) \
	)
}


Render_Static_Object_Changed :: proc(object: ^Object) {
	if object == nil {return}
	if Is_A_Class(object, &Part_Class) {
		Render_Static_Part_Changed(cast(^Part)object)
	} else if object.parent != nil && Is_A_Class(object.parent, &Part_Class) {

		Render_Static_Part_Changed(cast(^Part)object.parent)
	}
}


Render_Static_Structure_Changed :: proc(object: ^Object, previous, next: ^Object) {
	if object == nil {return}
	if len(object.children) > 0 ||
	   render_static_is_renderable(object) ||
	   (previous != nil && Is_A_Class(previous, &Part_Class)) ||
	   (next != nil && Is_A_Class(next, &Part_Class)) {
		Render_Static_Invalidate(object.signal_registry)
		if previous != nil {Render_Static_Invalidate(previous.signal_registry)}
		if next != nil {Render_Static_Invalidate(next.signal_registry)}
	}
}

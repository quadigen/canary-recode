package classes

Beam_Forget_Attachment :: proc(attachment: ^Object) {
	if attachment == nil || attachment.signal_registry == nil {return}
	descriptor := Find_Class(attachment.signal_registry, "Beam")
	if descriptor == nil {return}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		beam := cast(^Beam)object
		changed := false
		if beam.attachment0 == attachment {
			beam.attachment0 = nil
			changed = true
		}
		if beam.attachment1 == attachment {
			beam.attachment1 = nil
			changed = true
		}
		if changed {Beam_Release_Mesh(beam)}
	}
}

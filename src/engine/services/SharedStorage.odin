package services

// wire:service

import classes "../classes"

SharedStorage_Class := classes.Class_Info {
	name   = "SharedStorage",
	parent = &Service_Class,
}

SharedStorage :: struct {
	using service: Service,
}

shared_storage_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(SharedStorage)
	service.service = Service_Init(&SharedStorage_Class, "SharedStorage", data_model)
	return &service.object
}

shared_storage_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	classes.Object_Destroy(object)
	free(cast(^SharedStorage)object)
}

Register_SharedStorage_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&SharedStorage_Class,
		shared_storage_construct,
		shared_storage_destroy,
		creatable = false,
	)
}

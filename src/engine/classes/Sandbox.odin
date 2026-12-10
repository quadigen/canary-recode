package classes

import vm "../vm"
import "core:strings"

Sandbox_Policy :: struct {
	id:               u16,
	root:             ^Object,
	services:         map[string]bool,
	create_instances: bool,
	define_classes:   bool,
}

sandbox_policies: map[u16]^Sandbox_Policy

Sandbox_Register_Policy :: proc(policy: ^Sandbox_Policy) {
	sandbox_policies[policy.id] = policy
}

Sandbox_Forget_Policy :: proc(id: u16) {
	policy, found := sandbox_policies[id]
	if !found {return}
	delete_key(&sandbox_policies, id)
	for name in policy.services {delete(name)}
	delete(policy.services)
	free(policy)
}

Sandbox_Forget_Object :: proc(object: ^Object) {
	if len(sandbox_policies) == 0 {return}
	for _, policy in sandbox_policies {
		if policy.root == object {policy.root = nil}
	}
}

Sandbox_Policy_Of :: proc(L: ^vm.State) -> (^Sandbox_Policy, bool) {
	id, sandboxed := vm.ThreadSandboxId(L)
	if !sandboxed {return nil, false}
	if vm.sandbox_revoked[id] {return nil, true}
	return sandbox_policies[id], true
}

Sandbox_Class_Forbidden :: proc(info: ^Class_Info) -> bool {
	for current := info; current != nil; current = current.parent {
		switch current.name {
		case "BaseScript", "Service", "WebStreamClient", "DockWidgetPluginGui":
			return true
		}
		if strings.has_prefix(current.name, "Plugin") {return true}
	}
	return false
}

sandbox_object_allowed :: proc(policy: ^Sandbox_Policy, object: ^Object) -> bool {
	if policy == nil {return false}
	for current := object; current != nil; current = current.parent {
		if Script_Is_Script(current) {return false}
		if current == policy.root {return true}
		if current.parent == nil {return !Is_A(current, "DataModel")}
		if Is_A(current.parent, "DataModel") {return policy.services[current.class.name]}
	}
	return true
}

Sandbox_Object_Accessible :: proc(L: ^vm.State, object: ^Object) -> bool {
	policy, sandboxed := Sandbox_Policy_Of(L)
	if !sandboxed {return true}
	return sandbox_object_allowed(policy, object)
}

Sandbox_Check_Create :: proc(L: ^vm.State, descriptor: ^Class_Descriptor) -> string {
	policy, sandboxed := Sandbox_Policy_Of(L)
	if !sandboxed {return ""}
	if policy == nil {return "this mod has been unloaded"}
	if !policy.create_instances {return "this mod isn't allowed to create instances"}
	if descriptor != nil && Sandbox_Class_Forbidden(descriptor.info) {
		return "mods can't create this class"
	}
	return ""
}

Sandbox_Check_Define :: proc(L: ^vm.State) -> string {
	policy, sandboxed := Sandbox_Policy_Of(L)
	if !sandboxed {return ""}
	if policy == nil {return "this mod has been unloaded"}
	if !policy.define_classes {return "this mod isn't allowed to define classes"}
	return ""
}

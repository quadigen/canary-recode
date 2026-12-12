#+build !js
package services

import serializer "../serializer"
import vm "../vm"

scene_snapshot_current :: proc(registry: ^Registry, L: ^vm.State) -> ([]u8, serializer.Error) {
	exporter := cast(^ExportService)DataModel_Get_Service(registry.data_model, "ExportService")
	if exporter == nil {
		return nil, serializer.Error_Make(.Invalid_Argument, -1, "ExportService is unavailable")
	}
	return export_datamodel_stream(exporter, L, "", "", nil, "")
}

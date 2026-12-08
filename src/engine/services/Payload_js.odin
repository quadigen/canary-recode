#+build js
package services


Payload_Read_Self :: proc() -> (payload: Payload, ok: bool) {
	if len(payload_self_region) == 0 {return {}, false}
	return Payload_Parse_Region(payload_self_region)
}

package datatypes

// A Path2D control point. Tangents are offsets from Position, resolved in the
// same UDim2 space (scale of the Path2D parent's size plus pixels).
Path2DControlPoint :: struct {
	Position:     UDim2,
	LeftTangent:  UDim2,
	RightTangent: UDim2,
}

Path2DControlPoint_New :: proc(
	position: UDim2 = {},
	left_tangent: UDim2 = {},
	right_tangent: UDim2 = {},
) -> Path2DControlPoint {
	return Path2DControlPoint {
		Position = position,
		LeftTangent = left_tangent,
		RightTangent = right_tangent,
	}
}

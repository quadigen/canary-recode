package datatypes

import "core:math"
import "core:slice"

SPLINE_MAX_POINTS :: 1024
SPLINE_SAMPLES_PER_SEGMENT :: 16
SPLINE_MAX_SAMPLES :: 100000

Spline :: struct {
	Points:  []Vector3,
	Closed:  bool,
	Linear:  bool,
	lengths: []f64,
}

spline_v3_sub :: proc(a, b: Vector3) -> Vector3 {return {a.x - b.x, a.y - b.y, a.z - b.z}}
spline_v3_add :: proc(a, b: Vector3) -> Vector3 {return {a.x + b.x, a.y + b.y, a.z + b.z}}
spline_v3_scale :: proc(a: Vector3, s: f64) -> Vector3 {return {a.x * s, a.y * s, a.z * s}}
spline_v3_dot :: proc(a, b: Vector3) -> f64 {return a.x * b.x + a.y * b.y + a.z * b.z}
spline_v3_length :: proc(a: Vector3) -> f64 {return math.sqrt(spline_v3_dot(a, a))}

spline_v3_mix :: proc(a, b: Vector3, wa, wb: f64) -> Vector3 {
	return {a.x * wa + b.x * wb, a.y * wa + b.y * wb, a.z * wa + b.z * wb}
}

spline_v3_finite :: proc(a: Vector3) -> bool {
	return !math.is_nan(a.x) &&
		!math.is_nan(a.y) &&
		!math.is_nan(a.z) &&
		!math.is_inf(a.x) &&
		!math.is_inf(a.y) &&
		!math.is_inf(a.z)
}

Spline_Segment_Count :: proc(spline: Spline) -> int {
	n := len(spline.Points)
	if n < 2 {return 0}
	return spline.Closed ? n : n - 1
}

Spline_Length :: proc(spline: Spline) -> f64 {
	if len(spline.lengths) == 0 {return 0}
	return spline.lengths[len(spline.lengths) - 1]
}

Spline_New :: proc(points: []Vector3, closed := false, linear := false) -> (Spline, bool) {
	if len(points) < 2 || len(points) > SPLINE_MAX_POINTS {return {}, false}
	if closed && len(points) < 3 {return {}, false}
	for point in points {
		if !spline_v3_finite(point) {return {}, false}
	}
	spline := Spline {
		Points = slice.clone(points),
		Closed = closed,
		Linear = linear,
	}
	spline_build_lengths(&spline)
	return spline, true
}

Spline_Clone :: proc(spline: Spline) -> Spline {
	return Spline {
		Points = slice.clone(spline.Points),
		Closed = spline.Closed,
		Linear = spline.Linear,
		lengths = slice.clone(spline.lengths),
	}
}

Spline_Destroy :: proc(spline: Spline) {
	delete(spline.Points)
	delete(spline.lengths)
}

Spline_Equal :: proc(a, b: Spline) -> bool {
	if a.Closed != b.Closed || a.Linear != b.Linear || len(a.Points) != len(b.Points) {
		return false
	}
	for point, i in a.Points {
		if point != b.Points[i] {return false}
	}
	return true
}

spline_point :: proc(spline: Spline, index: int) -> Vector3 {
	n := len(spline.Points)
	if spline.Closed {
		return spline.Points[((index % n) + n) % n]
	}
	if index < 0 {
		return spline_v3_sub(spline_v3_scale(spline.Points[0], 2), spline.Points[1])
	}
	if index >= n {
		return spline_v3_sub(spline_v3_scale(spline.Points[n - 1], 2), spline.Points[n - 2])
	}
	return spline.Points[index]
}

spline_knot :: proc(a, b: Vector3) -> f64 {
	step := math.sqrt(spline_v3_length(spline_v3_sub(b, a)))
	return step < 1e-6 ? 1e-6 : step
}

spline_segment_position :: proc(spline: Spline, segment: int, u: f64) -> Vector3 {
	p1 := spline_point(spline, segment)
	p2 := spline_point(spline, segment + 1)
	if spline.Linear {
		return spline_v3_mix(p1, p2, 1 - u, u)
	}
	p0 := spline_point(spline, segment - 1)
	p3 := spline_point(spline, segment + 2)
	t0 := 0.0
	t1 := t0 + spline_knot(p0, p1)
	t2 := t1 + spline_knot(p1, p2)
	t3 := t2 + spline_knot(p2, p3)
	t := t1 + (t2 - t1) * u
	a1 := spline_v3_mix(p0, p1, (t1 - t) / (t1 - t0), (t - t0) / (t1 - t0))
	a2 := spline_v3_mix(p1, p2, (t2 - t) / (t2 - t1), (t - t1) / (t2 - t1))
	a3 := spline_v3_mix(p2, p3, (t3 - t) / (t3 - t2), (t - t2) / (t3 - t2))
	b1 := spline_v3_mix(a1, a2, (t2 - t) / (t2 - t0), (t - t0) / (t2 - t0))
	b2 := spline_v3_mix(a2, a3, (t3 - t) / (t3 - t1), (t - t1) / (t3 - t1))
	return spline_v3_mix(b1, b2, (t2 - t) / (t2 - t1), (t - t1) / (t2 - t1))
}

spline_locate :: proc(spline: Spline, t: f64) -> (segment: int, u: f64) {
	segments := Spline_Segment_Count(spline)
	scaled := t * f64(segments)
	segment = int(math.floor(scaled))
	if segment >= segments {segment = segments - 1}
	if segment < 0 {segment = 0}
	u = clamp(scaled - f64(segment), 0, 1)
	return
}

Spline_Normalize_T :: proc(spline: Spline, t: f64) -> f64 {
	if math.is_nan(t) {return 0}
	if spline.Closed {
		wrapped := t - math.floor(t)
		if wrapped == 0 && t > 0 && t == math.floor(t) {return 1}
		return wrapped
	}
	return clamp(t, 0, 1)
}

Spline_Position :: proc(spline: Spline, t: f64) -> Vector3 {
	if Spline_Segment_Count(spline) == 0 {
		return len(spline.Points) > 0 ? spline.Points[0] : {}
	}
	segment, u := spline_locate(spline, Spline_Normalize_T(spline, t))
	return spline_segment_position(spline, segment, u)
}

Spline_Tangent :: proc(spline: Spline, t: f64) -> Vector3 {
	segments := Spline_Segment_Count(spline)
	if segments == 0 {return {0, 0, -1}}
	segment, u := spline_locate(spline, Spline_Normalize_T(spline, t))
	h := 1e-4
	lo := max(u - h, 0)
	hi := min(u + h, 1)
	delta := spline_v3_sub(
		spline_segment_position(spline, segment, hi),
		spline_segment_position(spline, segment, lo),
	)
	length := spline_v3_length(delta)
	if length < 1e-12 {
		delta = spline_v3_sub(spline_point(spline, segment + 1), spline_point(spline, segment))
		length = spline_v3_length(delta)
		if length < 1e-12 {return {0, 0, -1}}
	}
	return spline_v3_scale(delta, 1 / length)
}

Spline_CFrame :: proc(spline: Spline, t: f64, up := Vector3{0, 1, 0}) -> CFrame {
	position := Spline_Position(spline, t)
	tangent := Spline_Tangent(spline, t)
	up_axis := up
	if spline_v3_length(up_axis) < 1e-9 {up_axis = {0, 1, 0}}
	cross := Vector3 {
		tangent.y * up_axis.z - tangent.z * up_axis.y,
		tangent.z * up_axis.x - tangent.x * up_axis.z,
		tangent.x * up_axis.y - tangent.y * up_axis.x,
	}
	if spline_v3_length(cross) < 1e-6 {
		up_axis = math.abs(tangent.z) < 0.9 ? Vector3{0, 0, 1} : Vector3{1, 0, 0}
	}
	return CFrame_LookAlong_Up(position, tangent, up_axis)
}

spline_build_lengths :: proc(spline: ^Spline) {
	segments := Spline_Segment_Count(spline^)
	samples := segments * SPLINE_SAMPLES_PER_SEGMENT
	spline.lengths = make([]f64, samples + 1)
	previous := spline_segment_position(spline^, 0, 0)
	total := 0.0
	for i in 1 ..= samples {
		segment := (i - 1) / SPLINE_SAMPLES_PER_SEGMENT
		u := f64(i - segment * SPLINE_SAMPLES_PER_SEGMENT) / SPLINE_SAMPLES_PER_SEGMENT
		current := spline_segment_position(spline^, segment, u)
		total += spline_v3_length(spline_v3_sub(current, previous))
		spline.lengths[i] = total
		previous = current
	}
}

Spline_Normalize_Distance :: proc(spline: Spline, distance: f64) -> f64 {
	length := Spline_Length(spline)
	if math.is_nan(distance) || length <= 0 {return 0}
	if spline.Closed {
		wrapped := distance - math.floor(distance / length) * length
		if wrapped == 0 && distance > 0 {return length}
		return wrapped
	}
	return clamp(distance, 0, length)
}

Spline_T_At_Distance :: proc(spline: Spline, distance: f64) -> f64 {
	samples := len(spline.lengths) - 1
	if samples <= 0 {return 0}
	target := Spline_Normalize_Distance(spline, distance)
	lo, hi := 0, samples
	for hi - lo > 1 {
		mid := (lo + hi) / 2
		if spline.lengths[mid] < target {lo = mid} else {hi = mid}
	}
	span := spline.lengths[hi] - spline.lengths[lo]
	fraction := span > 0 ? (target - spline.lengths[lo]) / span : 0
	return (f64(lo) + clamp(fraction, 0, 1)) / f64(samples)
}

Spline_Distance_At_T :: proc(spline: Spline, t: f64) -> f64 {
	samples := len(spline.lengths) - 1
	if samples <= 0 {return 0}
	scaled := Spline_Normalize_T(spline, t) * f64(samples)
	index := min(int(math.floor(scaled)), samples - 1)
	fraction := scaled - f64(index)
	return spline.lengths[index] + (spline.lengths[index + 1] - spline.lengths[index]) * fraction
}

Spline_Closest :: proc(spline: Spline, point: Vector3) -> (t: f64, position: Vector3) {
	samples := len(spline.lengths) - 1
	if samples <= 0 {
		return 0, Spline_Position(spline, 0)
	}
	best := 0
	best_distance := math.F64_MAX
	for i in 0 ..= samples {
		candidate := Spline_Position(spline, f64(i) / f64(samples))
		offset := spline_v3_sub(candidate, point)
		distance := spline_v3_dot(offset, offset)
		if distance < best_distance {
			best_distance = distance
			best = i
		}
	}
	lo := f64(max(best - 1, 0)) / f64(samples)
	hi := f64(min(best + 1, samples)) / f64(samples)
	ratio := (math.sqrt(5.0) - 1) / 2
	for _ in 0 ..< 40 {
		a := hi - (hi - lo) * ratio
		b := lo + (hi - lo) * ratio
		da := spline_v3_sub(Spline_Position(spline, a), point)
		db := spline_v3_sub(Spline_Position(spline, b), point)
		if spline_v3_dot(da, da) < spline_v3_dot(db, db) {hi = b} else {lo = a}
	}
	t = (lo + hi) / 2
	return t, Spline_Position(spline, t)
}

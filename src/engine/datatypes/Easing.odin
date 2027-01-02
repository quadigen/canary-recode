package datatypes

import "core:math"

ease_bounce_out :: proc(t: f64) -> f64 {
	n1: f64 = 7.5625
	d1: f64 = 2.75

	if t < 1 / d1 {
		return n1 * t * t
	}

	if t < 2 / d1 {
		x := t - 1.5 / d1
		return n1 * x * x + 0.75
	}

	if t < 2.5 / d1 {
		x := t - 2.25 / d1
		return n1 * x * x + 0.9375
	}

	x := t - 2.625 / d1
	return n1 * x * x + 0.984375
}

ease_in :: proc(alpha: f64, style: i64) -> f64 {
	t := clamp(alpha, 0.0, 1.0)

	switch style {
	case 0:
		return t

	case 1:
		return 1 - math.cos((t * math.PI) / 2)

	case 2:
		c1: f64 = 1.70158
		c3 := c1 + 1
		return c3 * t * t * t - c1 * t * t

	case 3:
		return t * t

	case 4:
		t2 := t * t
		return t2 * t2

	case 5:
		t2 := t * t
		return t2 * t2 * t

	case 6:
		return 1 - ease_bounce_out(1 - t)

	case 7:
		if t == 0 || t == 1 {
			return t
		}
		c4 := (2 * math.PI) / 3
		return -math.pow(2.0, 10 * t - 10) * math.sin((t * 10 - 10.75) * c4)

	case 8:
		if t == 0 {
			return 0
		}
		return math.pow(2.0, 10 * t - 10)

	case 9:
		return 1 - math.sqrt(max(0.0, 1 - t * t))

	case 10:
		return t * t * t
	}

	return t
}

Ease_Value :: proc(alpha: f64, style: i64, direction: i64) -> f64 {
	t := clamp(alpha, 0.0, 1.0)

	switch direction {
	case 0:
		return ease_in(t, style)

	case 1:
		return 1 - ease_in(1 - t, style)

	case 2:
		if t < 0.5 {
			return ease_in(t * 2, style) / 2
		}
		return 1 - ease_in((1 - t) * 2, style) / 2
	}

	return ease_in(t, style)
}

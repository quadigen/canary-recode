package datatypes


import "core:math"
import "core:math/rand"

OCEAN_N :: 64
OCEAN_GRAVITY :: f32(9.81)

Ocean_Settings :: struct {
	wind_speed:     f32,
	wind_direction: f32,
	choppiness:     f32,
	amplitude:      f32,
}

Ocean_State :: struct {
	settings: Ocean_Settings,
	seeded:   bool,
	patch:    f32,
	h0:       [OCEAN_N * OCEAN_N]complex64,
	omega:    [OCEAN_N * OCEAN_N]f32,
	time:     f32,
	valid:    bool,
	field:    [OCEAN_N * OCEAN_N][4]f32,
	velocity: [OCEAN_N * OCEAN_N]f32,
	revision: u64,
}

ocean: Ocean_State


Ocean_Patch_Size :: proc(settings: Ocean_Settings) -> f32 {
	longest := settings.wind_speed * settings.wind_speed / OCEAN_GRAVITY
	return clamp(longest * 12, 40, 800)
}

@(private = "file")
ocean_wave_number :: proc(index: int, patch: f32) -> f32 {
	n := index < OCEAN_N / 2 ? index : index - OCEAN_N
	return 2 * math.PI * f32(n) / patch
}

@(private = "file")
ocean_seed :: proc(state: ^Ocean_State, settings: Ocean_Settings) {
	state.settings = settings
	state.patch = Ocean_Patch_Size(settings)
	wind := max(settings.wind_speed, 0.5)
	angle := settings.wind_direction * math.PI / 180
	wx, wz := math.cos(angle), math.sin(angle)
	largest := wind * wind / OCEAN_GRAVITY
	smallest := largest * 0.001
	generator := rand.create(0x0cea4)
	context.random_generator = rand.default_random_generator(&generator)
	energy: f64
	for j in 0 ..< OCEAN_N {
		for i in 0 ..< OCEAN_N {
			kx, kz := ocean_wave_number(i, state.patch), ocean_wave_number(j, state.patch)
			k := math.sqrt(kx * kx + kz * kz)
			index := j * OCEAN_N + i


			u1 := max(rand.float32(), 1e-7)
			u2 := rand.float32()
			radius := math.sqrt(-2 * math.ln(u1))
			gr, gi := radius * math.cos(2 * math.PI * u2), radius * math.sin(2 * math.PI * u2)
			if k < 1e-6 {
				state.h0[index] = 0
				state.omega[index] = 0
				continue
			}
			alignment := (kx * wx + kz * wz) / k
			phillips :=
				math.exp(-1 / (k * k * largest * largest)) /
				(k * k * k * k) *
				alignment *
				alignment
			if alignment < 0 {phillips *= 0.07}
			phillips *= math.exp(-k * k * smallest * smallest)
			amplitude := math.sqrt(phillips * 0.5)
			state.h0[index] = complex(gr * amplitude, gi * amplitude)
			state.omega[index] = math.sqrt(OCEAN_GRAVITY * k)
			energy += f64(gr * gr + gi * gi) * f64(phillips) * 0.5
		}
	}


	target := 0.21 * wind * wind / OCEAN_GRAVITY * 0.25 * max(settings.amplitude, 0)
	scale := energy > 0 ? target / f32(math.sqrt(2 * energy)) : 0
	for &value in state.h0 {value *= complex(scale, 0)}
	state.seeded = true
	state.valid = false
}


@(private = "file")
ocean_fft :: proc(data: []complex64, stride: int) {
	n := OCEAN_N
	for i, j := 1, 0; i < n; i += 1 {
		bit := n >> 1
		for ; j & bit != 0; bit >>= 1 {j ~= bit}
		j ~= bit
		if i < j {data[i * stride], data[j * stride] = data[j * stride], data[i * stride]}
	}
	for length := 2; length <= n; length <<= 1 {
		angle := 2 * math.PI / f32(length)
		step := complex(math.cos(angle), math.sin(angle))
		for start := 0; start < n; start += length {
			w := complex64(1)
			for k in 0 ..< length / 2 {
				a := data[(start + k) * stride]
				b := data[(start + k + length / 2) * stride] * w
				data[(start + k) * stride] = a + b
				data[(start + k + length / 2) * stride] = a - b
				w *= step
			}
		}
	}
}

@(private = "file")
ocean_fft_2d :: proc(data: []complex64) {
	for row in 0 ..< OCEAN_N {ocean_fft(data[row * OCEAN_N:], 1)}
	for column in 0 ..< OCEAN_N {ocean_fft(data[column:], OCEAN_N)}
}


Ocean_Update :: proc(settings: Ocean_Settings, time: f32) -> ^Ocean_State {
	state := &ocean
	if !state.seeded || state.settings != settings {ocean_seed(state, settings)}
	if state.valid && state.time == time {return state}
	first, second: [OCEAN_N * OCEAN_N]complex64
	chop := max(settings.choppiness, 0)
	for j in 0 ..< OCEAN_N {
		for i in 0 ..< OCEAN_N {
			index := j * OCEAN_N + i
			mirror := ((OCEAN_N - j) % OCEAN_N) * OCEAN_N + (OCEAN_N - i) % OCEAN_N
			omega := state.omega[index]
			c, s := math.cos(omega * time), math.sin(omega * time)
			forward := complex(c, -s)
			h0 := state.h0[index]
			h0_mirror := state.h0[mirror]
			h := h0 * forward + conj(h0_mirror) * conj(forward)
			dh :=
				complex64(complex(0, -omega)) * h0 * forward +
				complex64(complex(0, omega)) * conj(h0_mirror) * conj(forward)
			kx, kz := ocean_wave_number(i, state.patch), ocean_wave_number(j, state.patch)
			k := math.sqrt(kx * kx + kz * kz)
			dx, dz: complex64
			if k > 1e-6 {

				dx = complex64(complex(0, -kx / k * chop)) * h
				dz = complex64(complex(0, -kz / k * chop)) * h
			}
			i_unit := complex64(complex(0, 1))
			first[index] = h + i_unit * dx
			second[index] = dz + i_unit * dh
		}
	}
	ocean_fft_2d(first[:])
	ocean_fft_2d(second[:])
	for index in 0 ..< OCEAN_N * OCEAN_N {
		state.field[index] = {imag(first[index]), real(first[index]), real(second[index]), 1}
		state.velocity[index] = imag(second[index])
	}


	cell := state.patch / OCEAN_N
	for j in 0 ..< OCEAN_N {
		for i in 0 ..< OCEAN_N {
			right := j * OCEAN_N + (i + 1) % OCEAN_N
			left := j * OCEAN_N + (i + OCEAN_N - 1) % OCEAN_N
			up := ((j + 1) % OCEAN_N) * OCEAN_N + i
			down := ((j + OCEAN_N - 1) % OCEAN_N) * OCEAN_N + i
			dxdx := (state.field[right].x - state.field[left].x) / (2 * cell)
			dzdz := (state.field[up].z - state.field[down].z) / (2 * cell)
			dxdz := (state.field[up].x - state.field[down].x) / (2 * cell)
			dzdx := (state.field[right].z - state.field[left].z) / (2 * cell)
			state.field[j * OCEAN_N + i].w = (1 + dxdx) * (1 + dzdz) - dxdz * dzdx
		}
	}
	state.time = time
	state.valid = true
	state.revision += 1
	return state
}


Ocean_Field_At :: proc(state: ^Ocean_State, x, z: f32) -> (displacement: [3]f32, velocity: f32) {
	u := x / state.patch * OCEAN_N - 0.5
	v := z / state.patch * OCEAN_N - 0.5
	fu, fv := math.floor(u), math.floor(v)
	tu, tv := u - fu, v - fv
	i0 := ((int(fu) % OCEAN_N) + OCEAN_N) % OCEAN_N
	j0 := ((int(fv) % OCEAN_N) + OCEAN_N) % OCEAN_N
	i1, j1 := (i0 + 1) % OCEAN_N, (j0 + 1) % OCEAN_N
	weights := [4]f32{(1 - tu) * (1 - tv), tu * (1 - tv), (1 - tu) * tv, tu * tv}
	indices := [4]int{j0 * OCEAN_N + i0, j0 * OCEAN_N + i1, j1 * OCEAN_N + i0, j1 * OCEAN_N + i1}
	for corner in 0 ..< 4 {
		sample := state.field[indices[corner]]
		displacement += [3]f32{sample.x, sample.y, sample.z} * weights[corner]
		velocity += state.velocity[indices[corner]] * weights[corner]
	}
	return
}


Ocean_Sample :: proc(settings: Ocean_Settings, x, z, time: f32) -> (elevation, velocity: f32) {
	state := Ocean_Update(settings, time)
	qx, qz := x, z
	for _ in 0 ..< 6 {
		d, _ := Ocean_Field_At(state, qx, qz)
		qx, qz = x - d.x, z - d.z
	}
	d, speed := Ocean_Field_At(state, qx, qz)
	return d.y, speed
}

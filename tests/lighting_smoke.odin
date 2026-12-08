package main


import enums "../src/engine/enum"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

STEP_DT :: f32(1.0 / 60.0)
VIEWPORT_WIDTH :: i32(800)
VIEWPORT_HEIGHT :: i32(600)

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic(name)
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	view: renderer.RendererObject
	engine_runtime.Environment_Init(&environment, &script_vm, &view)

	view.HasViewportRect = true
	view.ViewportRect = {0, 0, VIEWPORT_WIDTH, VIEWPORT_HEIGHT}


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	assert(type(lighting.ClockTime) == "number",
		"ClockTime must be a number, got " .. type(lighting.ClockTime))

	lighting.ClockTime = 14.5
	assert(lighting.ClockTime == 14.5,
		"ClockTime round trip failed: " .. tostring(lighting.ClockTime))

	-- Fractional hours must survive, since a script advancing the clock writes
	-- a fractional value every frame.
	lighting.ClockTime = 0.25
	assert(lighting.ClockTime == 0.25,
		"fractional ClockTime must round trip: " .. tostring(lighting.ClockTime))

	-- Midnight has to be reachable exactly, not only as a wrapped value.
	lighting.ClockTime = 0
	assert(lighting.ClockTime == 0, "midnight must be exactly 0")

	-- A clock left running wraps through midnight rather than sticking at 24
	-- or going negative.
	lighting.ClockTime = 23.5
	lighting.ClockTime = lighting.ClockTime + 1
	assert(lighting.ClockTime == 0.5,
		"ClockTime must wrap past midnight, got " .. tostring(lighting.ClockTime))

	lighting.ClockTime = 1
	lighting.ClockTime = lighting.ClockTime - 2
	assert(lighting.ClockTime == 23,
		"ClockTime must wrap below zero, got " .. tostring(lighting.ClockTime))

	-- An unclamped advance stays in range over many steps.
	lighting.ClockTime = 0
	for _ = 1, 500 do
		lighting.ClockTime = lighting.ClockTime + 0.37
	end
	assert(lighting.ClockTime >= 0 and lighting.ClockTime < 24,
		"ClockTime must stay within a single day, got " .. tostring(lighting.ClockTime))
	`,
		"lighting_clocktime",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	assert(lighting.GlobalShadows == true, "GlobalShadows must default on")
	lighting.GlobalShadows = false
	assert(lighting.GlobalShadows == false, "GlobalShadows round trip failed")
	lighting.GlobalShadows = true
	assert(lighting.GlobalShadows == true, "GlobalShadows must round trip back")

	lighting.ShadowSoftness = 0.5
	assert(lighting.ShadowSoftness == 0.5, "ShadowSoftness round trip failed")

	-- ShadowSoftness is a 0..1 dial, so out-of-range values clamp.
	lighting.ShadowSoftness = 5
	assert(lighting.ShadowSoftness == 1, "ShadowSoftness must clamp high")
	lighting.ShadowSoftness = -3
	assert(lighting.ShadowSoftness == 0, "ShadowSoftness must clamp low")

	-- ShadowType is an EnumItem, not a string or numeric value.
	assert(typeof(lighting.ShadowType) == "EnumItem")
	assert(lighting.ShadowType == Enum.ShadowType.Auto)
	assert(lighting.ShadowType.EnumType == Enum.ShadowType)
	assert(Enum.ShadowType:FromName("PCSS") == Enum.ShadowType.PCSS)
	assert(Enum.ShadowType:FromValue(Enum.ShadowType.PCF.Value) == Enum.ShadowType.PCF)
	for _, mode in ipairs({Enum.ShadowType.PCF, Enum.ShadowType.DPCF,
		Enum.ShadowType.VSM, Enum.ShadowType.PCSS, Enum.ShadowType.Auto}) do
		lighting.ShadowType = mode
		assert(lighting.ShadowType == mode)
	end
	for _, invalid in ipairs({"PCSS", 3, Enum.NormalId.Top}) do
		assert(not pcall(function() lighting.ShadowType = invalid end),
			"ShadowType must reject values other than Enum.ShadowType")
		assert(lighting.ShadowType == Enum.ShadowType.Auto,
			"Invalid ShadowType assignment must not change its value")
	end

	lighting.ShadowSoftness = 0.5
	assert(lighting.ShadowContactShadows, "Automatic contact shadows must follow softness")
	lighting.ShadowContactShadows = false
	lighting.ShadowSoftness = 1
	assert(not lighting.ShadowContactShadows, "Explicit contact setting must override softness")
	lighting.ShadowContactShadows = true
	assert(lighting.ShadowContactShadows)

	-- Field, below minimum, above maximum, expected min, expected max, ordinary value.
	local numeric = {
		{"ShadowDistance", -1, 9000, 0, 4096, 230},
		{"ShadowNearHint", -1, 9000, 0.001, 4096, 0.75},
		{"ShadowFarHint", -1, 9000, 0.01, 8192, 300},
		{"ShadowCascadeSplitLambda", -1, 2, 0, 1, 0.45},
		{"ShadowContactSteps", -10, 1000, 1, 64, 32},
		{"ShadowContactDistance", -10, 500, 0, 100, 1.5},
		{"ShadowBias", -1, 2, 0, 1, 0.003},
		{"ShadowNormalBias", -1, 100, 0, 16, 0.5},
		{"ShadowPolygonOffsetConstant", -1, 100, 0, 16, 1.0},
		{"ShadowPolygonOffsetSlope", -1, 100, 0, 16, 3.0},
		{"ShadowBulbRadius", -100, 500, -1, 100, 0.4},
		{"ShadowPenumbraScale", -1, 200, 0, 20, 1.5},
		{"ShadowPenumbraRatioScale", -1, 200, 0, 20, 2.0},
		{"ShadowVSMBlur", -1, 200, 0, 125, 4},
		{"ShadowVSMBleedReduction", -1, 2, 0, 1, 0.3},
        {"ShadowPCSSMaxPenumbraRatio", -1, 150, 0.01, 100, 4.0},
        {"ShadowPCSSMaxSearchRadius", -1, 150, 0.001, 100, 0.25},
        {"ShadowVSMAnisotropy", -2, 40, 0, 4, 2},
        {"SunAngularRadius", -10, 20, 0, 10, 0.55},
        {"SunHaloSize", -10, 200, 0, 100, 8},
        {"SunHaloFalloff", -10, 3000, 0, 1000, 65},
	}
	for _, c in ipairs(numeric) do
		local name, low, high, minVal, maxVal, middle = table.unpack(c)
		lighting[name] = low
		assert(lighting[name] == minVal, name .. " minimum clamp failed")
		lighting[name] = high
		assert(lighting[name] == maxVal, name .. " maximum clamp failed")
		lighting[name] = middle
		assert(lighting[name] == middle, name .. " round trip failed")
	end
    assert(lighting.ShadowVSMMSAASamples == 1)
    for _, samples in ipairs({1, 2, 4, 8}) do
        lighting.ShadowVSMMSAASamples = samples
        assert(lighting.ShadowVSMMSAASamples == samples)
    end
    assert(not pcall(function()
        lighting.ShadowVSMMSAASamples = 3
    end), "non-power-of-two VSM sample counts must be rejected")
    assert(lighting.ShadowVSMMSAASamples == 8)
    assert(not pcall(function() lighting.ShadowVSMMSAASamples = 1.5 end),
        "fractional VSM sample counts must be rejected")
    assert(lighting.ShadowVSMMSAASamples == 8)
    lighting.ShadowVSMMSAASamples = 1

    for _, name in ipairs({"ShadowPCSSMaxSearchRadius", "SunAngularRadius",
        "ShadowVSMAnisotropy"}) do
        local before = lighting[name]
        assert(not pcall(function() lighting[name] = math.huge end),
            name .. " must reject infinite values")
        assert(lighting[name] == before, name .. " must be unchanged on invalid input")
    end
	for _, name in ipairs({"ShadowStable", "ShadowLiSPSM",
		"ShadowVSMHighPrecision", "ShadowVSMELVSM", "ShadowVSMMipmapping"}) do
		lighting[name] = true
		assert(lighting[name] == true, name .. " true round trip failed")
		lighting[name] = false
		assert(lighting[name] == false, name .. " false round trip failed")
	end
	lighting.ShadowMapSize = 8192
	assert(lighting.ShadowMapSize == 8192)
	lighting.ShadowCascades = 4
	assert(lighting.ShadowCascades == 4)
	lighting.ShadowMapSize = 2048
	lighting.ShadowCascades = 2
	lighting.ShadowType = Enum.ShadowType.Auto
	lighting.ShadowSoftness = 0

	lighting.Brightness = 1.5
	assert(lighting.Brightness == 1.5, "Brightness round trip failed")
	lighting.Brightness = -10
	assert(lighting.Brightness == 0, "Brightness must clamp at zero")

	lighting.Ambient = Color3.new(0.1, 0.2, 0.3)
	assert(lighting.Ambient == Color3.new(0.1, 0.2, 0.3), "Ambient round trip failed")
	lighting.OutdoorAmbient = Color3.new(0.4, 0.5, 0.6)
	assert(lighting.OutdoorAmbient == Color3.new(0.4, 0.5, 0.6),
		"OutdoorAmbient round trip failed")

	lighting.ExposureCompensation = 0.25
	assert(lighting.ExposureCompensation == 0.25,
		"ExposureCompensation round trip failed")
	`,
		"lighting_shadow_properties",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	for _, name in ipairs({
		"Atmosphere", "BloomEffect", "ColorCorrectionEffect",
		"DepthOfFieldEffect", "SunRaysEffect", "SSAOEffect",
	}) do
		local effect = lighting:FindFirstChild(name)
		assert(effect ~= nil, "Lighting must ship a default " .. name)
		assert(effect.ClassName == name,
			"default " .. name .. " has the wrong class: " .. tostring(effect.ClassName))
	end

	-- These are on by default: they are what a place gets without authoring.
	assert(lighting.BloomEffect.Enabled == true, "BloomEffect must default enabled")
	assert(lighting.ColorCorrectionEffect.Enabled == true,
		"ColorCorrectionEffect must default enabled")
	assert(lighting.SSAOEffect.Enabled == true, "SSAOEffect must default enabled")
	assert(lighting.Atmosphere.Enabled == true, "Atmosphere must default enabled")

	assert(lighting.SunRaysEffect.Enabled == true, "SunRaysEffect must default enabled")

	-- Both of these blur the whole frame, so shipping them on would make every
	-- fresh place an unreadable smear.
	assert(lighting.DepthOfFieldEffect.Enabled == false,
		"DepthOfFieldEffect must default disabled")
	assert(lighting.BlurEffect.Enabled == false,
		"BlurEffect must default disabled")

	-- Bloom's class default of 1.0 is Filament's full strength, which blows a
	-- daylight frame out to white.
	assert(lighting.BloomEffect.Intensity < 1.0,
		"default BloomEffect intensity must be softened, got "
			.. tostring(lighting.BloomEffect.Intensity))
	`,
		"lighting_default_effects",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	for _, name in ipairs({
		"AntiAliasingEffect", "DitheringEffect", "RenderQualityEffect",
		"VignetteEffect", "ScreenSpaceReflectionsEffect",
	}) do
		local effect = lighting:FindFirstChild(name)
		assert(effect ~= nil, "Lighting must ship a default " .. name)
		assert(effect.ClassName == name,
			"default " .. name .. " has the wrong class: " .. tostring(effect.ClassName))
		-- All of these ship disabled (advanced_lighting_smoke asserts the same
		-- for ScreenSpaceReflectionsEffect).
		assert(effect.Enabled == false, name .. " has the wrong default enabled state")
	end

	-- No anti-aliasing mode is on until a script asks for one.
	local aa = lighting.AntiAliasingEffect
	assert(aa.FXAA == false, "FXAA must not default on")
	assert(aa.TAA == false, "TAA must not default on")
	assert(aa.MSAA == false, "MSAA must not default on")
	`,
		"lighting_view_effect_defaults",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	local aa = lighting.AntiAliasingEffect
	aa.FXAA = true
	assert(aa.FXAA == true, "FXAA round trip failed")
	aa.TAA = true
	assert(aa.TAA == true, "TAA round trip failed")
	aa.MSAA = true
	assert(aa.MSAA == true, "MSAA round trip failed")

	aa.SampleCount = 8
	assert(aa.SampleCount == 8, "SampleCount round trip failed")
	-- Filament's MSAA tops out at 8 samples.
	aa.SampleCount = 99
	assert(aa.SampleCount == 8, "SampleCount must clamp to 8")
	aa.SampleCount = 0
	assert(aa.SampleCount == 1, "SampleCount must clamp to 1")

	-- Dithering is pure on/off, so Enabled is the entire contract.
	lighting.DitheringEffect.Enabled = true
	assert(lighting.DitheringEffect.Enabled == true, "Dithering Enabled round trip failed")

	-- Quality maps onto LOW/MEDIUM/HIGH/ULTRA as 0..3.
	local quality = lighting.RenderQualityEffect
	quality.Quality = 2
	assert(quality.Quality == 2, "Quality round trip failed")
	quality.Quality = 99
	assert(quality.Quality == 3, "Quality must clamp to ULTRA")
	quality.Quality = -5
	assert(quality.Quality == 0, "Quality must clamp to LOW")

	local vignette = lighting.VignetteEffect
	vignette.Midpoint = 0.75
	assert(vignette.Midpoint == 0.75, "Vignette Midpoint round trip failed")
	vignette.Roundness = 0.2
	assert(vignette.Roundness == 0.2, "Vignette Roundness round trip failed")
	vignette.Feather = 0.6
	assert(vignette.Feather == 0.6, "Vignette Feather round trip failed")
	vignette.Color = Color3.new(0.1, 0.2, 0.3)
	assert(vignette.Color == Color3.new(0.1, 0.2, 0.3), "Vignette Color round trip failed")
	vignette.Transparency = 0.5
	assert(vignette.Transparency == 0.5, "Vignette Transparency round trip failed")

	-- The Filament side clamps these, so the property must too.
	vignette.Midpoint = 4
	assert(vignette.Midpoint == 1, "Vignette Midpoint must clamp high")
	vignette.Transparency = -1
	assert(vignette.Transparency == 0, "Vignette Transparency must clamp low")

	local ssr = lighting.ScreenSpaceReflectionsEffect
	ssr.Thickness = 0.75
	assert(ssr.Thickness == 0.75, "SSR Thickness round trip failed")
	ssr.Bias = 0.02
	assert(ssr.Bias == 0.02, "SSR Bias round trip failed")
	ssr.MaxDistance = 25
	assert(ssr.MaxDistance == 25, "SSR MaxDistance round trip failed")
	ssr.Stride = 1
	assert(ssr.Stride == 1, "SSR Stride round trip failed")

	-- A negative range would make Filament trace backwards, so it floors.
	ssr.MaxDistance = -10
	assert(ssr.MaxDistance == 0, "SSR MaxDistance must floor at zero")
	ssr.Thickness = -1
	assert(ssr.Thickness == 0, "SSR Thickness must floor at zero")
	`,
		"lighting_view_effect_properties",
	)


	run_script(
		&script_vm,
		`
	local aa = Instance.new("AntiAliasingEffect")
	aa.FXAA = true
	aa.SampleCount = 4

	local clone = aa:Clone()
	assert(clone ~= nil, "Clone returned nil")
	assert(clone.ClassName == "AntiAliasingEffect", "wrong cloned class")
	assert(clone.FXAA == true, "Clone must copy FXAA")
	assert(clone.SampleCount == 4, "Clone must copy SampleCount")

	local vignette = Instance.new("VignetteEffect")
	vignette.Midpoint = 0.3
	vignette.Color = Color3.new(0, 0.5, 1)
	local vignette_clone = vignette:Clone()
	assert(vignette_clone.Midpoint == 0.3, "Clone must copy Vignette Midpoint")
	assert(vignette_clone.Color == Color3.new(0, 0.5, 1), "Clone must copy Vignette Color")

	clone:Destroy()
	vignette_clone:Destroy()
	`,
		"lighting_view_effect_clone",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	for hour = 0, 23 do
		lighting.ClockTime = hour
		lighting.GlobalShadows = (hour % 2) == 0
	end

	lighting.ClockTime = 12
	assert(lighting.ClockTime == 12, "noon must round trip after a sweep")
	`,
		"lighting_clock_sweep",
	)


	run_script(
		&script_vm,
		`
	local lighting = game:GetService("Lighting")

	for _, name in ipairs({
		"Atmosphere", "BloomEffect", "ColorCorrectionEffect",
		"DepthOfFieldEffect", "SunRaysEffect", "SSAOEffect",
		"AntiAliasingEffect", "DitheringEffect", "RenderQualityEffect",
		"VignetteEffect", "ScreenSpaceReflectionsEffect",
	}) do
		local effect = lighting:FindFirstChild(name)
		assert(effect ~= nil, "Lighting must ship a default " .. name)
		assert(effect.CanReplicate == false,
			name .. " must not replicate: the client builds its own copy")

		-- Exactly one instance of each, not a server copy shadowing the local
		-- one under an identical name.
		local seen = 0
		for _, child in lighting:GetChildren() do
			if child.ClassName == name then
				seen = seen + 1
			end
		end
		assert(seen == 1,
			name .. " must exist exactly once under Lighting, found " .. seen)
	end

	-- A script-authored effect still replicates normally; only the runtime's
	-- own defaults are excluded.
	local authored = Instance.new("BloomEffect")
	authored.Parent = lighting
	assert(authored.CanReplicate == true,
		"a script-created effect must keep the default replication behaviour")
	authored:Destroy()
	`,
		"lighting_no_replication",
	)

	lighting := cast(^services.Lighting)services.Find_Service(&environment.services, "Lighting").object
	run_script(
		&script_vm,
		`
local l = game:GetService("Lighting")
assert(l.QualityPreset == Enum.QualityPreset.Custom)
assert(typeof(l.QualityPreset) == "EnumItem")
assert(#Enum.QualityPreset:GetEnumItems() == 5)
l.DynamicResolution = true
l.AdaptiveShadowResolution = false
l.ResolutionScale = 0.625
l.ShadowMapSize = 3072
l.ShadowCascades = 2
l.ShadowType = Enum.ShadowType.VSM
l.Clouds.ResolutionScale = 0.5
l.DynamicResolutionEffect.Enabled = true
l.RenderQualityEffect.Enabled = true
l.RenderQualityEffect.Quality = 1
for _, p in Enum.QualityPreset:GetEnumItems() do
    l.QualityPreset = p
    assert(l.QualityPreset == p)
    assert(l.DynamicResolution and not l.AdaptiveShadowResolution)
    assert(l.ResolutionScale == 0.625 and l.ShadowMapSize == 3072 and l.ShadowCascades == 2)
    assert(l.Clouds.ResolutionScale == 0.5 and l.ShadowType == Enum.ShadowType.VSM)
    assert(l.DynamicResolutionEffect.Enabled and l.RenderQualityEffect.Quality == 1)
end
l.QualityPreset = Enum.QualityPreset.Ultra
for _, invalid in {"Ultra", 4, Enum.ShadowType.PCF} do
    assert(not pcall(function() l.QualityPreset = invalid end))
    assert(l.QualityPreset == Enum.QualityPreset.Ultra)
end
`,
		"quality_preset_api",
	)
	assert(lighting.quality_preset == .Ultra)
	for p in enums.QualityPreset {
		lighting.quality_preset = p
		s := services.Lighting_Get_Quality_Settings(lighting)
		switch p {
		case .Custom:
			assert(s.dynamic_resolution && !s.adaptive_shadows && s.min_scale == 0.625)
			assert(s.shadow_size == 3072 && s.shadow_cascades == 2 && s.shadow_filter == 1)
		case .Low:
			assert(
				s.dynamic_resolution &&
				s.adaptive_shadows &&
				s.min_scale == 0.5 &&
				s.shadow_size == 512 &&
				s.shadow_cascades == 1 &&
				s.cloud_scale == 0.25 &&
				s.hdr_quality == 0,
			)
		case .Medium:
			assert(
				s.dynamic_resolution &&
				s.adaptive_shadows &&
				s.min_scale == 0.75 &&
				s.shadow_size == 1024 &&
				s.shadow_cascades == 2 &&
				s.cloud_scale == 0.5 &&
				s.hdr_quality == 1,
			)
		case .High:
			assert(
				!s.dynamic_resolution &&
				!s.adaptive_shadows &&
				s.min_scale == 1 &&
				s.shadow_size == 2048 &&
				s.shadow_cascades == 3 &&
				s.cloud_scale == 0.75 &&
				s.hdr_quality == 2,
			)
		case .Ultra:
			assert(
				!s.dynamic_resolution &&
				!s.adaptive_shadows &&
				s.min_scale == 1 &&
				s.shadow_size == 4096 &&
				s.shadow_cascades == 4 &&
				s.cloud_scale == 1 &&
				s.hdr_quality == 3,
			)
		}
	}
	run_script(
		&script_vm,
		`game.Lighting.QualityPreset = Enum.QualityPreset.Custom; assert(game.Lighting.ShadowMapSize == 3072)`,
		"quality_preset_restore",
	)
	fmt.println("lighting_smoke: PASSED")
}

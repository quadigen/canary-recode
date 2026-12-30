package classes
import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import vm "../vm"
import "core:c"
import "core:fmt"
import strings "core:strings"

IMAGE_LABEL_CLASS_ICONS := #load_directory("../assets/images/icons")
IMAGE_LABEL_GLOBAL_ICONS := #load_directory("../assets/images/")

BUILTIN_ICON_PREFIX :: "builtin://icons/"
BUILTIN_GLOBAL_ICON_PREFIX :: "builtin://global-icons/"
RUNTIME_IMAGE_PREFIX :: "memory://"

Runtime_Image_Asset :: struct {
	id:   string,
	data: string,
}

runtime_image_assets: [dynamic]Runtime_Image_Asset
ImageLabel_Class := Class_Info {
	name   = "ImageLabel",
	parent = &GuiObject_Class,
}

ImageLabel :: struct {
	using gui_object:   GuiObject,
	image:              string,
	owned_image:        string,
	stored_image:       ^kineffi.KineSkiaImage,
	icon_pack_revision: u64,
	aseprite_playback:  ^Aseprite_Image_Playback,
	animated_source:    bool,
	editable_image:     ^EditableImage,
	image_transparency: f32,
	image_color3:       datatypes.Color3,
	image_rect_offset:  datatypes.Vector2,
	image_rect_size:    datatypes.Vector2,
	resample_mode:      enums.ResampleMode,
	scale_type:         enums.ScaleType,
	slice_center:       datatypes.Rect,
	slice_scale:        f32,
	tile_size:          datatypes.UDim2,
	tile_offset:        datatypes.Vector2,
}
ImageLabel_Init :: proc() -> ImageLabel {
	gui := GuiObject_Init()
	gui.object.class = &ImageLabel_Class
	return ImageLabel {
		gui_object = gui,
		image = "",
		owned_image = "",
		stored_image = nil,
		image_transparency = 0,
		image_color3 = datatypes.Color3{R = 1, G = 1, B = 1},
		image_rect_offset = datatypes.Vector2{X = 0, Y = 0},
		image_rect_size = datatypes.Vector2{X = 0, Y = 0},
		resample_mode = .Default,
		scale_type = .Stretch,
		slice_center = datatypes.Rect{},
		slice_scale = 1,
		tile_size = datatypes.UDim2{X_Scale = 1, Y_Scale = 1},
	}
}
ImageLabel_Find_Class_Icon :: proc(name: string) -> ([]u8, bool) {
	for file in IMAGE_LABEL_CLASS_ICONS {
		if file.name == name {
			return file.data, true
		}
	}
	return nil, false
}
ImageLabel_Find_Global_Icon :: proc(name: string) -> ([]u8, bool) {
	for file in IMAGE_LABEL_GLOBAL_ICONS {
		if file.name == name {
			return file.data, true
		}
	}
	return nil, false
}
ImageLabel_Resolve_Default_Builtin_Image :: proc(path: string) -> ([]u8, bool) {
	if strings.has_prefix(path, BUILTIN_ICON_PREFIX) {
		name := path[len(BUILTIN_ICON_PREFIX):]
		return ImageLabel_Find_Class_Icon(name)
	}
	if strings.has_prefix(path, BUILTIN_GLOBAL_ICON_PREFIX) {
		name := path[len(BUILTIN_GLOBAL_ICON_PREFIX):]
		return ImageLabel_Find_Global_Icon(name)
	}
	return nil, false
}
ImageLabel_Resolve_Builtin_Image :: proc(path: string) -> ([]u8, bool) {
	if data, found := IconPack_Resolve(path); found {return data, true}
	return ImageLabel_Resolve_Default_Builtin_Image(path)
}

ImageLabel_Refresh_Icon_Pack :: proc(label: ^ImageLabel) {
	if label.editable_image == nil &&
	   IconPack_Is_URI(label.image) &&
	   label.icon_pack_revision != IconPack_Revision() {
		ImageLabel_Load_Image(label, label.image)
	}
}

ImageLabel_Destroy_Stored_Image :: proc(image_label: ^ImageLabel) {
	if image_label == nil {
		return
	}
	if image_label.aseprite_playback != nil {
		aseprite_image_destroy(image_label.aseprite_playback)
		image_label.aseprite_playback = nil
		image_label.stored_image = nil
	}
	image_label.animated_source = false
	if image_label.stored_image != nil {
		kineffi.Kine_Skia_Image_Destroy(image_label.stored_image)
		image_label.stored_image = nil
	}
}
ImageLabel_Load_Image :: proc(image_label: ^ImageLabel, path: string) {
	if image_label == nil {
		return
	}
	ImageLabel_Destroy_Stored_Image(image_label)
	image_label.icon_pack_revision = IconPack_Revision()
	if len(path) == 0 {
		return
	}
	if strings.has_prefix(path, "builtin://") {
		if override, found := IconPack_Resolve(path); found {
			image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
				raw_data(override),
				uintptr(len(override)),
			)
			if image_label.stored_image != nil {return}
		}
		data, found := ImageLabel_Resolve_Default_Builtin_Image(path)
		if !found || len(data) == 0 {return}
		if ImageLabel_Load_Animated_Bytes(image_label, transmute([]u8)data) {return}
		image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
			&data[0],
			uintptr(len(data)),
		)
		return
	}
	if strings.has_prefix(path, RUNTIME_IMAGE_PREFIX) {
		data, found := ImageLabel_Find_Runtime_Image(path)
		if !found || len(data) == 0 {
			return
		}
		if ImageLabel_Load_Animated_Bytes(image_label, transmute([]u8)data) {return}
		image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
			raw_data(data),
			uintptr(len(data)),
		)
		return
	}
	DATA_SVG_PREFIX :: "data:image/svg+xml;utf8,"
	if strings.has_prefix(path, DATA_SVG_PREFIX) {
		data := path[len(DATA_SVG_PREFIX):]
		if len(data) == 0 {return}
		if ImageLabel_Load_Animated_Bytes(image_label, transmute([]u8)data) {return}
		image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
			raw_data(data),
			uintptr(len(data)),
		)
		return
	}
	if data, found := assetstore.Resolve_Bytes(path); found {
		if len(data) == 0 {
			return
		}
		if ImageLabel_Load_Animated_Bytes(image_label, transmute([]u8)data) {return}
		image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
			raw_data(data),
			uintptr(len(data)),
		)
		return
	}
	if cached, found := ImageLabel_Resolve_Cached_Roblox_Image(path); found {
		defer delete(cached)
		if ImageLabel_Load_Animated_Bytes(image_label, cached) {return}
		image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromMemory(
			raw_data(cached),
			uintptr(len(cached)),
		)
		if image_label.stored_image != nil {return}
	}
	when ODIN_OS == .JS {
		if strings.has_prefix(path, "rbxassetid://") ||
		   strings.has_prefix(path, "http://") ||
		   strings.has_prefix(path, "https://") {
			cpath := strings.clone_to_cstring(path)
			image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromFile(cpath)
			delete(cpath)
			return
		}
	}
	if assetstore.Is_Uri(path) {
		assetstore.Report_Missing_Asset(path, "ImageLabel image")
		return
	}
	if strings.has_prefix(path, "rbxassetid://") || strings.has_prefix(path, "rbxasset://") {
		assetstore.Report_Missing_Asset(path, "ImageLabel image")
		return
	}
	format := animated_path_format(path)
	if format != "" {
		image_label.animated_source = true
		if format == "aseprite" {
			resolved := assetstore.Resolve_Path(path)
			defer delete(resolved)
			data, found := assetstore.Read_Asset_File(resolved)
			defer delete(data)
			if found {ImageLabel_Load_Animated_Bytes(image_label, data)}
			return
		}
	}
	cpath := assetstore.Resolve_C_Path(path)
	if cpath == nil {return}
	image_label.stored_image = kineffi.Kine_Skia_Image_LoadFromFile(cpath)
	delete(cpath)
}
ImageLabel_Unbind_Editable :: proc(label: ^ImageLabel) {
	if label == nil || label.editable_image == nil {return}
	old := label.editable_image
	i := 0
	for i < len(old.attached_labels) {
		if old.attached_labels[i] == label {
			old.attached_labels[i] = old.attached_labels[len(old.attached_labels) - 1]
			resize(&old.attached_labels, len(old.attached_labels) - 1)
		} else {
			i += 1
		}
	}
	label.editable_image = nil
}

ImageLabel_Set_Editable :: proc(label: ^ImageLabel, source: ^EditableImage) {
	if label == nil || label.editable_image == source {return}
	ImageLabel_Unbind_Editable(label)
	if source == nil {return}
	label.editable_image = source
	append(&source.attached_labels, label)
	ImageLabel_Refresh_Bound_Image(label)
}

ImageLabel_Refresh_Bound_Image :: proc(label: ^ImageLabel) {
	if label == nil || label.editable_image == nil {return}
	ImageLabel_Destroy_Stored_Image(label)
	delete(label.owned_image)
	label.owned_image = ""
	label.image = ""
	if label.editable_image.source != "" {
		label.owned_image = assetstore.Resolve_Ugc_Asset(label.editable_image.source, .Texture)
		label.image = label.owned_image
		ImageLabel_Load_Image(label, label.image)
	}
	gui_invalidate_draw(&label.object)
	surfacegui_mark_dirty_for(&label.object)
	Gui_Render_Mark_Dirty()
}

ImageLabel_Set_Image :: proc(image_label: ^ImageLabel, path: string) {
	if image_label == nil {
		return
	}
	had_editable := image_label.editable_image != nil
	ImageLabel_Unbind_Editable(image_label)
	if image_label.image == path && !had_editable {
		return
	}
	copy := assetstore.Resolve_Ugc_Asset(path, .Texture)
	delete(image_label.owned_image)
	image_label.owned_image = copy
	image_label.image = image_label.owned_image
	ImageLabel_Load_Image(image_label, image_label.image)
}
ImageLabel_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	image_label := new(ImageLabel)
	image_label^ = ImageLabel_Init()
	image_label.name = "ImageLabel"
	return &image_label.object
}
ImageLabel_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	image_label := cast(^ImageLabel)object
	ImageLabel_Unbind_Editable(image_label)
	ImageLabel_Destroy_Stored_Image(image_label)
	GuiObject_Free_Signals(cast(^GuiObject)object)
	delete(image_label.owned_image)
	image_label.owned_image = ""
	image_label.image = ""
	Object_Destroy(object)
	free(image_label)
}
ImageLabel_Register_Runtime_Image :: proc(id: string, data: string) -> string {
	for &asset in runtime_image_assets {
		if asset.id == id {
			delete(asset.data)
			asset.data = strings.clone(data)
			return asset.id
		}
	}
	asset := Runtime_Image_Asset {
		id   = strings.clone(id),
		data = strings.clone(data),
	}
	append(&runtime_image_assets, asset)
	return runtime_image_assets[len(runtime_image_assets) - 1].id
}
ImageLabel_Find_Runtime_Image :: proc(id: string) -> (string, bool) {
	for &asset in runtime_image_assets {
		if asset.id == id {
			return asset.data, true
		}
	}
	return "", false
}
Texture_Resolve_Bytes :: proc(path: string) -> ([]u8, bool) {
	if strings.has_prefix(path, RUNTIME_IMAGE_PREFIX) {
		data, found := ImageLabel_Find_Runtime_Image(path)
		return transmute([]u8)data, found
	}
	return assetstore.Resolve_Bytes(path)
}
ImageLabel_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	image_label := cast(^ImageLabel)object
	switch key {
	case "Image":
		if image_label.editable_image != nil {
			Push_Object(L, &image_label.editable_image.object)
		} else {
			vm.PushString(L, image_label.image)
		}
	case "ImageContent":
		if datatype_registry == nil {return false}
		datatypes.Push_Content(L, datatype_registry, datatypes.Content_From_URI(image_label.image))
	case "IsLoaded":
		source := image_label.editable_image
		vm.PushBoolean(
			L,
			image_label.stored_image != nil || (source != nil && source.source == ""),
		)
	case "ImageTransparency":
		vm.PushNumber(L, f64(image_label.image_transparency))
	case "ImageColor3":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, image_label.image_color3)
	case "ImageRectOffset":
		if datatype_registry == nil {return false}
		datatypes.Push_Vector2(L, datatype_registry, image_label.image_rect_offset)
	case "ImageRectSize":
		if datatype_registry == nil {return false}
		datatypes.Push_Vector2(L, datatype_registry, image_label.image_rect_size)
	case "ResampleMode":
		if enum_registry == nil {return false}
		enums.Push_Item_By_Value(L, enum_registry, "ResampleMode", i64(image_label.resample_mode))
	case "ScaleType":
		if enum_registry == nil {return false}
		enums.Push_Item_By_Value(L, enum_registry, "ScaleType", i64(image_label.scale_type))
	case "SliceCenter":
		if datatype_registry == nil {return false}
		datatypes.Push_Rect(L, datatype_registry, image_label.slice_center)
	case "SliceScale":
		vm.PushNumber(L, f64(image_label.slice_scale))
	case "TileSize":
		if datatype_registry == nil {return false}
		datatypes.Push_UDim2(L, datatype_registry, image_label.tile_size)
	case "TileOffset":
		if datatype_registry == nil {return false}
		datatypes.Push_Vector2(L, datatype_registry, image_label.tile_offset)
	case:
		return GuiObject_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}
ImageLabel_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	image_label := cast(^ImageLabel)object
	switch key {
	case "Image", "ImageContent":
		if key == "Image" {
			if source := object_from_argument(L, value_index); source != nil {
				if !Is_A_Class(source, &EditableImage_Class) {
					_ = vm.RaiseError(L, "expected an Image instance or an image URI")
					return true
				}
				ImageLabel_Set_Editable(image_label, cast(^EditableImage)source)
				return true
			}
		}
		if datatype_registry != nil &&
		   vm.IsUserdataType(L, value_index, &datatype_registry.content) {
			content := datatypes.Arg_Content(L, value_index, datatype_registry)
			ImageLabel_Set_Image(image_label, content.uri)
		} else if key == "Image" {
			ImageLabel_Set_Image(image_label, vm.ArgString(L, value_index))
		} else {
			_ = vm.RaiseError(L, "expected Content")
		}
	case "IsLoaded":
		_ = vm.RaiseError(L, "IsLoaded is read-only")
	case "ImageTransparency":
		image_label.image_transparency = clamp(f32(vm.ArgNumber(L, value_index)), 0, 1)
	case "ImageColor3":
		if datatype_registry == nil {return false}
		image_label.image_color3 = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "ImageRectOffset":
		if datatype_registry == nil {return false}
		image_label.image_rect_offset = datatypes.Arg_Vector2(L, value_index, datatype_registry)
	case "ImageRectSize":
		if datatype_registry == nil {return false}
		image_label.image_rect_size = datatypes.Arg_Vector2(L, value_index, datatype_registry)
	case "ResampleMode":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry)
		switch item.enum_type.name {
		case "ResampleMode":
			image_label.resample_mode = enums.ResampleMode(item.value)
		case "ResamplerMode":
			image_label.resample_mode = .Default
			if enums.ResamplerMode(item.value) == .Pixelated {
				image_label.resample_mode = .Nearest
			}
		case:
			_ = vm.RaiseError(L, "expected Enum.ResampleMode or Enum.ResamplerMode")
		}
	case "ScaleType":
		if enum_registry == nil {return false}
		image_label.scale_type = enums.ScaleType(
			enums.Arg_Item(L, value_index, enum_registry, "ScaleType").value,
		)
	case "SliceCenter":
		if datatype_registry == nil {return false}
		image_label.slice_center = datatypes.Arg_Rect(L, value_index, datatype_registry)
	case "SliceScale":
		image_label.slice_scale = max(f32(0), f32(vm.ArgNumber(L, value_index)))
	case "TileSize":
		if datatype_registry == nil {return false}
		image_label.tile_size = datatypes.Arg_UDim2(L, value_index, datatype_registry)
	case "TileOffset":
		if datatype_registry == nil {return false}
		v := datatypes.Arg_Vector2(L, value_index, datatype_registry)
		if !part2d_finite(v.X) || !part2d_finite(v.Y) {
			_ = vm.RaiseError(L, "TileOffset must be finite")
			return true
		}
		image_label.tile_offset = v
	case:
		return GuiObject_set(L, object, datatype_registry, enum_registry, key, value_index)
	}
	return true
}

ImageLabel_Draw_Image_Patch :: proc(
	label: ^ImageLabel,
	ctx: ^Class_Step_Context,
	sx, sy, sw, sh: f32,
	dx, dy, dw, dh: f32,
) {
	if sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0 {return}
	color := label.image_color3
	has_color := color.R < 0.999 || color.G < 0.999 || color.B < 0.999
	guilib.drawImageScaled(
		ctx.renderer.SkiaSurface,
		label.stored_image,
		sx,
		sy,
		sw,
		sh,
		dx,
		dy,
		dw,
		dh,
		0,
		0,
		i32(enums.ScaleType.Stretch),
		i32(label.resample_mode),
		color,
		has_color,
		label.image_transparency,
	)
}
ImageLabel_Draw_Sliced :: proc(
	label: ^ImageLabel,
	ctx: ^Class_Step_Context,
	dest: guilib.Rect,
) -> bool {
	if label == nil || label.stored_image == nil {return false}
	image_width := f32(kineffi.Kine_Skia_Image_GetWidth(label.stored_image))
	image_height := f32(kineffi.Kine_Skia_Image_GetHeight(label.stored_image))
	sx := clamp(f32(label.image_rect_offset.X), f32(0), image_width)
	sy := clamp(f32(label.image_rect_offset.Y), f32(0), image_height)
	sw := f32(label.image_rect_size.X)
	sh := f32(label.image_rect_size.Y)
	if sw <= 0 {sw = image_width - sx}
	if sh <= 0 {sh = image_height - sy}
	sw = min(sw, image_width - sx)
	sh = min(sh, image_height - sy)
	if sw <= 0 || sh <= 0 {return false}
	left := clamp(f32(label.slice_center.Min.X), f32(0), sw)
	top := clamp(f32(label.slice_center.Min.Y), f32(0), sh)
	right := clamp(f32(label.slice_center.Max.X), left, sw)
	bottom := clamp(f32(label.slice_center.Max.Y), top, sh)
	if left == 0 && top == 0 && right == 0 && bottom == 0 {return false}
	scale := max(f32(0), label.slice_scale)
	dst_left := left * scale
	dst_top := top * scale
	dst_right := (sw - right) * scale
	dst_bottom := (sh - bottom) * scale
	border_w := dst_left + dst_right
	if border_w > dest.width && border_w > 0 {
		factor := dest.width / border_w
		dst_left *= factor
		dst_right *= factor
	}
	border_h := dst_top + dst_bottom
	if border_h > dest.height && border_h > 0 {
		factor := dest.height / border_h
		dst_top *= factor
		dst_bottom *= factor
	}
	src_x := [4]f32{sx, sx + left, sx + right, sx + sw}
	src_y := [4]f32{sy, sy + top, sy + bottom, sy + sh}
	dst_x := [4]f32 {
		dest.x,
		dest.x + dst_left,
		dest.x + dest.width - dst_right,
		dest.x + dest.width,
	}
	dst_y := [4]f32 {
		dest.y,
		dest.y + dst_top,
		dest.y + dest.height - dst_bottom,
		dest.y + dest.height,
	}
	for y in 0 ..< 3 {
		for x in 0 ..< 3 {
			patch_x := src_x[x]
			patch_y := src_y[y]
			patch_w := src_x[x + 1] - patch_x
			patch_h := src_y[y + 1] - patch_y
			if x == 1 && patch_w <= 0 {
				patch_x = sx + clamp(left - 0.5, f32(0), sw - 1)
				patch_w = min(f32(1), sw)
			}
			if y == 1 && patch_h <= 0 {
				patch_y = sy + clamp(top - 0.5, f32(0), sh - 1)
				patch_h = min(f32(1), sh)
			}
			ImageLabel_Draw_Image_Patch(
				label,
				ctx,
				patch_x,
				patch_y,
				patch_w,
				patch_h,
				dst_x[x],
				dst_y[y],
				dst_x[x + 1] - dst_x[x],
				dst_y[y + 1] - dst_y[y],
			)
		}
	}
	return true
}
ImageLabel_render :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	rect, visible := GuiObject_get_rect(object, ctx)
	if !visible {
		return
	}
	image_label := cast(^ImageLabel)object
	ImageLabel_Refresh_Icon_Pack(image_label)
	if image_label.aseprite_playback != nil {
		ImageLabel_Tick_Aseprite(image_label)
		if len(image_label.aseprite_playback.images) > 1 {ctx.gui_dynamic = true}
	}
	if image_label.editable_image != nil && image_label.editable_image.source == "" {
		ctx.gui_dynamic = true
	}
	if image_label.stored_image != nil &&
	   kineffi.Kine_Skia_Image_IsAnimating(image_label.stored_image) != 0 {
		ctx.gui_dynamic = true
	}
	image_shadow := false
	should_draw := true
	blur_sigma: f32 = 0
	has_blur := false
	if image_label.stored_image != nil {
		shadow_object := Find_First_Child_Of_Class(object, "UIShadow")
		blur_filter := Find_First_Child_Of_Class(object, "BlurImageFilter")
		if shadow_object != nil {
			shadow := cast(^UIShadow)shadow_object
			if shadow.enabled && shadow.showfortext != true {
				short_edge := min(rect.width, rect.height)
				offset_x := shadow.offset.X_Scale * rect.width + shadow.offset.X_Offset
				offset_y := shadow.offset.Y_Scale * rect.height + shadow.offset.Y_Offset
				spread_x := shadow.spread.X_Scale * rect.width + shadow.spread.X_Offset
				spread_y := shadow.spread.Y_Scale * rect.height + shadow.spread.Y_Offset
				params := guilib.ShadowParams {
					offsetX   = offset_x,
					offsetY   = offset_y,
					blurSigma = max(f32(0), gui_resolve_udim(shadow.blur_radius, short_edge)),
					spread    = max(f32(0), (spread_x + spread_y) * 0.5),
					color     = shadow.color,
					alpha     = 1 - f32(shadow.transparency),
				}
				guilib.drawImageShadow(
					ctx.renderer.SkiaSurface,
					image_label.stored_image,
					rect,
					params,
				)
				image_shadow = true
			}
		}
		if blur_filter != nil {
			filter := cast(^BlurImageFilter)blur_filter
			if filter.enabled {
				blur_sigma = max(
					f32(0),
					gui_resolve_udim(filter.blur_radius, min(rect.width, rect.height)),
				)
				has_blur = true
			}
		}
	}
	GuiObject_render(object, ctx, image_shadow)
	if image_label.editable_image != nil && image_label.editable_image.source == "" {
		source := image_label.editable_image
		if source.width > 0 &&
		   source.height > 0 &&
		   len(source.pixels) == source.width * source.height * 4 {
			alpha := u8(clamp((1.0 - image_label.image_transparency) * 255.0, f32(0), f32(255)))
			kineffi.Kine_Skia_Surface_DrawPixels(
				ctx.renderer.SkiaSurface,
				raw_data(source.pixels),
				i32(source.width),
				i32(source.height),
				u32(source.width * 4),
				rect.x,
				rect.y,
				rect.width,
				rect.height,
				0,
				alpha,
			)
		}
		return
	}
	if image_label.stored_image != nil {
		motion_blur_object := Find_First_Child_Of_Class(object, "UIMotionBlur")
		motion_blur_active := false
		if motion_blur_object != nil {
			motion_blur := cast(^UIMotionBlur)motion_blur_object
			if motion_blur.enabled {
				length := gui_resolve_udim(motion_blur.length, min(rect.width, rect.height))
				if length > 0 {
					guilib.beginMotionBlur(
						ctx.renderer.SkiaSurface,
						rect,
						f32(motion_blur.angle),
						length,
					)
					motion_blur_active = true
				}
			}
		}
		rect.bgTransparency = image_label.image_transparency
		if has_blur {
			guilib.drawImageBlurred(
				ctx.renderer.SkiaSurface,
				image_label.stored_image,
				rect,
				blur_sigma,
			)
		} else if image_label.scale_type != .Slice ||
		   !ImageLabel_Draw_Sliced(image_label, ctx, rect) {
			color := image_label.image_color3
			has_color := color.R < 0.999 || color.G < 0.999 || color.B < 0.999
			src_offset := image_label.image_rect_offset
			src_size := image_label.image_rect_size
			tile_x := gui_resolve_udim(
				datatypes.UDim {
					Scale = image_label.tile_size.X_Scale,
					Offset = image_label.tile_size.X_Offset,
				},
				rect.width,
			)
			tile_y := gui_resolve_udim(
				datatypes.UDim {
					Scale = image_label.tile_size.Y_Scale,
					Offset = image_label.tile_size.Y_Offset,
				},
				rect.height,
			)
			lit :=
				len(ctx.world2d_lights) > 0 &&
				Is_A_Class(object, &Sprite2D_Class) &&
				Sprite2D_Draw_Lit(
					cast(^Sprite2D)object,
					ctx,
					rect.x,
					rect.y,
					rect.width,
					rect.height,
					tile_x,
					tile_y,
				)
			if !lit {
				guilib.drawImageScaled(
					ctx.renderer.SkiaSurface,
					image_label.stored_image,
					f32(src_offset.X),
					f32(src_offset.Y),
					f32(src_size.X),
					f32(src_size.Y),
					rect.x,
					rect.y,
					rect.width,
					rect.height,
					tile_x,
					tile_y,
					i32(enums.ScaleType.Stretch) if image_label.scale_type == .Slice else i32(image_label.scale_type),
					i32(image_label.resample_mode),
					color,
					has_color,
					image_label.image_transparency,
					3,
					1,
					image_label.tile_offset.X,
					image_label.tile_offset.Y,
				)
			}
		}
		if motion_blur_active {
			guilib.endMotionBlur(ctx.renderer.SkiaSurface)
		}
	}
}

ImageLabel_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ImageLabel)source
	dst := cast(^ImageLabel)destination
	ImageLabel_Unbind_Editable(dst)
	ImageLabel_Destroy_Stored_Image(dst)
	delete(dst.owned_image)
	dst.owned_image = strings.clone(src.image)
	dst.image = dst.owned_image
	dst.image_transparency = src.image_transparency
	dst.image_color3 = src.image_color3
	dst.image_rect_offset = src.image_rect_offset
	dst.image_rect_size = src.image_rect_size
	dst.resample_mode = src.resample_mode
	dst.scale_type = src.scale_type
	dst.slice_center = src.slice_center
	dst.slice_scale = src.slice_scale
	dst.tile_size = src.tile_size
	dst.tile_offset = src.tile_offset
	ImageLabel_Load_Image(dst, dst.image)
	if src.editable_image != nil {
		ImageLabel_Set_Editable(dst, src.editable_image)
	}
}
Register_ImageLabel :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ImageLabel_Class,
		ImageLabel_construct,
		ImageLabel_destroy,
		get = ImageLabel_get,
		set = ImageLabel_set,
		clone = ImageLabel_clone,
		properties = []string {
			"Image",
			"ImageContent",
			"IsLoaded",
			"ImageTransparency",
			"ImageColor3",
			"ImageRectOffset",
			"ImageRectSize",
			"ResampleMode",
			"ScaleType",
			"SliceCenter",
			"SliceScale",
			"TileSize",
			"TileOffset",
		},
	)
}

extends RefCounted
## Runtime-only material hints inferred from the user's imported color atlas.
## R: shallow relief, G: roughness, B: small warm lights, A: dark glazing.
## Vessel materials distinguish cabin glass from lamp lenses sharing this tile.
## Albedo is untouched.
## The per-texel work is Accel's (compiled where the platform has it).
const Accel = preload("res://native/accel.gd")

static func derive(source: Image, atlas_size: Vector2=Vector2(128,128)) -> Image:
	var width := source.get_width();var height := source.get_height()
	var pixels := source.duplicate() as Image
	if pixels.get_format()!=Image.FORMAT_RGBA8:pixels.convert(Image.FORMAT_RGBA8)
	var data := Accel.bits(pixels.get_data())
	var size := PackedFloat64Array([width,height])
	var luma: PackedFloat32Array=Accel.surface_luma(data,size)[0]
	# Infer geometry at the imported atlas's scale. A three-pixel kernel on
	# an 8x replacement would otherwise turn paint grain into rapidly changing
	# normals. Keep the sharper colour, emission and glass masks independent.
	var relief := relief_image(luma,width,height,atlas_size)
	var params := PackedFloat64Array([width,height,atlas_size.x,atlas_size.y])
	params.append_array(Accel.bits(relief.get_data()))
	# Small, compact warm islands are lamps; broad painted panels are not.
	var hints: PackedFloat32Array=Accel.surface_compose(data,params)[0]
	var result := Image.create_from_data(width,height,false,Image.FORMAT_RGBAF,hints.to_byte_array())
	# Smooth height ramps need more than eight bits: quantizing them again at
	# replacement resolution would reintroduce steps in the screen derivative.
	var enlarged := width>atlas_size.x or height>atlas_size.y
	result.convert(Image.FORMAT_RGBAH if enlarged else Image.FORMAT_RGBA8)
	result.generate_mipmaps()
	return result

static func relief_image(luma: PackedFloat32Array, width: int, height: int, atlas_size: Vector2) -> Image:
	var coarse := Image.create_from_data(width,height,false,Image.FORMAT_RF,luma.to_byte_array())
	var w := mini(width,maxi(1,roundi(atlas_size.x)))
	var h := mini(height,maxi(1,roundi(atlas_size.y)))
	if w!=width or h!=height:coarse.resize(w,h,Image.INTERPOLATE_TRILINEAR)
	var filtered: PackedFloat32Array=Accel.box_filter(Accel.bits(coarse.get_data()),PackedFloat64Array([w,h]))[0]
	var result := Image.create_from_data(w,h,false,Image.FORMAT_RF,filtered.to_byte_array())
	if w!=width or h!=height:result.resize(width,height,Image.INTERPOLATE_BILINEAR)
	return result

class_name VoxelModel
extends Resource
## A voxel building as saved by tools/buildings/*.py: one byte per 10 cm voxel. Never edited by hand.
## Byte: bits 0-5 = palette index (0 = air, 63 = a window pane or wire net), bits 6-7 = soot (0-3).

enum { PLASTER, BRICK, STONE, WOOD, TILE, GLASS, METAL, CLOTH, CONCRETE }

const VOXEL := 0.1
const PANE := 63

@export var size := Vector3i.ONE
## Cell that sits at the node's origin (a corner of cell space, so it may lie between voxels).
@export var origin := Vector3.ZERO
## Everything from this layer up is the attic floor and the roof, which can be hidden.
@export var cut_y := 1000
## How many voxels a floor or an eave of this building may span (see VoxelGrid.unsupported).
@export var reach := 24
@export var colors := PackedColorArray()
@export var materials := PackedByteArray()
## Surface pattern drawn by assets/shaders/voxel.gdshader.
@export var patterns := PackedByteArray()
## Deflated bytes: cells (x runs fastest, then z, then y), bit rows along z, bit rows along x.
@export var data := PackedByteArray()
## Flat panes, 8 numbers each: first cell, last cell, kind (0 window, 1 wire net), voxels in it.
@export var panes := PackedInt32Array()
## Moving parts (doors, sails): models of their own with a hinge.
@export var parts: Array[VoxelModel] = []
@export var part_name := ""
## Hinge of a part, in metres from the origin of the building, and the axis it turns around.
@export var pivot := Vector3.ZERO
@export var axis := Vector3.UP


func grid() -> VoxelGrid:
	var out := VoxelGrid.new()
	out.setup(size)
	var cell_count := size.x * size.y * size.z
	var z_bytes := size.x * size.y * out.words_z * 8
	var x_bytes := size.z * size.y * out.words_x * 8
	var raw := data.decompress(cell_count + z_bytes + x_bytes, FileAccess.COMPRESSION_DEFLATE)
	out.cells = raw.slice(0, cell_count)
	out.bits_z = raw.slice(cell_count, cell_count + z_bytes).to_int64_array()
	out.bits_x = raw.slice(cell_count + z_bytes).to_int64_array()
	return out


## 64 x 1 texture: colour, and the pattern number in alpha.
func palette_texture() -> ImageTexture:
	var image := Image.create_empty(64, 1, false, Image.FORMAT_RGBA8)
	for i in colors.size():
		var color := colors[i]
		color.a8 = patterns[i]
		image.set_pixel(i, 0, color)
	return ImageTexture.create_from_image(image)

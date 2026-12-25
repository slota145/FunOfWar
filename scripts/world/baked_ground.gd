class_name BakedGround
extends Resource
## The shape and colours of a map, worked out beforehand by tools/bake_map.gd, because it takes a second or more.

## Added to every height (in voxels), so that it fits a byte.
const LIFT := 64

@export var tops: PackedByteArray
@export var kinds: PackedByteArray

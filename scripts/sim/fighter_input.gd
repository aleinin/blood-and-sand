class_name FighterInput
extends RefCounted
## One tick of intent. Humans, AI and (later) remote players all produce this.

var move := Vector2.ZERO
var yaw := 0.0
var want := ""        ## action name ("light", "dodge", ...) or a raw attack id for AI
var block := false
var hold := false     ## attack button still held
var sprint := false
var chain := false    ## AI only: link the next attack early in recovery


func pack() -> Array:
	return [move, yaw, want, block, hold, sprint]


static func unpack(a: Array) -> FighterInput:
	var i := FighterInput.new()
	i.move = (a[0] as Vector2).limit_length(1.0)
	i.yaw = a[1]
	i.want = a[2]
	i.block = a[3]
	i.hold = a[4]
	i.sprint = a[5]
	return i

class_name UserCmd
extends RefCounted
## One simulation tick of intent. The human and the bots both produce this and
## nothing else, so a network peer can later be a third producer.

var move := Vector2.ZERO  ## x = right, y = forward, length <= 1
var yaw := 0.0
var pitch := 0.0
var absorb := 0.0  ## degrees of upward recoil the player pulled down this tick
var jump := false
var crouch := false
var walk := false
var fire := false
var aim := false
var reload := false
var use := false
var seq := -1  ## network play: number of this tick, also seeds the bullet spread
var build := 0  ## index into Build.KINDS while choosing where to put something up
var slot := -1  ## inventory index to switch to, -1 = keep

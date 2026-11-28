class_name CombatZone
extends Area3D

enum Kind { HEAD, TORSO, FOREARM, SHIN }

const CONFUSE_DURATION := 2.0

@export var kind: Kind = Kind.TORSO
@export var fighter: Node

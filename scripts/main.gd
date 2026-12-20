extends Node3D

@onready var player: DriverVehicle = $Vehicle
@onready var hud: CanvasLayer = $HUD

func _process(_delta: float) -> void:
	hud.update_stats(player.speed_mps, player.distance_m, "Prototype area · not real map data")

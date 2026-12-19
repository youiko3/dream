extends AnimatedSprite2D

const ACTIVE: SpriteFrames = preload("res://DeskFX/Animations/FX_CheckpointLoop.tres")

func _on_activation_finished() -> void:
    sprite_frames = ACTIVE
    play(&"default")
    frame = 1

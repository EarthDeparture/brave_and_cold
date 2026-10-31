class_name Bear
extends Wolf
## Brown bear: same brain as the wolf (alert -> chase -> maul) but slower, much tougher, far deadlier,
## and it only bothers with you inside a shorter sight range. Reuses Wolf states; different body and numbers.


func _init() -> void:
	model_path = "res://assets/models/animals/bear_rig.glb"   # R7 bear v3: skinned, 30 bones, 12 clips
	CLIP_SPEED = {"walk": 0.63, "stalk": 0.63, "trot": 2.06, "gallop": 3.75}   # bear_anim CLIP_SPEED (gallop stride 0.60)
	RIG_LIMBS = {"bear_leg_fl": "forearm.L", "bear_leg_fr": "forearm.R", "bear_leg_bl": "shin.L",
		"bear_leg_br": "shin.R", "bear_head": "head"}
	tex_gain = 1.9
	gallop_at = 3.4
	turn_w = 0.60   # 32-frame turn clips
	lunge_d = 0.35
	part_prefix = "bear"
	death_msg = "Mauled by a bear"
	WALK_SPEED = 1.3
	TROT_SPEED = 2.8
	RUN_SPEED = 6.4
	SIGHT_RANGE = 26.0
	ALERT_TIME = 1.6
	BITE_RANGE = 2.3
	BITE_DAMAGE = 38.0
	BITE_COOLDOWN = 1.7
	GIVE_UP_DIST = 60.0
	hp = 260.0
	struggle_gain = 0.085
	body_radius = 0.9
	sate_portions = 5

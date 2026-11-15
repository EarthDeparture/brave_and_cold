extends "res://tests/visual/perf_gpu.gd"
## W19p: frame budget gate (rendered, minimised window). Five views on the shipped Quality preset with SMAA:
## GPU ms and draw calls must stay inside perf_gpu.BUDGET. Measured on Troy's GTX 1080 Ti at 1080p.
func _initialize() -> void:
	extra_args = ["budget", "base_aa=smaa", "views=deck,trail,air_hill,store,cabin_window"]
	super._initialize()

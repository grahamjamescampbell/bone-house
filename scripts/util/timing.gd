class_name Timing
extends RefCounted

## Waiting, the way the game does it.

## Waits `seconds` on a Timer node owned by `owner`. Unlike a SceneTreeTimer it stops while
## the game is paused (the Escape menu), and it simply vanishes, never resuming the caller,
## if `owner` leaves the tree. Use it as `await Timing.wait(self, 0.5)`.
static func wait(owner: Node, seconds: float) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(seconds, 0.001)
	owner.add_child(timer)
	timer.start()
	await timer.timeout
	timer.queue_free()

extends RefCounted

# Only the finger that picked up the object may move or release it.
# A physical mouse can also test phone controls without a touchscreen.
const NONE := -2
const MOUSE := -1
var _pointer := NONE


func cancel() -> void:
	_pointer = NONE


func handle(event: InputEvent, grab: Callable, move: Callable, release: Callable) -> bool:
	var id: int
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		id = event.index
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
			return false
		id = MOUSE
	else:
		return false

	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed and not event.canceled:
			if _pointer != NONE or not grab.call(event.position):
				return false
			_pointer = id
		elif id == _pointer:
			cancel()
			release.call(event.position, event.canceled)
		else:
			return false
	elif id == _pointer:
		move.call(event.position)
	else:
		return false
	return true

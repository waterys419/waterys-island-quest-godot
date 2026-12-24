extends Node
## Last intentional keyboard/pad input, including menus and exploration.
signal changed
var last_pad := false
var pad_name := ""
var pad_guid := ""
var last_confirm_key := ""

static func pad_glyph(device_name: String, guid: String) -> String:
	var name_lower := device_name.to_lower()
	# SDL GUID stores the little-endian USB vendor at byte 4.
	var vendor := guid.substr(8, 4).to_lower() if guid.length() == 32 else ""
	if vendor == "4c05" or "playstation" in name_lower or "dualshock" in name_lower or "dualsense" in name_lower or name_lower in ["ps3 controller", "ps4 controller", "ps5 controller"]:
		return "X"
	if vendor == "7e05" or "nintendo" in name_lower or "switch pro" in name_lower or "joy-con" in name_lower:
		return "B"
	return "A"

static func key_label(event: InputEventKey) -> String:
	var code := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if event.physical_keycode != 0:
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(code)
		if mapped != 0: code = mapped
	return OS.get_keycode_string(code)

func era_glyph(forward: bool) -> String:
	if not last_pad:
		return "E" if forward else "Q"
	match pad_glyph(pad_name, pad_guid):
		"X": return "R1" if forward else "L1"
		"B": return "R" if forward else "L"
		_: return "RB" if forward else "LB"


func era_pair() -> String:
	# Keyboard lists forward first. On pads show the physical left/right order.
	var first := not last_pad
	return era_glyph(first) + "/" + era_glyph(not first)


func confirm_glyph() -> String:
	if last_pad: return pad_glyph(pad_name, pad_guid)
	var labels: Array[String] = []
	for binding in InputMap.action_get_events("confirm"):
		if binding is InputEventKey: labels.append(key_label(binding))
	if last_confirm_key in labels: return last_confirm_key
	return labels[0] if not labels.is_empty() else "?"

func observe(event: InputEvent, device_name: String = "", guid: String = "") -> void:
	if event is InputEventKey:
		if not event.pressed or event.echo: return
		last_pad = false
		if event.is_action_pressed("confirm"): last_confirm_key = key_label(event)
	elif event is InputEventJoypadButton:
		if not event.pressed: return
		last_pad = true
		pad_name = device_name
		pad_guid = guid
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) < 0.55: return # Ignore idle stick drift.
		last_pad = true
		pad_name = device_name
		pad_guid = guid
	else:
		return
	changed.emit()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		observe(event, Input.get_joy_name(event.device), Input.get_joy_guid(event.device))
	else:
		observe(event)

static func face_glyph(button: int, device_name: String, guid: String) -> String:
	var south := pad_glyph(device_name, guid)
	var labels := ["A","B","X","Y"]
	if south == "X": labels = ["X","O","Square","Triangle"]
	elif south == "B": labels = ["B","A","Y","X"]
	return labels[clampi(button,0,3)]

func qte_keys() -> Array[int]:
	var keys: Array[int] = []
	# Follow the current first keyboard Confirm binding; there is no rebind screen.
	for binding in InputMap.action_get_events("confirm"):
		if binding is InputEventKey:
			var code: int = binding.physical_keycode if binding.physical_keycode else binding.keycode
			if binding.physical_keycode:
				var mapped := DisplayServer.keyboard_get_keycode_from_physical(code)
				if mapped: code = mapped
			keys.append(code)
			break
	if keys.is_empty(): keys.append(KEY_Z)
	for code in [KEY_C,KEY_V,KEY_B,KEY_F,KEY_G,KEY_H,KEY_J]:
		var key := InputEventKey.new()
		key.keycode = code
		if code not in keys and not key.is_action("cancel") and not key.is_action("menu"):
			keys.append(code)
		if keys.size() == 4: break
	return keys

func qte_glyph(button: int) -> String:
	if last_pad: return face_glyph(button,pad_name,pad_guid)
	return OS.get_keycode_string(qte_keys()[clampi(button,0,3)])

func qte_button(event: InputEvent) -> int:
	if event is InputEventJoypadButton:
		return event.button_index if event.button_index in [0,1,2,3] else -1
	if event is InputEventKey:
		# All aliases of Confirm (e.g. Enter) still operate the south slot.
		if event.is_action("confirm"): return 0
		return qte_keys().find(event.keycode)
	return -1

func any_qte_pressed() -> bool:
	if Input.is_action_pressed("confirm"): return true
	for code in qte_keys():
		if Input.is_key_pressed(code): return true
	for device in Input.get_connected_joypads():
		for button in range(4):
			if Input.is_joy_button_pressed(device,button): return true
	return false


func action_pair() -> Array[String]:
	var cancel := "?"
	for binding in InputMap.action_get_events("cancel"):
		if last_pad and binding is InputEventJoypadButton:
			cancel = face_glyph(binding.button_index,pad_name,pad_guid)
			break
		if not last_pad and binding is InputEventKey:
			cancel = key_label(binding)
			break
	return [confirm_glyph(),cancel]

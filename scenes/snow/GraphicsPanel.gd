class_name GraphicsPanel
extends CanvasLayer
## Graphics settings for the snow section: Low / High presets, a switch for
## each effect, and a frame-rate readout. F2 (or the GFX button on the left
## edge, for touch) shows and hides it. Works while the game is paused.

var _panel: PanelContainer
var _fps: Label
var _quality: Array[Button] = []
var _checks: Dictionary = {}


func _ready() -> void:
	layer = 25
	name = "GraphicsPanel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)

	var toggle := Button.new()
	toggle.text = "GFX"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	toggle.position = Vector2(8, -24)
	toggle.add_theme_font_size_override("font_size", 18)
	toggle.pressed.connect(toggle_panel)
	root.add_child(toggle)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(Palette.UI_PANEL, 0.94), 16, 14.0))
	_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_panel.position = Vector2(84, -300)
	_panel.visible = false
	root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Graphics  (F2)"
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	_fps = Label.new()
	_fps.add_theme_font_size_override("font_size", 16)
	_fps.add_theme_color_override("font_color", Palette.UI_MUTED)
	box.add_child(_fps)
	var row := HBoxContainer.new()
	box.add_child(row)
	for q: int in [Graphics.Quality.LOW, Graphics.Quality.HIGH]:
		var b := Button.new()
		b.text = "Low" if q == Graphics.Quality.LOW else "High"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(Graphics.set_quality.bind(q))
		row.add_child(b)
		_quality.append(b)
	for e: StringName in Graphics.EFFECTS:
		var check := CheckBox.new()
		check.text = Graphics.LABELS[e]
		check.focus_mode = Control.FOCUS_NONE
		check.add_theme_font_size_override("font_size", 16)
		check.toggled.connect(func(on: bool) -> void: Graphics.set_effect(e, on))
		box.add_child(check)
		_checks[e] = check
	Graphics.changed.connect(_sync)
	_sync()


func toggle_panel() -> void:
	_panel.visible = not _panel.visible


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_F2:
		toggle_panel()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _panel.visible:
		var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_fps.text = "%d FPS  ·  %.1f ms process" % [Engine.get_frames_per_second(), ms]


func _sync() -> void:
	_quality[0].set_pressed_no_signal(not Graphics.is_high())
	_quality[1].set_pressed_no_signal(Graphics.is_high())
	for e: StringName in _checks:
		(_checks[e] as CheckBox).set_pressed_no_signal(Graphics.is_on(e))

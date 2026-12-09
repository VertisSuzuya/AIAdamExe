extends CanvasLayer
# Dotykové ovládání (autoload "touch_verbs"): pět poloprůhledných tlačítek
# u pravého okraje pro volbu kurzoru (1 chůze, 2 podívat se, 3 sebrat,
# 4 použít, 5 mluvit), stejně jako klávesy 1–5 (select_actions_cursor
# ve verbs_mouseicons.gd). Zobrazí se jen na zařízení s dotykovou obrazovkou.
# Vrstva 2 jako ostatní UI (víčka únavy ve vrstvě 1, kurzor 3, dialogy 4).

## Pro zkoušení na PC bez dotykové obrazovky přepni na true.
const FORCE_SHOW: bool = false

const VERBS = ["walk", "look", "pickup", "use", "talk"]
const BUTTON_SIZE: float = 96.0
const BUTTON_GAP: float = 12.0
const RIGHT_MARGIN: float = 16.0
## Horní okraj prvního tlačítka (pod hodinami vpravo nahoře).
const TOP: float = 170.0

var _buttons: Array = []
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _last_action: String = "?"
var _icons_set: bool = false


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if not (FORCE_SHOW or DisplayServer.is_touchscreen_available()):
		set_process(false)
		return
	_style_normal = _make_style(false)
	_style_selected = _make_style(true)
	for i in VERBS.size():
		var button := Button.new()
		button.position = Vector2(1920.0 - RIGHT_MARGIN - BUTTON_SIZE,
				TOP + i * (BUTTON_SIZE + BUTTON_GAP))
		button.size = Vector2(BUTTON_SIZE, BUTTON_SIZE)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_stylebox_override("pressed", _style_selected)
		button.pressed.connect(_on_button_pressed.bind(i))
		add_child(button)
		_buttons.append(button)


func _process(_delta: float) -> void:
	var verbs_menu: Node = _verbs_menu()
	var show: bool = verbs_menu != null \
			and escoria.main != null and escoria.main.current_scene is ESCRoom \
			and not get_tree().paused \
			and not _menu_open() \
			and escoria.inputs_manager != null \
			and escoria.inputs_manager.input_mode == ESCInputsManager.INPUT_ALL
	visible = show
	if not show:
		return

	# Ikony = obrázky kurzorů z verbs_menu (vznikne až se scénou hry).
	if not _icons_set:
		_icons_set = true
		for i in VERBS.size():
			var cursor: TextureRect = verbs_menu.get_node_or_null("actions/" + VERBS[i])
			if cursor:
				_buttons[i].icon = cursor.texture

	# Zvýraznit zvolenou akci (jen když se změní).
	var current: String = escoria.action_manager.current_action
	if current == _last_action:
		return
	_last_action = current
	for i in VERBS.size():
		var selected: bool = VERBS[i] == current
		var style: StyleBoxFlat = _style_selected if selected else _style_normal
		_buttons[i].add_theme_stylebox_override("normal", style)
		_buttons[i].add_theme_stylebox_override("hover", style)
		_buttons[i].modulate.a = 1.0 if selected else 0.6


func _on_button_pressed(index: int) -> void:
	var verbs_menu: Node = _verbs_menu()
	if verbs_menu:
		verbs_menu.select_actions_cursor(index)
	_last_action = "?"


func _verbs_menu() -> Node:
	var game = escoria.game_scene
	if game == null or not is_instance_valid(game) or not game.is_inside_tree():
		return null
	return game.get_node_or_null("mouse_layer/verbs_menu")


func _menu_open() -> bool:
	for path in ["ui/pause_menu", "ui/main_menu"]:
		var menu = escoria.game_scene.get_node_or_null(path)
		if menu and menu.visible:
			return true
	return false


# Pozadí ve stylu UI (barvy jako dialogy a inventář).
func _make_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.215686, 0.219608, 0.8 if selected else 0.45)
	style.border_color = Color(0.0, 0.792157, 0.803922, 1.0)
	style.set_border_width_all(4 if selected else 2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	return style

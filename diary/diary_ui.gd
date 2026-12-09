extends Control
# Kořen scény diary_ui. Panel (uzel "panel") vyjíždí zleva a zajíždí zpět
# po kliknutí na vyčnívající záložku „AIdam“ (oblast tab_rect, jezdí s panelem).
#
# Obsah bere z autoloadu diary: záložky dnů (jen dny do aktuálního),
# záznamy vybraného dne a u aktuálního dne tlačítko „Začít den znovu“
# (načte checkpoint dne, potvrzuje se druhým kliknutím).
# Záložky a tlačítko se vytváří ze skriptu, pozice jsou v exportech níže.

const DAY_NAMES = ["Pondělí", "Úterý", "Středa", "Čtvrtek", "Pátek", "Sobota", "Neděle"]
const DAY_SHORT = ["Po", "Út", "St", "Čt", "Pá", "So", "Ne"]

const INFO_TAB = 7
const INFO_TEXT = """[b]Kurzory[/b]
• Kolečko myši nebo klávesy 1–5 přepínají kurzor:
  1 chůze, 2 podívat se, 3 sebrat-prohrabat, 4 použít+věci z inventáře, 5 mluvit.
• Pravé tlačítko je rovnou využití podívání se na něco.
• Najetím na věc se kurzor sám přepne na nejvhodnější akci(stále někde může chybět).

[b]Pohyb[/b]
• Klikni, kam má Olda jít. Dvojklikem běží.
• Šipka u kurzoru znamená východ do jiného místa.

[b]Předměty[/b]
• Inventář otevřeš a zavřeš kliknutím na záložku INVENTÁŘ dole.
• Použití: zvol kurzor „použít“ (4), klikni na předmět v inventáři
  a pak na věc nebo osobu, na kterou ho chceš použít.

[b]Čas[/b]
• Čas běží jen mimo rozhovory. Každý den musíš splnit úkol a jít spát.
• Když nestihneš do 1:00, den začne znovu od rána.
• Den můžeš začít znovu i sám, tlačítkem v deníku.

[b]Ostatní[/b]
• Doporučuju si hru ukládat a pojmenovávat pro lehčí průchod hrou.
• Klik mimo diologové okno instantně dopíše momentální dialog.
• Esc otevře menu (uložení, načtení, nastavení)."""


@export var peek_width: float = 48.0      # kolik panelu zůstane vidět, když je zavřený
@export var slide_time: float = 0.35
## Záložka „AIdam“ v souřadnicích panelu, klik na ni deník otevře a zavře.
@export var tab_rect: Rect2 = Rect2(512, 70, 64, 175)

## Oblast záložek dnů a tlačítka v souřadnicích panelu (x, y, šířka, výška).
@export var tabs_rect: Rect2 = Rect2(60, 110, 405, 56)
@export var restart_rect: Rect2 = Rect2(60, 690, 405, 50)
@export var button_font_size: int = 24
## Jak dlouho čeká tlačítko „Začít den znovu“ na potvrzení (s).
@export var confirm_time: float = 3.0

@onready var panel: Control = $panel
@onready var day_label: Label = $panel/den
@onready var entries_label: RichTextLabel = $panel/MarginContainer/VBoxContainer/RichTextLabel

var _tween: Tween
var _is_open: bool = false
var _open_x: float = 0.0
var _initialized: bool = false

var _tab_buttons: Array = []
var _restart_button: Button
var _selected_day: int = 0
var _confirming: bool = false
var _confirm_left: float = 0.0
var _menus: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Zavřený panel nesmí chytat kliknutí do hry. Při otevření se přepne na Stop.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entries_label.bbcode_enabled = true
	_build_controls()
	diary.changed.connect(_refresh)
	# V hlavním a pauzovém menu se deník schová (jako hodiny v casui.gd).
	var ui: Node = get_node_or_null("../../ui")
	if ui:
		for menu_name in ["pause_menu", "main_menu"]:
			var menu: Node = ui.get_node_or_null(menu_name)
			if menu:
				_menus.append(menu)
				menu.visibility_changed.connect(_update_visibility)
	_update_visibility()
	_select_day(_current_day())
	await get_tree().process_frame
	# Otevřená pozice = tak, jak jsi panel umístil v editoru. Velikost se nemění.
	_open_x = panel.position.x
	panel.position.x = _closed_x()
	_initialized = true


func _update_visibility() -> void:
	var menu_open: bool = false
	for menu in _menus:
		if menu.visible:
			menu_open = true
	visible = not menu_open
	if menu_open and _is_open:
		_set_open(false)


func _closed_x() -> float:
	return -panel.size.x + peek_width


func _process(delta: float) -> void:
	if not _confirming:
		return
	_confirm_left -= delta
	if _confirm_left <= 0.0:
		_cancel_confirm()


func _on_tab_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		# Klik na záložku nesmí projít do hry (Olda by šel).
		get_viewport().set_input_as_handled()
		if _initialized:
			_set_open(not _is_open)


func _set_open(value: bool) -> void:
	_is_open = value
	panel.mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	_set_buttons_mouse(value)
	if value:
		# Při otevření ukázat aktuální den.
		_select_day(_current_day())
	else:
		_cancel_confirm()
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var target_x: float = _open_x if value else _closed_x()
	var t := _tween.tween_property(panel, "position:x", target_x, slide_time)
	t.set_trans(Tween.TRANS_CUBIC)
	t.set_ease(Tween.EASE_OUT)


func _build_controls() -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "day_tabs"
	tabs.position = tabs_rect.position
	tabs.size = tabs_rect.size
	tabs.add_theme_constant_override("separation", 4)
	panel.add_child(tabs)
	for i in DAY_SHORT.size():
		var button := Button.new()
		button.text = DAY_SHORT[i]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", button_font_size)
		button.pressed.connect(_select_day.bind(i))
		tabs.add_child(button)
		_tab_buttons.append(button)
		
	var info_button := Button.new()
	info_button.text = "?"
	info_button.toggle_mode = true
	info_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_button.add_theme_font_size_override("font_size", button_font_size)
	info_button.pressed.connect(_select_day.bind(INFO_TAB))
	tabs.add_child(info_button)
	_tab_buttons.append(info_button)
	
	_restart_button = Button.new()
	_restart_button.name = "restart_day"
	_restart_button.position = restart_rect.position
	_restart_button.size = restart_rect.size
	_restart_button.add_theme_font_size_override("font_size", button_font_size)
	_restart_button.pressed.connect(_on_restart_pressed)
	panel.add_child(_restart_button)
	_cancel_confirm()
	_set_buttons_mouse(false)

	# Záložka jezdí s panelem a chytá klik i u zavřeného deníku.
	var tab := Control.new()
	tab.name = "open_tab"
	tab.position = tab_rect.position
	tab.size = tab_rect.size
	tab.mouse_filter = Control.MOUSE_FILTER_STOP
	tab.gui_input.connect(_on_tab_gui_input)
	panel.add_child(tab)


# Zavřený deník nesmí chytat kliknutí do hry ani přes tlačítka.
func _set_buttons_mouse(enabled: bool) -> void:
	var filter := Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	for button in _tab_buttons:
		button.mouse_filter = filter
	_restart_button.mouse_filter = filter


func _current_day() -> int:
	if escoria.globals_manager != null and escoria.globals_manager.has("game_day"):
		return clampi(int(escoria.globals_manager.get_global("game_day")), 0, 6)
	return 0


func _select_day(day: int) -> void:
	_selected_day = INFO_TAB if day == INFO_TAB else clampi(day, 0, _current_day())
	_cancel_confirm()
	_refresh()


func _refresh() -> void:
	var today: int = _current_day()
	for i in _tab_buttons.size():
		_tab_buttons[i].disabled = i > today and i != INFO_TAB
		_tab_buttons[i].set_pressed_no_signal(i == _selected_day)

	if _selected_day == INFO_TAB:
		day_label.text = "Nápověda"
		entries_label.text = INFO_TEXT
		_restart_button.visible = false
		return

	_selected_day = mini(_selected_day, today)
	day_label.text = DAY_NAMES[_selected_day]

	var entries: Array = diary.entries_for_day(_selected_day)
	if entries.is_empty():
		entries_label.text = "[i]Zatím nic.[/i]"
	else:
		var lines: PackedStringArray = []
		for entry in entries:
			lines.append("• " + str(entry))
		entries_label.text = "\n".join(lines)

	_restart_button.visible = _selected_day == today and _can_restart()


# Restart dne jde jen ve hře, s uloženým checkpointem a když hodiny běží
# (ne v laboratoři před příchodem domů).
func _can_restart() -> bool:
	if escoria.globals_manager == null or not escoria.globals_manager.has("clock_enabled"):
		return false
	if not escoria.globals_manager.get_global("clock_enabled"):
		return false
	return FileAccess.file_exists(game_clock.CHECKPOINT_PATH)


func _on_restart_pressed() -> void:
	if not _confirming:
		_confirming = true
		_confirm_left = confirm_time
		_restart_button.text = "Opravdu? Ztratíš dnešní postup."
		return
	_cancel_confirm()
	_set_open(false)
	# Stejně jako vypršení dne v 1:00: game_clock načte checkpoint.
	escoria.globals_manager.set_global("checkpoint_load_requested", true)


func _cancel_confirm() -> void:
	_confirming = false
	if _restart_button:
		_restart_button.text = "Začít den znovu"

extends Control

# UI Elements
@onready var memory_game_label: Label
@onready var start_game_label: Label
@onready var start_button: Button

# Animation
var pulse_timer := 0.0

func _ready():
	print("MENU READY running")
	_setup_background()
	_setup_ui()

func _setup_background():
	"""Setup sky blue background color matching the game"""
	var panel := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.6, 0.8, 0.95)  # Sky blue background (same as game)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	move_child(panel, 0)  # Move to back

func _setup_ui():
	"""Setup UI elements: Memory Game label, Start Game label, and Start button"""
	# Hide/remove pre-existing UI elements
	var instruction_label = get_node_or_null("InstructionLabel")
	if instruction_label:
		instruction_label.visible = false
	
	# Hide any existing VBoxContainer content
	var existing_vbox = get_node_or_null("VBoxContainer")
	if existing_vbox:
		# Hide all children of existing VBoxContainer
		for child in existing_vbox.get_children():
			if child is Label:
				child.visible = false
			elif child is Button and child.name != "StartButton":
				child.visible = false
	
	# Find or create container
	var container := VBoxContainer.new()
	container.set_anchors_preset(Control.PRESET_CENTER)
	container.add_theme_constant_override("separation", 20)  # Reduced spacing to fit on screen
	add_child(container)
	
	# Create "Memory Game" label (big and pulsating, but sized to fit)
	memory_game_label = Label.new()
	memory_game_label.text = "Memory Game"
	memory_game_label.add_theme_font_size_override("font_size", 100)  # Slightly smaller to fit
	memory_game_label.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2))  # Dark text
	memory_game_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	memory_game_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	memory_game_label.custom_minimum_size = Vector2(0, 180)  # Reduced height to fit
	container.add_child(memory_game_label)
	
	# Create "Start Game" label (small, above button)
	start_game_label = Label.new()
	start_game_label.text = "Start Game"
	start_game_label.add_theme_font_size_override("font_size", 20)  # Small text
	start_game_label.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2))  # Dark text
	start_game_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_game_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	start_game_label.custom_minimum_size = Vector2(0, 30)  # Minimal height
	container.add_child(start_game_label)
	
	# Find start button (should exist in scene)
	start_button = get_node_or_null("StartButton")
	if not start_button:
		# If button doesn't exist, create it
		start_button = Button.new()
		start_button.text = "Start"
		start_button.custom_minimum_size = Vector2(150, 50)
		start_button.pressed.connect(_on_start_button_pressed)
		container.add_child(start_button)
	else:
		# Hide the old button and create a new one in the container
		start_button.visible = false
		# Create new button in container
		start_button = Button.new()
		start_button.name = "StartButton"
		start_button.text = "Start"
		start_button.custom_minimum_size = Vector2(150, 50)
		start_button.pressed.connect(_on_start_button_pressed)
		container.add_child(start_button)
	
	# Style the button
	_style_start_button()

func _style_start_button():
	"""Style the start button with pastel colors"""
	if not start_button:
		return
	
	var style_box := StyleBoxFlat.new()
	style_box.bg_color = Color(0.9, 0.85, 0.95)  # Light pastel purple
	style_box.border_color = Color(0.7, 0.6, 0.8)
	style_box.border_width_left = 2
	style_box.border_width_right = 2
	style_box.border_width_top = 2
	style_box.border_width_bottom = 2
	style_box.corner_radius_top_left = 8
	style_box.corner_radius_top_right = 8
	style_box.corner_radius_bottom_left = 8
	style_box.corner_radius_bottom_right = 8
	start_button.add_theme_stylebox_override("normal", style_box)
	
	var hover_style := style_box.duplicate()
	hover_style.bg_color = hover_style.bg_color.lightened(0.1)
	start_button.add_theme_stylebox_override("hover", hover_style)
	
	var pressed_style := style_box.duplicate()
	pressed_style.bg_color = pressed_style.bg_color.darkened(0.1)
	start_button.add_theme_stylebox_override("pressed", pressed_style)
	
	start_button.add_theme_font_size_override("font_size", 20)
	start_button.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2))

func _process(delta: float):
	"""Animate the Memory Game label with pulsing effect"""
	if not memory_game_label:
		return
	
	pulse_timer += delta * 2.0  # Speed of pulse
	var scale_factor := 1.0 + sin(pulse_timer) * 0.1  # Pulse between 0.9 and 1.1
	memory_game_label.add_theme_font_size_override("font_size", 100 * scale_factor)

func _on_start_button_pressed():
	"""Start the Memory Game (Module 1: Object Memory / Episodic Memory)"""
	get_tree().change_scene_to_file("res://main.tscn")

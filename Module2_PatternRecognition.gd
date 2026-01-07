# ============================================================================
# Module 2: Pattern Recognition
# ============================================================================
# Project: Cognitive Engagement Game for Alzheimer's & Dementia
# Purpose: Pattern recognition and sequence completion game
#          Designed as a cognitive engagement tool with advanced adaptive difficulty
# 
# Game Mechanics:
#   1. Player is shown a sequence of colors/shapes/objects
#   2. Player repeats or completes the pattern
#   3. Adaptive Difficulty: Automatically adjusts based on THREE factors:
#      - Accuracy (primary): Score performance
#      - Response Time (secondary): Speed of answers
#      - Frequency of Play (tertiary): Session frequency
#
# Design Principles:
#   - Accessibility: Large buttons, high contrast, minimal text
#   - Low Pressure: Encouraging feedback, no penalties
#   - Adaptive: Difficulty adjusts smoothly based on multiple factors
#   - Visual Engagement: Calm color palette, clear patterns
#   - Cognitive Target: Perirhinal cortex (object similarity), attention and recognition
#
# Technical Notes:
#   - Built with Godot 4 and GDScript
#   - Uses Node2D as base, CanvasLayer for UI
#   - State machine pattern: intro -> pattern -> response -> done
#   - Dynamic UI generation for pattern buttons
#   - Response time tracking for adaptive difficulty
#   - Session frequency tracking for engagement-based adaptation
# ============================================================================

extends Node2D

# UI Element References
@onready var vbox = $CanvasLayer/UI/MarginContainer/VBoxContainer
@onready var instruction_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/InstructionLabel
@onready var feedback_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/FeedbackLabel
@onready var next_button: Button = $CanvasLayer/UI/MarginContainer/NextButton
@onready var pattern_container: HBoxContainer = $CanvasLayer/UI/MarginContainer/VBoxContainer/CenterContainer/PatternContainer
@onready var response_container: HBoxContainer = $CanvasLayer/UI/MarginContainer/VBoxContainer/CenterContainer/ResponseContainer

# Quit button (created dynamically)
var quit_button: Button = null

# Game State Variables
var phase := "intro"  # State machine: "intro", "pattern", "response", "done"
var pattern_length := 3  # Starting pattern length (increases with difficulty)
var current_pattern := []  # Current pattern to remember
var player_response := []  # Player's response pattern
var pattern_index := 0  # Current position in pattern
var score := 0
var round_number := 0

# Response Time Tracking
var round_start_time := 0.0
var response_times := []

# Frequency of Play Tracking
var sessions_today := 0
var last_session_date := ""
var total_sessions := 0

# Adaptive Difficulty
var difficulty := 0.0  # 0.0 (easiest) to 1.0 (hardest)
var last_accuracy := 0.0
var last_avg_time := 0.0

# Color palette for patterns (calm, accessible colors per RFC)
var pattern_colors := [
	Color(0.2, 0.6, 0.9),   # Soft blue
	Color(0.9, 0.5, 0.3),   # Soft orange
	Color(0.4, 0.8, 0.4),   # Soft green
	Color(0.9, 0.7, 0.3),   # Soft yellow
	Color(0.7, 0.4, 0.8),   # Soft purple
	Color(0.8, 0.4, 0.4)    # Soft red
]

# Pattern complexity settings
var min_pattern_length := 3
var max_pattern_length := 7

# ============================================================================
# INITIALIZATION
# ============================================================================

func _ready():
	"""Initialize the module: setup UI, connect signals, show intro"""
	_load_progress()
	_update_session_tracking()
	_setup_ui_styling()
	_connect_signals()
	_show_intro()

func _setup_ui_styling():
	"""Setup UI styling for accessibility"""
	if instruction_label:
		instruction_label.add_theme_font_size_override("font_size", 36)
		instruction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _connect_signals():
	"""Connect button signals"""
	if next_button:
		if next_button.pressed.is_connected(_on_next_pressed):
			next_button.pressed.disconnect(_on_next_pressed)
		next_button.pressed.connect(_on_next_pressed)
	else:
		push_error("NextButton not found")

func _show_intro():
	"""Display introduction screen"""
	phase = "intro"
	instruction_label.text = "Pattern Recognition\n\nWatch the pattern, then repeat it!"
	feedback_label.text = ""
	if next_button:
		next_button.visible = true
		next_button.text = "Begin"
	if pattern_container:
		pattern_container.visible = false
	if response_container:
		response_container.visible = false
	if quit_button:
		quit_button.visible = false

# ============================================================================
# ADAPTIVE DIFFICULTY SYSTEM
# ============================================================================

func _clamp01(x: float) -> float:
	return max(0.0, min(1.0, x))

func _calculate_pattern_length() -> int:
	"""Calculate pattern length based on difficulty"""
	var t := _clamp01(difficulty)
	return int(round(lerp(float(min_pattern_length), float(max_pattern_length), t)))

func _update_session_tracking():
	"""Track frequency of play"""
	var current_date := Time.get_date_string_from_system()
	if last_session_date != current_date:
		sessions_today = 1
		last_session_date = current_date
	else:
		sessions_today += 1
	total_sessions += 1

func _update_difficulty_from_round():
	"""Update adaptive difficulty based on accuracy, response time, and frequency"""
	var acc: float = last_accuracy
	if acc < 0.0:
		acc = 0.0
	
	# Factor 1: Accuracy
	var accuracy_adjustment := 0.0
	if acc >= 0.8:
		accuracy_adjustment = 0.12
	elif abs(acc - 0.333) < 0.01:
		accuracy_adjustment = 0.0  # 1/3 accuracy: keep same
	elif acc < 0.333:
		accuracy_adjustment = -0.12
	elif acc < 0.5:
		accuracy_adjustment = (acc - 0.416) * 0.05
	else:
		accuracy_adjustment = (acc - 0.65) * 0.05
	
	# Factor 2: Response Time
	var time_factor := 0.0
	if last_avg_time > 0.0:
		var normalized_time: float = clamp(last_avg_time / 10.0, 0.0, 1.0)
		time_factor = (1.0 - normalized_time) * 0.3
	
	# Factor 3: Frequency
	var frequency_factor := 0.0
	if sessions_today >= 3:
		frequency_factor = 0.05
	elif sessions_today >= 2:
		frequency_factor = 0.02
	
	# Apply adjustments
	difficulty += accuracy_adjustment + time_factor + frequency_factor
	difficulty = _clamp01(difficulty)
	
	response_times.clear()

# ============================================================================
# GAME FLOW
# ============================================================================

func _start_round():
	"""Start a new round"""
	round_number += 1
	_update_session_tracking()
	pattern_length = _calculate_pattern_length()
	current_pattern.clear()
	player_response.clear()
	pattern_index = 0
	score = 0
	
	# Generate random pattern
	for i in range(pattern_length):
		current_pattern.append(randi() % pattern_colors.size())
	
	phase = "pattern"
	instruction_label.text = "Watch the pattern"
	feedback_label.text = ""
	next_button.visible = true
	next_button.text = "I'm Ready"
	
	_show_pattern()

func _show_pattern():
	"""Display the pattern to the player"""
	if not pattern_container:
		return
	
	# Clear existing pattern buttons
	for child in pattern_container.get_children():
		child.queue_free()
	
	# Create pattern buttons
	for color_index in current_pattern:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(100, 100)
		btn.disabled = true
		
		var style := StyleBoxFlat.new()
		style.bg_color = pattern_colors[color_index]
		style.corner_radius_top_left = 8
		style.corner_radius_top_right = 8
		style.corner_radius_bottom_left = 8
		style.corner_radius_bottom_right = 8
		btn.add_theme_stylebox_override("normal", style)
		
		pattern_container.add_child(btn)
	
	pattern_container.visible = true
	if response_container:
		response_container.visible = false

func _start_response():
	"""Start response phase"""
	phase = "response"
	round_start_time = Time.get_ticks_msec() / 1000.0
	pattern_index = 0
	player_response.clear()
	
	instruction_label.text = "Repeat the pattern by tapping the colors"
	feedback_label.text = ""
	next_button.visible = false
	
	if pattern_container:
		pattern_container.visible = false
	
	_show_response_buttons()

func _show_response_buttons():
	"""Show buttons for player to respond"""
	if not response_container:
		return
	
	# Clear existing buttons
	for child in response_container.get_children():
		child.queue_free()
	
	# Create response buttons (all colors available)
	for i in range(pattern_colors.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(100, 100)
		btn.name = "Color_%d" % i
		
		var style := StyleBoxFlat.new()
		style.bg_color = pattern_colors[i]
		style.border_color = Color(0.3, 0.3, 0.3)
		style.border_width_left = 2
		style.border_width_right = 2
		style.border_width_top = 2
		style.border_width_bottom = 2
		style.corner_radius_top_left = 8
		style.corner_radius_top_right = 8
		style.corner_radius_bottom_left = 8
		style.corner_radius_bottom_right = 8
		btn.add_theme_stylebox_override("normal", style)
		
		var hover_style := style.duplicate()
		hover_style.bg_color = hover_style.bg_color.lightened(0.1)
		btn.add_theme_stylebox_override("hover", hover_style)
		
		btn.pressed.connect(func(idx = i): _on_color_pressed(idx))
		response_container.add_child(btn)
	
	response_container.visible = true

func _on_color_pressed(color_index: int):
	"""Handle color button press"""
	if phase != "response":
		return
	
	player_response.append(color_index)
	
	# Check if correct
	if player_response[pattern_index] == current_pattern[pattern_index]:
		score += 1
		pattern_index += 1
		
		# Check if pattern complete
		if pattern_index >= pattern_length:
			_finish()
			return
		
		feedback_label.text = "Good! Continue..."
	else:
		# Wrong answer - show feedback and finish
		feedback_label.text = "That's okay. Nice effort!"
		pattern_index += 1
		if pattern_index >= pattern_length:
			_finish()

func _finish():
	"""Complete the round"""
	# Calculate response time
	var round_time := (Time.get_ticks_msec() / 1000.0) - round_start_time
	response_times.append(round_time)
	
	# Calculate accuracy
	var accuracy := float(score) / float(pattern_length) if pattern_length > 0 else 0.0
	last_accuracy = accuracy
	
	# Calculate average response time
	if response_times.size() > 0:
		var total_time := 0.0
		for time in response_times:
			total_time += time
		last_avg_time = total_time / float(response_times.size())
	
	_update_difficulty_from_round()
	phase = "done"
	
	# Feedback
	if accuracy >= 0.8:
		instruction_label.text = "Great job! You remembered the pattern well."
	elif accuracy >= 0.5:
		instruction_label.text = "Good work! Keep practicing."
	else:
		instruction_label.text = "Nice effort! Every try helps."
	
	feedback_label.text = ""
	next_button.visible = true
	next_button.text = "Move On"
	
	if response_container:
		response_container.visible = false
	
	_create_quit_button()

func _on_next_pressed():
	"""Handle Next button press"""
	if phase == "intro":
		_start_round()
	elif phase == "pattern":
		_start_response()
	elif phase == "done":
		_start_round()

# ============================================================================
# SAVE/LOAD SYSTEM
# ============================================================================

func _save_progress():
	"""Save progress"""
	var config = ConfigFile.new()
	config.set_value("progress", "difficulty", difficulty)
	config.set_value("progress", "last_accuracy", last_accuracy)
	config.set_value("progress", "last_avg_time", last_avg_time)
	config.set_value("progress", "sessions_today", sessions_today)
	config.set_value("progress", "last_session_date", last_session_date)
	config.set_value("progress", "total_sessions", total_sessions)
	config.set_value("progress", "round_number", round_number)
	config.save("user://module2_progress.cfg")

func _load_progress():
	"""Load progress"""
	var config = ConfigFile.new()
	if config.load("user://module2_progress.cfg") == OK:
		difficulty = config.get_value("progress", "difficulty", 0.0)
		last_accuracy = config.get_value("progress", "last_accuracy", 0.0)
		last_avg_time = config.get_value("progress", "last_avg_time", 0.0)
		sessions_today = config.get_value("progress", "sessions_today", 0)
		last_session_date = config.get_value("progress", "last_session_date", "")
		total_sessions = config.get_value("progress", "total_sessions", 0)
		round_number = config.get_value("progress", "round_number", 0)

func _create_quit_button():
	"""Create quit button"""
	if quit_button != null:
		quit_button.visible = true
		return
	
	quit_button = Button.new()
	quit_button.text = "Quit"
	quit_button.custom_minimum_size = Vector2(120, 50)
	
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.7, 0.5, 0.5)
	style.border_color = Color(0.5, 0.35, 0.35)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	quit_button.add_theme_stylebox_override("normal", style)
	
	if next_button and next_button.get_parent():
		next_button.get_parent().add_child(quit_button)
		quit_button.pressed.connect(_on_quit_pressed)

func _on_quit_pressed():
	"""Handle quit button"""
	_save_progress()
	get_tree().quit()


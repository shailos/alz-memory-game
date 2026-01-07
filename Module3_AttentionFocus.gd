# ============================================================================
# Module 3: Attention & Focus
# ============================================================================
# Project: Cognitive Engagement Game for Alzheimer's & Dementia
# Purpose: Attention and focus training - tap specific objects, ignore distractors
#          Designed as a cognitive engagement tool with advanced adaptive difficulty
# 
# Game Mechanics:
#   1. Objects appear on screen one at a time
#   2. Player taps the target object, ignores distractors
#   3. Speed is adjustable based on difficulty
#   4. Adaptive Difficulty: Automatically adjusts based on THREE factors:
#      - Accuracy (primary): Score performance
#      - Response Time (secondary): Speed of answers
#      - Frequency of Play (tertiary): Session frequency
#
# Design Principles:
#   - Accessibility: Large buttons, high contrast, minimal text
#   - Low Pressure: Encouraging feedback, no penalties, adjustable speed
#   - Adaptive: Difficulty adjusts smoothly based on multiple factors
#   - Visual Engagement: Calm color palette, clear objects
#   - Cognitive Target: Working memory, attention, context-friendly and low physical demand
#
# Technical Notes:
#   - Built with Godot 4 and GDScript
#   - Uses Node2D as base, CanvasLayer for UI
#   - State machine pattern: intro -> playing -> done
#   - Dynamic object spawning with timing based on difficulty
#   - Response time tracking for adaptive difficulty
#   - Session frequency tracking for engagement-based adaptation
# ============================================================================

extends Node2D

# UI Element References
@onready var vbox = $CanvasLayer/UI/MarginContainer/VBoxContainer
@onready var instruction_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/InstructionLabel
@onready var feedback_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/FeedbackLabel
@onready var next_button: Button = $CanvasLayer/UI/MarginContainer/NextButton
@onready var game_area: Control = $CanvasLayer/UI/MarginContainer/VBoxContainer/CenterContainer/GameArea

# Quit button (created dynamically)
var quit_button: Button = null

# Game State Variables
var phase := "intro"  # State machine: "intro", "playing", "done"
var target_object := ""  # Object to tap
var current_object: Button = null  # Currently displayed object
var objects_shown := 0  # Number of objects shown in this round
var max_objects := 10  # Objects per round (adjusts with difficulty)
var score := 0
var round_number := 0

# Response Time Tracking
var object_spawn_time := 0.0
var response_times := []

# Frequency of Play Tracking
var sessions_today := 0
var last_session_date := ""
var total_sessions := 0

# Adaptive Difficulty
var difficulty := 0.0  # 0.0 (easiest) to 1.0 (hardest)
var last_accuracy := 0.0
var last_avg_time := 0.0

# Object pool (everyday objects per RFC)
var objects_pool := [
	"Apple", "Banana", "Bread", "Egg", "Milk",
	"Cup", "Spoon", "Plate", "Bowl", "Glass",
	"Key", "Book", "Hat", "Shoe", "Sock",
	"Phone", "Ring", "Pen", "Watch", "Bag"
]

# Timing settings (speed adjusts with difficulty)
var min_time_between_objects := 3.0  # Easiest: slower
var max_time_between_objects := 1.0  # Hardest: faster
var object_display_timer := 0.0
var time_until_next := 0.0

# ============================================================================
# INITIALIZATION
# ============================================================================

func _ready():
	"""Initialize the module"""
	_load_progress()
	_update_session_tracking()
	_setup_ui_styling()
	_connect_signals()
	_show_intro()

func _setup_ui_styling():
	"""Setup UI styling"""
	if instruction_label:
		instruction_label.add_theme_font_size_override("font_size", 36)
		instruction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	
	if game_area:
		game_area.custom_minimum_size = Vector2(400, 400)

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
	instruction_label.text = "Attention & Focus\n\nTap the target object when it appears!"
	feedback_label.text = ""
	if next_button:
		next_button.visible = true
		next_button.text = "Begin"
	if game_area:
		game_area.visible = false
	if quit_button:
		quit_button.visible = false

# ============================================================================
# ADAPTIVE DIFFICULTY SYSTEM
# ============================================================================

func _clamp01(x: float) -> float:
	return max(0.0, min(1.0, x))

func _calculate_max_objects() -> int:
	"""Calculate number of objects based on difficulty"""
	var t := _clamp01(difficulty)
	return int(round(lerp(5.0, 15.0, t)))

func _calculate_time_between_objects() -> float:
	"""Calculate time between objects based on difficulty (faster = harder)"""
	var t := _clamp01(difficulty)
	return lerp(min_time_between_objects, max_time_between_objects, t)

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
		var normalized_time: float = clamp(last_avg_time / 5.0, 0.0, 1.0)  # Faster threshold for this module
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
	max_objects = _calculate_max_objects()
	objects_shown = 0
	score = 0
	time_until_next = 0.0
	object_display_timer = 0.0
	
	# Select target object
	var temp_pool := objects_pool.duplicate()
	temp_pool.shuffle()
	target_object = temp_pool[0]
	
	phase = "playing"
	instruction_label.text = "Tap the " + target_object + " when you see it!"
	feedback_label.text = ""
	next_button.visible = false
	
	if game_area:
		game_area.visible = true
	
	# Start first object immediately
	_spawn_object()

func _process(delta):
	"""Process frame updates for timing"""
	if phase != "playing":
		return
	
	object_display_timer += delta
	
	# Check if it's time to spawn next object
	if object_display_timer >= time_until_next:
		if objects_shown < max_objects:
			_spawn_object()
		else:
			# Round complete
			_finish()

func _spawn_object():
	"""Spawn a new object (target or distractor)"""
	if not game_area:
		return
	
	# Clear previous object
	if current_object:
		current_object.queue_free()
		current_object = null
	
	# Determine if this should be target or distractor
	var is_target := (randf() < 0.4)  # 40% chance of target
	
	var obj_name := ""
	if is_target:
		obj_name = target_object
	else:
		# Pick a distractor (different from target)
		var distractors := objects_pool.duplicate()
		distractors.erase(target_object)
		distractors.shuffle()
		obj_name = distractors[0]
	
	# Create object button
	current_object = Button.new()
	current_object.text = obj_name
	current_object.custom_minimum_size = Vector2(150, 150)
	current_object.add_theme_font_size_override("font_size", 24)
	
	# Style based on whether it's target or distractor
	var style := StyleBoxFlat.new()
	if is_target:
		style.bg_color = Color(0.4, 0.8, 0.4)  # Green for target
	else:
		style.bg_color = Color(0.9, 0.9, 0.9)  # Light gray for distractor
	style.border_color = Color(0.3, 0.3, 0.3)
	style.border_width_left = 3
	style.border_width_right = 3
	style.border_width_top = 3
	style.border_width_bottom = 3
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	current_object.add_theme_stylebox_override("normal", style)
	
	# Center the button
	current_object.position = Vector2(
		(game_area.size.x - current_object.custom_minimum_size.x) / 2,
		(game_area.size.y - current_object.custom_minimum_size.y) / 2
	)
	
	current_object.pressed.connect(func(): _on_object_pressed(is_target))
	game_area.add_child(current_object)
	
	objects_shown += 1
	object_spawn_time = Time.get_ticks_msec() / 1000.0
	object_display_timer = 0.0
	time_until_next = _calculate_time_between_objects()

func _on_object_pressed(is_target: bool):
	"""Handle object button press"""
	if phase != "playing" or not current_object:
		return
	
	var response_time := (Time.get_ticks_msec() / 1000.0) - object_spawn_time
	response_times.append(response_time)
	
	if is_target:
		# Correct - tapped target
		score += 1
		feedback_label.text = "Good!"
	else:
		# Wrong - tapped distractor
		feedback_label.text = "That's okay. Look for the " + target_object
	
	# Remove object immediately
	if current_object:
		current_object.queue_free()
		current_object = null

func _finish():
	"""Complete the round"""
	# Remove any remaining object
	if current_object:
		current_object.queue_free()
		current_object = null
	
	# Calculate accuracy
	var accuracy := float(score) / float(max_objects) if max_objects > 0 else 0.0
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
		instruction_label.text = "Excellent! You stayed focused."
	elif accuracy >= 0.5:
		instruction_label.text = "Good work! Keep practicing."
	else:
		instruction_label.text = "Nice effort! Every try helps."
	
	feedback_label.text = ""
	next_button.visible = true
	next_button.text = "Move On"
	
	if game_area:
		game_area.visible = false
	
	_create_quit_button()

func _on_next_pressed():
	"""Handle Next button press"""
	if phase == "intro":
		_start_round()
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
	config.save("user://module3_progress.cfg")

func _load_progress():
	"""Load progress"""
	var config = ConfigFile.new()
	if config.load("user://module3_progress.cfg") == OK:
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


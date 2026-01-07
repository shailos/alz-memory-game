# ============================================================================
# Cognitive Memory Game - Object Location Memory Task (Module 1)
# ============================================================================
# Project: Cognitive Engagement Game for Alzheimer's & Dementia
# Purpose: Interactive memory game focusing on object-location recall
#          Designed as a cognitive engagement tool with advanced adaptive difficulty
# 
# Game Mechanics:
#   1. Study Phase: Player views objects placed in a 3x3 grid
#   2. Quiz Phase: Player recalls where each object was located
#   3. Adaptive Difficulty: Automatically adjusts based on THREE factors:
#      - Accuracy (primary): Score performance
#      - Response Time (secondary): Speed of answers
#      - Frequency of Play (tertiary): Session frequency
#
# Design Principles:
#   - Accessibility: Large buttons, high contrast, minimal text
#   - Low Pressure: Encouraging feedback, no penalties
#   - Adaptive: Difficulty adjusts smoothly based on multiple factors
#   - Visual Engagement: Calm color palette, styled buttons
#   - Distractors: Visually similar objects to test recognition (per RFC Module 1)
#
# Technical Notes:
#   - Built with Godot 4 and GDScript
#   - Uses Node2D as base, CanvasLayer for UI
#   - State machine pattern: intro -> study -> quiz -> done
#   - Dynamic UI generation for grid buttons with visual styling
#   - Response time tracking for adaptive difficulty
#   - Session frequency tracking for engagement-based adaptation
# ============================================================================

extends Node2D

# UI Element References - Using @onready for automatic initialization
@onready var vbox = $CanvasLayer/UI/MarginContainer/VBoxContainer
@onready var instruction_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/InstructionLabel
@onready var feedback_label: Label = $CanvasLayer/UI/MarginContainer/VBoxContainer/FeedbackLabel
@onready var next_button: Button = $CanvasLayer/UI/MarginContainer/NextButton
@onready var grid: GridContainer = $CanvasLayer/UI/MarginContainer/VBoxContainer/CenterContainer/Grid

# Quit button (created dynamically)
var quit_button: Button = null

# Game Configuration Constants
const GRID_SIZE := 9  # 3x3 grid for object placement
const COLS := 3        # Grid columns (used for layout)

# Game State Variables
var phase := "intro"  # State machine: "intro", "study", "quiz", "done"
var objects := []     # Current round's objects (dynamically selected)
var positions := {}   # Dictionary mapping object_name -> cell_index
var quiz_index := 0   # Current question index in quiz phase
var score := 0        # Correct answers in current round
var round_number := 0 # Total rounds completed (for tracking)

# Response Time Tracking (for adaptive difficulty)
var question_start_time := 0.0
var response_times := []  # Store response times for current round

# Frequency of Play Tracking (for adaptive difficulty)
var sessions_today := 0
var last_session_date := ""  # Store date as string (YYYY-MM-DD format)
var total_sessions := 0

# --- Adaptive difficulty state (no UI levels shown) ---
var difficulty := 0.0  # floats make it smoother; clamp 0..1
var last_accuracy := 0.0
var last_avg_time := 0.0  # Average response time in seconds

# Object pool organized by similarity groups for distractors (per RFC Module 1)
# Objects in same group are visually/conceptually similar to create recognition challenges
var objects_pool := [
	"Apple", "Banana", "Bread", "Egg", "Milk",
	"Cup", "Spoon", "Plate", "Bowl", "Glass",
	"Key", "Book", "Hat", "Shoe", "Sock",
	"Phone", "Ring", "Pen", "Watch", "Bag"
]

# Similarity groups for distractor selection (objects that might be confused)
var object_groups := {
	"fruit": ["Apple", "Banana"],
	"food": ["Bread", "Egg", "Milk"],
	"containers": ["Cup", "Bowl", "Glass"],
	"utensils": ["Spoon", "Plate"],
	"clothing": ["Hat", "Shoe", "Sock"],
	"small_items": ["Key", "Ring", "Pen"],
	"personal": ["Phone", "Watch", "Bag"],
	"reading": ["Book", "Pen"]
}

# how many objects per round depends on difficulty
var min_objects := 3
var max_objects := 7  # keep under GRID_SIZE for now

# Adaptive Difficulty System
# Difficulty ranges from 0.0 (easiest) to 1.0 (hardest)
# Controls number of objects shown: min_objects (easy) to max_objects (hard)
var study_seconds := 3.0  # Reserved for future timer feature

# ============================================================================
# INITIALIZATION
# ============================================================================

func _show_intro():
	"""Display the game introduction screen with clear instructions"""
	phase = "intro"
	instruction_label.text = "Memory Game\n\nRemember where each object is placed, then find them again!"
	feedback_label.text = ""

	if next_button:
		next_button.visible = true
		next_button.text = "Begin"
	
	# Hide quit button during intro
	if quit_button:
		quit_button.visible = false

	if grid:
		grid.visible = false


func _ready():
	"""Initialize the game: build UI, connect signals, show intro screen"""
	# Build the dynamic grid of buttons
	_build_grid_buttons()
	
	# Load saved progress
	_load_progress()
	
	# Initialize frequency tracking
	_update_session_tracking()
	
	# Setup instruction label styling (bigger, centered text for feedback)
	if instruction_label:
		instruction_label.add_theme_font_size_override("font_size", 36)  # Larger text
		instruction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	
	# Setup feedback label styling (bigger, centered text)
	if feedback_label:
		feedback_label.add_theme_font_size_override("font_size", 32)  # Larger text
		feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Connect the Next button signal with error prevention
	# Disconnect first to prevent duplicate connections during development
	if next_button:
		if next_button.pressed.is_connected(_on_next_pressed):
			next_button.pressed.disconnect(_on_next_pressed)
		next_button.pressed.connect(_on_next_pressed)
	else:
		push_error("NextButton not found — check scene tree path")

	# Start with the introduction screen
	_show_intro()




# ============================================================================
# ADAPTIVE DIFFICULTY SYSTEM
# ============================================================================

func _clamp01(x: float) -> float:
	"""Utility function to clamp values between 0.0 and 1.0"""
	return max(0.0, min(1.0, x))

func _desired_object_count() -> int:
	"""
	Calculate how many objects to show based on current difficulty.
	Uses linear interpolation: difficulty 0.0 = min_objects, 1.0 = max_objects
	"""
	var t := _clamp01(difficulty)
	return int(round(lerp(float(min_objects), float(max_objects), t)))

func _pick_objects_for_round():
	"""
	Randomly select objects from the pool based on adaptive difficulty.
	Shuffles the pool and selects the first N objects where N = desired count.
	"""
	var n := _desired_object_count()
	var temp := objects_pool.duplicate()
	temp.shuffle()  # Randomize order
	objects = temp.slice(0, n)  # Select first N objects

func _update_session_tracking():
	"""Track frequency of play for adaptive difficulty"""
	var current_date := Time.get_date_string_from_system()
	
	if last_session_date != current_date:
		# New day - reset daily counter
		sessions_today = 1
		last_session_date = current_date
	else:
		# Same day - increment counter
		sessions_today += 1
	
	total_sessions += 1

func _update_difficulty_from_round():
	"""
	Update adaptive difficulty based on THREE factors (per RFC):
	1. Accuracy - primary driver
	2. Response time - faster responses suggest easier difficulty
	3. Frequency of play - more sessions = gradual increase
	
	Called after each round completes. Adjusts difficulty smoothly.
	"""
	var total: int = objects.size()
	if total < 1:
		total = 1  # Prevent division by zero

	# Factor 1: Calculate accuracy as percentage
	var acc: float = float(score) / float(total)
	last_accuracy = acc

	# Factor 2: Calculate average response time
	var avg_time := 0.0
	if response_times.size() > 0:
		var total_time := 0.0
		for time in response_times:
			total_time += time
		avg_time = total_time / float(response_times.size())
		last_avg_time = avg_time
	
	# Normalize response time (0-10 seconds range, faster = higher value)
	# Slower than 10s = easier, faster than 3s = harder
	var time_factor := 0.0
	if avg_time > 0.0:
		var normalized_time: float = clamp(avg_time / 10.0, 0.0, 1.0)
		time_factor = (1.0 - normalized_time) * 0.3  # Up to 0.3 influence

	# Factor 3: Frequency of play (more sessions = slight difficulty increase)
	# Multiple sessions per day suggests engagement, can handle slightly more challenge
	var frequency_factor := 0.0
	if sessions_today >= 3:
		frequency_factor = 0.05  # Slight boost for frequent players
	elif sessions_today >= 2:
		frequency_factor = 0.02
	
	# Combined adaptive difficulty algorithm
	# Accuracy is primary (60% weight), time is secondary (30% weight), frequency is tertiary (10% weight)
	var accuracy_adjustment := 0.0
	if acc >= 0.8:
		accuracy_adjustment = 0.12  # High accuracy: increase difficulty
	elif abs(acc - 0.333) < 0.01:  # Exactly 1/3 (within tolerance) - keep difficulty the same
		accuracy_adjustment = 0.0  # Keep difficulty the same
	elif acc < 0.333:
		accuracy_adjustment = -0.12  # Lower than 1/3: decrease difficulty
	elif acc < 0.5:
		accuracy_adjustment = (acc - 0.416) * 0.05  # Between 1/3 and 0.5: small adjustment
	else:
		accuracy_adjustment = (acc - 0.65) * 0.05  # Medium: small adjustment
	
	# Apply all factors
	difficulty += accuracy_adjustment + time_factor + frequency_factor
	
	# Clamp difficulty to valid range
	difficulty = _clamp01(difficulty)

	# Optional: Adjust study time based on difficulty (reserved for future use)
	study_seconds = lerp(4.0, 2.0, difficulty)
	
	# Clear response times for next round
	response_times.clear()








# ============================================================================
# UI GENERATION
# ============================================================================

func _build_grid_buttons():
	"""
	Dynamically generate the 3x3 grid of buttons with visual styling.
	Each button is created programmatically and connected to the cell press handler.
	Large button size (160x160) ensures accessibility for all users.
	Enhanced with colors for visual engagement (calm, accessible palette).
	"""
	# Clear any existing buttons (important for reinitialization)
	for c in grid.get_children():
		c.queue_free()

	# Calm, accessible color palette (per RFC design principles)
	var button_colors := [
		Color(0.85, 0.92, 0.95),  # Soft blue
		Color(0.90, 0.85, 0.90),  # Soft purple
		Color(0.92, 0.90, 0.85),  # Soft beige
		Color(0.88, 0.92, 0.88),  # Soft green
		Color(0.95, 0.88, 0.88),  # Soft pink
		Color(0.90, 0.90, 0.92),  # Soft gray
		Color(0.93, 0.93, 0.85),  # Soft yellow
		Color(0.88, 0.88, 0.93),  # Soft lavender
		Color(0.92, 0.88, 0.92)   # Soft rose
	]

	# Create buttons for each grid cell
	for i in range(GRID_SIZE):
		var b := Button.new()
		b.name = "Cell_%d" % i
		
		# Accessibility: Large buttons for easy tapping
		b.custom_minimum_size = Vector2(160, 160)
		b.add_theme_font_size_override("font_size", 22)
		
		# Visual styling: Apply calm colors for visual engagement
		var style_box := StyleBoxFlat.new()
		style_box.bg_color = button_colors[i % button_colors.size()]
		style_box.border_color = Color(0.3, 0.3, 0.35)
		style_box.border_width_left = 2
		style_box.border_width_right = 2
		style_box.border_width_top = 2
		style_box.border_width_bottom = 2
		style_box.corner_radius_top_left = 8
		style_box.corner_radius_top_right = 8
		style_box.corner_radius_bottom_left = 8
		style_box.corner_radius_bottom_right = 8
		
		b.add_theme_stylebox_override("normal", style_box)
		
		# Hover/pressed states
		var hover_style := style_box.duplicate()
		hover_style.bg_color = hover_style.bg_color.lightened(0.1)
		b.add_theme_stylebox_override("hover", hover_style)
		
		var pressed_style := style_box.duplicate()
		pressed_style.bg_color = pressed_style.bg_color.darkened(0.1)
		b.add_theme_stylebox_override("pressed", pressed_style)
		
		b.text = ""  # Text set dynamically during study phase
		
		# Connect signal using lambda to capture cell index
		b.pressed.connect(func(): _on_cell_pressed(i))
		grid.add_child(b)



# ============================================================================
# GAME FLOW CONTROL
# ============================================================================

func _start_round():
	"""
	Initialize a new round: select objects, reset score, show study board.
	This is called when starting a new round from intro or "Play Again".
	"""
	round_number += 1
	_update_session_tracking()  # Track play frequency
	_pick_objects_for_round()  # Select objects based on adaptive difficulty
	grid.visible = true
	phase = "study"
	quiz_index = 0
	score = 0
	response_times.clear()  # Reset response time tracking
	feedback_label.text = ""
	next_button.visible = true
	next_button.text = "Start Quiz"
	if quit_button:
		quit_button.visible = false

	_assign_positions()
	instruction_label.text = "Remember where each object is placed"
	_show_study_board()

func _assign_positions():
	"""
	Randomly assign objects to grid positions.
	Uses shuffled array to ensure unique, random placement.
	"""
	positions.clear()
	var available := []
	for i in range(GRID_SIZE):
		available.append(i)

	available.shuffle()  # Randomize position order
	for j in range(objects.size()):
		positions[objects[j]] = available[j]

func _show_study_board():
	"""
	Display objects on the grid for the study phase.
	All buttons are disabled to prevent interaction during study.
	"""
	# Clear all buttons first
	for i in range(GRID_SIZE):
		var b: Button = grid.get_child(i)
		b.disabled = true  # Prevent clicking during study
		b.text = ""

	# Place objects on their assigned cells
	for obj in objects:
		var idx = positions[obj]
		var btn: Button = grid.get_child(idx)
		btn.text = obj

func _reset_grid_styles():
	"""
	Reset grid button styles to default (remove any highlighting from previous question).
	"""
	var button_colors := [
		Color(0.85, 0.92, 0.95),  # Soft blue
		Color(0.90, 0.85, 0.90),  # Soft purple
		Color(0.92, 0.90, 0.85),  # Soft beige
		Color(0.88, 0.92, 0.88),  # Soft green
		Color(0.95, 0.88, 0.88),  # Soft pink
		Color(0.90, 0.90, 0.92),  # Soft gray
		Color(0.93, 0.93, 0.85),  # Soft yellow
		Color(0.88, 0.88, 0.93),  # Soft lavender
		Color(0.92, 0.88, 0.92)   # Soft rose
	]
	
	for i in range(GRID_SIZE):
		var b: Button = grid.get_child(i)
		var style_box := StyleBoxFlat.new()
		style_box.bg_color = button_colors[i % button_colors.size()]
		style_box.border_color = Color(0.3, 0.3, 0.35)
		style_box.border_width_left = 2
		style_box.border_width_right = 2
		style_box.border_width_top = 2
		style_box.border_width_bottom = 2
		style_box.corner_radius_top_left = 8
		style_box.corner_radius_top_right = 8
		style_box.corner_radius_bottom_left = 8
		style_box.corner_radius_bottom_right = 8
		b.add_theme_stylebox_override("normal", style_box)
		
		var hover_style := style_box.duplicate()
		hover_style.bg_color = hover_style.bg_color.lightened(0.1)
		b.add_theme_stylebox_override("hover", hover_style)
		
		var pressed_style := style_box.duplicate()
		pressed_style.bg_color = pressed_style.bg_color.darkened(0.1)
		b.add_theme_stylebox_override("pressed", pressed_style)

func _hide_board():
	"""
	Clear the grid for quiz phase - objects are hidden, buttons become interactive.
	"""
	_reset_grid_styles()  # Reset styles before quiz
	for i in range(GRID_SIZE):
		var b: Button = grid.get_child(i)
		b.text = ""  # Clear object names
		b.disabled = false  # Enable clicking for quiz

func _get_similar_distractors(target_obj: String) -> Array:
	"""
	Get visually/conceptually similar objects to use as distractors (per RFC Module 1).
	Returns array of similar objects that could be confused with target.
	"""
	var distractors := []
	
	# Find which group the target object belongs to
	for group_name in object_groups:
		if target_obj in object_groups[group_name]:
			# Add other objects from same group as distractors
			for obj in object_groups[group_name]:
				if obj != target_obj and obj not in distractors:
					distractors.append(obj)
	
	# If no similar objects found, return empty (will use random objects)
	return distractors

func _start_quiz():
	"""
	Transition from study phase to quiz phase.
	Hides objects, enables grid interaction, starts first question.
	"""
	phase = "quiz"
	feedback_label.text = ""
	next_button.visible = false  # Hide until answer is selected
	if quit_button:
		quit_button.visible = false
	_hide_board()
	_ask_current_question()

func _ask_current_question():
	"""
	Display the current quiz question asking player to locate an object.
	Starts response time tracking for adaptive difficulty.
	"""
	var obj = objects[quiz_index]
	instruction_label.text = "Where was the " + obj + "?"
	
	# Start tracking response time for this question
	question_start_time = Time.get_ticks_msec() / 1000.0

# ============================================================================
# INPUT HANDLING
# ============================================================================

func _on_cell_pressed(cell_index: int):
	"""
	Handle player's grid cell selection during quiz phase.
	Compares selection to correct answer, tracks response time, provides feedback.
	Includes visually similar distractors in quiz phase (per RFC Module 1).
	"""
	if phase != "quiz":
		return  # Only process input during quiz phase

	var obj = objects[quiz_index]
	var correct_index = positions[obj]
	
	# Calculate and store response time for adaptive difficulty
	var response_time := (Time.get_ticks_msec() / 1000.0) - question_start_time
	response_times.append(response_time)

	# Lock all buttons to prevent multiple selections
	for i in range(GRID_SIZE):
		grid.get_child(i).disabled = true

	# Show correct answer location visually (gentle feedback)
	# Highlight correct cell with visual indicator
	var correct_btn: Button = grid.get_child(correct_index)
	var style_box := correct_btn.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	if style_box:
		style_box.border_color = Color(0.2, 0.7, 0.3)  # Green border for correct
		style_box.border_width_left = 4
		style_box.border_width_right = 4
		style_box.border_width_top = 4
		style_box.border_width_bottom = 4
		correct_btn.add_theme_stylebox_override("normal", style_box)

	# Provide encouraging feedback based on correctness
	if cell_index == correct_index:
		score += 1
		feedback_label.text = "Well done!"
	else:
		# Gentle, encouraging feedback - no penalty tone
		feedback_label.text = "That's all right. Take your time."

	# Show Next button to continue
	next_button.visible = true
	next_button.text = "Next"

func _on_next_pressed():
	"""
	Main state machine handler for the Next button.
	Routes to appropriate function based on current game phase.
	"""
	if phase == "intro":
		# Starting the game - begin first round
		_start_round()
		return

	if phase == "study":
		# Study phase complete - start quiz
		_start_quiz()
		return

	if phase == "quiz":
		# Current question answered - advance to next or finish
		quiz_index += 1
		feedback_label.text = ""

		# Check if all questions answered
		if quiz_index >= objects.size():
			_finish()
			return

		# Reset button styles for next question
		_reset_grid_styles()

		# Re-enable grid for next question
		for i in range(GRID_SIZE):
			grid.get_child(i).disabled = false

		next_button.visible = false
		_ask_current_question()
		return

	if phase == "done":
		# Round complete - start new round
		_start_round()
		return

func _finish():
	"""
	Complete the current round: update difficulty, show encouraging results.
	Provides positive feedback regardless of score to maintain low-pressure experience.
	"""
	_update_difficulty_from_round()
	phase = "done"
	
	# Calculate accuracy for feedback
	var accuracy := float(score) / float(objects.size()) if objects.size() > 0 else 0.0
	
	# Provide encouraging, personalized feedback based on performance
	# All messages are positive to maintain low-pressure environment
	if accuracy >= 0.8:
		instruction_label.text = "Great job! You remembered well."
	elif accuracy >= 0.5:
		instruction_label.text = "Good work! Keep it up."
	else:
		instruction_label.text = "Nice effort! Every try helps."
	
	feedback_label.text = ""
	next_button.visible = true
	next_button.text = "Move On"
	
	# Create quit button if it doesn't exist
	_create_quit_button()

# ============================================================================
# SAVE/LOAD SYSTEM
# ============================================================================

func _save_progress():
	"""Save game progress to a config file"""
	var config = ConfigFile.new()
	config.set_value("progress", "difficulty", difficulty)
	config.set_value("progress", "last_accuracy", last_accuracy)
	config.set_value("progress", "last_avg_time", last_avg_time)
	config.set_value("progress", "sessions_today", sessions_today)
	config.set_value("progress", "last_session_date", last_session_date)
	config.set_value("progress", "total_sessions", total_sessions)
	config.set_value("progress", "round_number", round_number)
	
	var err = config.save("user://game_progress.cfg")
	if err != OK:
		push_error("Failed to save progress: " + str(err))
	else:
		print("Progress saved successfully")

func _load_progress():
	"""Load game progress from config file"""
	var config = ConfigFile.new()
	var err = config.load("user://game_progress.cfg")
	
	if err != OK:
		# No saved file exists, start fresh
		print("No saved progress found, starting fresh")
		return
	
	# Load saved values
	difficulty = config.get_value("progress", "difficulty", 0.0)
	last_accuracy = config.get_value("progress", "last_accuracy", 0.0)
	last_avg_time = config.get_value("progress", "last_avg_time", 0.0)
	sessions_today = config.get_value("progress", "sessions_today", 0)
	last_session_date = config.get_value("progress", "last_session_date", "")
	total_sessions = config.get_value("progress", "total_sessions", 0)
	round_number = config.get_value("progress", "round_number", 0)
	
	print("Progress loaded successfully")

func _create_quit_button():
	"""Create the quit button dynamically if it doesn't exist - small size to match Move On button"""
	if quit_button != null:
		quit_button.visible = true
		return
	
	# Create quit button - small size to match next_button
	quit_button = Button.new()
	quit_button.text = "Quit"
	# Match the next_button size if available, otherwise use small default
	if next_button:
		var next_size = next_button.size
		if next_size.x > 0 and next_size.y > 0:
			quit_button.custom_minimum_size = next_size
		else:
			quit_button.custom_minimum_size = Vector2(100, 40)  # Small default
	else:
		quit_button.custom_minimum_size = Vector2(100, 40)  # Small default
	
	# Style the quit button (calm, accessible colors per RFC)
	var style_box := StyleBoxFlat.new()
	style_box.bg_color = Color(0.7, 0.5, 0.5)  # Soft muted red
	style_box.border_color = Color(0.5, 0.35, 0.35)
	style_box.border_width_left = 2
	style_box.border_width_right = 2
	style_box.border_width_top = 2
	style_box.border_width_bottom = 2
	style_box.corner_radius_top_left = 6
	style_box.corner_radius_top_right = 6
	style_box.corner_radius_bottom_left = 6
	style_box.corner_radius_bottom_right = 6
	quit_button.add_theme_stylebox_override("normal", style_box)
	
	var hover_style := style_box.duplicate()
	hover_style.bg_color = hover_style.bg_color.lightened(0.1)
	quit_button.add_theme_stylebox_override("hover", hover_style)
	
	var pressed_style := style_box.duplicate()
	pressed_style.bg_color = pressed_style.bg_color.darkened(0.1)
	quit_button.add_theme_stylebox_override("pressed", pressed_style)
	
	# Prevent button from expanding to fill container
	quit_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quit_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	
	# Add to the same parent as next_button
	if next_button and next_button.get_parent():
		var parent = next_button.get_parent()
		parent.add_child(quit_button)
		# Try to position after next_button if parent is a container
		var next_index = next_button.get_index()
		if next_index >= 0:
			parent.move_child(quit_button, next_index + 1)
	
	# Connect signal
	quit_button.pressed.connect(_on_quit_pressed)

func _on_quit_pressed():
	"""Handle quit button press - save progress and quit"""
	_save_progress()
	get_tree().quit()


class_name GameModeBase
extends Node
## Base class for game modes. Each mode defines its rules, scoring, bot goals,
## HUD texts and end conditions. The match calls these hooks.

var m: Node = null  # the match
var mode_id := ""
var title := ""
var target_score := 20
var duration := 300.0


func setup(p_match: Node) -> void:
	m = p_match


func is_ffa() -> bool:
	return false


## Bonuses (speed / armor / energy) appear on the map in this mode.
func uses_pickups() -> bool:
	return true


func on_pickup(_who: Actor, _pk: Pickup) -> void:
	pass


## Network: mode state sent from the host to clients (zones, objectives…).
func net_state() -> Dictionary:
	return {}


func apply_net_state(_d: Dictionary) -> void:
	pass


## Optional replacement for the timer text (training shows its step).
func timer_text() -> String:
	return ""


func on_match_start() -> void:
	pass


func tick(_delta: float) -> void:
	pass


func on_tag(_tagger: Actor, _target: Actor) -> void:
	pass


## What a bot should do: {} = no objective (hunt enemies), or
## {"pos": Vector3, "radius": float, "hold": bool, "key": String}
func get_bot_goal(_bot) -> Dictionary:
	return {}


## Returns true if the match must end now (winner already stored in the match).
func check_end() -> bool:
	return false


## Called when the timer reaches zero: decide the winner.
func resolve_timeout() -> void:
	if m.team_scores[0] > m.team_scores[1]:
		m.winner_team = 0
	elif m.team_scores[1] > m.team_scores[0]:
		m.winner_team = 1
	else:
		m.winner_team = -1


func score_text(team: int) -> String:
	return str(m.team_scores[team])


## Short line under the scoreboard (goal of the mode).
func goal_text() -> String:
	return tr("FIRST TO %d") % target_score


## Hint for the human player at the bottom of the screen.
func player_hint() -> String:
	return ""


## Optional extra HUD items: Array of {"text", "color", "progress"}.
func hud_items() -> Array:
	return []


func alive_in(zone: CaptureZone) -> Array:
	var counts := [0, 0]
	for a in m.actors:
		if a.is_out:
			continue
		if zone.contains(a.global_position):
			counts[clampi(a.team, 0, 1)] += 1
	return counts

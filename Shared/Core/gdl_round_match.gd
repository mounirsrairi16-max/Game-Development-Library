class_name GdlRoundMatch
extends RefCounted
## Generic round-based match rules (bomb / demolition family), data driven.
##
## Two squads ("attackers" / "defenders") play a fixed number of rounds per
## half, swap sides at halftime and win by reaching the win target. A tied
## regulation score enters overtime: small blocks of rounds, sides swap every
## block, and one squad must lead by the overtime lead to win.
## A common preset is MR12: 12 rounds per half, 13 wins, 2-round lead,
## swap every 4 overtime rounds.
##
##   var m := GdlRoundMatch.new()
##   m.configure({"rounds_per_half": 12, "wins_required": 13, "overtime_lead": 2, "overtime_swap_interval": 4})
##   var r := m.record_round(true)   # squad A (the local team) won round 1
##   r["side_swap"], r["entered_overtime"], r["complete"]

signal round_recorded(result: Dictionary)
signal match_complete(winner_side: String)

const SIDE_A := "attackers"
const SIDE_B := "defenders"

var rounds_per_half: int = 1
var wins_required: int = 1
var overtime_lead: int = 1
var overtime_swap_interval: int = 1

var score_a: int = 0
var score_b: int = 0
var completed_rounds: int = 0
var is_overtime: bool = false
var is_complete: bool = false
var winner_side: String = ""


func configure(cfg: Dictionary) -> void:
	rounds_per_half = maxi(1, int(cfg.get("rounds_per_half", 1)))
	wins_required = maxi(1, int(cfg.get("wins_required", 1)))
	overtime_lead = maxi(1, int(cfg.get("overtime_lead", 1)))
	overtime_swap_interval = maxi(1, int(cfg.get("overtime_swap_interval", 1)))
	reset()


func reset() -> void:
	score_a = 0
	score_b = 0
	completed_rounds = 0
	is_overtime = false
	is_complete = false
	winner_side = ""
	round_recorded.emit(round_result())


func regulation_rounds() -> int:
	return rounds_per_half * 2


## 1-based number of the round that will be played next.
func current_round() -> int:
	return completed_rounds + 1


## The side squad A plays on for a 1-based round number.
func side_for_round(round_number: int) -> String:
	var first_half: int = rounds_per_half
	if round_number <= first_half:
		return SIDE_A
	if round_number <= regulation_rounds():
		return SIDE_B
	var overtime_round: int = round_number - regulation_rounds()
	var block: int = int((overtime_round - 1) / overtime_swap_interval)
	return SIDE_A if block % 2 == 0 else SIDE_B


func side_a() -> String:
	return side_for_round(current_round())


## Record the outcome of the current round and return the round result.
## result keys: squad_a_won, winner_side, completed_rounds, score_a, score_b,
## side_swap, entered_overtime, complete.
func record_round(squad_a_won: bool) -> Dictionary:
	if is_complete:
		push_error("GdlRoundMatch: cannot record a round after the match is complete")
		return round_result()
	if squad_a_won:
		score_a += 1
	else:
		score_b += 1
	completed_rounds += 1
	var side_before: String = side_for_round(completed_rounds)
	var entered_overtime: bool = false
	if not is_overtime:
		if score_a >= wins_required or score_b >= wins_required:
			_complete_leader()
		elif completed_rounds >= regulation_rounds():
			if score_a == score_b:
				is_overtime = true
				entered_overtime = true
			else:
				_complete_leader()
	elif absi(score_a - score_b) >= overtime_lead:
		_complete_leader()
	var result := round_result()
	result["side_swap"] = (not is_complete) and side_for_round(current_round()) != side_before
	result["entered_overtime"] = entered_overtime
	result["squad_a_won"] = squad_a_won
	result["winner_side"] = side_before if squad_a_won else _other(side_before)
	round_recorded.emit(result)
	if is_complete:
		match_complete.emit(winner_side)
	return result


## Host authority: copy the authoritative score state to a client (no signals).
func apply_network_state(current_round_number: int, p_score_a: int, p_score_b: int, p_overtime: bool, p_complete: bool) -> void:
	score_a = maxi(0, p_score_a)
	score_b = maxi(0, p_score_b)
	completed_rounds = maxi(0, current_round_number - 1)
	is_overtime = p_overtime
	is_complete = p_complete
	if is_complete:
		winner_side = SIDE_A if score_a >= score_b else SIDE_B
	else:
		winner_side = ""


func round_result() -> Dictionary:
	return {
		"squad_a_won": false,
		"winner_side": "",
		"completed_rounds": completed_rounds,
		"score_a": score_a,
		"score_b": score_b,
		"side_swap": false,
		"entered_overtime": false,
		"complete": is_complete,
	}


func _complete_leader() -> void:
	is_complete = true
	winner_side = SIDE_A if score_a > score_b else SIDE_B


static func _other(side: String) -> String:
	return SIDE_B if side == SIDE_A else SIDE_A

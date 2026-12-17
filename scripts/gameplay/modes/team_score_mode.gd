extends GameModeBase
## MODE 1 — TEAM SCORE: every tag of an opponent is one point for your team.


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "team_score"
	title = "TEAM SCORE"
	target_score = clampi(Game.team_size * 6, 15, 50)
	duration = 300.0


func on_tag(tagger: Actor, target: Actor) -> void:
	if tagger.team == target.team:
		return
	m.team_scores[tagger.team] += 1
	tagger.score += 1


func check_end() -> bool:
	for t in 2:
		if m.team_scores[t] >= target_score:
			m.winner_team = t
			return true
	return false


func player_hint() -> String:
	return tr("Tag opponents to score for your team")

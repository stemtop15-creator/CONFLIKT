extends GameModeBase
## MODE 4 — FREE FOR ALL: everyone against everyone, one shared leaderboard.


func setup(p_match: Node) -> void:
	super.setup(p_match)
	mode_id = "free_for_all"
	title = "FREE FOR ALL"
	target_score = 15
	duration = 240.0


func is_ffa() -> bool:
	return true


func on_tag(tagger: Actor, _target: Actor) -> void:
	tagger.score += 1


func check_end() -> bool:
	for a in m.actors:
		if a.score >= target_score:
			m.winner_actor = a
			return true
	return false


func resolve_timeout() -> void:
	var best: Actor = null
	var tie := false
	for a in m.actors:
		if best == null or a.score > best.score:
			best = a
			tie = false
		elif a.score == best.score:
			tie = true
	m.winner_actor = null if tie else best


func leader() -> Actor:
	var best: Actor = null
	for a in m.actors:
		if best == null or a.score > best.score:
			best = a
	return best


func score_text(team: int) -> String:
	if team == 0:
		return str(m.player.score)
	var l := leader()
	return str(l.score) if l else "0"


func player_hint() -> String:
	return tr("Everyone is an opponent — tag anyone!")

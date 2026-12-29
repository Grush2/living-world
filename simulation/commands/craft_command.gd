extends SimulationCommand

func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id)

class_name SavedSimulation
extends RefCounted

var world: WorldData
var resources: ResourceData
var registry: CharacterRegistry
var players: PlayerManager
var local_player: PlayerData
var character_generator: CharacterGenerator
var movement: PathMovementSystem
var commands: CommandProcessor
var needs: NeedsSystem
var behavior: NpcBehaviorSystem
var runner: SimulationRunner
var tutorial_flags: int = 0

class_name FactionData
extends Resource
## A faction of the "Битва баз" mode: its castle and the buildings it can build.
## Stored in data/lane/factions/*.tres.

@export var display_name: String = "Faction"
@export_multiline var description: String = ""
## Roof color of the faction's buildings.
@export var color: Color = Color(0.7, 0.7, 0.7)
## The main building: sends the basic troops every wave; the side loses when it falls.
@export var castle: BuildingData
## What the player can build (keys 1, 2, 3… in this order).
@export var buildings: Array[BuildingData] = []
## Defense towers (keys after the buildings), built on the tower line at the forest edge.
@export var towers: Array[BuildingData] = []


## Economy buildings (lumber mill, quarry, farm, forge, bank): built behind the castle.
@export var economy: Array[BuildingData] = []


## Buildings, then towers, then economy: the order of the build buttons (keys for the first 8).
func get_build_list() -> Array[BuildingData]:
	var list: Array[BuildingData] = buildings.duplicate()
	list.append_array(towers)
	list.append_array(economy)
	return list

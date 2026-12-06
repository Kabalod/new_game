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

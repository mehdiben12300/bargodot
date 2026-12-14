class_name MenuItem
extends Resource
## A drink on the menu: its price and which stock it uses.
## One .tres per drink in resources/menu/.

@export var display_name := "Drink"
## Off = not sold: guests don't order it, the register doesn't show it, and a
## glass with its recipe isn't recognised as this drink.
@export var on_menu := true
@export_enum("Coffee", "Wine", "Spirits", "Cocktails", "Soft drinks") var category := 0
@export var price := 5.0
## Stock id -> servings used, e.g. {&"gin": 1, &"tonic": 1}. Ids that are not
## stock items (hot_water) are free ingredients from the machines.
@export var recipe: Dictionary[StringName, int] = {}
## Containers it is served in; the first is the ideal one. Empty = any glass.
@export var glasses: PackedStringArray = []
## Served as a whole unopened unit (a bottle of wine) instead of in a glass.
@export var serve_bottle := false
## Minutes a guest takes to drink it.
@export var drink_minutes := 1.5

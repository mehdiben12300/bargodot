class_name StockItem
extends Resource
## Something the bar buys and serves from: a bottle of gin, a bag of coffee beans,
## a crate of tonic... One .tres per stock item in resources/stock/.
##
## Stock is counted in units (bottles, bags) and used in servings (shots,
## espresso doses). Units with a physical `item` are real objects in the bar:
## the register counts the ones on shelves/counters and in the waiter's bag, an
## order delivers new ones to the delivery area, and when the last serving of an
## opened unit is poured that object disappears. Units without `item` (milk,
## mixers) are only numbers.

@export var id: StringName = &""
@export var display_name := "Stock item"
@export_enum("Coffee", "Wine", "Spirits", "Mixers") var category := 0
## What one unit is, e.g. "bottle 70 cl", "bag 1 kg".
@export var unit_name := "bottle"
## What one serving is, e.g. "4 cl shot", "18 g dose".
@export var serving_name := "serving"
@export var servings_per_unit := 17
## Purchase price of one unit in euros.
@export var unit_cost := 15.0
## Physical unit (bottle/bag) delivered and counted in the world. Null = abstract.
@export var item: ItemData
## Starting units for abstract stock (physical stock starts with what is placed in the level).
@export var start_units := 0
## Below this many units the stock list shows the item in red.
@export var low_units := 1
## Volume of one serving poured into a glass (ml) and the liquid's colour.
@export var serving_ml := 40
@export var liquid_color := Color(0.9, 0.85, 0.7, 0.55)

extends Node
## Autoload "Economy": the bar's cash drawer, tips, stock, menu, drink recipes and
## sales. The cash register UI (ui/register/register_ui.gd) is a view on this.
##
## Stock rules (see StockItem):
##   - physical stock = bottles/bags (HoldableItems with ItemData.stock_id) anywhere
##     in the bar, plus sealed units in the waiter's bag. Each bottle keeps its own
##     servings_left: pouring (F) takes from the bottle in your hand; an empty bottle
##     stays until you throw it in the bottle bin.
##   - coffee is ground from the grinder hopper (fill it with a bag of beans).
##   - milk and mixers have no object: they are servings in the under-counter fridge.
##   - ordering pays immediately and delivers physical units to the free spots of
##     the delivery area (a PlacementSurface in group "delivery_surface").

signal money_changed(money: float)
signal tips_changed(tips: float)
signal stock_changed
signal sale_made(entry: Dictionary)

const STOCK_DIR := "res://resources/stock/"
const MENU_DIR := "res://resources/menu/"
const STOCK_GROUP := &"stock_units"
## Free ingredients from the machines (not stock): id -> [ml, colour].
const FREE := {&"hot_water": [120, Color(0.75, 0.62, 0.45, 0.25)], &"water": [180, Color(0.62, 0.8, 0.98, 0.55)]}

@export var starting_money := 1000.0

var money := 0.0
var tips := 0.0
var stock: Array[StockItem] = []
var menu: Array[MenuItem] = []
## Every sale, payment and purchase: {time, kind, text, amount}.
var ledger: Array[Dictionary] = []
var revenue := 0.0
var spent := 0.0
var drinks_sold := 0
var sold_by_item: Dictionary[String, int] = {}
## Service ratings (0..5 stars) of tables that paid.
var ratings: Array[float] = []

var _by_id: Dictionary[StringName, StockItem] = {}
var _fridge: Dictionary[StringName, int] = {}  # abstract stock: servings left


func _ready() -> void:
	add_to_group(&"economy")
	money = starting_money
	for res in _load_dir(STOCK_DIR):
		var s := res as StockItem
		if s:
			stock.append(s)
			_by_id[s.id] = s
			if s.item == null:
				_fridge[s.id] = s.start_units * s.servings_per_unit
	stock.sort_custom(func(a: StockItem, b: StockItem) -> bool:
		return a.category < b.category or (a.category == b.category and a.display_name < b.display_name))
	for res in _load_dir(MENU_DIR):
		if res is MenuItem and (res as MenuItem).on_menu:
			menu.append(res)
	menu.sort_custom(func(a: MenuItem, b: MenuItem) -> bool:
		return a.category < b.category or (a.category == b.category and a.price < b.price))


func get_stock(id: StringName) -> StockItem:
	return _by_id.get(id)


func is_fridge_item(id: StringName) -> bool:
	var s := get_stock(id)
	return s != null and s.item == null


# --- Stock levels ---------------------------------------------------------------

## Physical, non-empty units of `id` in the world.
func world_units(id: StringName) -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for node in get_tree().get_nodes_in_group(STOCK_GROUP):
		var it := node as HoldableItem
		if it and it.data and it.data.stock_id == id and not it.is_queued_for_deletion() and not it.is_empty_bottle():
			out.append(it)
	return out


## Units on hand (bottles/bags incl. opened ones, or fridge units).
func units(id: StringName) -> int:
	var s := get_stock(id)
	if s == null:
		return 0
	if s.item == null:
		return ceili(float(_fridge.get(id, 0)) / s.servings_per_unit)
	var bag := _bag()
	return world_units(id).size() + (bag.count_stock(id) if bag else 0)


## All servings on hand: bottles + bag + (for coffee) the grinder hopper.
func servings(id: StringName) -> int:
	var s := get_stock(id)
	if s == null:
		return 0
	if s.item == null:
		return _fridge.get(id, 0)
	var n := 0
	for it in world_units(id):
		n += it.servings()
	var bag := _bag()
	if bag:
		n += bag.count_stock(id) * s.servings_per_unit
	return n + (grinder_doses() if id == &"coffee_beans" else 0)


## Servings that can be used right now: coffee only from the grinder hopper,
## bottles only when they are out of the bag, fridge items as they are.
func available(id: StringName) -> int:
	if not _by_id.has(id):
		return 999  # free ingredient (hot water)
	if id == &"coffee_beans":
		return grinder_doses()
	if is_fridge_item(id):
		return _fridge.get(id, 0)
	var n := 0
	for it in world_units(id):
		n += it.servings()
	return n


func grinder_doses() -> int:
	var g := get_tree().get_first_node_in_group(&"grinder")
	return g.doses if g else 0


func can_make(ticket: Array[MenuItem]) -> bool:
	return missing_for(ticket).is_empty()


## Stock names that are short for this ticket.
func missing_for(ticket: Array[MenuItem]) -> PackedStringArray:
	var need: Dictionary[StringName, int] = {}
	for m in ticket:
		for id in m.recipe:
			need[id] = need.get(id, 0) + m.recipe[id]
	var out: PackedStringArray = []
	for id in need:
		if available(id) < need[id]:
			var s := get_stock(id)
			var label := s.display_name if s else String(id)
			out.append(label + (" (grinder)" if id == &"coffee_beans" else ""))
	return out


# --- Using stock ----------------------------------------------------------------

## Takes `amount` servings of `id` from wherever it is (grinder, opened bottles
## first, the fridge). Returns false (and takes nothing) if there isn't enough.
func consume(id: StringName, amount: int) -> bool:
	if not _by_id.has(id):
		return true
	if available(id) < amount:
		return false
	if is_fridge_item(id):
		_fridge[id] -= amount
	elif id == &"coffee_beans":
		get_tree().get_first_node_in_group(&"grinder").use_doses(amount)
	else:
		var left := amount
		var units_list := world_units(id)
		units_list.sort_custom(func(a: HoldableItem, b: HoldableItem) -> bool: return a.servings() < b.servings())
		for it in units_list:
			while left > 0 and it.servings() > 0:
				pour_out(it, 1)
				left -= 1
	stock_changed.emit()
	return true


## Takes servings out of a bottle/bag object.
func pour_out(unit: HoldableItem, amount := 1) -> void:
	unit.servings_left = maxi(unit.servings() - amount, 0)
	unit.state_changed.emit()
	stock_changed.emit()
	get_tree().call_group(&"hud", &"refresh_hands")


## F: pour one serving from `bottle` into `glass`. Returns a message.
func pour(bottle: HoldableItem, glass: HoldableItem) -> String:
	if glass.dirty:
		return "That %s is dirty: wash it first" % glass.item_name.to_lower()
	if bottle.is_empty_bottle():
		return "The bottle is empty"
	var id := bottle.data.stock_id
	if id == &"coffee_beans":
		return "Beans go in the grinder, not in a glass"
	if not glass.add_ingredient(id):
		return "The %s is full" % glass.item_name.to_lower()
	pour_out(bottle)
	var s := get_stock(id)
	return "Poured %s %s" % [s.serving_name if s else "", s.display_name.to_lower() if s else String(id)]


## Takes a fridge item (milk, tonic, cola) into a glass.
func pour_from_fridge(id: StringName, glass: HoldableItem) -> String:
	if glass.dirty:
		return "That glass is dirty: wash it first"
	if available(id) <= 0:
		return "Out of %s - order more at the register" % get_stock(id).display_name.to_lower()
	if not glass.add_ingredient(id):
		return "The %s is full" % glass.item_name.to_lower()
	consume(id, 1)
	return "Added %s" % get_stock(id).display_name.to_lower()


# --- Recipes --------------------------------------------------------------------

## Menu drink whose recipe is exactly `contents`, or null.
func identify(contents: Dictionary) -> MenuItem:
	if contents.is_empty():
		return null
	for m in menu:
		if m.serve_bottle or m.recipe.size() != contents.size():
			continue
		var same := true
		for id in m.recipe:
			if contents.get(id, 0) != m.recipe[id]:
				same = false
				break
		if same:
			return m
	return null


func drink_name(contents: Dictionary) -> String:
	if contents.size() == 1 and contents.has(&"water"):
		return "Glass of water"
	var m := identify(contents)
	if m:
		return m.display_name
	var parts: PackedStringArray = []
	for id in contents:
		var s := get_stock(id)
		var label := s.display_name.to_lower() if s else String(id).replace("_", " ")
		parts.append(label if contents[id] == 1 else "%dx %s" % [contents[id], label])
	return "Unfinished: " + ", ".join(parts)


## Recipes still possible from these contents (for hints).
func could_become(contents: Dictionary) -> Array[MenuItem]:
	var out: Array[MenuItem] = []
	for m in menu:
		if m.serve_bottle:
			continue
		var ok := true
		for id in contents:
			if m.recipe.get(id, 0) < contents[id]:
				ok = false
				break
		if ok:
			out.append(m)
	return out


func serving_volume(id: StringName) -> int:
	if FREE.has(id):
		return FREE[id][0]
	var s := get_stock(id)
	return s.serving_ml if s else 40


func volume_ml(contents: Dictionary) -> int:
	var v := 0
	for id in contents:
		v += serving_volume(id) * contents[id]
	return v


func liquid_color(contents: Dictionary) -> Color:
	var total := 0.0
	var c := Color(0, 0, 0, 0)
	for id in contents:
		var col: Color = FREE[id][1] if FREE.has(id) else (get_stock(id).liquid_color if get_stock(id) else Color(0.8, 0.8, 0.7, 0.4))
		var w := float(serving_volume(id) * contents[id])
		c += col * w
		total += w
	return c / total if total > 0.0 else Color(0.8, 0.8, 0.8, 0.3)


# --- Selling --------------------------------------------------------------------

## Quick sale at the register (walk-in, takeaway): uses stock from wherever it is.
func sell(ticket: Array[MenuItem]) -> bool:
	if ticket.is_empty() or not can_make(ticket):
		return false
	var total := 0.0
	var names: PackedStringArray = []
	for m in ticket:
		for id in m.recipe:
			consume(id, m.recipe[id])
		total += m.price
		names.append(m.display_name)
		_count_sold(m)
	revenue += total
	_add_money(total)
	var entry := _log("sale", "Walk-in: " + ", ".join(names), total)
	stock_changed.emit()
	sale_made.emit(entry)
	return true


## A table paid its bill (drinks were made and served by hand). Cash paid to
## the waiter goes into the wallet (`to_drawer` false) until it is dropped.
func receive_payment(table_label: String, items: Array[MenuItem], amount: float, tip: float, stars: float, to_drawer := true) -> void:
	for m in items:
		_count_sold(m)
	revenue += amount
	if to_drawer:
		_add_money(amount)
	tips += tip
	tips_changed.emit(tips)
	ratings.append(stars)
	var entry := _log("payment", "%s (%d drinks) + tip %s" % [table_label, items.size(), _money_text(tip)], amount)
	sale_made.emit(entry)


func average_rating() -> float:
	if ratings.is_empty():
		return 0.0
	var t := 0.0
	for r in ratings:
		t += r
	return t / ratings.size()


func _count_sold(m: MenuItem) -> void:
	drinks_sold += 1
	sold_by_item[m.display_name] = sold_by_item.get(m.display_name, 0) + 1


# --- Ordering -------------------------------------------------------------------

func max_order(id: StringName) -> int:
	var s := get_stock(id)
	if s == null or s.unit_cost <= 0.0:
		return 0
	var by_money := int(floor(money / s.unit_cost + 0.0001))
	if s.item == null:
		return by_money
	return mini(by_money, free_delivery_spots().size())


## Pays for `qty` units and delivers them. Returns how many were delivered.
func order(id: StringName, qty: int) -> int:
	var s := get_stock(id)
	if s == null:
		return 0
	qty = mini(qty, max_order(id))
	if qty <= 0:
		return 0
	if s.item == null:
		_fridge[id] = _fridge.get(id, 0) + qty * s.servings_per_unit
	else:
		var spots := free_delivery_spots()
		for i in qty:
			spots[i].spawn(load(s.item.scene_path))
	var cost := qty * s.unit_cost
	spent += cost
	_add_money(-cost)
	_log("order", "%d x %s (%s)" % [qty, s.display_name, s.unit_name], -cost)
	stock_changed.emit()
	if s.item:
		get_tree().call_group(&"hud", &"notify", "Delivery: %d x %s on the counter's left end" % [qty, s.display_name], "info")
	return qty


func free_delivery_spots() -> Array[PlacementSpot]:
	var out: Array[PlacementSpot] = []
	for surface in get_tree().get_nodes_in_group(&"delivery_surface"):
		for spot in (surface as PlacementSurface).get_spots():
			if spot.is_free() and not spot.has_meta(&"free_spot") and not (surface as PlacementSurface).spot_blocked(spot):
				out.append(spot)
	return out


func stock_value() -> float:
	var v := 0.0
	for s in stock:
		v += float(servings(s.id)) / s.servings_per_unit * s.unit_cost
	return v


# --- Helpers --------------------------------------------------------------------

func _add_money(amount: float) -> void:
	money += amount
	money_changed.emit(money)


func _money_text(v: float) -> String:
	return "€%.2f" % v


func _log(kind: String, text: String, amount: float) -> Dictionary:
	var t := Time.get_time_dict_from_system()
	var entry := {"time": "%02d:%02d" % [t.hour, t.minute], "kind": kind, "text": text, "amount": amount}
	ledger.append(entry)
	return entry


func _bag() -> Inventory:
	return get_tree().get_first_node_in_group(&"player_inventory") as Inventory


func _load_dir(dir: String) -> Array[Resource]:
	var out: Array[Resource] = []
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with(".tres"):
			out.append(load(dir + f))
	return out


## Called when a stock unit is placed, picked up, bagged... so views refresh.
func notify_stock_moved() -> void:
	stock_changed.emit()


## The waiter drops cash from the wallet into the drawer.
func deposit(amount: float, text := "Takings dropped from the wallet") -> void:
	if amount <= 0.0:
		return
	_add_money(amount)
	_log("drop", text, amount)


## Money spent on the business (licences, upgrades).
func spend(amount: float, text: String) -> void:
	spent += amount
	_add_money(-amount)
	_log("buy", text, -amount)


# --- Saving -------------------------------------------------------------------------

## Money, totals, the fridge and every bottle/bag in the bar (with how full it is).
func save_data() -> Dictionary:
	var units := {}
	for s in stock:
		if s.item == null:
			continue
		var list := []
		for it in world_units(s.id):
			list.append(it.servings_left)
		units[String(s.id)] = list
	var fridge := {}
	for id in _fridge:
		fridge[String(id)] = _fridge[id]
	return {"money": money, "tips": tips, "revenue": revenue, "spent": spent, "drinks_sold": drinks_sold,
		"sold_by_item": sold_by_item, "ratings": ratings.slice(maxi(0, ratings.size() - 60)), "fridge": fridge, "units": units}


func load_data(d: Dictionary) -> void:
	money = float(d.get("money", money))
	tips = float(d.get("tips", tips))
	revenue = float(d.get("revenue", 0.0))
	spent = float(d.get("spent", 0.0))
	drinks_sold = int(d.get("drinks_sold", 0))
	sold_by_item.clear()
	for k in d.get("sold_by_item", {}):
		sold_by_item[String(k)] = int(d.sold_by_item[k])
	ratings.clear()
	for r in d.get("ratings", []):
		ratings.append(float(r))
	for k in d.get("fridge", {}):
		_fridge[StringName(k)] = int(d.fridge[k])
	# Bottles and bags: remove the ones that were used up, add the ones bought,
	# and give each the fill level it had.
	var saved: Dictionary = d.get("units", {})
	for s in stock:
		if s.item == null or not saved.has(String(s.id)):
			continue
		var want: Array = saved[String(s.id)]
		var have := world_units(s.id)
		while have.size() > want.size():
			have.pop_back().remove_from_world()
		var spots := free_delivery_spots()
		while have.size() < want.size() and not spots.is_empty():
			var it: HoldableItem = spots.pop_front().spawn(load(s.item.scene_path))
			have.append(it)
		for i in mini(have.size(), want.size()):
			have[i].servings_left = int(want[i])
			have[i].state_changed.emit()
	money_changed.emit(money)
	tips_changed.emit(tips)
	stock_changed.emit()


## A brand-new café (new career / quick play): start money, nothing sold yet,
## the fridge full again.
func reset_all() -> void:
	money = starting_money
	tips = 0.0
	revenue = 0.0
	spent = 0.0
	drinks_sold = 0
	sold_by_item.clear()
	ratings.clear()
	ledger.clear()
	for s in stock:
		if s.item == null:
			_fridge[s.id] = s.start_units * s.servings_per_unit
	money_changed.emit(money)
	stock_changed.emit()

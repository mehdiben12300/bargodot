extends SceneTree
## Creates the starting stock list (resources/stock/*.tres) and drink menu
## (resources/menu/*.tres). Missing files are written in full; existing files only
## get the service fields below updated (serving volume and colour; glasses,
## drinking time, serve-the-bottle), so prices and recipes edited in the
## Inspector are kept. Delete a file to regenerate it completely.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> -s res://scripts/tools/build_shop_data.gd

const STOCK_DIR := "res://resources/stock/"
const MENU_DIR := "res://resources/menu/"
const ITEMS := "res://resources/items/"

enum { COFFEE, WINE, SPIRITS, MIXERS }
enum { M_COFFEE, M_WINE, M_SPIRITS, M_COCKTAILS, M_SOFT }

## id, name, category, unit, serving, servings/unit, unit cost, ItemData id ("" = no object), start units
const STOCK := [
	["coffee_beans", "Coffee beans", COFFEE, "bag 1 kg", "18 g dose", 55, 18.0, "coffee_beans_bag", 0],
	["milk", "Milk", COFFEE, "carton 1 L", "125 ml", 8, 1.2, "", 6],
	["syrup", "Sugar syrup", MIXERS, "bottle 75 cl", "2 cl", 37, 6.0, "bottle_01", 0],
	["tonic", "Tonic water", MIXERS, "crate of 24", "20 cl bottle", 24, 14.0, "", 1],
	["cola", "Cola", MIXERS, "crate of 24", "33 cl bottle", 24, 12.0, "", 1],
	["red_wine", "Red wine", WINE, "bottle 75 cl", "15 cl glass", 5, 9.0, "bottle_02", 0],
	["white_wine", "White wine", WINE, "bottle 75 cl", "15 cl glass", 5, 8.5, "bottle_04", 0],
	["sparkling_wine", "Sparkling wine", WINE, "bottle 75 cl", "12 cl flute", 6, 12.0, "bottle_05", 0],
	["vodka", "Vodka", SPIRITS, "bottle 70 cl", "4 cl", 17, 15.0, "vodka_bottle", 0],
	["gin", "London dry gin", SPIRITS, "bottle 70 cl", "4 cl", 17, 17.0, "gin_bottle", 0],
	["rum", "White rum", SPIRITS, "bottle 70 cl", "4 cl", 17, 16.0, "rum_bottle", 0],
	["coconut_rum", "Coconut rum", SPIRITS, "bottle 70 cl", "4 cl", 17, 14.0, "coconut_rum_bottle", 0],
	["tequila", "Tequila", SPIRITS, "bottle 70 cl", "4 cl", 17, 18.0, "tequila_bottle", 0],
	["scotch", "Scotch whisky", SPIRITS, "bottle 70 cl", "4 cl", 17, 30.0, "scotch_bottle", 0],
	["irish_whiskey", "Irish whiskey", SPIRITS, "bottle 70 cl", "4 cl", 17, 21.0, "irish_whiskey_bottle", 0],
	["tennessee_whiskey", "Tennessee whiskey", SPIRITS, "bottle 70 cl", "4 cl", 17, 22.0, "tennessee_whiskey_bottle", 0],
	["cognac", "Cognac", SPIRITS, "bottle 70 cl", "4 cl", 17, 35.0, "cognac_bottle", 0],
	["orange_liqueur", "Orange liqueur", SPIRITS, "bottle 70 cl", "2 cl", 35, 22.0, "orange_liqueur_bottle", 0],
	["coffee_liqueur", "Coffee liqueur", SPIRITS, "bottle 70 cl", "2 cl", 35, 17.0, "coffee_liqueur_bottle", 0],
	["irish_cream", "Irish cream", SPIRITS, "bottle 70 cl", "4 cl", 17, 16.0, "irish_cream_bottle", 0],
	["blue_curacao", "Blue curaçao", SPIRITS, "bottle 70 cl", "2 cl", 35, 12.0, "blue_curacao_bottle", 0],
	["anise", "Anise spirit", SPIRITS, "bottle 70 cl", "4 cl", 17, 19.0, "anise_bottle", 0],
	["sambuca", "Sambuca", SPIRITS, "bottle 70 cl", "4 cl", 17, 15.0, "sambuca_bottle", 0],
	["limoncello", "Limoncello cream", SPIRITS, "bottle 70 cl", "4 cl", 17, 14.0, "limoncello_bottle", 0],
	["herbal_liqueur", "Herbal liqueur", SPIRITS, "bottle 70 cl", "4 cl", 17, 17.0, "herbal_liqueur_bottle", 0],
	["herbal_bitter", "Herbal bitter", SPIRITS, "bottle 70 cl", "4 cl", 17, 16.0, "herbal_bitter_bottle", 0],
	["amaro", "Amaro", SPIRITS, "bottle 70 cl", "4 cl", 17, 16.0, "amaro_bottle", 0],
	["maple_liqueur", "Maple whisky liqueur", SPIRITS, "bottle 70 cl", "4 cl", 17, 24.0, "maple_liqueur_bottle", 0],
]

## name, category, price, recipe
const MENU := [
	["Espresso", M_COFFEE, 2.5, {"coffee_beans": 1}],
	["Double espresso", M_COFFEE, 3.5, {"coffee_beans": 2}],
	["Americano", M_COFFEE, 3.0, {"coffee_beans": 1, "hot_water": 1}],
	["Cappuccino", M_COFFEE, 3.8, {"coffee_beans": 1, "milk": 1}],
	["Caffe latte", M_COFFEE, 4.2, {"coffee_beans": 1, "milk": 2}],
	["Glass of red wine", M_WINE, 6.5, {"red_wine": 1}],
	["Glass of white wine", M_WINE, 6.5, {"white_wine": 1}],
	["Glass of sparkling wine", M_WINE, 8.0, {"sparkling_wine": 1}],
	["Bottle of red wine", M_WINE, 29.0, {"red_wine": 5}],
	["Vodka", M_SPIRITS, 5.5, {"vodka": 1}],
	["Gin", M_SPIRITS, 6.0, {"gin": 1}],
	["White rum", M_SPIRITS, 5.5, {"rum": 1}],
	["Tequila", M_SPIRITS, 6.0, {"tequila": 1}],
	["Scotch whisky", M_SPIRITS, 9.0, {"scotch": 1}],
	["Irish whiskey", M_SPIRITS, 7.5, {"irish_whiskey": 1}],
	["Tennessee whiskey", M_SPIRITS, 7.5, {"tennessee_whiskey": 1}],
	["Cognac", M_SPIRITS, 12.0, {"cognac": 1}],
	["Herbal liqueur shot", M_SPIRITS, 5.0, {"herbal_liqueur": 1}],
	["Sambuca", M_SPIRITS, 5.0, {"sambuca": 1}],
	["Limoncello cream", M_SPIRITS, 5.0, {"limoncello": 1}],
	["Amaro", M_SPIRITS, 6.0, {"amaro": 1}],
	["Irish cream on ice", M_SPIRITS, 6.5, {"irish_cream": 1}],
	["Gin & tonic", M_COCKTAILS, 9.0, {"gin": 1, "tonic": 1}],
	["Rum & cola", M_COCKTAILS, 8.5, {"rum": 1, "cola": 1}],
	["Coconut rum & cola", M_COCKTAILS, 8.0, {"coconut_rum": 1, "cola": 1}],
	["Margarita", M_COCKTAILS, 10.0, {"tequila": 1, "orange_liqueur": 1, "syrup": 1}],
	["Espresso martini", M_COCKTAILS, 11.0, {"vodka": 1, "coffee_liqueur": 1, "coffee_beans": 1, "syrup": 1}],
	["White Russian", M_COCKTAILS, 10.0, {"vodka": 1, "coffee_liqueur": 1, "milk": 1}],
	["Irish coffee", M_COCKTAILS, 8.5, {"irish_whiskey": 1, "coffee_beans": 1, "milk": 1, "syrup": 1}],
	["B-52", M_COCKTAILS, 7.0, {"coffee_liqueur": 1, "irish_cream": 1, "orange_liqueur": 1}],
	["Blue lagoon", M_COCKTAILS, 9.0, {"vodka": 1, "blue_curacao": 1, "tonic": 1}],
	["Sidecar", M_COCKTAILS, 11.0, {"cognac": 1, "orange_liqueur": 1, "syrup": 1}],
	["Tonic water", M_SOFT, 3.0, {"tonic": 1}],
	["Cola", M_SOFT, 3.0, {"cola": 1}],
]


## stock id -> [serving ml, liquid colour]
const POUR := {
	"coffee_beans": [30, Color(0.2, 0.11, 0.05, 0.97)], "milk": [125, Color(0.97, 0.95, 0.9, 0.97)],
	"syrup": [20, Color(1, 1, 1, 0.25)], "tonic": [150, Color(0.9, 0.95, 1.0, 0.25)],
	"cola": [150, Color(0.2, 0.08, 0.03, 0.92)], "red_wine": [150, Color(0.42, 0.03, 0.08, 0.92)],
	"white_wine": [150, Color(0.95, 0.9, 0.55, 0.45)], "sparkling_wine": [120, Color(0.98, 0.9, 0.6, 0.45)],
	"scotch": [40, Color(0.75, 0.42, 0.12, 0.8)], "irish_whiskey": [40, Color(0.78, 0.48, 0.16, 0.78)],
	"tennessee_whiskey": [40, Color(0.72, 0.38, 0.1, 0.8)], "cognac": [40, Color(0.6, 0.3, 0.08, 0.85)],
	"orange_liqueur": [20, Color(0.98, 0.95, 0.85, 0.3)], "coffee_liqueur": [20, Color(0.15, 0.07, 0.03, 0.95)],
	"irish_cream": [40, Color(0.85, 0.72, 0.55, 0.97)], "blue_curacao": [20, Color(0.1, 0.45, 0.95, 0.85)],
	"anise": [40, Color(0.95, 0.95, 0.85, 0.35)], "limoncello": [40, Color(0.98, 0.92, 0.6, 0.95)],
	"herbal_liqueur": [40, Color(0.25, 0.12, 0.05, 0.95)], "herbal_bitter": [40, Color(0.85, 0.7, 0.35, 0.7)],
	"amaro": [40, Color(0.3, 0.12, 0.05, 0.92)], "maple_liqueur": [40, Color(0.7, 0.4, 0.15, 0.85)],
}
const CLEAR := Color(0.95, 0.97, 1.0, 0.2)  # vodka, gin, rum, tequila, sambuca...

## drink -> [glasses (ideal first), minutes to drink]; "bottle" = served as the bottle
const SERVICE := {
	"Espresso": [["cup"], 0.6], "Double espresso": [["cup"], 0.8], "Americano": [["cup"], 1.2],
	"Cappuccino": [["cup"], 1.2], "Caffe latte": [["cup", "highball_glass", "tumbler"], 1.5],
	"Glass of red wine": [["wine_glass", "brandy_glass"], 2.0], "Glass of white wine": [["wine_glass"], 2.0],
	"Glass of sparkling wine": [["champagne_flute", "wine_glass"], 1.8], "Bottle of red wine": ["bottle", 4.0],
	"Vodka": [["shot_glass", "tumbler"], 0.8], "Gin": [["shot_glass", "tumbler"], 0.8],
	"White rum": [["shot_glass", "tumbler"], 0.8], "Tequila": [["shot_glass", "tumbler"], 0.6],
	"Scotch whisky": [["tumbler", "brandy_glass"], 1.5], "Irish whiskey": [["tumbler", "brandy_glass"], 1.5],
	"Tennessee whiskey": [["tumbler", "brandy_glass"], 1.5], "Cognac": [["brandy_glass", "tumbler"], 1.8],
	"Herbal liqueur shot": [["shot_glass", "tumbler"], 0.5], "Sambuca": [["shot_glass", "tumbler"], 0.6],
	"Limoncello cream": [["shot_glass", "tumbler", "wine_glass"], 0.8], "Amaro": [["tumbler", "brandy_glass"], 1.2],
	"Irish cream on ice": [["tumbler", "brandy_glass"], 1.2],
	"Gin & tonic": [["highball_glass", "wine_glass", "tumbler"], 1.8], "Rum & cola": [["highball_glass", "tumbler"], 1.8],
	"Coconut rum & cola": [["highball_glass", "tumbler"], 1.8], "Margarita": [["cocktail_glass"], 1.8],
	"Espresso martini": [["cocktail_glass"], 1.5], "White Russian": [["tumbler", "brandy_glass"], 1.8],
	"Irish coffee": [["brandy_glass", "wine_glass"], 1.5], "B-52": [["shot_glass", "tumbler"], 0.6],
	"Blue lagoon": [["highball_glass", "cocktail_glass", "wine_glass"], 1.8], "Sidecar": [["cocktail_glass"], 1.6],
	"Tonic water": [["highball_glass", "tumbler"], 1.2], "Cola": [["highball_glass", "tumbler"], 1.2],
}


func _update_existing() -> int:
	var n := 0
	for row in STOCK:
		var path: String = STOCK_DIR + row[0] + ".tres"
		var s := load(path) as StockItem
		if s == null:
			continue
		var p: Array = POUR.get(row[0], [40, CLEAR])
		s.serving_ml = p[0]
		s.liquid_color = p[1]
		ResourceSaver.save(s, path)
		n += 1
	for f in ResourceLoader.list_directory(MENU_DIR):
		var m := load(MENU_DIR + f) as MenuItem
		if m == null or not SERVICE.has(m.display_name):
			continue
		var spec: Array = SERVICE[m.display_name]
		m.serve_bottle = spec[0] is String and spec[0] == "bottle"
		m.glasses = PackedStringArray() if m.serve_bottle else PackedStringArray(spec[0])
		m.drink_minutes = spec[1]
		if m.display_name == "Americano":
			m.recipe = {&"coffee_beans": 1, &"hot_water": 1} as Dictionary[StringName, int]
		ResourceSaver.save(m, MENU_DIR + f)
		n += 1
	return n


func _initialize() -> void:
	for d in [STOCK_DIR, MENU_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	var made := 0
	for row in STOCK:
		var path: String = STOCK_DIR + row[0] + ".tres"
		if ResourceLoader.exists(path):
			continue
		var s := StockItem.new()
		s.id = StringName(row[0])
		s.display_name = row[1]
		s.category = row[2]
		s.unit_name = row[3]
		s.serving_name = row[4]
		s.servings_per_unit = row[5]
		s.unit_cost = row[6]
		if row[7] != "":
			s.item = load(ITEMS + row[7] + ".tres") as ItemData
			if s.item == null:
				push_error("Missing item " + row[7])
		s.start_units = row[8]
		ResourceSaver.save(s, path)
		made += 1
	for row in MENU:
		var path: String = MENU_DIR + (row[0] as String).to_snake_case().replace("&", "and").replace("__", "_") + ".tres"
		if ResourceLoader.exists(path):
			continue
		var m := MenuItem.new()
		m.display_name = row[0]
		m.category = row[1]
		m.price = row[2]
		var recipe: Dictionary[StringName, int] = {}
		for k in row[3]:
			recipe[StringName(k)] = row[3][k]
		m.recipe = recipe
		ResourceSaver.save(m, path)
		made += 1
	print("Wrote %d new stock/menu files, updated service fields in %d" % [made, _update_existing()])
	quit()

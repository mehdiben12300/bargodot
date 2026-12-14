class_name Wallet
extends Node
## The waiter's wallet (always on the belt, never in the bag): real notes and
## coins, counted in cents. Guests pay their bill in cash into it, the waiter
## gives the change out of it, and the takings are dropped into the register's
## drawer from the POS (the float and the tips stay in the wallet).

signal changed

## Euro notes and coins, cents. Biggest first.
const DENOMS: Array[int] = [5000, 2000, 1000, 500, 200, 100, 50, 20, 10]
## A waiter's float at the start of the shift (€70.60).
const START := {1000: 2, 500: 4, 200: 8, 100: 8, 50: 8, 20: 8, 10: 10}

var counts: Dictionary[int, int] = {}
## Cash belonging to the bar (bills paid), not yet dropped in the drawer.
var takings := 0
## Tips received this shift (yours).
var tips := 0
var float_cents := 0


func _ready() -> void:
	add_to_group(&"wallet")
	for d in DENOMS:
		counts[d] = START.get(d, 0)
	float_cents = total()


func total() -> int:
	var t := 0
	for d in counts:
		t += d * counts[d]
	return t


func count(denom: int) -> int:
	return counts.get(denom, 0)


func add(denom: int, n := 1) -> void:
	counts[denom] = count(denom) + n
	changed.emit()


func take(denom: int, n := 1) -> bool:
	if count(denom) < n:
		return false
	counts[denom] -= n
	changed.emit()
	return true


## Adds a whole amount as notes/coins (biggest first). Returns the breakdown.
func add_amount(cents: int) -> Dictionary:
	var out := breakdown(cents)
	for d in out:
		add(d, out[d])
	return out


## The usual notes/coins for an amount (infinite supply, biggest first).
static func breakdown(cents: int) -> Dictionary:
	var out := {}
	var left := cents
	for d in DENOMS:
		var n := left / d
		if n > 0:
			out[d] = n
			left -= n * d
	return out


## Takes up to `cents` out of the wallet (biggest pieces first, never more
## than asked). Returns how much was actually taken.
func take_amount(cents: int) -> int:
	var left := cents
	for d in DENOMS:
		while left >= d and count(d) > 0:
			counts[d] -= 1
			left -= d
	changed.emit()
	return cents - left


## How much of the cash can go to the drawer: everything but the float and tips.
func droppable() -> int:
	return maxi(0, mini(takings, total() - float_cents - tips))


static func text(cents: int) -> String:
	return "€%d.%02d" % [cents / 100, cents % 100]


static func denom_text(d: int) -> String:
	return "€%d" % (d / 100) if d >= 100 else "%dc" % d

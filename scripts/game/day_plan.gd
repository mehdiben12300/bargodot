class_name DayPlan
extends RefCounted
## What makes each day different: the weather, the drink of the day, the rush
## hours and the special events (a birthday party, the health inspector, an
## influencer). Plain data + a roll() that Game calls at the start of a day.
##
##   weather      changes what guests order (coffee on cold/rainy days, cold
##                drinks on hot ones) and how many walk in
##   special      the drink of the day: guests order it more, it tips better
##   rushes       busy periods: guests arrive about twice as fast, one more
##                table can be busy; the quiet hours in between are for chores
##   events       one or two per day (not on day 1), at a set hour

## cat = order weight multiplier per menu category
## (Coffee, Wine, Spirits, Cocktails, Soft drinks); arrivals multiplies how many
## guests come in (higher = more).
const WEATHER := {
	&"sunny": {"label": "Sunny", "intro": "Sunny and mild - a good day for business.",
		"cat": [1.0, 1.1, 1.0, 1.2, 1.2], "arrivals": 1.15},
	&"rainy": {"label": "Rainy", "intro": "Rain all day - fewer guests, but they stay longer and want hot coffee.",
		"cat": [1.6, 1.0, 1.1, 0.8, 0.6], "arrivals": 0.85, "stay": 1.25},
	&"cold": {"label": "Cold", "intro": "A cold, grey day - expect lots of coffee orders.",
		"cat": [1.8, 1.1, 1.2, 0.7, 0.5], "arrivals": 1.0},
	&"hot": {"label": "Hot", "intro": "A hot day - soft drinks and cocktails will sell, and people are thirsty.",
		"cat": [0.7, 1.0, 0.9, 1.5, 2.0], "arrivals": 1.1},
	&"cloudy": {"label": "Cloudy", "intro": "An ordinary cloudy day.",
		"cat": [1.0, 1.0, 1.0, 1.0, 1.0], "arrivals": 1.0},
}
const WEATHER_WEIGHT := {&"sunny": 0.25, &"rainy": 0.18, &"cold": 0.17, &"hot": 0.15, &"cloudy": 0.25}

## Hours (decimal) of the busy periods. "needs" = only with that licence.
const RUSHES := [
	{"from": 8.25, "to": 9.75, "name": "Morning rush", "text": "MORNING RUSH - commuters want their coffee, fast!"},
	{"from": 12.5, "to": 14.0, "name": "Lunch rush", "text": "LUNCH RUSH - the office crowd is coming in!"},
	{"from": 17.5, "to": 19.0, "name": "Aperitivo", "text": "APERITIVO HOUR - after-work drinks!", "needs": "alcohol"},
]
## During a rush guests arrive this much faster, and this many more tables can be busy.
const RUSH_ARRIVAL := 0.4
const RUSH_EXTRA_TABLES := 1

const EVENTS := {
	&"birthday": {"from_day": 2, "hours": [11.0, 15.0, 16.5],
		"announce": "Booking: a birthday party is coming at %s. Keep a big table clean for them!",
		"arrive": "The birthday party has arrived! Make it special - they tip big when they're happy."},
	&"inspector": {"from_day": 3, "hours": [10.0, 13.0, 15.5, 17.0],
		"announce": "Rumour: the health inspector is visiting cafés in town today. Keep tables wiped, floors dry, dirty glasses cleared.",
		"arrive": "The HEALTH INSPECTOR just walked in - is the café clean?"},
	&"influencer": {"from_day": 2, "hours": [10.5, 14.5, 16.0],
		"announce": "A local influencer said online they might drop by today...",
		"arrive": "An INFLUENCER is here! Their post will change how many guests come tomorrow."},
}


static func roll(day: int, has_alcohol: bool, rng: RandomNumberGenerator, specials: Array[MenuItem]) -> Dictionary:
	var plan := {"weather": _weighted(WEATHER_WEIGHT, rng), "special": "", "events": []}
	if not specials.is_empty():
		plan.special = specials[rng.randi() % specials.size()].display_name
	var rushes: Array = []
	for r: Dictionary in RUSHES:
		if r.has("needs") and not (r.needs == "alcohol" and has_alcohol):
			continue
		rushes.append(r.name)
	plan.rushes = rushes
	if day >= 2:
		var pool: Array = []
		for id: StringName in EVENTS:
			if day >= int(EVENTS[id].from_day):
				pool.append(id)
		pool.shuffle()
		var count := 1 if day < 5 or rng.randf() < 0.5 else 2
		var used_hours: Array = []
		for id: StringName in pool.slice(0, count):
			var hours: Array = EVENTS[id].hours.duplicate()
			hours.shuffle()
			var h: float = hours[0]
			for x: float in hours:
				if not used_hours.has(x):
					h = x
					break
			used_hours.append(h)
			plan.events.append({"id": String(id), "hour": h, "done": false})
	return plan


static func weather(id: Variant) -> Dictionary:
	return WEATHER.get(StringName(str(id)), WEATHER[&"cloudy"])


## The rush going on at this hour ({} if none).
static func rush_at(hour: float, has_alcohol: bool) -> Dictionary:
	for r: Dictionary in RUSHES:
		if r.has("needs") and not (r.needs == "alcohol" and has_alcohol):
			continue
		if hour >= r.from and hour < r.to:
			return r
	return {}


static func hour_text(hour: float) -> String:
	return "%02d:%02d" % [int(hour), int(roundf(fmod(hour, 1.0) * 60.0))]


static func _weighted(w: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var r := rng.randf()
	for k: StringName in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return w.keys()[0]

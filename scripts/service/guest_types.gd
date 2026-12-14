class_name GuestTypes
extends RefCounted
## Kinds of guests and what they say. Plain data, read by the Service autoload.
##
## Every party has one kind (its leader's). The kind changes how patient they
## are, how long they sit over a drink, how often they order another round, how
## much they tip, how hard they judge the drinks, and how much they like a chat.
##
##   patience      multiplies every waiting limit (lower = gets annoyed sooner)
##   drink_speed   multiplies the time spent over each drink
##   round_chance  chance of ordering another round after each one
##   tip           multiplies the tip
##   strict        multiplies the penalty for bad drinks / wrong glasses
##   chat_bonus    satisfaction from the first chat with the waiter
##   chat_limit    chats they enjoy before it gets too much

const KINDS := {
	&"normal": {
		"label": "", "weight": 0.5,
		"patience": 1.0, "drink_speed": 1.0, "round_chance": 0.25, "tip": 1.0, "strict": 1.0,
		"chat_bonus": 0.03, "chat_limit": 2,
	},
	&"regular": {
		"label": "regular", "weight": 0.17,
		"patience": 1.3, "drink_speed": 1.1, "round_chance": 0.35, "tip": 1.25, "strict": 1.0,
		"chat_bonus": 0.06, "chat_limit": 3,
	},
	&"hurry": {
		"label": "in a hurry", "weight": 0.15,
		"patience": 0.55, "drink_speed": 0.5, "round_chance": 0.0, "tip": 1.1, "strict": 1.0,
		"chat_bonus": 0.0, "chat_limit": 0,
	},
	&"chatty": {
		"label": "chatty", "weight": 0.11,
		"patience": 1.15, "drink_speed": 1.35, "round_chance": 0.4, "tip": 1.0, "strict": 0.8,
		"chat_bonus": 0.07, "chat_limit": 4,
	},
	&"critic": {
		"label": "food critic", "weight": 0.07,
		"patience": 0.9, "drink_speed": 1.0, "round_chance": 0.1, "tip": 0.8, "strict": 1.6,
		"chat_bonus": 0.02, "chat_limit": 1,
	},
	# Event guests (weight 0: they only come when DayPlan schedules them).
	&"birthday": {
		"label": "birthday party", "weight": 0.0,
		"patience": 1.1, "drink_speed": 1.2, "round_chance": 0.55, "tip": 2.0, "strict": 1.0,
		"chat_bonus": 0.08, "chat_limit": 4,
	},
	&"inspector": {
		"label": "health inspector", "weight": 0.0,
		"patience": 0.9, "drink_speed": 0.8, "round_chance": 0.0, "tip": 0.0, "strict": 1.3,
		"chat_bonus": 0.0, "chat_limit": 1,
	},
	&"influencer": {
		"label": "influencer", "weight": 0.0,
		"patience": 0.8, "drink_speed": 1.0, "round_chance": 0.15, "tip": 1.0, "strict": 1.4,
		"chat_bonus": 0.1, "chat_limit": 2,
	},
}

## Weighted kinds that walk in on their own (not the event guests).
static func random_kinds() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in KINDS:
		if float(KINDS[k].weight) > 0.0:
			out.append(k)
	return out

const REGULAR_NAMES := ["Mr. Weber", "Giulia", "Old Henri", "Mrs. Okafor", "Dimitri", "Frau Lenz", "Rosa", "Professor Amin"]

## Lines by kind; "normal" is the fallback for anything a kind doesn't have.
const LINES := {
	&"normal": {
		"greet": ["Hi there!", "Hello!", "Good morning!", "Oh, hello.", "Nice place."],
		"chat": ["Lovely little café.", "Busy today, huh?", "I like the music.", "We come here after work sometimes.", "Is it always this cosy?"],
		"chat_more": ["Ha, yes. Anyway...", "Mm-hm.", "Sure, sure."],
		"chat_tired": ["We're fine, thanks.", "Er... we're good, really."],
		"ambient": ["...and then he just left!", "Did you see the match?", "This week was so long.", "I should really go to the gym.",
			"Have you tried the new place downtown?", "My sister is moving to Lisbon.", "I love rainy days like this.", "Remind me to call mum."],
		"reply": ["No way!", "Haha, really?", "Same here.", "Hm, true.", "Oh, I know!", "Typical."],
		"served": ["Thank you!", "Thanks!", "Lovely, thanks.", "Perfect."],
		"served_fast": ["Wow, that was quick!", "That was fast, thanks!"],
		"served_bad": ["Hm, this %s is not great.", "This %s tastes a bit off..."],
		"waiting": ["Excuse me, are our drinks coming?", "Is our order on its way?"],
		"walkout": ["We've waited long enough.", "Forget it, we're going."],
		"bye_good": ["Thank you, goodbye!", "Lovely, see you!", "Have a nice day!"],
		"bye_bad": ["Bye.", "Hm. Goodbye."],
	},
	&"regular": {
		"greet": ["Hey, good to see you again!", "Morning! The usual spot, as always.", "Ah, my favourite waiter!"],
		"chat": ["Same as ever, thanks for asking!", "How's the boss treating you?", "I've been coming here for years, you know.", "You're doing a fine job, kid."],
		"chat_more": ["Ha! Go on, you're busy.", "Tell me more next time."],
		"ambient": ["This place hasn't changed a bit.", "Remember the old espresso machine?", "Best coffee in town, I keep saying."],
		"served": ["Just how I like it.", "Ah, perfect, thanks!", "You remembered!"],
		"bye_good": ["See you tomorrow!", "Same time tomorrow!"],
	},
	&"hurry": {
		"greet": ["Hi - I'm in a bit of a rush!", "Hello, quickly please, I have a train."],
		"chat": ["Sorry, no time to chat!", "Can we talk later? I'm late."],
		"chat_tired": ["Please, just the drink...", "I really have to go soon."],
		"ambient": ["*checks watch*", "Ugh, the meeting's in ten minutes.", "Where did I put my keys..."],
		"served": ["Great, thanks!", "Finally - thanks!"],
		"served_fast": ["Brilliant, that was quick!", "You're a lifesaver!"],
		"waiting": ["Sorry, I'm in a hurry - is it coming?", "I really need to go soon!"],
		"walkout": ["I can't wait any longer, sorry.", "I'm late, forget it!"],
		"bye_good": ["Thanks, gotta run!", "Bye - running!"],
	},
	&"chatty": {
		"greet": ["Oh hello! How ARE you today?", "Hiii! Is it busy? It looks busy!"],
		"chat": ["You know, my neighbour has a cat that looks just like you. In a nice way!", "So how long have you worked here? I love it!",
			"I was just saying, the lights here are so warm.", "Do you get many weird customers? Don't answer that!"],
		"chat_more": ["And THEN, guess what...", "Oh, I could talk all day!", "Wait, I have another story..."],
		"ambient": ["So I told her, I said, listen...", "...and that's the third time this month!", "Oh, you'll never guess who I saw!",
			"Wait wait, let me finish!", "Honestly, the whole thing was SO funny."],
		"reply": ["Hahaha!", "Stop it!", "Noooo!", "You're joking!"],
		"served": ["Ooh, that looks gorgeous!", "Oh, thank you, darling!"],
		"bye_good": ["Bye bye! We'll be back!", "Lovely as always, ciao!"],
	},
	&"critic": {
		"greet": ["Good day.", "Hm. Interesting decor."],
		"chat": ["I prefer to form my own opinion, thank you.", "Let's see what this place can do."],
		"chat_tired": ["I'm working, if you don't mind.", "Please. I'm taking notes."],
		"ambient": ["*writes something in a notebook*", "Hm.", "The acoustics are... acceptable.", "*sniffs the air*"],
		"served": ["Hm. Correct.", "Let's see.", "Acceptable presentation."],
		"served_fast": ["Prompt. Good.", "Efficient, I'll note that."],
		"served_bad": ["This %s is not up to standard.", "I'll be mentioning this %s."],
		"bye_good": ["You'll read about this. Favourably.", "Good day. Impressive."],
		"bye_bad": ["You'll read about this.", "Good day."],
	},
	&"birthday": {
		"greet": ["It's my birthday today!", "Hello! We're celebrating!", "Party time!"],
		"chat": ["Thank you! I'm 30 today, can you believe it?", "We come here every year for my birthday!", "Thank you so much!"],
		"ambient": ["Happy birthday to youuu...", "Speech! Speech!", "Who brought the candles?", "To another great year!", "*everybody laughs*"],
		"reply": ["Cheers!", "Hahaha!", "To the birthday girl!", "Hip hip hooray!"],
		"served": ["Cheers, everybody!", "Ooh, lovely! Thank you!"],
		"served_fast": ["Wow, so quick! Best birthday ever!"],
		"waiting": ["Excuse me, it's a birthday - are our drinks coming?"],
		"walkout": ["We'll celebrate somewhere else.", "Some birthday this is..."],
		"bye_good": ["Best birthday ever, thank you!", "Thank you for making it special!"],
		"bye_bad": ["Well... thanks anyway.", "Bye."],
	},
	&"inspector": {
		"greet": ["Good day. Municipal health inspection.", "Afternoon. Just a routine visit."],
		"chat": ["I'm here in an official capacity.", "Carry on as normal, please."],
		"chat_tired": ["Please. I'm working.", "I'll call you if I need you."],
		"ambient": ["*looks at the floor*", "*runs a finger along the table*", "*writes on a clipboard*", "*glances at the glass washer*"],
		"served": ["Thank you.", "Noted."],
		"served_fast": ["Prompt. Noted."],
		"served_bad": ["This %s is not served to standard.", "I'm noting this %s."],
		"bye_good": ["Everything in order. Good day.", "A clean establishment. Well done."],
		"bye_bad": ["You'll get my report.", "Good day."],
	},
	&"influencer": {
		"greet": ["Hiii! Is it okay if I film a bit?", "OMG this place is so aesthetic!"],
		"chat": ["Can you hold this drink up for the camera? Kidding!", "My followers are going to LOVE this place.", "What's your best drink? For the content."],
		"chat_more": ["Wait, let me get my good side...", "Say hi to my followers!"],
		"ambient": ["*takes a photo of the drink*", "Hey guys, so I'm at this cute café...", "The lighting here is perfect!", "*films the espresso machine*"],
		"served": ["Ooh, it's so pretty!", "Wait, don't touch it - photo first!"],
		"served_fast": ["Fast AND pretty? Ten out of ten!"],
		"served_bad": ["Hm, this %s won't look good in the video...", "This %s is... not giving."],
		"waiting": ["Hello? My stream is waiting!", "Is my drink coming? I'm live!"],
		"walkout": ["Ugh, I'm posting about this.", "This is going in my stories. Not in a good way."],
		"bye_good": ["Tagging you in my post, bye!", "Five stars, I'm posting this now!"],
		"bye_bad": ["Hm. Bye.", "I'll... post something."],
	},
}

## What an influencer posts after the visit, by stars.
const POST_GOOD := ["\"Hidden gem alert! Best coffee in town, go NOW\"", "\"Obsessed with this café. 10/10\"", "\"Cosiest place in the city, the staff are angels\""]
const POST_MID := ["\"Cute café, service could be quicker\"", "\"It's okay! Nice vibes\""]
const POST_BAD := ["\"Do NOT go here. Waited forever.\"", "\"Honestly? Skip it.\"", "\"Worst café experience ever\""]

## What the waiter says when starting a chat.
const WAITER_OPENERS := ["How is everything?", "Enjoying your visit?", "Lovely day, isn't it?", "Everything all right here?", "First time here?"]

const REVIEW_GOOD := ["\"Charming, precise service.\"", "\"A hidden gem with real craft.\"", "\"The best espresso I've had this year.\""]
const REVIEW_MID := ["\"Pleasant, if unremarkable.\"", "\"Solid, but room to grow.\""]
const REVIEW_BAD := ["\"Avoid.\"", "\"Slow and careless.\"", "\"A disappointment from start to finish.\""]


static func pick_kind(rng: RandomNumberGenerator) -> StringName:
	var r := rng.randf()
	for k: StringName in KINDS:
		r -= float(KINDS[k].weight)
		if r <= 0.0:
			return k
	return &"normal"


static func stat(kind: StringName, key: String) -> Variant:
	var d: Dictionary = KINDS.get(kind, KINDS[&"normal"])
	return d.get(key, KINDS[&"normal"][key])


static func label(kind: StringName) -> String:
	return String(stat(kind, "label"))


## A random line of `key` for this kind (falls back to the normal guest's lines).
static func line(kind: StringName, key: String, rng: RandomNumberGenerator) -> String:
	var d: Dictionary = LINES.get(kind, {})
	var pool: Array = d.get(key, LINES[&"normal"].get(key, [""]))
	return String(pool[rng.randi() % pool.size()])


static func any(pool: Array, rng: RandomNumberGenerator) -> String:
	return String(pool[rng.randi() % pool.size()])

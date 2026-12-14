extends SceneTree
## Synthesises the coffee-bar sound effects that no free pack in git-resources has
## (grinder motor, vibratory pump, steam wand, tamping...) and writes them as
## 16-bit mono WAVs to res://assets/audio/sfx/synth/. Everything is generated
## from noise, filters and oscillators modelled on the real machines, so there
## are no licensing questions. Re-run to tweak; the game only loads the WAVs.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://scripts/tools/build_sounds.gd

const OUT := "res://assets/audio/sfx/synth/"
const RATE := 44100

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 7
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_save("grinder", _grinder(4.2))
	_save("grinder_long", _grinder(6.0))
	_save("tamp", _tamp())
	_save("espresso_shot", _shot(16.0))
	_save("steam_wand", _steam(7.0))
	_save("hot_water", _hot_water(4.0))
	_save("pour_milk", _pour(1.3, 260.0, 1400.0))
	_save("pour_water", _pour(1.1, 500.0, 2600.0))
	_save("pen_scribble", _scribble(2.2))
	_save("pos_beep", _beep(0.09, 2350.0))
	_save("pos_error", _beep(0.28, 420.0))
	_save("receipt_printer", _printer(1.8))
	_save("till_bell", _bell(1.6))
	_save("door_chime", _chime())
	_save("cup_clink", _clink(2900.0, 0.35))
	_save("saucer_clink", _clink(2200.0, 0.45))
	_save("glass_shatter", _shatter())
	print("Sounds written to ", OUT)
	quit()


# --- Sounds ---------------------------------------------------------------------

## Burr grinder (EK43-style): motor whine with harmonics, the burrs' gritty
## crunch (beans cracking, denser at the start) and the spin up/down.
func _grinder(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var phase := 0.0
	var bp := Biquad.bandpass(3200.0, 0.9)
	var bp2 := Biquad.bandpass(900.0, 1.2)
	var lp := OnePole.new(0.0)
	var crack := 0.0
	for i in n:
		var t := float(i) / RATE
		var spin := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(seconds - 0.5, seconds, t))
		var f := 95.0 + 55.0 * spin + 1.5 * sin(TAU * 3.1 * t)
		phase += TAU * f / RATE
		var motor := sin(phase) * 0.35 + sin(phase * 2.0) * 0.22 + sin(phase * 3.0) * 0.12 + sin(phase * 7.0) * 0.05
		# Beans cracking: random impulses, many while the hopper feeds, fewer later.
		var density := 0.012 * spin * (1.0 - 0.5 * clampf(t / seconds, 0.0, 1.0))
		if _rng.randf() < density:
			crack = _rng.randf_range(0.6, 1.0)
		crack *= 0.985
		var noise := _rng.randf_range(-1.0, 1.0)
		var grit := bp.process(noise * (0.35 + crack)) * 0.9 + bp2.process(noise * crack) * 0.6
		out[i] = (motor * 0.55 * spin + grit * spin) * 0.7
	_fade(out, 0.01, 0.05)
	return _normalize(out, 0.8)


## Tamper pressed into the basket: a dull thud, a short grind of coffee bed
## and the little "clack" when the tamper is lifted.
func _tamp() -> PackedFloat32Array:
	var n := int(0.6 * RATE)
	var out := _buf(n)
	var lp := OnePole.new(0.12)
	for i in n:
		var t := float(i) / RATE
		var thud := sin(TAU * (70.0 + 50.0 * exp(-t * 30.0)) * t) * exp(-t * 22.0)
		var press := lp.process(_rng.randf_range(-1.0, 1.0)) * exp(-pow((t - 0.12) * 14.0, 2.0)) * 0.8
		var clack := 0.0
		if t > 0.42:
			var u := t - 0.42
			clack = (sin(TAU * 1900.0 * u) * 0.5 + _rng.randf_range(-0.5, 0.5)) * exp(-u * 90.0) * 0.5
		out[i] = thud + press + clack
	return _normalize(out, 0.75)


## A full shot on a vibratory pump machine: solenoid click, the pump's 50 Hz
## buzz, pre-infusion, the espresso trickling into the cup and the 3-way
## valve's "pssh" at the end.
func _shot(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var lp := OnePole.new(0.25)
	var drip := Biquad.bandpass(700.0, 2.5)
	var hiss := Biquad.bandpass(4200.0, 0.8)
	var stream := 0.0
	for i in n:
		var t := float(i) / RATE
		var on := smoothstep(0.05, 0.25, t) * (1.0 - smoothstep(seconds - 1.1, seconds - 0.85, t))
		# Vibratory pump: half-wave rectified 50 Hz with rich harmonics.
		var s := sin(TAU * 50.0 * t)
		var pump := lp.process(maxf(s, 0.0) * 2.0 - 0.6) * (0.55 + 0.1 * sin(TAU * 0.7 * t))
		# Load on the pump grows as the puck resists (pitch/level drop after 3 s).
		pump *= on * (1.0 - 0.25 * smoothstep(1.0, 4.0, t))
		# Espresso stream into the cup: starts after pre-infusion.
		var flow := smoothstep(3.5, 6.0, t) * (1.0 - smoothstep(seconds - 1.6, seconds - 0.9, t))
		if _rng.randf() < 0.004 * flow + 0.0004:
			stream = _rng.randf_range(0.5, 1.0)
		stream *= 0.993
		var liquid := drip.process(_rng.randf_range(-1.0, 1.0)) * (0.25 + stream) * flow * 0.7
		var click := 0.0
		for c in [0.04, seconds - 0.9]:
			var u: float = t - c
			if u > 0.0 and u < 0.03:
				click += (_rng.randf_range(-1.0, 1.0)) * exp(-u * 200.0)
		var valve := 0.0
		var v := t - (seconds - 0.88)
		if v > 0.0:
			valve = hiss.process(_rng.randf_range(-1.0, 1.0)) * exp(-v * 6.0) * 0.8
		out[i] = pump * 0.6 + liquid + click * 0.8 + valve
	_fade(out, 0.005, 0.05)
	return _normalize(out, 0.75)


## Steam wand texturing milk: the purge blast, the "chirp/tearing" stretching
## phase with the tip near the surface, then the smoother rolling hiss that
## deepens as the milk heats up.
func _steam(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var hp := OnePole.new(0.0)
	var bp := Biquad.bandpass(5200.0, 0.7)
	var low := Biquad.bandpass(380.0, 1.4)
	var chirp := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var hiss := bp.process(noise)
		var purge := exp(-t * 3.0) * smoothstep(0.0, 0.03, t)
		var stretch := smoothstep(0.8, 1.1, t) * (1.0 - smoothstep(3.0, 3.6, t))
		if _rng.randf() < 0.0025 * stretch:
			chirp = 1.0
		chirp *= 0.996
		var tear := low.process(noise) * (0.4 + chirp) * stretch * (0.6 + 0.4 * sin(TAU * 13.0 * t))
		var roll := smoothstep(3.0, 3.8, t) * low.process(noise) * (0.5 + 0.25 * sin(TAU * 4.0 * t)) * (0.6 + 0.4 * t / seconds)
		var env := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(seconds - 0.25, seconds, t))
		out[i] = (hiss * (0.55 + purge) + tear * 0.9 + roll * 0.8) * env
	return _normalize(out, 0.7)


## Hot water from the machine's tap: valve hiss plus water splashing into a cup.
func _hot_water(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var water := Biquad.bandpass(1100.0, 0.8)
	var bubble := Biquad.bandpass(420.0, 3.0)
	var hiss := Biquad.bandpass(5000.0, 0.8)
	for i in n:
		var t := float(i) / RATE
		var env := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(seconds - 0.35, seconds, t))
		var noise := _rng.randf_range(-1.0, 1.0)
		var b := bubble.process(noise) * (0.5 + 0.5 * sin(TAU * (7.0 + 3.0 * sin(t)) * t))
		out[i] = (water.process(noise) * 0.8 + b * 0.6 + hiss.process(noise) * 0.25) * env
	return _normalize(out, 0.7)


## Liquid poured from a pitcher/carafe: a gurgling band of noise whose pitch
## rises as the glass fills.
func _pour(seconds: float, f0: float, f1: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var bp := Biquad.bandpass(f0, 1.5)
	for i in n:
		var t := float(i) / RATE
		if i % 256 == 0:
			bp = bp.retuned(lerpf(f0, f1, t / seconds), 1.5)
		var env := smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(seconds - 0.25, seconds, t))
		var gurgle := 0.6 + 0.4 * sin(TAU * 9.0 * t + sin(TAU * 2.3 * t) * 2.0)
		out[i] = bp.process(_rng.randf_range(-1.0, 1.0)) * gurgle * env
	return _normalize(out, 0.65)


## Ballpoint pen on an order pad: short strokes of bright scratchy noise.
func _scribble(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var bp := Biquad.bandpass(3800.0, 1.1)
	var stroke_end := 0.0
	var stroke_start := 0.0
	var t_next := 0.05
	for i in n:
		var t := float(i) / RATE
		if t >= t_next:
			stroke_start = t
			stroke_end = t + _rng.randf_range(0.06, 0.22)
			t_next = stroke_end + _rng.randf_range(0.02, 0.12)
		var env := 0.0
		if t < stroke_end:
			var u := (t - stroke_start) / maxf(stroke_end - stroke_start, 0.001)
			env = sin(PI * u) * (0.7 + 0.3 * sin(TAU * 25.0 * t))
		out[i] = bp.process(_rng.randf_range(-1.0, 1.0)) * env
	return _normalize(out, 0.45)


## POS touch-screen key beep.
func _beep(seconds: float, f: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	for i in n:
		var t := float(i) / RATE
		var sq := signf(sin(TAU * f * t)) * 0.4 + sin(TAU * f * t) * 0.6
		out[i] = sq * smoothstep(0.0, 0.004, t) * (1.0 - smoothstep(seconds - 0.02, seconds, t))
	return _normalize(out, 0.35)


## Thermal receipt printer: the stepper motor's buzz in bursts, then the tear.
func _printer(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var bp := Biquad.bandpass(2600.0, 1.0)
	var tear := Biquad.bandpass(5000.0, 0.7)
	for i in n:
		var t := float(i) / RATE
		var line := 1.0 if fmod(t, 0.16) < 0.12 else 0.25
		var step := maxf(sin(TAU * 410.0 * t), 0.0)
		var motor := (step * 0.6 + bp.process(_rng.randf_range(-1.0, 1.0)) * 0.4) * line
		motor *= 1.0 - smoothstep(seconds - 0.45, seconds - 0.4, t)
		var r := 0.0
		var u := t - (seconds - 0.38)
		if u > 0.0:
			r = tear.process(_rng.randf_range(-1.0, 1.0)) * sin(PI * clampf(u / 0.3, 0.0, 1.0))
		out[i] = motor * 0.6 + r * 0.8
	_fade(out, 0.005, 0.03)
	return _normalize(out, 0.55)


## Cash drawer: the bell ring ("ka-ching") and the drawer rolling out.
func _bell(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	var roll := Biquad.bandpass(300.0, 0.9)
	var partials := [[1.0, 1.0, 3.0], [2.76, 0.5, 4.5], [5.4, 0.25, 7.0], [8.93, 0.12, 9.0]]
	for i in n:
		var t := float(i) / RATE
		var bell := 0.0
		var u := t - 0.12
		if u > 0.0:
			for p in partials:
				bell += sin(TAU * 1650.0 * p[0] * u) * p[1] * exp(-u * p[2])
		var slide := roll.process(_rng.randf_range(-1.0, 1.0)) * smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.25, 0.45, t))
		var thunk := 0.0
		var k := t - 0.42
		if k > 0.0:
			thunk = sin(TAU * 90.0 * k) * exp(-k * 25.0)
		out[i] = bell * 0.5 + slide * 0.8 + thunk * 0.6
	return _normalize(out, 0.7)


## Shop door bell (two small bells).
func _chime() -> PackedFloat32Array:
	var seconds := 1.8
	var n := int(seconds * RATE)
	var out := _buf(n)
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for strike in [[0.0, 2100.0], [0.09, 2650.0], [0.21, 2100.0], [0.33, 2650.0]]:
			var u: float = t - strike[0]
			if u > 0.0:
				s += (sin(TAU * strike[1] * u) + 0.4 * sin(TAU * strike[1] * 2.71 * u) * exp(-u * 6.0)) * exp(-u * 3.2) * 0.4
		out[i] = s
	return _normalize(out, 0.5)


## Porcelain cup set down on a saucer/tray.
func _clink(f: float, seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := _buf(n)
	for i in n:
		var t := float(i) / RATE
		var s := sin(TAU * f * t) * exp(-t * 18.0) + sin(TAU * f * 2.32 * t) * 0.5 * exp(-t * 26.0) \
				+ sin(TAU * f * 3.9 * t) * 0.25 * exp(-t * 40.0)
		var tick := _rng.randf_range(-1.0, 1.0) * exp(-t * 600.0)
		out[i] = s * 0.6 + tick * 0.5
	return _normalize(out, 0.5)


# --- DSP helpers ----------------------------------------------------------------

class OnePole:
	var a := 0.0
	var y := 0.0

	func _init(coef: float) -> void:
		a = coef

	## Low-pass with coefficient `a` (0 = pass through, near 1 = heavy smoothing).
	func process(x: float) -> float:
		y = a * y + (1.0 - a) * x
		return y


class Biquad:
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0

	static func bandpass(f: float, q: float) -> Biquad:
		var b := Biquad.new()
		b._set_bp(f, q)
		return b

	func retuned(f: float, q: float) -> Biquad:
		_set_bp(f, q)
		return self

	func _set_bp(f: float, q: float) -> void:
		var w := TAU * f / 44100.0
		var alpha := sin(w) / (2.0 * q)
		var a0 := 1.0 + alpha
		b0 = alpha / a0
		b1 = 0.0
		b2 = -alpha / a0
		a1 = -2.0 * cos(w) / a0
		a2 = (1.0 - alpha) / a0

	func process(x: float) -> float:
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		return y


func _buf(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	return b


func _fade(b: PackedFloat32Array, fade_in: float, fade_out: float) -> void:
	var fi := int(fade_in * RATE)
	var fo := int(fade_out * RATE)
	for i in mini(fi, b.size()):
		b[i] *= float(i) / fi
	for i in mini(fo, b.size()):
		b[b.size() - 1 - i] *= float(i) / fo


func _normalize(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in b:
		m = maxf(m, absf(v))
	for i in b.size():
		b[i] = b[i] / m * peak
	return b


func _save(name: String, samples: PackedFloat32Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	var err := wav.save_to_wav(OUT + name + ".wav")
	print("  %s.wav  %.2f s  err=%d" % [name, samples.size() / float(RATE), err])


## Glass breaking on a hard floor: the crack, a burst of shards ringing at
## high inharmonic frequencies, then fewer and fewer tinkles as pieces settle.
func _shatter() -> PackedFloat32Array:
	var seconds := 1.6
	var n := int(seconds * RATE)
	var out := _buf(n)
	var crack := Biquad.bandpass(3000.0, 0.6)
	var thud := OnePole.new(0.97)
	# Each tinkle: [start, freq, decay, amp]
	var tinkles: Array = []
	for i in 140:
		var t0 := pow(_rng.randf(), 2.2) * (seconds - 0.2)
		tinkles.append([t0, _rng.randf_range(2500.0, 9500.0), _rng.randf_range(25.0, 70.0), _rng.randf_range(0.15, 0.6) * (1.0 - t0 / seconds)])
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		if t < 0.06:
			s += crack.process(_rng.randf_range(-1.0, 1.0)) * (1.0 - t / 0.06) * 2.2
			s += thud.process(_rng.randf_range(-1.0, 1.0)) * (1.0 - t / 0.06) * 3.0
		for k in tinkles:
			var u: float = t - k[0]
			if u > 0.0 and u < 0.12:
				s += sin(TAU * k[1] * u) * exp(-u * k[2]) * k[3]
		out[i] = s
	_fade(out, 0.001, 0.1)
	return _normalize(out, 0.85)

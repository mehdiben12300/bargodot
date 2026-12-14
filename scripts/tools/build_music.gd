extends SceneTree
## Composes and synthesises the café's background music: three seamless loops
## in a quiet jazz trio style, written to res://assets/audio/music/ as WAVs.
##   1. "Morning Roast"  - swing, F major, 84 bpm (AABA, 32 bars)
##   2. "Rio Espresso"   - bossa nova, Bb major, 100 bpm
##   3. "Last Order"     - slow ballad, Eb major, 66 bpm
## Instruments are synthesised: FM electric piano (Rhodes-like comping), upright
## bass (walking / bossa patterns), brushes, ride cymbal, soft kick and a
## vibraphone melody improvised over the chord tones, plus a small room reverb.
## Note tails wrap around the end, so each track loops without a click.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://scripts/tools/build_music.gd

const OUT := "res://assets/audio/music/"
const RATE := 32000

var _rng := RandomNumberGenerator.new()
var _buf := PackedFloat32Array()

const MAJ7 := [4, 7, 11, 14]
const M7 := [3, 7, 10, 14]
const DOM7 := [4, 9, 10, 14]   # 3, 13, b7, 9
const M7B5 := [3, 6, 10, 15]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# Chords as [root midi note, quality, beats]. Roots around the bass register.
	var F := 41
	var swing_a := [[F, MAJ7, 4], [F + 9 - 12, M7, 4], [F + 2, M7, 4], [F + 7 - 12, DOM7, 4],
		[F + 4, M7, 4], [F + 9 - 12, DOM7, 4], [F + 2, M7, 4], [F + 7 - 12, DOM7, 4]]
	var swing_b := [[F + 5, MAJ7, 4], [F + 5, M7, 2], [F + 10 - 12, DOM7, 2], [F + 4, M7, 4], [F + 9 - 12, DOM7, 4],
		[F + 2, M7, 4], [F + 7 - 12, DOM7, 4], [F, MAJ7, 4], [F + 2, M7, 2], [F + 7 - 12, DOM7, 2]]
	_track("morning_roast", 84.0, true, false, swing_a + swing_a + swing_b + swing_a, 11)
	var Bb := 46 - 12
	var bossa := [[Bb + 12, MAJ7, 4], [Bb + 12, MAJ7, 4], [Bb + 14, M7, 4], [Bb + 7 + 12, DOM7, 4],
		[Bb + 16, M7, 4], [Bb + 9 + 12, DOM7, 4], [Bb + 14, M7, 4], [Bb + 7 + 12, DOM7, 4],
		[Bb + 17, MAJ7, 4], [Bb + 17, M7, 4], [Bb + 16, M7, 4], [Bb + 9 + 12, DOM7, 4],
		[Bb + 14, M7, 4], [Bb + 7 + 12, DOM7, 4], [Bb + 12, MAJ7, 4], [Bb + 7 + 12, DOM7, 4]]
	_track("rio_espresso", 100.0, false, true, bossa + bossa, 23)
	var Eb := 39
	var ballad := [[Eb, MAJ7, 4], [Eb + 9 - 12, M7, 4], [Eb + 5, M7, 4], [Eb + 10 - 12, DOM7, 4],
		[Eb + 7, M7, 4], [Eb + 12 - 12, DOM7, 4], [Eb + 5, M7, 4], [Eb + 10 - 12, DOM7, 4],
		[Eb + 8, MAJ7, 4], [Eb + 8, M7, 4], [Eb + 7, M7, 4], [Eb, DOM7, 4],
		[Eb + 5, M7, 4], [Eb + 10 - 12, DOM7, 4], [Eb, MAJ7, 4], [Eb + 10 - 12, DOM7, 4]]
	_track("last_order", 66.0, true, false, ballad, 37)
	quit()


func _track(name: String, bpm: float, swing: bool, bossa: bool, chords: Array, seed: int) -> void:
	_rng.seed = seed
	var beat := 60.0 / bpm
	var beats := 0
	for c in chords:
		beats += c[2]
	var total := int(beats * beat * RATE)
	_buf = PackedFloat32Array()
	_buf.resize(total)
	var t := 0.0
	var b := 0
	for ci in chords.size():
		var c: Array = chords[ci]
		var next: Array = chords[(ci + 1) % chords.size()]
		var root: int = c[0]
		var q: Array = c[1]
		var n: int = c[2]
		_comp(t, n, beat, root, q, swing, bossa)
		_bass(t, n, beat, root, q, next[0], bossa)
		_drums(t, n, beat, swing, bossa, b)
		if b >= 4:  # melody enters after the intro bar
			_melody(t, n, beat, root, q, swing, ballad_feel(bpm))
		t += n * beat
		b += n
	_reverb()
	_normalize(0.8)
	_save(name)


func ballad_feel(bpm: float) -> bool:
	return bpm < 75.0


# --- Parts ---------------------------------------------------------------------------

## Electric piano comping: rootless voicings on a few hits per bar.
func _comp(t0: float, beats: int, beat: float, root: int, q: Array, swing: bool, bossa: bool) -> void:
	var voicing: Array[int] = []
	for iv in q:
		var note: int = root + int(iv)
		while note < 52:
			note += 12
		while note > 66:
			note -= 12
		voicing.append(note)
	var hits: Array = []
	if bossa:
		hits = [[0.0, 1.2], [1.5, 0.9], [3.0, 0.9]] if beats == 4 else [[0.0, 1.0], [1.5, 0.5]]
	else:
		var patterns := [[[0.0, 1.5], [1.66, 0.4], [3.0, 0.8]], [[1.0, 0.5], [2.66, 1.2]], [[0.0, 2.0], [3.66, 0.4]],
			[[0.66, 0.6], [2.0, 1.0], [3.66, 0.3]]]
		hits = patterns[_rng.randi() % patterns.size()] if beats == 4 else [[0.0, 1.2]]
	for h in hits:
		var start: float = t0 + float(h[0]) * beat + _rng.randf_range(0.0, 0.012)
		var dur: float = float(h[1]) * beat
		var vel := _rng.randf_range(0.55, 0.75)
		for i in voicing.size():
			_rhodes(start + i * 0.006, dur, _freq(voicing[i]), vel * 0.22)


## Upright bass: walking quarter notes (swing) or root-fifth (bossa).
func _bass(t0: float, beats: int, beat: float, root: int, q: Array, next_root: int, bossa: bool) -> void:
	var r := root
	while r > 43:
		r -= 12
	while r < 31:
		r += 12
	if bossa:
		_bassnote(t0, beat * 1.4, _freq(r), 0.6)
		_bassnote(t0 + 1.5 * beat, beat * 0.45, _freq(r + 7), 0.45)
		if beats == 4:
			_bassnote(t0 + 2.0 * beat, beat * 1.4, _freq(r + 7), 0.55)
			_bassnote(t0 + 3.5 * beat, beat * 0.45, _freq(r), 0.45)
		return
	var third: int = int(q[0])
	var tones := [r, r + (7 if _rng.randf() < 0.6 else third), r + (third if _rng.randf() < 0.5 else 12)]
	var nr := next_root
	while nr > r + 6:
		nr -= 12
	while nr < r - 6:
		nr += 12
	for i in beats:
		var note: int
		if i == beats - 1:
			note = nr + (1 if _rng.randf() < 0.5 else -1)  # chromatic approach
		else:
			note = tones[mini(i, tones.size() - 1)]
		_bassnote(t0 + i * beat, beat * 0.95, _freq(note), 0.55 if i == 0 else 0.45)


func _drums(t0: float, beats: int, beat: float, swing: bool, bossa: bool, bar_beat: int) -> void:
	for i in beats:
		var bt := t0 + i * beat
		if bossa:
			_rim(bt + (0.0 if i % 2 == 0 else 0.5 * beat), 0.18)
			_shaker(bt, beat * 0.5, 0.05)
			_shaker(bt + 0.5 * beat, beat * 0.5, 0.035)
			if i % 2 == 0:
				_kick(bt, 0.35)
			continue
		# Ride: "ding  ding-da ding  ding-da"
		_ride(bt, 0.11 if i % 2 == 0 else 0.09)
		if i % 2 == 1 and swing:
			_ride(bt + beat * 0.66, 0.06)
		# Brushes: swirl on every beat, slap on 2 and 4.
		_brush(bt, beat, 0.03)
		if i % 2 == 1:
			_snare_brush(bt, 0.16)
		if i == 0 and bar_beat % 8 == 0:
			_kick(bt, 0.3)


## Vibraphone melody: chord tones and passing notes, phrased in two-bar ideas.
func _melody(t0: float, beats: int, beat: float, root: int, q: Array, swing: bool, ballad: bool) -> void:
	if _rng.randf() < 0.22:
		return  # breathing space
	var scale: Array[int] = []
	for iv in [0] + q:
		var n: int = root + int(iv)
		while n < 65:
			n += 12
		while n > 79:
			n -= 12
		scale.append(n)
	scale.sort()
	var grid := 1.0 if ballad else 0.5
	var pos := 0.0 if _rng.randf() < 0.5 else grid
	var idx := _rng.randi() % scale.size()
	while pos < beats - 0.25:
		var step_len := grid * (_rng.randi_range(1, 3) if not ballad else _rng.randi_range(1, 2))
		var start := pos
		if swing and fmod(pos, 1.0) > 0.25:
			start = floor(pos) + 0.66
		_vibes(t0 + start * beat, step_len * beat * 0.95, _freq(scale[idx]), _rng.randf_range(0.18, 0.26))
		idx = clampi(idx + _rng.randi_range(-2, 2), 0, scale.size() - 1)
		pos += step_len
		if _rng.randf() < 0.18:
			pos += grid  # rest


# --- Instruments ---------------------------------------------------------------------

func _rhodes(start: float, dur: float, f: float, amp: float) -> void:
	var n := int((dur + 1.2) * RATE)
	var s0 := int(start * RATE)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.004, 1.0) * exp(-t * 1.1)
		if t > dur:
			env *= exp(-(t - dur) * 7.0)
		var idx := 1.6 * exp(-t * 3.5) + 0.25
		var v := sin(TAU * f * t + idx * sin(TAU * f * t)) + 0.04 * sin(TAU * f * 14.0 * t) * exp(-t * 25.0)
		v *= 1.0 + 0.08 * sin(TAU * 4.8 * t)
		_add(s0 + i, v * env * amp)


func _bassnote(start: float, dur: float, f: float, amp: float) -> void:
	var n := int((dur + 0.25) * RATE)
	var s0 := int(start * RATE)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.006, 1.0) * exp(-t * 2.2)
		if t > dur:
			env *= exp(-(t - dur) * 18.0)
		var v := sin(TAU * f * t) + 0.45 * sin(TAU * 2.0 * f * t) * exp(-t * 4.0) + 0.15 * sin(TAU * 3.0 * f * t) * exp(-t * 7.0)
		_add(s0 + i, v * env * amp * 0.5)


func _vibes(start: float, dur: float, f: float, amp: float) -> void:
	var n := int((dur + 1.0) * RATE)
	var s0 := int(start * RATE)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.003, 1.0) * exp(-t * 1.4)
		if t > dur:
			env *= exp(-(t - dur) * 5.0)
		var v := sin(TAU * f * t) + 0.22 * sin(TAU * 4.0 * f * t) * exp(-t * 6.0) + 0.05 * sin(TAU * 10.0 * f * t) * exp(-t * 20.0)
		v *= 1.0 + 0.25 * sin(TAU * 5.5 * t)
		_add(s0 + i, v * env * amp)


const RIDE_F := [3150.0, 4270.0, 5110.0, 6300.0, 7420.0, 8550.0]


func _ride(start: float, amp: float) -> void:
	var n := int(0.9 * RATE)
	var s0 := int(start * RATE)
	var hp := 0.0
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var metal := 0.0
		for k in RIDE_F.size():
			metal += signf(sin(TAU * RIDE_F[k] * t + k))
		var noise := _rng.randf_range(-1.0, 1.0)
		hp = 0.7 * (hp + noise - prev)
		prev = noise
		var v := (metal / 6.0 * 0.6 + hp * 0.4) * (exp(-t * 5.0) * 0.8 + exp(-t * 40.0) * 0.6)
		_add(s0 + i, v * amp)


func _brush(start: float, dur: float, amp: float) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.25
		_add(s0 + i, lp * sin(PI * t / dur) * amp)


func _snare_brush(start: float, amp: float) -> void:
	var n := int(0.25 * RATE)
	var s0 := int(start * RATE)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.45
		_add(s0 + i, lp * minf(t / 0.01, 1.0) * exp(-t * 14.0) * amp)


func _rim(start: float, amp: float) -> void:
	var n := int(0.08 * RATE)
	var s0 := int(start * RATE)
	for i in n:
		var t := float(i) / RATE
		_add(s0 + i, (sin(TAU * 1700.0 * t) * 0.6 + _rng.randf_range(-0.4, 0.4)) * exp(-t * 60.0) * amp)


func _shaker(start: float, dur: float, amp: float) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var hp := noise - prev
		prev = noise
		_add(s0 + i, hp * exp(-t * 18.0) * amp)


func _kick(start: float, amp: float) -> void:
	var n := int(0.35 * RATE)
	var s0 := int(start * RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (48.0 + 60.0 * exp(-t * 30.0)) / RATE
		_add(s0 + i, sin(ph) * exp(-t * 9.0) * amp)


# --- Mixing --------------------------------------------------------------------------

## Adds into the loop buffer; tails past the end wrap to the start (seamless loop).
func _add(i: int, v: float) -> void:
	var n := _buf.size()
	_buf[i % n] += v


static func _freq(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


## Small room: four combs and two all-passes (Schroeder), mixed in lightly.
func _reverb() -> void:
	var n := _buf.size()
	var wet := PackedFloat32Array()
	wet.resize(n)
	for d in [1116, 1188, 1277, 1356]:
		var line := PackedFloat32Array()
		line.resize(d)
		var k := 0
		for pass_i in 2:  # second pass fills the wrap-around tail
			for i in n:
				var out := line[k]
				line[k] = _buf[i] + out * 0.78
				k = (k + 1) % d
				if pass_i == 1:
					wet[i] += out * 0.25
	for d in [556, 441]:
		var line := PackedFloat32Array()
		line.resize(d)
		var k := 0
		for i in n:
			var bufout := line[k]
			var inp := wet[i]
			line[k] = inp + bufout * 0.5
			wet[i] = bufout - inp * 0.5
			k = (k + 1) % d
	for i in n:
		_buf[i] = _buf[i] * 0.85 + wet[i] * 0.3


func _normalize(peak: float) -> void:
	var m := 0.0001
	for v in _buf:
		m = maxf(m, absf(v))
	for i in _buf.size():
		_buf[i] = tanh(_buf[i] / m * 1.1) * peak


func _save(name: String) -> void:
	var bytes := PackedByteArray()
	bytes.resize(_buf.size() * 2)
	for i in _buf.size():
		bytes.encode_s16(i * 2, int(clampf(_buf[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	var err := wav.save_to_wav(OUT + name + ".wav")
	print("  %s.wav  %.1f s  err=%d" % [name, _buf.size() / float(RATE), err])

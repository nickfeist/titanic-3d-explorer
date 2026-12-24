class_name OceanWaves
extends RefCounted

## The sea's spectrum in numbers: a moderate breeze by day, a flat calm with a low swell on
## the night of 14 April 1912. The strongest waves are kept here, so that scripts can ask for
## the height of the sea without reading anything back from the graphics card.
## assets/materials/ocean_spectrum.glsl repeats _wave(): change both.

const N := 256
const G := 9.81
## Side of each cascade's tile in m. None is a multiple of another, so no repeat shows.
const LENGTHS: Array[float] = [521.0, 137.0, 37.0, 9.7]
## The largest wave number of each cascade, which is where the next one starts.
const CUTS: Array[float] = [0.2412, 0.8976, 3.696, 31.0]
## Travelling aft and to port: a breeze on the starboard bow. Peak rad/s and strength are a
## JONSWAP sea for 7.5 m/s over 60 km, about 1.2 m from trough to crest.
const WIND_DIRECTION := Vector2(-0.5299989, 0.8479983)
const WIND_PEAK := 1.315
const WIND_ALPHA := 0.0099
const SWELL_DIRECTION := Vector2(0.8, 0.6)
const SWELL_NUMBER := 0.066
const SWELL_STRENGTH := 4.7
const CHOP := 1.12        ## How far water is drawn towards the crests.
const PERIOD := 1024.0    ## Every wave turns a whole number of times in this many seconds.
const AFT_SPEED := 4.6
const KEPT_WIND := 700
const KEPT_SWELL := 40
const MASK := 0xffffffff

static var _shared: OceanWaves

## Wave number x and z, speed in rad/s, and the wind's and the swell's complex amplitude.
var _kx: PackedFloat32Array
var _kz: PackedFloat32Array
var _speed: PackedFloat64Array
var _wind: PackedVector2Array
var _swell: PackedVector2Array


static func shared() -> OceanWaves:
	if _shared == null:
		_shared = OceanWaves.new()
	return _shared


## How strong the waves are, the finest ones, and the swell: x, y and z. 0 by day, 1 at night.
static func gains(night: float) -> Vector3:
	return Vector3(lerpf(1.0, 0.035, night), lerpf(1.4, 0.05, night), lerpf(0.8, 0.55, night))


func _init() -> void:
	var waves: Array[Array] = []
	for cascade in 2:
		var reach := ceili(CUTS[cascade] * LENGTHS[cascade] / TAU)
		for z in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var wave := _wave(cascade, x, z)
				if not wave.is_empty():
					waves.append(wave)
	var kept := {}
	waves.sort_custom(func(a: Array, b: Array) -> bool: return a[3].length_squared() > b[3].length_squared())
	for wave in waves.slice(0, KEPT_WIND):
		kept[wave] = true
	waves.sort_custom(func(a: Array, b: Array) -> bool: return a[4].length_squared() > b[4].length_squared())
	for wave in waves.slice(0, KEPT_SWELL):
		kept[wave] = true
	for wave: Array in kept:
		_kx.append(wave[0])
		_kz.append(wave[1])
		_speed.append(wave[2])
		_wind.append(wave[3])
		_swell.append(wave[4])


static func _pcg(v: int) -> int:
	var s := (v * 747796405 + 2891336453) & MASK
	var w := (((s >> ((s >> 28) + 4)) ^ s) * 277803737) & MASK
	return (w >> 22) ^ w


static func _gauss(key: int) -> Vector2:
	var a := (float(_pcg(key) >> 8) + 0.5) / 16777216.0
	var b := (float(_pcg((key + 0x40000000) & MASK) >> 8) + 0.5) / 16777216.0
	return sqrt(-2.0 * log(a)) * Vector2(cos(TAU * b), sin(TAU * b))


static func _spread_norm(s: float) -> float:
	if s < 5.0:
		return 0.163 + s * (0.192 + s * (-0.044 + s * (0.00776 - s * 0.000564)))
	return 0.393 + s * (0.059 + s * (-0.000953 + s * (0.0000107 - s * 0.000000048)))


static func _wave(cascade: int, x: int, z: int) -> Array:
	var dk := TAU / LENGTHS[cascade]
	var k := Vector2(x, z) * dk
	var number := k.length()
	if number <= (0.001 if cascade == 0 else CUTS[cascade - 1]) or number > CUTS[cascade]:
		return []
	var along := k / number
	var w := sqrt(G * number)
	var r := (w - WIND_PEAK) / ((0.07 if w < WIND_PEAK else 0.09) * WIND_PEAK)
	var jonswap := WIND_ALPHA * G * G / pow(w, 5.0) * exp(-1.25 * pow(WIND_PEAK / w, 4.0)) * pow(3.3, exp(-0.5 * r * r))
	var s := 9.0 * pow(minf(w / WIND_PEAK, WIND_PEAK / w), 0.9) + 0.9
	var facing := clampf(along.dot(WIND_DIRECTION), -1.0, 1.0)
	var wind := jonswap * (0.5 * G / w) / number * _spread_norm(s) * pow(0.5 + 0.5 * facing, s) * exp(-number * number * 0.0003)
	var far := (number - SWELL_NUMBER) / (0.25 * SWELL_NUMBER)
	var turn := acos(clampf(along.dot(SWELL_DIRECTION), -1.0, 1.0)) / 0.35
	var swell := SWELL_STRENGTH * exp(-far * far - turn * turn)
	var key := (x & (N - 1)) | (z & (N - 1)) << 8 | cascade << 16
	# Twice the amplitude: the other half of each wave is its mirror image in the spectrum.
	return [k.x, k.y, roundf(w * PERIOD / TAU) * TAU / PERIOD, _gauss(key) * sqrt(wind) * dk, _gauss(key + 0x01000000) * sqrt(swell) * dk]


## How far the water that rests at `rest` is moved, at `time` on the sea's own clock.
func offset(rest: Vector2, time: float, drift: float, night: float) -> Vector3:
	var gain := gains(night)
	var z := rest.y - drift
	var turns := fmod(time, PERIOD)
	var moved := Vector3.ZERO
	for i in _kx.size():
		var kx := _kx[i]
		var kz := _kz[i]
		var amplitude := _wind[i] * gain.x + _swell[i] * gain.z
		var phase := kx * rest.x + kz * z - _speed[i] * turns
		var c := cos(phase)
		var s := sin(phase)
		moved.y += amplitude.x * c - amplitude.y * s
		var aside := (amplitude.x * s + amplitude.y * c) * CHOP / sqrt(kx * kx + kz * kz)
		moved.x -= aside * kx
		moved.z -= aside * kz
	return moved


## Height of the surface straight above or below `point`, in m from sea level.
func height(point: Vector2, time: float, drift: float, night: float) -> float:
	var moved := offset(point, time, drift, night)
	for _i in 2:
		moved = offset(point - Vector2(moved.x, moved.z), time, drift, night)
	return moved.y


## The strongest waves for ocean_fallback.gdshader: wave number, height, and phase now.
func strongest(count: int, time: float, drift: float, night: float) -> PackedVector4Array:
	var gain := gains(night)
	var turns := fmod(time, PERIOD)
	var found: PackedVector4Array = []
	for i in count:
		# Some of the wind's waves, which come first, and some of the swell's.
		var at := i if i < count * 2 / 3 else _kx.size() - 1 - (count - 1 - i)
		var amplitude := _wind[at] * gain.x + _swell[at] * gain.z
		var phase := fposmod(-_kz[at] * drift - _speed[at] * turns + amplitude.angle(), TAU)
		found.append(Vector4(_kx[at], _kz[at], amplitude.length(), phase))
	return found

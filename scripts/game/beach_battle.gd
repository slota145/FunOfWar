class_name BeachBattle
extends BridgeBattle
## The defence of the beach: one endless assault from the sea. When the player says that he is ready, boats begin to come,
## ever more of them, and never stop. What counts is how long the headquarters behind the cliffs stands.

## Enemies on the field and in the boats at the same time.
const AT_ONCE := 60
## Boats: seconds until the next one at the beginning, at the least, and in how many seconds the pause gets half as long.
const PAUSE_FIRST := 21.0
const PAUSE_LEAST := 4.5
const PAUSE_HALVES := 210.0
const MEN_FIRST := 6
const MEN_MOST := 8
## The same for ferries with tanks, and when the first one comes.
const FERRY_FIRST := 200.0
const FERRY_PAUSE := 80.0
const FERRY_LEAST := 17.0
const FERRY_HALVES := 260.0
## Whoever holds so long gets heavy tanks, too: the first one for sure, then so large a share of the ferries, up to the most.
const HEAVY_FIRST := 420.0
const HEAVY_SHARE := 0.3
const HEAVY_MOST := 0.6
const HEAVY_GROWS := 600.0
const HEAVY_AT_ONCE := 3
## Boats keep so far from each other, and how far they land from the middle.
const LANE := 6.0
const LANES := 6
const FERRY_LANES := 2
## What the sea brings to the beach from a sunk boat.
const FLOTSAM := {"landing_boat": 2, "tank_ferry": 5}
## Nobody waits for the end of a wave here: how often the fortifications are looked after, and how long a wreck smokes.
const MEND_EVERY := 40.0
const WRECK_SMOKES := 25.0
const HEALS := 2.5
## So near to an enemy nobody goes on carrying scrap.
const DANGER := 15.0
## Guns see farther here: over the water.
const SEA_REACH := 72.0
const TANK_REACH := 64.0

var boats: Array[LandingCraft] = []
var sunk := 0
## Seconds since the whistle.
var held := 0.0
var _next_boat := 0.0
var _next_ferry := FERRY_FIRST
var _heavies := 0
## Until then nothing less important is said.
var _warned := 0.0
var _mend_in := MEND_EVERY
## Wrecks -> when they began to smoke.
var _smoking := {}
var _alarm := {}
var _look_back := 0.0
var _quiet_for := 0.0
var _in_yard := false
var _best_time := 0


# --- the place ---

func _make_map() -> BridgeMap:
	return BeachMap.new(_noise)


func _best() -> int:
	_best_time = Game.best_beach()
	return 0


func _paper() -> Texture2D:
	return load("res://assets/maps/beach_paper.jpg") if ResourceLoader.exists("res://assets/maps/beach_paper.jpg") else null


func _ambience() -> String:
	return "amb_sea"


func _prepare_ground() -> void:
	(map as BeachMap).close_steep(field.terrain)
	field.water = BeachMap.SEA


func _scenery() -> Node3D:
	return BeachScenery.new(field, map)


func _welcome_player() -> void:
	_say("BEACH_WELCOME", 16.0)


func _gun_place() -> Vector3:
	return BeachMap.CLIFF_GUN


func _first_bags() -> Array[Array]:
	return [[Vector3(-4.6, 0, -5.0), 0.0], [Vector3(-2.6, 0, -5.0), 0.0], [Vector3(4.4, 0, -4.0), 0.0], [Vector3(9.9, 0, -13.4), 0.0], [Vector3(-12.0, 0, -13.2), 0.0],
		[Vector3(-14.0, 0, -13.2), 0.0]]


func _place_armour() -> void:
	_armour.goals = PackedVector3Array([Vector3(0, 1.2, -14.0), Vector3(-6, 0.6, -28.0), Vector3(8, 0.6, -28.0)])
	_armour.boats = boats
	_armour.reach = TANK_REACH
	_armour.places = Rect2(-9, -9, 19, 19)
	gun.boats = boats
	gun.reach = SEA_REACH


## Nothing in the water and on the sand that it washes.
func _no_building(at: Vector3) -> bool:
	return super(at) or at.z < BeachMap.SHORE + 5.0


func _closes_way(at: Vector3) -> bool:
	return absf(at.x - _road(at.z)) < 2.4 and at.z > -30.0 or _flat_far(at, HQ) < 7.0 or _flat_far(at, BED) < 2.6


func foes() -> Array[Node3D]:
	var out := super()
	for boat in boats:
		if boat.is_afloat():
			out.append(boat)
	return out


func _on_armed(one: FieldGun) -> void:
	super(one)
	one.boats = boats
	if not one.is_light():
		one.reach = SEA_REACH


func _on_made(thing: Node3D) -> void:
	super(thing)
	if thing is FieldGun:
		(thing as FieldGun).boats = boats
		(thing as FieldGun).reach = maxf((thing as FieldGun).reach, SEA_REACH)


# --- posts ---

## Behind the bags in the gap and by the stairs.
func _open_place(i: int) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(-5.0 + (i % 6) * 2.0, 0, -2.0 + i / 6 * 1.8)


func _exit_for(at: Vector3) -> Vector3:
	return Vector3(at.x * 0.7, 0, BeachMap.SHORE)


func _goals_for(at: Vector3) -> Array[Vector3]:
	return [Vector3(at.x * 0.75, 0.7, -29.0), Vector3(at.x * 0.6 + 5.0, 0.2, -34.0), Vector3(at.x * 0.6 - 5.0, 0.2, -34.0)]


func _is_post(at: Vector3) -> bool:
	return at.z < 24.0 and at.z > BeachMap.SHORE + 5.0 and absf(at.x) < 44.0


## Best near the gap, and not too far back.
func _off_line(at: Vector3) -> float:
	return absf(at.x) * 0.02 + absf(at.z + 12.0) * 0.05


## From the cliffs one shoots far, but whoever has reached their foot is out of sight: every other man stays in the gap.
func _cover() -> Array[Vector3]:
	var high: Array[Vector3] = []
	var low: Array[Vector3] = []
	for at in super():
		(high if at.y > 2.0 else low).append(at)
	for i in 12:
		low.append(_on_ground(_open_place(i)))
	var out: Array[Vector3] = []
	for i in maxi(high.size(), low.size()):
		if i < low.size():
			out.append(low[i])
		if i < high.size():
			out.append(high[i])
	return out


## Those who see nobody run back when the enemy has come through to the headquarters, and return when it is quiet again.
func _hold_the_yard(delta: float) -> void:
	_look_back -= delta
	if _look_back > 0.0:
		return
	_look_back = 1.0
	var through := enemies.filter(func(e: Trooper) -> bool: return e.body.position.z > 1.0)
	if through.is_empty():
		_quiet_for += 1.0
		if _in_yard and _quiet_for > 6.0:
			_in_yard = false
			_give_posts()
		return
	_quiet_for = 0.0
	var k := 0
	for one in squad:
		if one.body.down or one.target or one.post.z > 9.0 or _is_crew(one.body):
			continue
		if k * 1.5 >= through.size() + 1:
			break
		k += 1
		_in_yard = true
		one.post = _on_ground(Vector3(randf_range(-7, 7), 0, randf_range(12, 17)))


# --- helpers ---

func _is_alarmed(man: PlayerSoldier) -> bool:
	var seen: Array = _alarm.get(man, [0.0, false])
	if field.now >= float(seen[0]):
		seen = [field.now + randf_range(0.4, 0.7), enemies.any(func(e: Trooper) -> bool: return _flat_far(e.body.position, man.position) < DANGER)]
		_alarm[man] = seen
	return seen[1]


## The assault never ends, so those who gather go on gathering, and the others build first and shoot then.
func _keeps_working(helper: Helper) -> bool:
	if _is_alarmed(helper.body):
		return false
	return helper.order == "gather" or helper.wants_work()


func _on_pressed(what: String) -> void:
	super(what)
	if what == "ready" and phase == "assault" and held == 0.0:
		_say("BEACH_COMES", 7.0)


# --- the assault ---

## Seconds until the next boat, so many seconds after the whistle.
static func pause_at(time: float) -> float:
	return maxf(PAUSE_LEAST, PAUSE_FIRST * pow(0.5, time / PAUSE_HALVES))


static func ferry_pause_at(time: float) -> float:
	return maxf(FERRY_LEAST, FERRY_PAUSE * pow(0.5, (time - FERRY_FIRST) / FERRY_HALVES))


static func men_at(time: float) -> int:
	return mini(MEN_MOST, MEN_FIRST + floori(time / 120.0))


func start_wave() -> void:
	if phase != "quiet":
		return
	_set_mode("play")
	phase = "assault"
	held = 0.0
	_next_boat = 0.0
	_next_ferry = FERRY_FIRST
	_mend_in = MEND_EVERY
	_armour.muster()
	_give_posts()
	Sounds.flat(field, "whistle", -4.0)


func _aboard() -> int:
	var count := 0
	for boat in boats:
		count += boat.men.size()
	return count


func _run_assault(delta: float) -> void:
	held += delta
	_clock = held
	if held >= _next_boat and enemies.size() + _aboard() < AT_ONCE:
		_next_boat = held + pause_at(held)
		send_boat("landing_boat")
	if held >= _next_ferry and enemy_tanks.size() < 8:
		_next_ferry = held + ferry_pause_at(held)
		send_boat("tank_ferry")
	_step_enemies(delta)
	_hold_the_yard(delta)
	_look_after(delta)


## A boat leaves the ships for a free place on the beach; null if there is none.
func send_boat(kind: String) -> LandingCraft:
	var most := FERRY_LANES if kind == "tank_ferry" else LANES
	var free: Array[float] = []
	for lane in range(-most, most + 1):
		var x := lane * LANE
		if boats.all(func(b: LandingCraft) -> bool: return absf(b.goal.x - x) > LANE - 0.5):
			free.append(x)
	if free.is_empty():
		return null
	var x: float = free[randi() % free.size()] + randf_range(-0.6, 0.6)
	var line := BeachMap.SHORE - (map as BeachMap).shore(x, BeachMap.SHORE)
	var boat := LandingCraft.new(field, kind, Vector3(x, 0, line - 1.6), BeachMap.SEA)
	field.add_child(boat)
	if kind == "tank_ferry":
		boat.take_tank(_enemy_tank(_kind_of_tank()))
	else:
		var men: Array[PlayerSoldier] = []
		for i in men_at(held):
			men.append(BridgeBattle.enemy_man(field))
		boat.take(men)
	boat.landed.connect(_on_landed)
	boat.rolled_out.connect(_on_rolled_out)
	boat.sunk.connect(_on_sunk)
	boat.gone.connect(func(b: LandingCraft) -> void: boats.erase(b))
	boats.append(boat)
	return boat


func _kind_of_tank() -> String:
	var here := enemy_tanks.filter(func(t: Tank) -> bool: return not t.wrecked and t.kind == "enemy_heavy_tank").size() \
			+ boats.filter(func(b: LandingCraft) -> bool: return b.tank != null and b.tank.kind == "enemy_heavy_tank").size()
	if held < HEAVY_FIRST or here >= HEAVY_AT_ONCE or _heavies > 0 and randf() > heavy_share_at(held):
		return "enemy_medium_tank"
	_heavies += 1
	_warned = held + 6.0
	_say("HEAVY_COMES_FIRST" if _heavies == 1 else "HEAVY_COMES", 7.0)
	return "enemy_heavy_tank"


static func heavy_share_at(time: float) -> float:
	return clampf(HEAVY_SHARE + (HEAVY_MOST - HEAVY_SHARE) * (time - HEAVY_FIRST) / HEAVY_GROWS, 0.0, HEAVY_MOST)


## Most go through the gap; those who land far from it climb the slides of sand to the cliffs and come from behind.
func _on_landed(man: PlayerSoldier, at: Vector3) -> void:
	field.add_child(man)
	man.position = _on_ground(at)
	var stages: Array[Vector3] = []
	var side := 0 if at.x < 0.0 else 1
	if absf(at.x) > 20.0 and randf() < 0.7:
		var slide := BeachMap.SLIDES[side].x + randf_range(-1.2, 1.2)
		var ramp := BeachMap.RAMPS[side].x + randf_range(-1.2, 1.2)
		stages = [Vector3(slide, 0, BeachMap.FRONT - 8.0), Vector3(slide, 0, BeachMap.FRONT + 6.5), Vector3(ramp, 0, BeachMap.BACK - BeachMap.RAMP_LONG - 1.5), Vector3(ramp, 0, BeachMap.BACK + 6.0)]
	else:
		var lane := randf_range(-4.5, 4.5)
		stages = [Vector3(lane * 1.4, 0, BeachMap.FRONT - 5.0), Vector3(lane, 0, -8.0), Vector3(lane, 0, 4.0)]
	_send_out(man, stages)


func _on_rolled_out(one: Tank, at: Vector3) -> void:
	field.add_child(one)
	one.rotation = Vector3.ZERO
	one.place(_on_ground(at), PI)
	_send_tank(one, _tank_way(one.position))


## Around the barriers, through the gap and to the headquarters.
func _tank_way(from: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var last := from
	for goal: Vector3 in [Vector3(0, 0, -20), Vector3(0, 0, -4), Vector3(-0.5, 0, 12), Vector3(-3, 0, 19)]:
		if goal.z < from.z + 2.0 and goal.z < 19.0:
			continue
		var way := yard.big.roads().find(last, goal)
		for i in range(3, way.size(), 4):
			out.append(way[i])
		out.append(goal)
		last = goal
	return out


## A tank that has got caught on the barriers presses them flat, and then looks for its way again.
func _look_for_way(one: Tank) -> void:
	var room: Vector3 = one.solid.half + Vector3(0.9, 0, 0.9)
	for thing in field.solids_near(one.position, 6.0):
		var own := one.solid.to_own(thing.at)
		if thing.half.is_equal_approx(BeachScenery.HEDGEHOG) and not thing.fallen and absf(own.x) < room.x and absf(own.z) < room.z:
			field.knock_down(thing, one.position)
			Sounds.at(field, "ricochet", thing.at, -4.0)
	_tank_minds[one]["way"] = _tank_way(one.position)


func _on_sunk(boat: LandingCraft) -> void:
	sunk += 1
	var ours := manned != null or tank != null
	var count: int = FLOTSAM[boat.kind]
	if boat.tank:
		knocked += 1
	if ours:
		knocked_by_player += 1
	var line := BeachMap.SHORE - (map as BeachMap).shore(boat.position.x, BeachMap.SHORE)
	for i in count:
		yard.drop("scrap", Vector3(boat.position.x + (i - count * 0.5) * 0.9, 0, line + 1.8 + 0.5 * (i % 2)), i * 1.3)
	if held > _warned:
		_say("FERRY_SUNK" if boat.kind == "tank_ferry" else "BOAT_SUNK", 4.0)


func enemies_left() -> int:
	return enemies.size() + _aboard()


## What happens after a wave at the bridge goes on all the time here.
func _look_after(delta: float) -> void:
	for man in field.people:
		if man.side > 0 and not man.down and man != soldier:
			man.health = minf(100.0, man.health + HEALS * delta)
	for one: Tank in enemy_tanks + tanks:
		if one.wrecked and not _smoking.has(one):
			_smoking[one] = held
	for one: Tank in _smoking.keys():
		if held - float(_smoking[one]) > WRECK_SMOKES:
			_smoking.erase(one)
			if one in enemy_tanks or one in tanks:
				_salvage(one)
	_mend_in -= delta
	if _mend_in <= 0.0:
		_mend_in = MEND_EVERY
		if yard.count_of("foreman_hut") > 0 and yard.mend() > 0:
			_say("BEACH_MENDS", 5.0)
	if not yard.conjured:
		Game.hold_beach(floori(held))


func _tick(delta: float) -> void:
	for boat: LandingCraft in boats.duplicate():
		boat.step(delta)
	for one in squad:
		if one.body.down:
			var left := float(one.body.get_meta("nap", 0.0)) - delta
			one.body.set_meta("nap", left)
			if left <= 0.0:
				_wake(one.body)
				_built_seen = -1
	super(delta)


# --- what the player reads ---

static func clock_text(seconds: int) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


func _show_state() -> void:
	super()
	var rolling := enemy_tanks.filter(func(t: Tank) -> bool: return not t.wrecked).size() + boats.filter(func(b: LandingCraft) -> bool: return b.tank != null).size()
	hud.battle["men"] = enemies_left()
	hud.battle["tanks"] = rolling
	hud.battle["clock"] = clock_text(floori(held))


func _finish() -> void:
	if not yard.conjured:
		Game.hold_beach(floori(held), true)
	super()


func _score() -> String:
	return tr("BEACH_SCORE") % [clock_text(floori(held)), sunk, knocked, knocked_by_player, naps]


func _record_line() -> String:
	if yard.conjured:
		return tr("END_CONJURED")
	return tr("END_RECORD") if floori(held) > _best_time else tr("BEACH_RECORD") % clock_text(_best_time)

import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.FloorState;
import mods.proximity_circle.Ring;

class MockNpcLookup extends NpcLookup {
	var table:Map<String, NpcMeta>;

	public function new(table:Map<String, NpcMeta>) {
		super();
		this.table = table;
	}

	override public function resolve(constant:String):NpcMeta {
		var m = table.get(constant);
		if (m != null)
			return m;
		return super.resolve(constant);
	}
}

class TestSuite {
	static var passed:Int = 0;
	static var failed:Int = 0;

	static function check(cond:Bool, label:String):Void {
		if (cond) {
			passed++;
		} else {
			failed++;
			Sys.println("FAIL: " + label);
		}
	}

	static function eq<T>(actual:T, expected:T, label:String):Void {
		if (actual == expected) {
			passed++;
		} else {
			failed++;
			Sys.println("FAIL: " + label + " (expected=" + Std.string(expected) + ", actual=" + Std.string(actual) + ")");
		}
	}

	static function near(actual:Float, expected:Float, eps:Float, label:String):Void {
		if (Math.abs(actual - expected) <= eps) {
			passed++;
		} else {
			failed++;
			Sys.println("FAIL: " + label + " (expected=" + expected + ", actual=" + actual + ")");
		}
	}

	static function makeObj(id:String, type:String, constant:String, x:Float = 0.0, y:Float = 0.0, radius:Float = 0.0, npcId:String = "",
			spawnConst:String = "", maxSpawns:Int = 1, triggerOnce:Bool = false):LibraryObj {
		return new LibraryObj(id, type, constant, x, y, radius, npcId, spawnConst, maxSpawns, triggerOnce);
	}

	static function makeLookup():MockNpcLookup {
		var m = new Map<String, NpcMeta>();
		m.set("MINI_BOSS_IMP", new NpcMeta(false, "Mini Boss Imp", true, false, true));
		m.set("CRAZED_YETI", new NpcMeta(false, "Crazed Yeti", false, false, true));
		m.set("RAPTOR", new NpcMeta(false, "Raptor", false, false, true));
		m.set("CASTLE_PRISON_SMASH_IRONCAGE_A", new NpcMeta(true, "Smashable Ironcage A", false, false, false));
		m.set("NORDIC_CAVE_SMASH_KINGSTATUE", new NpcMeta(true, "Kingstatue", false, false, false));
		m.set("JURASSIC_DINO_SMASH_CAGE_A", new NpcMeta(true, "Trap Cage A", false, false, false));
		m.set("NORDIC_VILLAGE_EXPLODING_BARREL", new NpcMeta(true, "Exploding Barrel", false, true, false));
		m.set("NORDIC_VILLAGE_SMASH_HOUSE_A", new NpcMeta(true, "Smashable House A", false, false, false));
		m.set("FROZEN_IMP_MINIBOSS", new NpcMeta(true, "Frozen Imp", false, false, false));
		m.set("FROZEN_CRAZEDYETI", new NpcMeta(true, "Frozen Yeti", false, false, false));
		m.set("CASTLE_PRISON_WALL_SECRET", new NpcMeta(true, "Secret Wall", false, false, false));
		m.set("RIVAL_BERSERKER", new NpcMeta(false, "Rival Berserker", true, false, true));
		m.set("JURASSIC_DINO_TRAP_CAVE", new NpcMeta(true, "Trap Cave", false, false, false));
		return new MockNpcLookup(m);
	}

	static function testFloorState():Void {
		var fs = new FloorState<String>();
		check(!fs.isListening(), "FloorState initial not listening");
		eq(fs.currentFloor(), null, "FloorState initial null");
		check(Type.enumEq(fs.frame(), Nothing), "FloorState Idle frame Nothing");

		fs.enter("F1");
		check(fs.isListening(), "FloorState Waiting listening");
		eq(fs.currentFloor(), "F1", "FloorState Waiting current");
		check(Type.enumEq(fs.frame(), Build("F1")), "FloorState frame Build");

		fs.built();
		check(!fs.isListening(), "FloorState Shown not listening");
		eq(fs.currentFloor(), "F1", "FloorState Shown current");
		check(Type.enumEq(fs.frame(), Nothing), "FloorState Shown frame Nothing");

		fs.refresh();
		check(fs.isListening(), "FloorState refresh re-enters Waiting");

		for (_ in 0...FloorState.MAX_WAIT_FRAMES)
			check(Type.enumEq(fs.frame(), Build("F1")), "FloorState builds up to MAX_WAIT_FRAMES");
		check(Type.enumEq(fs.frame(), GiveUp("F1")), "FloorState gives up after MAX_WAIT_FRAMES");
		check(!fs.isListening(), "FloorState Idle after GiveUp");
		eq(fs.currentFloor(), null, "FloorState current null after GiveUp");

		fs.enter("F2");
		fs.leave();
		check(!fs.isListening(), "FloorState leave -> Idle");
	}

	static function testEffectLatticeAndTiers():Void {
		check(EffectKind.DISARM < EffectKind.GATE, "DISARM < GATE");
		check(EffectKind.GATE < EffectKind.TRAP, "GATE < TRAP");
		check(EffectKind.TRAP < EffectKind.AMBUSH, "TRAP < AMBUSH");
		check(EffectKind.AMBUSH < EffectKind.BOSS, "AMBUSH < BOSS");
		eq(EffectKind.join(EffectKind.DISARM, EffectKind.GATE), EffectKind.GATE, "join DISARM/GATE");
		eq(EffectKind.join(EffectKind.TRAP, EffectKind.BOSS), EffectKind.BOSS, "join TRAP/BOSS");
		check(EffectKind.isUtility(EffectKind.DISARM), "DISARM is utility");
		check(EffectKind.isUtility(EffectKind.GATE), "GATE is utility");
		check(!EffectKind.isUtility(EffectKind.TRAP), "TRAP not utility");
		check(EffectKind.isBoss(EffectKind.BOSS), "BOSS is boss");

		eq(Tiers.BY_KIND.length, EffectKind.COUNT, "Tiers.BY_KIND has 5 specs");
		eq(Tiers.of(EffectKind.DISARM).color, Tiers.COLOR_GATE, "DISARM color Verdigris");
		eq(Tiers.of(EffectKind.GATE).color, Tiers.COLOR_GATE, "GATE color Verdigris");
		eq(Tiers.of(EffectKind.TRAP).color, Tiers.COLOR_TRAP, "TRAP color Terracotta");
		eq(Tiers.of(EffectKind.AMBUSH).color, Tiers.COLOR_AMBUSH, "AMBUSH color Brass");
		eq(Tiers.of(EffectKind.BOSS).color, Tiers.COLOR_BOSS, "BOSS color Plum-Burgundy");
		check(Tiers.of(EffectKind.DISARM).isUtility, "DISARM TierSpec utility");
		check(!Tiers.of(EffectKind.TRAP).isUtility, "TRAP TierSpec non-utility");
		eq(Tiers.of(EffectKind.BOSS).teethCount, 4, "BOSS teethCount 4");
		eq(Tiers.of(-5).kind, EffectKind.DISARM, "Tiers.of clamps low");
		eq(Tiers.of(99).kind, EffectKind.BOSS, "Tiers.of clamps high");
	}

	static function testDashPattern():Void {
		var pSmall = Ring.dashPattern(10.0, 22.0, 0.5);
		eq(pSmall.count, Ring.MIN_DASHES, "small ring clamps to MIN_DASHES");
		near(pSmall.count * pSmall.step, 2.0 * Math.PI, 1e-6, "dash steps span full circle");
		near(pSmall.sweep, pSmall.step * 0.5, 1e-6, "dash sweep matches fraction");

		var pLarge = Ring.dashPattern(100.0, 20.0, 0.72);
		check(pLarge.count > Ring.MIN_DASHES, "large ring scales dash count");
		near(pLarge.count * pLarge.step, 2.0 * Math.PI, 1e-6, "large ring full circle");
		near(pLarge.sweep, pLarge.step * 0.72, 1e-6, "large ring sweep matches fraction");

		var reused = new DashPattern(0, 0.0, 0.0);
		Ring.fillDashPattern(100.0, 20.0, 0.72, reused);
		eq(reused.count, pLarge.count, "fillDashPattern matches count");
		near(reused.step, pLarge.step, 1e-9, "fillDashPattern matches step");
		near(reused.sweep, pLarge.sweep, 1e-9, "fillDashPattern matches sweep");
	}

	static function testCorpusBug1PressurePlates():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_disarm", "LETrigger", "PROXIMITY_TRIGGER", 10, 10, 60),
			makeObj("ng_d", "LETriggerGate", "NOT_GATE"),
			makeObj("spikes1", "LETriggerable", "CASTLE_SPIKES", 50, 10),
			makeObj("plate1", "LETriggerable", "CASTLE_ARENA_TRAP_TRIGGER", 10, 10),
			makeObj("z_gate", "LETrigger", "PROXIMITY_TRIGGER", 100, 10, 60),
			makeObj("ng_g", "LETriggerGate", "NOT_GATE"),
			makeObj("gate1", "LETriggerable", "CASTLE_EXITGATE", 140, 10),
			makeObj("plate2", "LETriggerable", "NORDIC_TEMPLE_TRAP_TRIGGER_A", 100, 10),
			makeObj("z_dud", "LETrigger", "PROXIMITY_TRIGGER", 200, 10, 60),
			makeObj("plate3", "LETriggerable", "CASTLE_CATACOMB_TRAP_TRIGGER_B", 200, 10),
			makeObj("cage", "LENPC", "JURASSIC_DINO_SMASH_CAGE_A", 300, 10),
			makeObj("w_cage", "LETrigger", "NPC_LIFE_TRIGGER", 300, 10, 0, "cage"),
			makeObj("ng_c", "LETriggerGate", "NOT_GATE"),
			makeObj("gen_r", "LENPCGenerator", "NPC_GENERATOR", 310, 10, 0, "", "RAPTOR", 2),
			makeObj("mines", "LETriggerable", "MINE_TRAP", 320, 10),
			makeObj("plate4", "LETriggerable", "JURASSIC_DINO_TRAP_TRIGGER", 300, 10)
		];
		var links = [
			new Link("z_disarm", "ng_d"),
			new Link("ng_d", "spikes1"),
			new Link("z_disarm", "plate1"),
			new Link("z_gate", "ng_g"),
			new Link("ng_g", "gate1"),
			new Link("z_gate", "plate2"),
			new Link("z_dud", "plate3"),
			new Link("w_cage", "ng_c"),
			new Link("ng_c", "gen_r"),
			new Link("ng_c", "mines"),
			new Link("ng_c", "plate4")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = Ring.analyzeGraph(null, graph, lookup);
		var hazards = Ring.hazardsOf([new TileInfo("default", 0, 0)], analysis, lookup);

		eq(hazards.length, 3, "Bug1: dud plate zone dropped");

		var disarmH = findHazardAt(hazards, 10, 10, true);
		check(disarmH != null, "Bug1: disarm zone found");
		eq(disarmH.outcome.effect, EffectKind.DISARM, "Bug1: disarm effect is DISARM");
		check(disarmH.outcome.isDisarmOnly(), "Bug1: isDisarmOnly true");
		eq(disarmH.outcome.summary, "Disarms Trap", "Bug1: disarm summary clean");

		var gateH = findHazardAt(hazards, 100, 10, true);
		check(gateH != null, "Bug1: gate zone found");
		eq(gateH.outcome.effect, EffectKind.GATE, "Bug1: gate effect is GATE");
		check(gateH.outcome.isGateOpenOnly(), "Bug1: isGateOpenOnly true");
		eq(gateH.outcome.summary, "Opens Gate", "Bug1: gate summary clean");

		var cageH = findHazardAt(hazards, 300, 10, false);
		check(cageH != null, "Bug1: prop trap found");
		eq(cageH.outcome.summary, "Spawns 2x Raptor + Proximity Mines", "Bug1: plate no longer crowds out Proximity Mines");
	}

	static function testCorpusBug2SuicideChaining():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_ice", "LETrigger", "PROXIMITY_TRIGGER", 10, 20, 90, "", "", 1, true),
			makeObj("sui_imp", "LETrigger", "NPC_SUICIDE_TRIGGER", 10, 20, 0, "f_imp"),
			makeObj("sui_yeti", "LETrigger", "NPC_SUICIDE_TRIGGER", 10, 20, 0, "f_yeti"),
			makeObj("f_imp", "LENPC", "FROZEN_IMP_MINIBOSS", 50, 20),
			makeObj("f_yeti", "LENPC", "FROZEN_CRAZEDYETI", 60, 20),
			makeObj("lt_imp", "LETrigger", "NPC_LIFE_TRIGGER", 50, 20, 0, "f_imp"),
			makeObj("lt_yeti", "LETrigger", "NPC_LIFE_TRIGGER", 60, 20, 0, "f_yeti"),
			makeObj("ng_imp", "LETriggerGate", "NOT_GATE"),
			makeObj("ng_yeti", "LETriggerGate", "NOT_GATE"),
			makeObj("gen_imp", "LENPCGenerator", "NPC_GENERATOR", 50, 20, 0, "", "MINI_BOSS_IMP", 1),
			makeObj("gen_yeti", "LENPCGenerator", "NPC_GENERATOR", 60, 20, 0, "", "CRAZED_YETI", 2)
		];
		var links = [
			new Link("z_ice", "sui_imp"),
			new Link("z_ice", "sui_yeti"),
			new Link("lt_imp", "ng_imp"),
			new Link("ng_imp", "gen_imp"),
			new Link("lt_yeti", "ng_yeti"),
			new Link("ng_yeti", "gen_yeti")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = Ring.analyzeGraph(null, graph, lookup);
		var hazards = Ring.hazardsOf([new TileInfo("default", 0, 0)], analysis, lookup);
		var zIce = findHazardAt(hazards, 10, 20, true);
		check(zIce != null, "Bug2: Ice Dragon freeze zone emitted");
		eq(zIce.outcome.effect, EffectKind.BOSS, "Bug2: Ice Dragon freeze zone promoted to BOSS");
		eq(zIce.outcome.summary, "Mini-Boss: Imp + 2x Crazed Yeti", "Bug2+Bug4: clean Mini-Boss summary");
	}

	static function testCorpusBug3TimerParityAndDedup():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_wave", "LETrigger", "PROXIMITY_TRIGGER", 10, 30, 80),
			makeObj("or1", "LETriggerGate", "OR_GATE"),
			makeObj("tm1", "LETrigger", "AUTO_TIMER_TRIGGER"),
			makeObj("ng_phase", "LETriggerGate", "NOT_GATE"),
			makeObj("ng_off", "LETriggerGate", "NOT_GATE"),
			makeObj("tm2", "LETrigger", "ASYM_AUTO_TIMER_TRIGGER"),
			makeObj("ng_phase2", "LETriggerGate", "NOT_GATE"),
			makeObj("spikes", "LETriggerable", "NORDIC_SPIKES", 50, 30)
		];
		var links = [
			new Link("z_wave", "or1"),
			new Link("or1", "tm1"),
			new Link("tm1", "ng_phase"),
			new Link("ng_phase", "spikes"),
			new Link("or1", "ng_off"),
			new Link("ng_off", "tm2"),
			new Link("tm2", "ng_phase2"),
			new Link("ng_phase2", "spikes")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = Ring.analyzeGraph(null, graph, lookup);
		var hazards = Ring.hazardsOf([new TileInfo("default", 0, 0)], analysis, lookup);
		var z = findHazardAt(hazards, 10, 30, true);
		check(z != null, "Bug3: dual-parity timer zone emitted");
		eq(z.outcome.effect, EffectKind.TRAP, "Bug3: effect is TRAP");
		eq(z.outcome.summary, "Spike Trap", "Bug3: no contradictory + Disarms Trap");
	}

	static function testCorpusBug4And5NamesBarrelsAndSecretWalls():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_local", "LETrigger", "PROXIMITY_TRIGGER", 100, 100, 70),
			makeObj("sui_local", "LETrigger", "NPC_SUICIDE_TRIGGER", 100, 100, 0, "b_local"),
			makeObj("b_local", "LENPC", "NORDIC_VILLAGE_EXPLODING_BARREL", 110, 100),
			makeObj("z_remote", "LETrigger", "PROXIMITY_TRIGGER", 300, 100, 60),
			makeObj("sui_rem", "LETrigger", "NPC_SUICIDE_TRIGGER", 300, 100, 0, "b_rem"),
			makeObj("b_rem", "LENPC", "NORDIC_VILLAGE_EXPLODING_BARREL", 420, 100),
			makeObj("z_dino", "LETrigger", "PROXIMITY_TRIGGER", 500, 100, 60),
			makeObj("cave", "LENPC", "JURASSIC_DINO_TRAP_CAVE", 520, 100),
			makeObj("lt_cave", "LETrigger", "NPC_LIFE_TRIGGER", 520, 100, 0, "cave"),
			makeObj("gen_fod", "LENPCGenerator", "NPC_GENERATOR", 530, 100, 0, "", "FODDER", 3),
			makeObj("gen_bru", "LENPCGenerator", "NPC_GENERATOR", 540, 100, 0, "", "BRUISER", 3),
			makeObj("sw", "LENPC", "CASTLE_PRISON_WALL_SECRET", 600, 100),
			makeObj("w_sw", "LETrigger", "NPC_LIFE_TRIGGER", 600, 100, 0, "sw"),
			makeObj("ng_sw", "LETriggerGate", "NOT_GATE"),
			makeObj("gen_sw", "LENPCGenerator", "NPC_GENERATOR", 610, 100, 0, "", "FODDER", 2),
			makeObj("cage", "LENPC", "CASTLE_PRISON_SMASH_IRONCAGE_A", 700, 100),
			makeObj("w_cage", "LETrigger", "NPC_DAMAGE_TRIGGER", 700, 100, 0, "cage"),
			makeObj("statue", "LENPC", "NORDIC_CAVE_SMASH_KINGSTATUE", 800, 100),
			makeObj("w_stat", "LETrigger", "NPC_LIFE_TRIGGER", 800, 100, 0, "statue"),
			makeObj("ng_st", "LETriggerGate", "NOT_GATE"),
			makeObj("kill_all", "LETriggerable", "FLOOR_KILL_ALL_NPCS", 810, 100)
		];
		var links = [
			new Link("z_local", "sui_local"),
			new Link("z_remote", "sui_rem"),
			new Link("z_dino", "lt_cave"),
			new Link("lt_cave", "gen_fod"),
			new Link("lt_cave", "gen_bru"),
			new Link("w_sw", "ng_sw"),
			new Link("ng_sw", "gen_sw"),
			new Link("w_cage", "gen_fod"),
			new Link("w_stat", "ng_st"),
			new Link("ng_st", "kill_all")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = Ring.analyzeGraph(null, graph, lookup);
		var hazards = Ring.hazardsOf([new TileInfo("default", 0, 0)], analysis, lookup);

		check(findHazardAt(hazards, 100, 100, true) == null, "Bug5: local 1-barrel fuse suppressed");
		var rem = findHazardAt(hazards, 300, 100, true);
		check(rem != null, "Bug5: remote bomb plate kept");
		eq(rem.outcome.effect, EffectKind.TRAP, "Bug5: remote bomb plate is TRAP");
		eq(rem.outcome.summary, "Exploding Barrels", "Bug5: remote bomb plate summary");

		var dino = findHazardAt(hazards, 500, 100, true);
		check(dino != null, "Bug5: PROXIMITY -> NPC_LIFE_TRIGGER recovered");
		eq(dino.outcome.summary, "Spawns 3x Bruiser + 3x Fodder", "Bug4: deterministic Bruiser > Fodder ordering");

		check(findHazardAt(hazards, 600, 100, false) == null, "WALL_SECRET excluded");

		var cage = findHazardAt(hazards, 700, 100, false);
		check(cage != null, "Iron Cage prop emitted");
		check(cage.cause.isHitProp(), "NPC_DAMAGE_TRIGGER maps to KIND_PROP_HIT");
		eq(cage.cause.propName, "Iron Cage", "Bug4: Ironcage -> Iron Cage");

		var stat = findHazardAt(hazards, 800, 100, false);
		check(stat != null, "King Statue prop emitted");
		eq(stat.cause.propName, "King Statue", "Bug4: Kingstatue -> King Statue");
		eq(stat.outcome.summary, "Clears Enemies", "Bug4: FLOOR_KILL_ALL_NPCS -> Clears Enemies");
		eq(stat.outcome.effect, EffectKind.GATE, "Bug4: Clears Enemies is GATE");
	}

	static function testTransposeReverseGraphDisarmDiscovery():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_arm_a", "LETrigger", "PROXIMITY_TRIGGER", 10, 10, 60),
			makeObj("z_disarm_sw", "LETrigger", "PROXIMITY_TRIGGER", 80, 10, 50),
			makeObj("ng_sw", "LETriggerGate", "NOT_GATE"),
			makeObj("b_disarm", "LENPC", "NORDIC_VILLAGE_EXPLODING_BARREL", 120, 10),
			makeObj("lt_b", "LETrigger", "NPC_LIFE_TRIGGER", 120, 10, 0, "b_disarm"),
			makeObj("spikes_a", "LETriggerable", "CASTLE_SPIKES", 40, 10),
			makeObj("z_arm_b", "LETrigger", "PROXIMITY_TRIGGER", 300, 10, 60),
			makeObj("z_timer_stop", "LETrigger", "PROXIMITY_TRIGGER", 360, 10, 50),
			makeObj("ng_stop", "LETriggerGate", "NOT_GATE"),
			makeObj("tm_b", "LETrigger", "AUTO_TIMER_TRIGGER"),
			makeObj("ng_out", "LETriggerGate", "NOT_GATE"),
			makeObj("spikes_b", "LETriggerable", "NORDIC_SPEARS", 330, 10)
		];
		var links = [
			new Link("z_arm_a", "spikes_a"),
			new Link("z_disarm_sw", "ng_sw"),
			new Link("ng_sw", "spikes_a"),
			new Link("lt_b", "spikes_a"),
			new Link("z_arm_b", "tm_b"),
			new Link("z_timer_stop", "ng_stop"),
			new Link("ng_stop", "tm_b"),
			new Link("tm_b", "ng_out"),
			new Link("ng_out", "spikes_b")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = Ring.analyzeGraph(null, graph, lookup);
		var hazards = Ring.hazardsOf([new TileInfo("default", 0, 0)], analysis, lookup);

		var sourcesA:Array<Int> = [];
		graph.disarmSourcesOf(5, sourcesA);
		eq(sourcesA.length, 2, "Reverse graph discovers both switch + barrel disarm for spikes_a");

		var hArmA = findHazardAt(hazards, 10, 10, true);
		check(hArmA != null, "z_arm_a hazard present");
		eq(hArmA.disarmCount, 2, "Hazard.disarmCount reports 2 upstream disarm sources");

		var sourcesB:Array<Int> = [];
		graph.disarmSourcesOf(11, sourcesB);
		eq(sourcesB.length, 1, "Reverse graph discovers timer-stop disarm switch for spikes_b");
		eq(sourcesB[0], 7, "Reverse graph identifies z_timer_stop (node 7)");

		var hArmB = findHazardAt(hazards, 300, 10, true);
		check(hArmB != null, "z_arm_b hazard present");
		eq(hArmB.disarmCount, 1, "Hazard.disarmCount reports 1 upstream timer-stop disarm");
	}

	static function testFloorRuntimeSafeBubbleAndDirtyMask():Void {
		var rt = new FloorRuntime();
		var out1 = new Outcome("Spike Trap", EffectKind.TRAP, 0, [], []);
		var out2 = new Outcome("Spawns 3x Fodder", EffectKind.AMBUSH, Outcome.FLAG_SPAWN_TEXT, [new SpawnRef(500, 0, "FODDER", 3)], []);
		var h1 = new Hazard(200.0, 0.0, new TriggerCause(TriggerCause.KIND_ZONE, 50.0, true, false, "", ""), out1, 0);
		var h2 = new Hazard(500.0, 0.0, new TriggerCause(TriggerCause.KIND_ZONE, 40.0, true, false, "", ""), out2, 0);
		var p1 = new Hazard(350.0, 0.0, new TriggerCause(TriggerCause.KIND_PROP_BREAK, 0.0, false, false, "BARREL", "Barrel"), out2, 0);

		rt.loadHazards([h1, h2, p1], false);
		eq(rt.zoneCount, 2, "SoA lowered 2 zones");
		eq(rt.propHazards.length, 1, "SoA partitioned 1 prop hazard");
		near(rt.x[0], 200.0, 1e-6, "SoA x[0]");
		near(rt.r[0], 50.0, 1e-6, "SoA r[0]");
		near(rt.rSq[0], 2500.0, 1e-6, "SoA rSq[0]");
		eq(rt.effect[1], EffectKind.AMBUSH, "SoA effect[1]");
		check(!rt.bubbleValid, "safe bubble starts invalid after loadHazards");
		check(rt.hasDirty(FloorRuntime.DIRTY_FLOOR | FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD), "loadHazards marks dirty bits");
		rt.clearDirty(FloorRuntime.DIRTY_ALL);
		eq(rt.dirty, 0, "clearDirty clears all bits");

		var emptyF:Array<Float> = [];
		var scanned1 = rt.stepZones(1000, true, 0.0, 0.0, emptyF, emptyF, 0, false);
		check(scanned1, "First step runs full geometry scan");
		check(rt.bubbleValid, "Safe bubble armed after solo scan");
		near(rt.safeRadius, 150.0, 1e-5, "Safe bubble radius equals exact min boundary distance 150");
		eq(rt.insideNow[0], 0, "Player outside zone 0");
		eq(rt.dirty, 0, "No state change -> dirty remains 0");

		var scanned2 = rt.stepZones(1016, true, 100.0, 0.0, emptyF, emptyF, 0, false);
		check(!scanned2, "Movement inside safe bubble skips geometry scan");
		eq(rt.bubbleSkips, 1, "bubbleSkips incremented to 1");
		eq(rt.dirty, 0, "Skipped frame keeps dirty == 0");

		var scanned3 = rt.stepZones(1032, true, 149.0, 0.0, emptyF, emptyF, 0, false);
		check(!scanned3, "Movement 149 < 150 still inside safe bubble");
		eq(rt.bubbleSkips, 2, "bubbleSkips incremented to 2");

		var scanned4 = rt.stepZones(1048, true, 150.0, 0.0, emptyF, emptyF, 0, false);
		check(scanned4, "Boundary crossing forces full geometry scan");
		eq(rt.insideNow[0], 1, "Zone 0 entry detected immediately on boundary");
		eq(rt.status[0], FloorRuntime.STATUS_TRIGGERED, "One-shot non-gen trap settles to TRIGGERED");
		check(rt.hasDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD), "State change sets DIRTY_RINGS | DIRTY_HUD");

		var h3 = new Hazard(800.0, 0.0, new TriggerCause(TriggerCause.KIND_ZONE, 60.0, true, false, "", ""), out1, 0);
		var remap:Array<Int> = [];
		rt.loadHazards([h1, h2, h3, p1], true, remap);
		eq(rt.zoneCount, 3, "Secret room added 3rd zone");
		eq(rt.status[0], FloorRuntime.STATUS_TRIGGERED, "Cleared zone 0 preserved across secret-room reveal");
		eq(rt.status[2], FloorRuntime.STATUS_ARMED, "Newly revealed zone 2 starts ARMED");
		eq(remap[0], 0, "Remap tracks old index 0 -> 0");
		check(!rt.bubbleValid, "Safe bubble reset on secret-room reveal");
		check(!rt.hudBubbleValid, "HUD safe bubble reset on secret-room reveal");

		rt.clearDirty(FloorRuntime.DIRTY_ALL);
		rt.commitHudBubble(0.0, 0.0, 80.0);
		check(rt.canSkipHudScan(50.0, 0.0), "HUD safe bubble skips inside 80px");
		check(!rt.canSkipHudScan(80.0, 0.0), "HUD safe bubble exits at 80px");
		rt.markDirty(FloorRuntime.DIRTY_RINGS);
		check(rt.canSkipHudScan(10.0, 0.0), "DIRTY_RINGS alone does not block canSkipHudScan");
		rt.markDirty(FloorRuntime.DIRTY_PROPS);
		check(!rt.canSkipHudScan(0.0, 0.0), "DIRTY_PROPS overrides HUD safe bubble immediately");
	}

	static function findHazardAt(hazards:Array<Hazard>, x:Float, y:Float, isZone:Bool):Null<Hazard> {
		for (i in 0...hazards.length) {
			var h:Hazard = hazards[i];
			if (h.cause.isZone() == isZone && Math.abs(h.x - x) < 0.5 && Math.abs(h.y - y) < 0.5)
				return h;
		}
		return null;
	}

	static function main():Void {
		testFloorState();
		testEffectLatticeAndTiers();
		testDashPattern();
		testCorpusBug1PressurePlates();
		testCorpusBug2SuicideChaining();
		testCorpusBug3TimerParityAndDedup();
		testCorpusBug4And5NamesBarrelsAndSecretWalls();
		testTransposeReverseGraphDisarmDiscovery();
		testFloorRuntimeSafeBubbleAndDirtyMask();

		Sys.println("TestSuite: " + passed + " passed, " + failed + " failed.");
		if (failed > 0)
			Sys.exit(1);
	}
}

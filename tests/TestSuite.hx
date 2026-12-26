import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.FloorState;
import mods.proximity_circle.Ring;

class TestSuite {
	static var passed:Int = 0;
	static var failed:Int = 0;

	static function check(cond:Bool, label:String):Void {
		if (cond) passed++ else { failed++; Sys.println("FAIL: " + label); }
	}

	static function eq<T>(actual:T, expected:T, label:String):Void {
		if (actual == expected) passed++ else { failed++; Sys.println("FAIL: " + label + " (expected=" + Std.string(expected) + ", actual=" + Std.string(actual) + ")"); }
	}

	static function near(actual:Float, expected:Float, eps:Float, label:String):Void {
		if (Math.abs(actual - expected) <= eps) passed++ else { failed++; Sys.println("FAIL: " + label + " (expected=" + expected + ", actual=" + actual + ")"); }
	}

	static function makeObj(id:String, type:String, constant:String, x:Float = 0.0, y:Float = 0.0, radius:Float = 0.0, npcId:String = "",
			spawnConst:String = "", maxSpawns:Int = 1, triggerOnce:Bool = false):LibraryObj {
		return new LibraryObj(id, type, constant, x, y, radius, npcId, spawnConst, maxSpawns, triggerOnce);
	}

	static function makeLookup():NpcLookup {
		return NpcLookup.fromGameMasterJson({
			Attack: ([
				{Constant: "BARREL_BOOM", Team: "HOSTILE"},
				{Constant: "CHEST_LOOT", Team: "FRIENDLY"},
				{Constant: "TRAP_FLAME_SPIKE", Name: "Flame Spike Trap", Team: "HOSTILE"},
				{Constant: "IRON_LEGION_A", Name: "Iron Legion"},
				{Constant: "IRON_LEGION_B", Name: "Iron Legion"}
			] : Array<Dynamic>),
			DungeonEnemy: [
				{Constant: "TEST_PRESET", CRAZED_YETI: "M", RAPTOR: "B"}
			],
			Prop: [
				{Constant: "NORDIC_CAVE_WALL_3X1"}
			],
			Npc: [
				{Constant: "MINI_BOSS_IMP", Name: "Mini Boss Imp", CharType: "ENEMY", Species: "DEMON", IsBoss: 1, HasHealthbar: true},
				{Constant: "SKELETON_MINIBOSS", Name: "Skeleton Miniboss", CharType: "ENEMY", Species: "UNDEAD", IsBoss: 1, HasHealthbar: true},
				{Constant: "CRAZED_YETI", Name: "Crazed Yeti", CharType: "ENEMY", Species: "BEASTMAN", IsBoss: 0},
				{Constant: "RAPTOR", Name: "Raptor", CharType: "BEAST", Species: "ANIMAL", IsBoss: 0},
				{Constant: "RIVAL_BATTLE_CHEF", Name: "Battle Chef", CharType: "HERO", Species: "HUMAN", IsBoss: 1, HasHealthbar: true},
				{Constant: "WOLF_PET", Name: "Wolf Pet", CharType: "PET", Species: "ANIMAL", IsBoss: 0, HasHealthbar: true},
				{Constant: "CASTLE_PRISON_SMASH_IRONCAGE_A", Name: "Smashable Ironcage A", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "CASTLE_PRISON_SMASH_KINGSTATUE", Name: "King Statue", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "NORDIC_CAVE_SMASH_KINGSTATUE", Name: "Kingstatue", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "CASTLE_ARENA_SMASH_WEAPONRACK", Name: "Smashable Weaponrack", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "AZTEC_SMASH_WEAPON_RACK", Name: "Smashable Weapon Rack", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "JURASSIC_DINO_SMASH_CAGE_A", Name: "Trap Cage A", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "NORDIC_CAVE_SMASH_CAGE_B", Name: "Smashable Cage", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "NORDIC_VILLAGE_EXPLODING_BARREL", Name: "Exploding Barrel", CharType: "PROP", Species: "CONTAINER", DeathAttack: "BARREL_BOOM"},
				{Constant: "REWARD_CHEST_A", Name: "Treasure Chest", CharType: "PROP", Species: "CONTAINER", IsAttackable: 1, DeathAttack: "CHEST_LOOT"},
				{Constant: "FROZEN_IMP_MINIBOSS", Name: "Frozen Imp", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "FROZEN_CRAZEDYETI", Name: "Frozen Yeti", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "CASTLE_PRISON_WALL_SECRET", Name: "Secret Wall", CharType: "PROP", Species: "DOOR", IsAttackable: 1},
				{Constant: "JURASSIC_DINO_TRAP_CAVE", Name: "Trap Cave", CharType: "PROP", Species: "CONTAINER"},
				{Constant: "CASTLE_SPIKES", Name: "Trap Spike Tile", CharType: "PROP", Species: "TRAP", Weapon1: "EN_SPIKE_WPN"},
				{Constant: "NORDIC_SPIKES", Name: "Trap Spikes", CharType: "PROP", Species: "TRAP", Weapon1: "EN_SPIKE_WPN"},
				{Constant: "AZTEC_FLAMESPIKES", Name: "Spike Tile", CharType: "PROP", Species: "TRAP", Weapon1: "EN_FLAME_SPIKE_TRAP_WEAPON", Attack1: "TRAP_FLAME_SPIKE"},
				{Constant: "NORDIC_GARGOYLE_EMITTER", Name: "Gargoyle Arrow Trap", CharType: "PROP", Species: "TRAP", Weapon1: "EN_ARROW_WPN"},
				{Constant: "MINE_TRAP", Name: "Proximity Mine Trap", CharType: "BEAST", Species: "ENEMY", Weapon1: "EN_MINE_WPN"},
				{Constant: "CASTLE_EXITGATE", Name: "Exit Gate", CharType: "PROP", Species: "DOOR"},
				{Constant: "CASTLE_ARENA_TRAP_TRIGGER", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "NORDIC_TEMPLE_TRAP_TRIGGER_A", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "CASTLE_CATACOMB_TRAP_TRIGGER_B", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "JURASSIC_DINO_TRAP_TRIGGER", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"}
			]
		});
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

		for (_ in 0...FloorState.MAX_WAIT_FRAMES) check(Type.enumEq(fs.frame(), Build("F1")), "FloorState builds up to MAX_WAIT_FRAMES");
		check(Type.enumEq(fs.frame(), GiveUp("F1")), "FloorState gives up after MAX_WAIT_FRAMES");
		check(!fs.isListening(), "FloorState Idle after GiveUp");
		eq(fs.currentFloor(), null, "FloorState current null after GiveUp");

		fs.enter("F2");
		fs.leave();
		check(!fs.isListening(), "FloorState leave -> Idle");
	}

	static function testEffectLatticeTiersAndGameMaster():Void {
		check(EffectKind.DISARM < EffectKind.GATE, "DISARM < GATE");
		check(EffectKind.GATE < EffectKind.TRAP, "GATE < TRAP");
		check(EffectKind.TRAP < EffectKind.AMBUSH, "TRAP < AMBUSH");
		check(EffectKind.AMBUSH < EffectKind.BOSS, "AMBUSH < BOSS");
		eq(EffectKind.join(EffectKind.DISARM, EffectKind.GATE), EffectKind.GATE, "join DISARM/GATE");
		eq(EffectKind.join(EffectKind.TRAP, EffectKind.BOSS), EffectKind.BOSS, "join TRAP/BOSS");
		check(EffectKind.isBoss(EffectKind.BOSS), "BOSS is boss");

		eq(Tiers.BY_KIND.length, EffectKind.COUNT, "Tiers.BY_KIND has 5 specs");
		eq(Tiers.of(EffectKind.DISARM), Tiers.of(EffectKind.GATE), "DISARM & GATE share utility TierSpec");
		eq(Tiers.of(EffectKind.TRAP).color, Tiers.COLOR_TRAP, "TRAP color Terracotta");
		eq(Tiers.of(EffectKind.AMBUSH).color, Tiers.COLOR_AMBUSH, "AMBUSH color Brass");
		eq(Tiers.of(EffectKind.BOSS).color, Tiers.COLOR_BOSS, "BOSS color Plum-Burgundy");
		eq(Tiers.of(EffectKind.BOSS).teethCount, 4, "BOSS teethCount 4");
		eq(Tiers.of(-5).kind, EffectKind.DISARM, "Tiers.of clamps low");
		eq(Tiers.of(99).kind, EffectKind.BOSS, "Tiers.of clamps high");

		var lookup = makeLookup();
		check(lookup.resolve("RIVAL_BATTLE_CHEF").has(NpcMeta.MF_COMBATANT), "RIVAL_BATTLE_CHEF is combatant");
		check(lookup.resolve("RIVAL_BATTLE_CHEF").has(NpcMeta.MF_BOSS), "RIVAL_BATTLE_CHEF is boss");
		check(!lookup.resolve("WOLF_PET").has(NpcMeta.MF_BOSS), "WOLF_PET is not falsely boss");
		check((lookup.resolve("CRAZED_YETI").roleMask & NpcMeta.ROLE_MINIBOSS) != 0, "DungeonEnemy indexes CRAZED_YETI M role");
		check(lookup.resolve("REWARD_CHEST_A").has(NpcMeta.MF_CHEST), "FRIENDLY DeathAttack detects chest");
		check(lookup.resolve("NORDIC_VILLAGE_EXPLODING_BARREL").has(NpcMeta.MF_EXPLODING), "HOSTILE DeathAttack detects exploding barrel");
		check(!lookup.resolve("CASTLE_PRISON_WALL_SECRET").has(NpcMeta.MF_PROP_CONTAINER), "DOOR species excludes secret walls");
		check(lookup.resolve("NORDIC_CAVE_WALL_3X1").has(NpcMeta.MF_WALL_SINK), "GM Prop detects retractable wall");
		eq(Ring.cleanDisplayName("Trap FlameJet", "X", true), "Flame Jet", "cleanDisplayName splits camelCase");
		eq(Ring.cleanDisplayName("Blade TrapTrap Balde", "X", true), "Blade Trap", "Repeated-word truncation fixes DRH typo generically");
		eq(lookup.resolve("CASTLE_ARENA_SMASH_WEAPONRACK").name, "Weapon Rack", "GM self-dictionary splits Weaponrack");
		eq(lookup.resolve("SKELETON_MINIBOSS").name, "Skeleton", "GM boss affix cleanup strips trailing Miniboss");
		eq(lookup.resolve("MINIBOSS").roleMask, NpcMeta.ROLE_MINIBOSS, "Abstract role token MINIBOSS seeded in lookup");
	}

	static function testDashPattern():Void {
		var p = new DashPattern(0, 0.0, 0.0);
		DashPattern.fill(10.0, 22.0, 0.5, p);
		eq(p.count, DashPattern.MIN_DASHES, "small ring clamps to MIN_DASHES");
		near(p.count * p.step, 2.0 * Math.PI, 1e-6, "dash steps span full circle");
		near(p.sweep, p.step * 0.5, 1e-6, "dash sweep matches fraction");

		DashPattern.fill(100.0, 20.0, 0.72, p);
		check(p.count > DashPattern.MIN_DASHES, "large ring scales dash count");
		near(p.count * p.step, 2.0 * Math.PI, 1e-6, "large ring full circle");
		near(p.sweep, p.step * 0.72, 1e-6, "large ring sweep matches fraction");
	}

	static function testCorpusBug1PressurePlatesAndGameMasterLabels():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("decor_rug", "LEProp", "RUG_A", 0, 0),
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
			makeObj("z_garg", "LETrigger", "PROXIMITY_TRIGGER", 250, 10, 60),
			makeObj("garg1", "LETriggerable", "NORDIC_GARGOYLE_EMITTER", 260, 10),
			makeObj("z_flame", "LETrigger", "PROXIMITY_TRIGGER", 280, 10, 60),
			makeObj("fspike", "LETriggerable", "AZTEC_FLAMESPIKES", 290, 10),
			makeObj("cage", "LENPC", "JURASSIC_DINO_SMASH_CAGE_A", 300, 10),
			makeObj("w_cage", "LETrigger", "NPC_LIFE_TRIGGER", 300, 10, 0, "cage"),
			makeObj("ng_c", "LETriggerGate", "NOT_GATE"),
			makeObj("gen_r", "LENPCGenerator", "NPC_GENERATOR", 310, 10, 0, "", "RAPTOR", 2),
			makeObj("mines", "LETriggerable", "MINE_TRAP", 320, 10),
			makeObj("plate4", "LETriggerable", "JURASSIC_DINO_TRAP_TRIGGER", 300, 10)
		];
		var links = [
			new Link("z_disarm", "ng_d"), new Link("ng_d", "spikes1"), new Link("z_disarm", "plate1"),
			new Link("z_gate", "ng_g"), new Link("ng_g", "gate1"), new Link("z_gate", "plate2"),
			new Link("z_dud", "plate3"), new Link("z_garg", "garg1"), new Link("z_flame", "fspike"),
			new Link("w_cage", "ng_c"), new Link("ng_c", "gen_r"), new Link("ng_c", "mines"), new Link("ng_c", "plate4")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		eq(graph.nodeCount, objs.length - 1, "Unwired LEProp skipped at graph ingestion");
		var analysis = LibraryAnalysis.fromGraph(graph, lookup);
		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("default", 0, 0)], analysis, lookup, false);

		eq(rt.hazardCount, 5, "Bug1: dud plate zone dropped, 4 rings + 1 prop kept");
		eq(rt.ringCount, 4, "Bug1: 4 rings in partition 0..ringCount-1");

		var disarmIdx = findHazardAt(rt, 10, 10, false);
		check(disarmIdx >= 0, "Bug1: disarm zone found");
		eq(rt.heffect[disarmIdx], EffectKind.DISARM, "Bug1: disarm effect is DISARM");
		eq(rt.hsummary[disarmIdx], "Disarms Trap", "Bug1: disarm summary clean");

		var gateIdx = findHazardAt(rt, 100, 10, false);
		check(gateIdx >= 0, "Bug1: gate zone found");
		eq(rt.heffect[gateIdx], EffectKind.GATE, "Bug1: gate effect is GATE");
		check((rt.hflags[gateIdx] & FloorRuntime.HF_OPENS_GATE) != 0, "Bug1: HF_OPENS_GATE set");
		eq(rt.hsummary[gateIdx], "Opens Gate", "Bug1: gate summary clean");

		var gargIdx = findHazardAt(rt, 250, 10, false);
		eq(rt.hsummary[gargIdx], "Gargoyle Arrow Trap", "GMNpc.Name fixes Nordic Gargoyle Arrow Trap");

		var flameIdx = findHazardAt(rt, 280, 10, false);
		eq(rt.hsummary[flameIdx], "Flame Spike Trap", "Attack1 refinement upgrades Spike Tile -> Flame Spike Trap");

		var cageIdx = findHazardAt(rt, 300, 10, true);
		check(cageIdx >= rt.ringCount, "Bug1: prop trap stored in prop partition");
		eq(rt.hsummary[cageIdx], "2x Raptor + Proximity Mine Trap", "Bug1: plate ignored, GMNpc mine label used");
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
			new Link("z_ice", "sui_imp"), new Link("z_ice", "sui_yeti"),
			new Link("lt_imp", "ng_imp"), new Link("ng_imp", "gen_imp"),
			new Link("lt_yeti", "ng_yeti"), new Link("ng_yeti", "gen_yeti")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("default", 0, 0)], LibraryAnalysis.fromGraph(graph, lookup), lookup, false);
		var zIce = findHazardAt(rt, 10, 20, false);
		check(zIce >= 0, "Bug2: Ice Dragon freeze zone emitted");
		eq(rt.heffect[zIce], EffectKind.BOSS, "Bug2: Ice Dragon freeze zone promoted to BOSS");
		eq(rt.hsummary[zIce], "BOSS: Imp + 2x Crazed Yeti", "Bug2+Bug4: clean canonical BOSS summary");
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
			new Link("z_wave", "or1"), new Link("or1", "tm1"), new Link("tm1", "ng_phase"), new Link("ng_phase", "spikes"),
			new Link("or1", "ng_off"), new Link("ng_off", "tm2"), new Link("tm2", "ng_phase2"), new Link("ng_phase2", "spikes")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("default", 0, 0)], LibraryAnalysis.fromGraph(graph, lookup), lookup, false);
		var zIdx = findHazardAt(rt, 10, 30, false);
		check(zIdx >= 0, "Bug3: dual-parity timer zone emitted");
		eq(rt.heffect[zIdx], EffectKind.TRAP, "Bug3: effect is TRAP");
		eq(rt.hsummary[zIdx], "Spike Trap", "Bug3: normalized Spike Trap with no contradictory Disarms Trap");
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
			new Link("z_local", "sui_local"), new Link("z_remote", "sui_rem"),
			new Link("z_dino", "lt_cave"), new Link("lt_cave", "gen_fod"), new Link("lt_cave", "gen_bru"),
			new Link("w_sw", "ng_sw"), new Link("ng_sw", "gen_sw"),
			new Link("w_cage", "gen_fod"), new Link("w_stat", "ng_st"), new Link("ng_st", "kill_all")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("default", 0, 0)], LibraryAnalysis.fromGraph(graph, lookup), lookup, false);

		check(findHazardAt(rt, 100, 100, false) < 0, "Bug5: local 1-barrel fuse suppressed");
		var rem = findHazardAt(rt, 300, 100, false);
		check(rem >= 0, "Bug5: remote bomb plate kept");
		eq(rt.heffect[rem], EffectKind.TRAP, "Bug5: remote bomb plate is TRAP");
		eq(rt.hsummary[rem], "Exploding Barrels", "Bug5: remote bomb plate summary");

		var dino = findHazardAt(rt, 500, 100, false);
		check(dino >= 0, "Bug5: PROXIMITY -> NPC_LIFE_TRIGGER recovered");
		eq(rt.hsummary[dino], "3x Bruiser + 3x Fodder", "Bug4: deterministic Bruiser > Fodder ordering");

		check(findHazardAt(rt, 600, 100, true) < 0, "DOOR species secret wall excluded");

		var cage = findHazardAt(rt, 700, 100, true);
		check(cage >= 0, "Iron Cage prop emitted");
		check((rt.hflags[cage] & FloorRuntime.HF_PROP_HIT) != 0, "NPC_DAMAGE_TRIGGER sets HF_PROP_HIT");
		eq(rt.hlabel[cage], "Iron Cage", "Bug4: Ironcage -> Iron Cage");

		var stat = findHazardAt(rt, 800, 100, true);
		check(stat >= 0, "King Statue prop emitted");
		eq(rt.hlabel[stat], "King Statue", "Bug4: Kingstatue -> King Statue");
		eq(rt.hsummary[stat], "Clears Enemies", "Bug4: FLOOR_KILL_ALL_NPCS -> Clears Enemies");
		eq(rt.heffect[stat], EffectKind.GATE, "Bug4: Clears Enemies is GATE");
	}

	static function testUnifiedFloorRuntimeSafeBubbleAndBrokenExpiry():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z1", "LETrigger", "PROXIMITY_TRIGGER", 200, 0, 50, "", "", 1, true),
			makeObj("sp1", "LETriggerable", "CASTLE_SPIKES", 210, 0),
			makeObj("z2", "LETrigger", "PROXIMITY_TRIGGER", 500, 0, 40, "", "", 1, true),
			makeObj("g2", "LENPCGenerator", "NPC_GENERATOR", 500, 0, 0, "", "FODDER", 3),
			makeObj("p1", "LENPC", "CASTLE_PRISON_SMASH_IRONCAGE_A", 350, 0),
			makeObj("wp1", "LETrigger", "NPC_LIFE_TRIGGER", 350, 0, 0, "p1"),
			makeObj("ng_p", "LETriggerGate", "NOT_GATE")
		];
		var links = [
			new Link("z1", "sp1"), new Link("z2", "g2"), new Link("wp1", "ng_p"), new Link("ng_p", "g2")
		];
		var graph = TileGraph.fromObjects(objs, links, lookup);
		var analysis = LibraryAnalysis.fromGraph(graph, lookup, "t1");

		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("t1", 0, 0)], analysis, lookup, false);
		eq(rt.ringCount, 2, "Unified SoA: 2 rings");
		eq(rt.hazardCount, 3, "Unified SoA: 2 rings + 1 prop = 3 hazards");
		near(rt.hx[0], 200.0, 1e-6, "SoA hx[0]");
		near(rt.hradius[0], 50.0, 1e-6, "SoA hradius[0]");
		near(rt.hradiusSq[0], 2500.0, 1e-6, "SoA hradiusSq[0]");
		eq(rt.heffect[1], EffectKind.AMBUSH, "SoA heffect[1]");
		check((rt.hflags[2] & FloorRuntime.HF_PROP) != 0, "Index 2 is prop hazard");
		check(rt.heroBubbleValid[0] == 0, "safe bubble starts invalid");
		check(rt.findTargetHead("CASTLE_SPIKES", 210.0, 0.0) >= 0, "O(1) target placement index resolves spike");
		check(rt.findPropHead("CASTLE_PRISON_SMASH_IRONCAGE_A", 350.0, 0.0) == 2, "O(1) prop placement index resolves cage");
		rt.clearDirty(FloorRuntime.DIRTY_ALL);

		var hx:Array<Float> = [0.0]; var hy:Array<Float> = [0.0];
		check(rt.step(1000, hx, hy, 1, 1), "First step runs full scan");
		check(rt.heroBubbleValid[0] != 0, "Safe bubble armed");
		near(rt.heroSafeR[0], 150.0, 1e-5, "Safe bubble radius equals exact min boundary distance 150");
		check(!rt.isRingInside(0), "Player outside ring 0");
		eq(rt.dirty, 0, "No state change -> dirty == 0");

		hx[0] = 100.0;
		check(!rt.step(1016, hx, hy, 1, 1), "Inside safe bubble skips scan");
		eq(rt.bubbleSkips, 1, "bubbleSkips == 1");
		hx[0] = 149.0;
		check(!rt.step(1032, hx, hy, 1, 1), "149 < 150 still skipped");
		eq(rt.bubbleSkips, 2, "bubbleSkips == 2");

		hx[0] = 150.0;
		check(rt.step(1048, hx, hy, 1, 1), "Boundary crossing triggers scan");
		check(rt.isRingInside(0), "Ring 0 entry detected");
		eq(rt.hstatus[0], FloorRuntime.STATUS_CLEARED, "One-shot non-gen trap settles to CLEARED");
		check(rt.hasDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD), "State change marks dirty");

		// Test prop lifecycle & broken memory expiry inside unified SoA
		rt.markPropLive(2, 350.0, 0.0);
		check((rt.hbits[2] & FloorRuntime.HB_PROP_LIVE) != 0, "Prop marked live");
		rt.markPropBroken(2, 350.0, 0.0, 2000);
		check((rt.hbits[2] & FloorRuntime.HB_PROP_BROKEN) != 0, "Prop marked broken");
		check(rt.hasBrokenMemory(), "Broken memory scheduled");
		rt.step(8499, hx, hy, 1, 1);
		check((rt.hbits[2] & FloorRuntime.HB_PROP_BROKEN) != 0, "Broken memory still active before 6500ms");
		rt.step(8500, hx, hy, 1, 1);
		check((rt.hbits[2] & FloorRuntime.HB_PROP_BROKEN) == 0, "Broken memory expires cleanly at 6500ms");
		check(!rt.hasBrokenMemory(), "nextExpireMs cleared");

		// Test secret-room reveal preservation + O(Z+P) remap for BOTH rings and props
		var remap:Array<Int> = [];
		rt.loadAnalysis([new TileInfo("t1", 0, 0), new TileInfo("t1", 900, 0)], analysis, lookup, true, remap);
		eq(rt.ringCount, 4, "Secret room added 2 more rings");
		eq(rt.hazardCount, 6, "Secret room added 2 more rings + 1 more prop");
		eq(rt.hstatus[0], FloorRuntime.STATUS_CLEARED, "Cleared ring 0 preserved across reveal");
		eq(remap[0], 0, "Remap tracks ring 0 -> 0");
		eq(remap[2], 4, "Remap tracks prop 2 -> 4 after ring partition grew");
		check(rt.heroBubbleValid[0] == 0, "Safe bubble invalidated on reveal");

		rt.clearDirty(FloorRuntime.DIRTY_ALL);
		rt.commitHudBubble(0.0, 0.0, 80.0);
		check(rt.canSkipHudScan(50.0, 0.0), "HUD safe bubble skips inside 80px");
		check(!rt.canSkipHudScan(80.0, 0.0), "HUD safe bubble exits at 80px");
		rt.markDirty(FloorRuntime.DIRTY_PROPS);
		check(!rt.canSkipHudScan(0.0, 0.0), "DIRTY_PROPS overrides HUD safe bubble");
	}

	static function testCoopMultiHeroSafeBubblesAndLateJoinGate():Void {
		var lookup = makeLookup();
		var objs = [
			makeObj("z_all", "LETrigger", "PROXIMITY_ALL_HERO", 200, 0, 50, "", "", 1, false),
			makeObj("sp_all", "LETriggerable", "CASTLE_SPIKES", 210, 0),
			makeObj("z_gate", "LETrigger", "PROXIMITY_TRIGGER", 600, 0, 50, "", "", 1, true),
			makeObj("ng_g", "LETriggerGate", "NOT_GATE"),
			makeObj("g1", "LETriggerable", "CASTLE_EXITGATE", 620, 0),
			makeObj("z_dis", "LETrigger", "PROXIMITY_TRIGGER", 900, 0, 50, "", "", 1, true),
			makeObj("ng_d", "LETriggerGate", "NOT_GATE"),
			makeObj("sp_d", "LETriggerable", "CASTLE_SPIKES", 920, 0)
		];
		var links = [
			new Link("z_all", "sp_all"), new Link("z_gate", "ng_g"), new Link("ng_g", "g1"),
			new Link("z_dis", "ng_d"), new Link("ng_d", "sp_d")
		];
		var rt = new FloorRuntime();
		rt.loadAnalysis([new TileInfo("t", 0, 0)], LibraryAnalysis.fromGraph(TileGraph.fromObjects(objs, links, lookup), lookup, "t"), lookup, false);

		// Late-join already-opened one-shot gate clears without HB_HAD_HERO; DISARM ring does NOT falsely clear.
		rt.htargetTotal[1] = 1; rt.htargetMatched[1] = 1;
		check(rt.recomputeRingStatus(1, 1000), "Late-join one-shot opened gate immediately clears");
		eq(rt.hstatus[1], FloorRuntime.STATUS_CLEARED, "Gate ring is CLEARED on late-join");
		rt.htargetTotal[2] = 1; rt.htargetMatched[2] = 1;
		check(!rt.recomputeRingStatus(2, 1000), "DISARM ring does not falsely clear without HB_HAD_HERO");
		eq(rt.hstatus[2], FloorRuntime.STATUS_ARMED, "DISARM ring stays ARMED");

		// 2-hero co-op per-hero safe bubbles + 4-bit hheroMask + PROXIMITY_ALL_HERO
		var hx:Array<Float> = [0.0, 400.0]; var hy:Array<Float> = [0.0, 0.0];
		check(rt.step(1000, hx, hy, 2, 101), "Co-op initial step builds both bubbles");
		near(rt.heroSafeR[0], 150.0, 1e-5, "Hero 0 safe radius == 150");
		near(rt.heroSafeR[1], 150.0, 1e-5, "Hero 1 safe radius == 150");
		hx[0] = 50.0; hx[1] = 350.0;
		check(!rt.step(1016, hx, hy, 2, 101), "Co-op both heroes inside safe bubbles -> O(1) skip!");
		eq(rt.bubbleSkips, 1, "Co-op bubbleSkips == 1");
		// Hero 0 enters ALL_HERO ring while Hero 1 stays outside -> still not inside ALL_HERO, Hero 1 bubble untouched!
		hx[0] = 200.0;
		check(rt.step(1032, hx, hy, 2, 101), "Hero 0 exits bubble -> only hero 0 rescanned");
		eq(rt.hheroMask[0], 1, "Hero 0 bit set in hheroMask[0]");
		check(!rt.isRingInside(0), "ALL_HERO ring not active with only 1 of 2 heroes");
		near(rt.heroAnchorX[1], 400.0, 1e-5, "Hero 1 bubble anchor preserved untouched");
		// Hero 1 now joins Hero 0 inside ALL_HERO ring -> both bits set -> active!
		hx[1] = 200.0;
		check(rt.step(1048, hx, hy, 2, 101), "Hero 1 enters ring 0");
		eq(rt.hheroMask[0], 3, "Both hero bits set in hheroMask[0]");
		check(rt.isRingInside(0), "ALL_HERO ring active when all live heroes inside");
	}

	static function findHazardAt(rt:FloorRuntime, x:Float, y:Float, isProp:Bool):Int {
		var start = isProp ? rt.ringCount : 0;
		var end = isProp ? rt.hazardCount : rt.ringCount;
		for (i in start...end) if (Math.abs(rt.hx[i] - x) < 0.5 && Math.abs(rt.hy[i] - y) < 0.5) return i;
		return -1;
	}

	static function main():Void {
		testFloorState();
		testEffectLatticeTiersAndGameMaster();
		testDashPattern();
		testCorpusBug1PressurePlatesAndGameMasterLabels();
		testCorpusBug2SuicideChaining();
		testCorpusBug3TimerParityAndDedup();
		testCorpusBug4And5NamesBarrelsAndSecretWalls();
		testUnifiedFloorRuntimeSafeBubbleAndBrokenExpiry();
		testCoopMultiHeroSafeBubblesAndLateJoinGate();

		Sys.println("TestSuite: " + passed + " passed, " + failed + " failed.");
		if (failed > 0) Sys.exit(1);
	}
}

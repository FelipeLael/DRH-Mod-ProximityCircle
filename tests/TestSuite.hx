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
			spawnConst:String = "", maxSpawns:Int = 1, triggerOnce:Bool = false):Dynamic {
		return {
			id: id, type: type, constant: constant, x: x, y: y, radius: radius,
			npcId: npcId, spawnConstant: spawnConst, maxSpawns: maxSpawns, triggerOnce: triggerOnce
		};
	}

	static function makeLink(src:String, dst:String):Dynamic return {triggerId: src, triggerableId: dst};

	static function makeAnalysis(tileId:String, objs:Array<Dynamic>, links:Array<Dynamic>):LibraryAnalysis {
		return Ring.prepareLibrary({LETiles: [{id: tileId, LEObjects: objs}], LETriggers: links});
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
				{Constant: "MINE_TRAP", Name: "Proximity Mine Trap", CharType: "ENEMY", Species: "TRAP", Weapon1: "EN_MINE_WPN"},
				{Constant: "LION", Name: "Lion", CharType: "BEAST", Species: "ANIMAL", Weapon1: "EN_LION_WPN"},
				{Constant: "CASTLE_EXITGATE", Name: "Exit Gate", CharType: "PROP", Species: "DOOR"},
				{Constant: "CASTLE_ARENA_TRAP_TRIGGER", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "NORDIC_TEMPLE_TRAP_TRIGGER_A", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "CASTLE_CATACOMB_TRAP_TRIGGER_B", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"},
				{Constant: "JURASSIC_DINO_TRAP_TRIGGER", Name: "Plate", CharType: "PROP", Species: "TRIGGER", ActivateSound: "TEMP_SwitchHit2b"}
			]
		});
	}

	static function findHazardAt(hazards:Array<Hazard>, x:Float, y:Float, isProp:Bool):Null<Hazard> {
		for (i in 0...hazards.length) {
			var h = hazards[i];
			if (h.isProp == isProp && Math.abs(h.x - x) < 0.5 && Math.abs(h.y - y) < 0.5) return h;
		}
		return null;
	}

	static function countRings(hazards:Array<Hazard>):Int {
		var n = 0;
		while (n < hazards.length && !hazards[n].isProp) n++;
		return n;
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
		eq(lookup.resolve("LION").name, "Lion", "1-word combatant does not get Trap suffix");
		check(lookup.resolve("LION").has(NpcMeta.MF_COMBATANT), "LION is combatant");
		check(lookup.resolve("MINE_TRAP").has(NpcMeta.MF_ATTACK_TRAP), "ENEMY/TRAP stays attack trap");
		check(!lookup.resolve("MINE_TRAP").has(NpcMeta.MF_COMBATANT), "ENEMY/TRAP is not combatant");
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
		var objs:Array<Dynamic> = [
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
		var links:Array<Dynamic> = [
			makeLink("z_disarm", "ng_d"), makeLink("ng_d", "spikes1"), makeLink("z_disarm", "plate1"),
			makeLink("z_gate", "ng_g"), makeLink("ng_g", "gate1"), makeLink("z_gate", "plate2"),
			makeLink("z_dud", "plate3"), makeLink("z_garg", "garg1"), makeLink("z_flame", "fspike"),
			makeLink("w_cage", "ng_c"), makeLink("ng_c", "gen_r"), makeLink("ng_c", "mines"), makeLink("ng_c", "plate4")
		];
		var hazards = Ring.buildFloor([new TileInfo("default", 0, 0)], makeAnalysis("default", objs, links), lookup);

		eq(hazards.length, 5, "Bug1: dud plate zone dropped, 4 rings + 1 prop kept");
		eq(countRings(hazards), 4, "Bug1: 4 rings partitioned before props");

		var disarm = findHazardAt(hazards, 10, 10, false);
		check(disarm != null, "Bug1: disarm zone found");
		eq(disarm.effect, EffectKind.DISARM, "Bug1: disarm effect is DISARM");
		eq(disarm.summary, "Disarms Trap", "Bug1: disarm summary clean");

		var gate = findHazardAt(hazards, 100, 10, false);
		check(gate != null, "Bug1: gate zone found");
		eq(gate.effect, EffectKind.GATE, "Bug1: gate effect is GATE");
		check(gate.has(Hazard.HF_OPENS_GATE), "Bug1: HF_OPENS_GATE set");
		eq(gate.summary, "Opens Gate", "Bug1: gate summary clean");

		var garg = findHazardAt(hazards, 250, 10, false);
		eq(garg.summary, "Gargoyle Arrow Trap", "GMNpc.Name fixes Nordic Gargoyle Arrow Trap");

		var flame = findHazardAt(hazards, 280, 10, false);
		eq(flame.summary, "Flame Spike Trap", "Attack1 refinement upgrades Spike Tile -> Flame Spike Trap");

		var cage = findHazardAt(hazards, 300, 10, true);
		check(cage != null && cage.isProp, "Bug1: prop trap stored in prop partition");
		eq(cage.summary, "2x Raptor + Proximity Mine Trap", "Bug1: plate ignored, GMNpc mine label used");
	}

	static function testCorpusBug2SuicideChaining():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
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
		var links:Array<Dynamic> = [
			makeLink("z_ice", "sui_imp"), makeLink("z_ice", "sui_yeti"),
			makeLink("lt_imp", "ng_imp"), makeLink("ng_imp", "gen_imp"),
			makeLink("lt_yeti", "ng_yeti"), makeLink("ng_yeti", "gen_yeti")
		];
		var hazards = Ring.buildFloor([new TileInfo("default", 0, 0)], makeAnalysis("default", objs, links), lookup);
		var zIce = findHazardAt(hazards, 10, 20, false);
		check(zIce != null, "Bug2: Ice Dragon freeze zone emitted");
		eq(zIce.effect, EffectKind.BOSS, "Bug2: Ice Dragon freeze zone promoted to BOSS");
		eq(zIce.summary, "BOSS: Imp + 2x Crazed Yeti", "Bug2+Bug4: clean canonical BOSS summary");
	}

	static function testCorpusBug3TimerParityAndDedup():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
			makeObj("z_wave", "LETrigger", "PROXIMITY_TRIGGER", 10, 30, 80),
			makeObj("or1", "LETriggerGate", "OR_GATE"),
			makeObj("tm1", "LETrigger", "AUTO_TIMER_TRIGGER"),
			makeObj("ng_phase", "LETriggerGate", "NOT_GATE"),
			makeObj("ng_off", "LETriggerGate", "NOT_GATE"),
			makeObj("tm2", "LETrigger", "ASYM_AUTO_TIMER_TRIGGER"),
			makeObj("ng_phase2", "LETriggerGate", "NOT_GATE"),
			makeObj("spikes", "LETriggerable", "NORDIC_SPIKES", 50, 30)
		];
		var links:Array<Dynamic> = [
			makeLink("z_wave", "or1"), makeLink("or1", "tm1"), makeLink("tm1", "ng_phase"), makeLink("ng_phase", "spikes"),
			makeLink("or1", "ng_off"), makeLink("ng_off", "tm2"), makeLink("tm2", "ng_phase2"), makeLink("ng_phase2", "spikes")
		];
		var hazards = Ring.buildFloor([new TileInfo("default", 0, 0)], makeAnalysis("default", objs, links), lookup);
		var z = findHazardAt(hazards, 10, 30, false);
		check(z != null, "Bug3: dual-parity timer zone emitted");
		eq(z.effect, EffectKind.TRAP, "Bug3: effect is TRAP");
		eq(z.summary, "Spike Trap", "Bug3: normalized Spike Trap with no contradictory Disarms Trap");
	}

	static function testCorpusBug4And5NamesBarrelsAndSecretWalls():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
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
		var links:Array<Dynamic> = [
			makeLink("z_local", "sui_local"), makeLink("z_remote", "sui_rem"),
			makeLink("z_dino", "lt_cave"), makeLink("lt_cave", "gen_fod"), makeLink("lt_cave", "gen_bru"),
			makeLink("w_sw", "ng_sw"), makeLink("ng_sw", "gen_sw"),
			makeLink("w_cage", "gen_fod"), makeLink("w_stat", "ng_st"), makeLink("ng_st", "kill_all")
		];
		var hazards = Ring.buildFloor([new TileInfo("default", 0, 0)], makeAnalysis("default", objs, links), lookup);

		check(findHazardAt(hazards, 100, 100, false) == null, "Bug5: local 1-barrel fuse suppressed");
		var rem = findHazardAt(hazards, 300, 100, false);
		check(rem != null, "Bug5: remote bomb plate kept");
		eq(rem.effect, EffectKind.TRAP, "Bug5: remote bomb plate is TRAP");
		eq(rem.summary, "Exploding Barrels", "Bug5: remote bomb plate summary");

		var dino = findHazardAt(hazards, 500, 100, false);
		check(dino != null, "Bug5: PROXIMITY -> NPC_LIFE_TRIGGER recovered");
		eq(dino.summary, "3x Bruiser + 3x Fodder", "Bug4: deterministic Bruiser > Fodder ordering");

		check(findHazardAt(hazards, 600, 100, true) == null, "DOOR species secret wall excluded");

		var cage = findHazardAt(hazards, 700, 100, true);
		check(cage != null, "Iron Cage prop emitted");
		check(cage.has(Hazard.HF_PROP_HIT), "NPC_DAMAGE_TRIGGER sets HF_PROP_HIT");
		eq(cage.label, "Iron Cage", "Bug4: Ironcage -> Iron Cage");

		var stat = findHazardAt(hazards, 800, 100, true);
		check(stat != null, "King Statue prop emitted");
		eq(stat.label, "King Statue", "Bug4: Kingstatue -> King Statue");
		eq(stat.summary, "Clears Enemies", "Bug4: FLOOR_KILL_ALL_NPCS -> Clears Enemies");
		eq(stat.effect, EffectKind.GATE, "Bug4: Clears Enemies is GATE");
	}

	static function testHazardLifecycleBrokenExpiryAndSecretRoomReuse():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
			makeObj("z1", "LETrigger", "PROXIMITY_TRIGGER", 200, 0, 50, "", "", 1, true),
			makeObj("sp1", "LETriggerable", "CASTLE_SPIKES", 210, 0),
			makeObj("z2", "LETrigger", "PROXIMITY_TRIGGER", 500, 0, 40, "", "", 1, true),
			makeObj("g2", "LENPCGenerator", "NPC_GENERATOR", 500, 0, 0, "", "FODDER", 3),
			makeObj("p1", "LENPC", "CASTLE_PRISON_SMASH_IRONCAGE_A", 350, 0),
			makeObj("wp1", "LETrigger", "NPC_LIFE_TRIGGER", 350, 0, 0, "p1"),
			makeObj("ng_p", "LETriggerGate", "NOT_GATE")
		];
		var links:Array<Dynamic> = [
			makeLink("z1", "sp1"), makeLink("z2", "g2"), makeLink("wp1", "ng_p"), makeLink("ng_p", "g2")
		];
		var analysis = makeAnalysis("t1", objs, links);
		var hazards = Ring.buildFloor([new TileInfo("t1", 0, 0)], analysis, lookup);

		eq(countRings(hazards), 2, "Unified Hazard: 2 rings");
		eq(hazards.length, 3, "Unified Hazard: 2 rings + 1 prop = 3 hazards");
		var r0 = hazards[0]; var r1 = hazards[1]; var p0 = hazards[2];
		near(r0.x, 200.0, 1e-6, "Hazard x");
		near(r0.radius, 50.0, 1e-6, "Hazard radius");
		near(r0.radiusSq, 2500.0, 1e-6, "Hazard radiusSq");
		eq(r1.effect, EffectKind.AMBUSH, "Ring 1 effect is AMBUSH");
		check(p0.isProp && p0.has(Hazard.HF_PROP), "Index 2 is prop hazard");
		eq(r0.targets.length, 1, "Ring 0 has 1 TargetRef");
		eq(r0.targets[0].constant, "CASTLE_SPIKES", "Ring 0 target constant");

		// Trigger one-shot non-gen trap
		r0.inside = true; r0.hadHero = true; r0.enterMs = 1000;
		check(r0.recomputeStatus(1000), "One-shot non-gen trap changes status on step");
		eq(r0.status, Hazard.STATUS_CLEARED, "One-shot non-gen trap settles to CLEARED");

		// Prop lifecycle & broken memory expiry
		p0.markPropLive(350.0, 0.0);
		check(p0.propLive, "Prop marked live");
		p0.markPropBroken(350.0, 0.0, 2000);
		check(!p0.propLive, "Broken prop no longer live");
		check(p0.isBrokenMemory(8499), "Broken memory active before 6500ms");
		check(!p0.isBrokenMemory(8500), "Broken memory expires cleanly at 6500ms");

		// Secret-room reveal reuses EXACT same Hazard instances (zero index remapping!)
		var after = Ring.buildFloor([new TileInfo("t1", 0, 0), new TileInfo("t1", 900, 0)], analysis, lookup, hazards);
		eq(countRings(after), 4, "Secret room added 2 more rings");
		eq(after.length, 6, "Secret room added 2 more rings + 1 more prop");
		check(after[0] == r0, "Existing ring 0 object reused verbatim");
		check(after[1] == r1, "Existing ring 1 object reused verbatim");
		check(after[4] == p0, "Existing prop object reused verbatim at new partition slot");
		eq(after[0].status, Hazard.STATUS_CLEARED, "Cleared ring 0 state preserved across reveal");
	}

	static function testLateJoinGateAndDisarmSafety():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
			makeObj("z_all", "LETrigger", "PROXIMITY_ALL_HERO", 200, 0, 50, "", "", 1, false),
			makeObj("sp_all", "LETriggerable", "CASTLE_SPIKES", 210, 0),
			makeObj("z_gate", "LETrigger", "PROXIMITY_TRIGGER", 600, 0, 50, "", "", 1, true),
			makeObj("ng_g", "LETriggerGate", "NOT_GATE"),
			makeObj("g1", "LETriggerable", "CASTLE_EXITGATE", 620, 0),
			makeObj("z_dis", "LETrigger", "PROXIMITY_TRIGGER", 900, 0, 50, "", "", 1, true),
			makeObj("ng_d", "LETriggerGate", "NOT_GATE"),
			makeObj("sp_d", "LETriggerable", "CASTLE_SPIKES", 920, 0)
		];
		var links:Array<Dynamic> = [
			makeLink("z_all", "sp_all"), makeLink("z_gate", "ng_g"), makeLink("ng_g", "g1"),
			makeLink("z_dis", "ng_d"), makeLink("ng_d", "sp_d")
		];
		var hazards = Ring.buildFloor([new TileInfo("t", 0, 0)], makeAnalysis("t", objs, links), lookup);
		var zAll = hazards[0]; var zGate = hazards[1]; var zDis = hazards[2];

		check(zAll.has(Hazard.HF_ALL_HERO), "PROXIMITY_ALL_HERO sets HF_ALL_HERO");
		eq(zAll.label, "Floor Ring (All Hero)", "PROXIMITY_ALL_HERO label");

		// Late-join already-opened one-shot gate clears without hadHero; DISARM ring does NOT falsely clear.
		zGate.targetTotal = 1; zGate.targetMatched = 1;
		check(zGate.recomputeStatus(1000), "Late-join one-shot opened gate immediately clears");
		eq(zGate.status, Hazard.STATUS_CLEARED, "Gate ring is CLEARED on late-join");

		zDis.targetTotal = 1; zDis.targetMatched = 1;
		check(!zDis.recomputeStatus(1000), "DISARM ring does not falsely clear without hadHero");
		eq(zDis.status, Hazard.STATUS_ARMED, "DISARM ring stays ARMED");
	}

	static function testPhase2KillGatePartialSpawnsAndLockLatch():Void {
		var lookup = makeLookup();
		var objs:Array<Dynamic> = [
			// Case 1: Castle Prison EXIT_TILE pattern (MINIBOSSx3 unlocks gate; FODDERx10 is optional; P1 spikes excluded from unlock targets)
			makeObj("z_exit", "LETrigger", "PROXIMITY_TRIGGER", 100, 0, 180, "", "", 1, true),
			makeObj("g_req", "LENPCGeneratorWithAllSpawnsDeadTrigger", "NPC_GENERATOR_ALL_SPAWNS_DEAD_TRIGGER", 120, 0, 0, "", "MINIBOSS", 3),
			makeObj("g_opt1", "LENPCGenerator", "NPC_GENERATOR", 130, 0, 0, "", "FODDER", 5),
			makeObj("g_opt2", "LENPCGenerator", "NPC_GENERATOR", 140, 0, 0, "", "FODDER", 5),
			makeObj("sp_side", "LETriggerable", "CASTLE_SPIKES", 150, 0),
			makeObj("ng_exit", "LETriggerGate", "NOT_GATE"),
			makeObj("exit_gate", "LETriggerable", "CASTLE_EXITGATE", 200, 0),
			// Case 2: Arena Gauntlet lock-until-dead AND_GATE latch (self-locked jail gate excluded from unlockTargets so it doesn't falsely pre-clear)
			makeObj("z_jail", "LETrigger", "PROXIMITY_TRIGGER", 500, 0, 100, "", "", 1, true),
			makeObj("g_wave", "LENPCGeneratorWithAllSpawnsDeadTrigger", "NPC_GENERATOR_ALL_SPAWNS_DEAD_TRIGGER", 520, 0, 0, "", "RAPTOR", 4),
			makeObj("ng_wave", "LETriggerGate", "NOT_GATE"),
			makeObj("and_lock", "LETriggerGate", "AND_GATE"),
			makeObj("ng_jail", "LETriggerGate", "NOT_GATE"),
			makeObj("jail_gate", "LETriggerable", "CASTLE_EXITGATE", 560, 0)
		];
		var links:Array<Dynamic> = [
			makeLink("z_exit", "g_req"), makeLink("z_exit", "g_opt1"), makeLink("z_exit", "g_opt2"), makeLink("z_exit", "sp_side"),
			makeLink("g_req", "ng_exit"), makeLink("ng_exit", "exit_gate"),
			makeLink("z_jail", "g_wave"), makeLink("z_jail", "and_lock"),
			makeLink("g_wave", "ng_wave"), makeLink("ng_wave", "and_lock"),
			makeLink("and_lock", "ng_jail"), makeLink("ng_jail", "jail_gate")
		];
		var hazards = Ring.buildFloor([new TileInfo("t", 0, 0)], makeAnalysis("t", objs, links), lookup);

		var exit = findHazardAt(hazards, 100, 0, false);
		check(exit != null, "Phase2: Castle Prison exit ring emitted");
		check(exit.has(Hazard.HF_UNLOCKS_GATE), "Phase2: HF_UNLOCKS_GATE set");
		eq(exit.effect, EffectKind.BOSS, "Phase2: BOSS effect preserved");
		eq(exit.generators.length, 1, "Phase2: only required MINIBOSS generator tracked (optional FODDER excluded)");
		eq(exit.summary, "Kill 3x Mini-Boss -> Gate + Spike Trap", "Phase2: concise required-kill gate + side trap summary");
		eq(exit.targets.length, 1, "Phase2: only downstream Exit Gate tracked (side P1 spikes excluded)");
		eq(exit.targets[0].constant, "CASTLE_EXITGATE", "Phase2: Exit Gate constant");

		// Gate opening immediately clears ring even if surviving spawns remain (e.g. Nordic Caves 15s failsafe or late-join)
		exit.liveSpawns = 5; exit.targetTotal = 1; exit.targetMatched = 0;
		exit.recomputeStatus(1000);
		eq(exit.status, Hazard.STATUS_ACTIVE, "Phase2: ACTIVE while gate still closed and spawns alive");
		exit.targetMatched = 1;
		exit.recomputeStatus(1050);
		eq(exit.status, Hazard.STATUS_CLEARED, "Phase2: gate opening immediately clears ring despite surviving spawns");

		var jail = findHazardAt(hazards, 500, 0, false);
		check(jail != null, "LockLatch: Arena Gauntlet jail ring emitted");
		check(jail.has(Hazard.HF_UNLOCKS_GATE), "LockLatch: Phase 2 unlocks jail gate on wave death");
		eq(jail.targets.length, 0, "LockLatch: self-locked jail gate excluded from unlockTargets (never falsely pre-clears)");
		eq(jail.summary, "Kill 4x Raptor -> Gate + Locks Gate", "LockLatch: reports Locks Gate on step instead of false Opens Gate");
	}

	static function main():Void {
		testEffectLatticeTiersAndGameMaster();
		testDashPattern();
		testCorpusBug1PressurePlatesAndGameMasterLabels();
		testCorpusBug2SuicideChaining();
		testCorpusBug3TimerParityAndDedup();
		testCorpusBug4And5NamesBarrelsAndSecretWalls();
		testHazardLifecycleBrokenExpiryAndSecretRoomReuse();
		testLateJoinGateAndDisarmSafety();
		testPhase2KillGatePartialSpawnsAndLockLatch();

		Sys.println("TestSuite: " + passed + " passed, " + failed + " failed.");
		if (failed > 0) Sys.exit(1);
	}
}

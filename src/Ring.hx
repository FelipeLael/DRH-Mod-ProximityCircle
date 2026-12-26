package mods.proximity_circle;

/** Ordered severity lattice: DISARM (0) < GATE (1) < TRAP (2) < AMBUSH (3) < BOSS (4). */
class EffectKind {
	public static final DISARM:Int = 0; public static final GATE:Int = 1; public static final TRAP:Int = 2;
	public static final AMBUSH:Int = 3; public static final BOSS:Int = 4; public static final COUNT:Int = 5;
	public static function join(a:Int, b:Int):Int return a > b ? a : b;
	public static function isBoss(kind:Int):Bool return kind >= BOSS;
}

class TierSpec {
	public var kind:Int; public var color:UInt; public var pitch:Float; public var fraction:Float;
	public var coreWidth:Float; public var inkWidth:Float; public var washWidth:Float;
	public var teethCount:Int; public var teethDepth:Float;
	public var inkAlpha:Float; public var coreAlpha:Float; public var accentColor:UInt; public var accentAlpha:Float;
	public function new(kind:Int, color:UInt, pitch:Float, fraction:Float, coreWidth:Float, inkWidth:Float, washWidth:Float, teethCount:Int,
			teethDepth:Float, inkAlpha:Float, coreAlpha:Float, accentColor:UInt, accentAlpha:Float) {
		this.kind = kind; this.color = color; this.pitch = pitch; this.fraction = fraction;
		this.coreWidth = coreWidth; this.inkWidth = inkWidth; this.washWidth = washWidth;
		this.teethCount = teethCount; this.teethDepth = teethDepth;
		this.inkAlpha = inkAlpha; this.coreAlpha = coreAlpha; this.accentColor = accentColor; this.accentAlpha = accentAlpha;
	}
}

/** Shared palette and O(1) ring geometry table indexed by `EffectKind` (0..4). */
class Tiers {
	public static final COLOR_INK:UInt = 0x14110F; public static final COLOR_GATE:UInt = 0x6E9E9A;
	public static final COLOR_TRAP:UInt = 0xC26B54; public static final COLOR_AMBUSH:UInt = 0xC99A4E;
	public static final COLOR_BOSS:UInt = 0xA34E68; public static final COLOR_BOSS_ACCENT:UInt = 0xD4A94A;
	public static final COLOR_INSIDE:UInt = 0xDF8556; public static final COLOR_ACTIVE:UInt = 0xD96248;
	public static final COLOR_CLEARED:UInt = 0x8C877E; public static final COLOR_PROP_GLOW:UInt = 0xC9544D;
	public static final COLOR_SHIMMER:UInt = 0xE8DFD1;

	static final UTILITY_SPEC:TierSpec = new TierSpec(0, 0x6E9E9A, 14.0, 0.28, 1.7, 3.9, 0.0, 0, 0.0, 0.40, 0.60, 0x6E9E9A, 0.0);
	public static final BY_KIND:Array<TierSpec> = [
		UTILITY_SPEC, UTILITY_SPEC,
		new TierSpec(2, 0xC26B54, 20.0, 0.50, 2.0, 4.4, 9.0, 0, 0.0, 0.46, 0.72, 0xC26B54, 0.0),
		new TierSpec(3, 0xC99A4E, 26.0, 0.58, 2.2, 4.8, 10.0, 4, 7.5, 0.46, 0.74, 0xC99A4E, 0.72),
		new TierSpec(4, 0xA34E68, 24.0, 0.72, 2.6, 5.4, 12.0, 4, 9.0, 0.50, 0.80, 0xD4A94A, 0.82)
	];
	public static function of(kind:Int):TierSpec return BY_KIND[kind < 0 ? 0 : (kind >= 5 ? 4 : kind)];
}

/** 3-number arithmetic descriptor for uniform dashed circles (`count`, angular `step`, dash `sweep`). */
class DashPattern {
	public static final MIN_DASHES:Int = 8; static final TWO_PI:Float = 6.283185307179586;
	public var count:Int; public var step:Float; public var sweep:Float;
	public function new(count:Int, step:Float, sweep:Float) { this.count = count; this.step = step; this.sweep = sweep; }
	public static function fill(radius:Float, pitch:Float, fraction:Float, out:DashPattern):Void {
		var raw = Math.round(TWO_PI * radius / pitch); var count = raw < MIN_DASHES ? MIN_DASHES : raw;
		var step = TWO_PI / count; out.count = count; out.step = step; out.sweep = step * fraction;
	}
}

/** GameMaster-derived NPC/Prop semantic metadata (single source of truth for names, roles, and flags). */
class NpcMeta {
	public static final MF_PROP_CONTAINER:Int = 1 << 0; public static final MF_BOSS:Int = 1 << 1;
	public static final MF_EXPLODING:Int = 1 << 2; public static final MF_COMBATANT:Int = 1 << 3;
	public static final MF_CHEST:Int = 1 << 4; public static final MF_ATTACK_TRAP:Int = 1 << 5;
	public static final MF_IGNORED_SINK:Int = 1 << 6; public static final MF_GATE_SINK:Int = 1 << 7;
	public static final MF_WALL_SINK:Int = 1 << 8;
	public static final ROLE_FODDER:Int = 1; public static final ROLE_BRUISER:Int = 2; public static final ROLE_MINIBOSS:Int = 4;

	public var name:String; public var flags:Int; public var roleMask:Int;
	public function new(name:String, flags:Int, roleMask:Int = 0) { this.name = name; this.flags = flags; this.roleMask = roleMask; }
	public function has(bit:Int):Bool return (flags & bit) != 0;
}

/** Zero-hardcoding lookup built from DRH's `DB_GameMaster_C.json` (self-normalizing vocabulary + Attack1 refinement). */
class NpcLookup {
	var byConstant:Map<String, NpcMeta> = new Map();

	public function new() {
		put("MINIBOSS", new NpcMeta("Mini-Boss", NpcMeta.MF_COMBATANT | NpcMeta.MF_BOSS, NpcMeta.ROLE_MINIBOSS));
		put("BRUISER", new NpcMeta("Bruiser", NpcMeta.MF_COMBATANT, NpcMeta.ROLE_BRUISER));
		put("FODDER", new NpcMeta("Fodder", NpcMeta.MF_COMBATANT, NpcMeta.ROLE_FODDER));
	}

	public function put(constant:String, meta:NpcMeta):Void byConstant.set(constant, meta);

	public function resolve(constant:String):NpcMeta {
		var code = constant == null ? "" : constant;
		var cached = byConstant.get(code);
		if (cached != null) return cached;
		var upper = code.toUpperCase(); var f = 0;
		if (upper.indexOf("BOSS") >= 0) f |= NpcMeta.MF_BOSS | NpcMeta.MF_COMBATANT;
		if (upper.indexOf("WALL") >= 0) f |= NpcMeta.MF_WALL_SINK;
		else if (upper.indexOf("GATE") >= 0 || upper.indexOf("JAIL") >= 0) f |= NpcMeta.MF_GATE_SINK;
		else f |= NpcMeta.MF_ATTACK_TRAP;
		return new NpcMeta(Ring.humanizeConstant(code), f, 0);
	}

	/** Builds exact typed & pre-cleaned metadata from DRH's `mGameMasterJson` (Npc + Prop + Attack + DungeonEnemy). */
	public static function fromGameMasterJson(gm:Dynamic):NpcLookup {
		var lookup = new NpcLookup();
		if (gm == null) return lookup;

		var vocabFreq = new Map<String, Int>(); var spacedPairs = new Map<String, String>();
		var atkTeam = new Map<String, String>(); var atkName = new Map<String, String>();
		var attacks:Array<Dynamic> = gm.Attack != null ? gm.Attack : [];
		for (i in 0...attacks.length) {
			var a:Dynamic = attacks[i];
			if (a == null || a.Constant == null) continue;
			var ac = Std.string(a.Constant);
			if (a.Team != null) atkTeam.set(ac, Std.string(a.Team));
			if (a.Name != null) { var an = Std.string(a.Name); atkName.set(ac, an); indexVocab(an, vocabFreq, spacedPairs); }
		}
		var props:Array<Dynamic> = gm.Prop != null ? gm.Prop : [];
		for (i in 0...props.length) {
			var p:Dynamic = props[i];
			if (p != null && p.Constant != null) lookup.put(Std.string(p.Constant), new NpcMeta("", NpcMeta.MF_WALL_SINK, 0));
		}
		var npcs:Array<Dynamic> = gm.Npc != null ? gm.Npc : [];
		for (i in 0...npcs.length) { var n:Dynamic = npcs[i]; if (n != null && n.Name != null) indexVocab(Std.string(n.Name), vocabFreq, spacedPairs); }

		var roleByConst = new Map<String, Int>();
		var presets:Array<Dynamic> = gm.DungeonEnemy != null ? gm.DungeonEnemy : [];
		for (i in 0...presets.length) {
			var row:Dynamic = presets[i];
			if (row == null) continue;
			for (field in Reflect.fields(row)) {
				var v:Dynamic = Reflect.field(row, field);
				var bit = v == "F" ? NpcMeta.ROLE_FODDER : (v == "B" ? NpcMeta.ROLE_BRUISER : (v == "M" ? NpcMeta.ROLE_MINIBOSS : 0));
				if (bit != 0) { var prev = roleByConst.get(field); roleByConst.set(field, (prev == null ? 0 : prev) | bit); }
			}
		}

		for (i in 0...npcs.length) {
			var n:Dynamic = npcs[i];
			if (n == null || n.Constant == null) continue;
			var code = Std.string(n.Constant); var rawName = n.Name == null ? "" : Std.string(n.Name);
			var ct = n.CharType == null ? "" : Std.string(n.CharType); var sp = n.Species == null ? "" : Std.string(n.Species);
			var w1 = n.Weapon1 == null ? "" : Std.string(n.Weapon1); var snd = n.ActivateSound == null ? "" : Std.string(n.ActivateSound);
			var da = n.DeathAttack == null ? "" : Std.string(n.DeathAttack); var a1 = n.Attack1 == null ? "" : Std.string(n.Attack1);
			var bossFlag = isTruthy(n.IsBoss); var isCont = ct == "PROP" && sp == "CONTAINER";
			var isComb = (ct == "ENEMY" && sp != "DOOR" && sp != "TRAP") || (ct == "BEAST" && sp != "TRAP") || (ct == "HERO" && bossFlag);
			var f = isCont ? NpcMeta.MF_PROP_CONTAINER : 0;
			if (isComb) { f |= NpcMeta.MF_COMBATANT; if (bossFlag || isTruthy(n.HasHealthbar) || code.indexOf("BOSS") >= 0) f |= NpcMeta.MF_BOSS; }
			if (isCont && da != "") {
				var team = atkTeam.get(da);
				if (team == "HOSTILE") f |= NpcMeta.MF_EXPLODING;
				else if (team == "FRIENDLY" && isTruthy(n.IsAttackable)) f |= NpcMeta.MF_CHEST;
			}
			var isTrap = false;
			if (sp == "TRIGGER" && snd != "") f |= NpcMeta.MF_IGNORED_SINK;
			else if (w1 != "" && !isCont && !isComb) { f |= NpcMeta.MF_ATTACK_TRAP; isTrap = true; }
			else if (!isCont && !isComb) f |= NpcMeta.MF_GATE_SINK;

			var displayName = rawName;
			if (isTrap || isCont) {
				displayName = Ring.cleanDisplayName(rawName, code, isTrap, vocabFreq, spacedPairs);
				if (isTrap && a1 != "") {
					var an = atkName.get(a1);
					if (an != null && an != "") displayName = refineWithAttack(displayName, Ring.cleanDisplayName(an, a1, true, vocabFreq, spacedPairs));
				}
			} else if ((f & NpcMeta.MF_BOSS) != 0) displayName = stripBossAffix(rawName);
			var rm = roleByConst.get(code);
			lookup.put(code, new NpcMeta(displayName, f, rm == null ? 0 : rm));
		}
		return lookup;
	}

	static function indexVocab(text:String, freq:Map<String, Int>, pairs:Map<String, String>):Void {
		var words:Array<String> = text.split(" "); var prev = ""; var prevCap = "";
		for (i in 0...words.length) {
			var w = words[i]; var wl = w.toLowerCase();
			if (w.length < 2 || !Ring.isAlpha(w)) { prev = ""; prevCap = ""; continue; }
			var cap = w.charAt(0).toUpperCase() + wl.substr(1);
			var c = freq.get(wl); freq.set(wl, (c == null ? 0 : c) + 1);
			if (prev != "") pairs.set(prev + wl, prevCap + " " + cap);
			prev = wl; prevCap = cap;
		}
	}

	static function refineWithAttack(npcClean:String, atkClean:String):String {
		if (atkClean == "" || npcClean == "") return npcClean;
		var nw:Array<String> = npcClean.split(" "); var aw:Array<String> = atkClean.split(" ");
		return (aw.length > nw.length && atkClean.toLowerCase().indexOf(nw[0].toLowerCase()) >= 0) ? atkClean : npcClean;
	}

	static function stripBossAffix(name:String):String {
		var s = name == null ? "" : StringTools.trim(name); var lo = s.toLowerCase();
		if (StringTools.startsWith(lo, "mini-boss: ") || StringTools.startsWith(lo, "mini boss: ")) s = s.substr(11);
		else if (StringTools.startsWith(lo, "mini-boss ") || StringTools.startsWith(lo, "mini boss ")) s = s.substr(10);
		lo = s.toLowerCase();
		if (StringTools.endsWith(lo, " miniboss") || StringTools.endsWith(lo, " mini-boss") || StringTools.endsWith(lo, " mini boss"))
			s = StringTools.trim(s.substr(0, s.lastIndexOf(" ")));
		return s;
	}

	static function isTruthy(v:Dynamic):Bool return v == true || v == 1 || v == "1" || v == "true";
}

class TileInfo {
	public var id:String; public var x:Int; public var y:Int;
	public function new(id:String, x:Int, y:Int) { this.id = id; this.x = x; this.y = y; }
}

class SpawnRef {
	public var x:Float; public var y:Float; public var spawnConstant:String;
	public function new(x:Float, y:Float, spawnConstant:String) { this.x = x; this.y = y; this.spawnConstant = spawnConstant; }
}

class TargetRef {
	public var x:Float; public var y:Float; public var constant:String; public var expectedActive:Int;
	public function new(x:Float, y:Float, constant:String, expectedActive:Int) {
		this.x = x; this.y = y; this.constant = constant; this.expectedActive = expectedActive;
	}
}

/** Unified floor hazard (both step-triggered rings and breakable/hit-triggered trap props) with stable object identity. */
class Hazard {
	public static final STATUS_ARMED:Int = 0; public static final STATUS_ACTIVE:Int = 1; public static final STATUS_CLEARED:Int = 2;
	public static final HF_ONCE:Int = 1; public static final HF_ALL_HERO:Int = 2; public static final HF_HAS_GEN:Int = 4;
	public static final HF_OPENS_GATE:Int = 8; public static final HF_SPAWN_TEXT:Int = 16;
	public static final HF_PROP:Int = 32; public static final HF_PROP_HIT:Int = 64; public static final HF_UNLOCKS_GATE:Int = 128;
	public static final HERO_TRIGGER_DELAY_MS:Int = 1500; public static final BROKEN_MEMORY_MS:Int = 6500;

	public var isProp:Bool; public var x:Float; public var y:Float; public var radius:Float; public var radiusSq:Float;
	public var effect:Int; public var flags:Int; public var constant:String;
	public var summary:String; public var label:String; public var key:String;
	public var generators:Array<SpawnRef>; public var targets:Array<TargetRef>;

	public var status:Int = 0; public var inside:Bool = false; public var hadHero:Bool = false;
	public var hadSpawn:Bool = false; public var hadTarget:Bool = false; public var anyTransition:Bool = false;
	public var enterMs:Int = 0; public var liveSpawns:Int = 0;
	public var targetTotal:Int = 0; public var targetMatched:Int = 0;
	public var propLive:Bool = false; public var propBrokenUntilMs:Int = 0;

	public function new(isProp:Bool, x:Float, y:Float, radius:Float, effect:Int, flags:Int, constant:String, summary:String, label:String, key:String,
			generators:Array<SpawnRef>, targets:Array<TargetRef>) {
		this.isProp = isProp; this.x = x; this.y = y; this.radius = radius; this.radiusSq = radius * radius;
		this.effect = effect; this.flags = flags; this.constant = constant;
		this.summary = summary; this.label = label; this.key = key;
		this.generators = generators; this.targets = targets;
	}

	public function has(bit:Int):Bool return (flags & bit) != 0;
	public function isBrokenMemory(nowMs:Int):Bool return propBrokenUntilMs > 0 && nowMs < propBrokenUntilMs;

	public function recomputeStatus(nowMs:Int):Bool {
		var isOnce = has(HF_ONCE); var hasGen = has(HF_HAS_GEN);
		var allMatched = targetTotal > 0 && targetMatched == targetTotal;
		var next = STATUS_ARMED;
		if (has(HF_UNLOCKS_GATE) && allMatched) next = STATUS_CLEARED;
		else if (liveSpawns > 0) next = STATUS_ACTIVE;
		else if (!isOnce && !hasGen) next = (targetTotal > 0 && (anyTransition || allMatched)) ? STATUS_ACTIVE : STATUS_ARMED;
		else if (hadSpawn || hadTarget || (allMatched && (hadHero || (isOnce && !hasGen && has(HF_OPENS_GATE))))
			|| (isOnce && hadHero && (!hasGen || nowMs - enterMs >= HERO_TRIGGER_DELAY_MS))) next = STATUS_CLEARED;
		if (next == status) return false;
		status = next; return true;
	}

	public function markPropLive(px:Float, py:Float):Void { x = px; y = py; propLive = true; propBrokenUntilMs = 0; }
	public function markPropBroken(px:Float, py:Float, nowMs:Int):Void { x = px; y = py; propLive = false; status = STATUS_ACTIVE; propBrokenUntilMs = nowMs + BROKEN_MEMORY_MS; }

	/** Clones this tile-local template into world coordinates `(tileX + x, tileY + y)`. */
	public function instantiateAt(tileX:Float, tileY:Float, worldKey:String):Hazard {
		var gens:Array<SpawnRef> = [];
		for (i in 0...generators.length) { var g:SpawnRef = generators[i]; gens.push(new SpawnRef(tileX + g.x, tileY + g.y, g.spawnConstant)); }
		var tgts:Array<TargetRef> = [];
		for (i in 0...targets.length) { var t:TargetRef = targets[i]; tgts.push(new TargetRef(tileX + t.x, tileY + t.y, t.constant, t.expectedActive)); }
		return new Hazard(isProp, tileX + x, tileY + y, radius, effect, flags, constant, summary, label, worldKey, gens, tgts);
	}
}

private class SinkHit {
	public var id:String; public var active:Int;
	public function new(id:String, active:Int) { this.id = id; this.active = active; }
}

private class Clause {
	public static final CF_SPAWN:Int = 1; public static final CF_OPENS_GATE:Int = 2; public static final CF_SECONDARY:Int = 4;
	public var key:String; public var label:String; public var effect:Int; public var roleRank:Int; public var count:Int; public var flags:Int;
	public function new(key:String, label:String, effect:Int, roleRank:Int, count:Int, flags:Int) {
		this.key = key; this.label = label; this.effect = effect; this.roleRank = roleRank; this.count = count; this.flags = flags;
	}
	public function isSpawn():Bool return (flags & CF_SPAWN) != 0;
}

/** Lazy per-tile trigger-library compiler: parses & analyzes ONLY tiles placed on a floor. */
class LibraryAnalysis {
	static final EMPTY:Array<Hazard> = [];
	public var json:Dynamic;
	var rawTiles:Map<String, Dynamic> = new Map();
	var linksBySource:Map<String, Array<String>> = new Map();
	var tileCache:Map<String, Array<Hazard>> = new Map();

	public function new(json:Dynamic) {
		this.json = json;
		if (json == null) return;
		var tiles:Array<Dynamic> = json.LETiles != null ? json.LETiles : [];
		for (i in 0...tiles.length) { var t:Dynamic = tiles[i]; if (t != null && t.id != null && !rawTiles.exists(t.id)) rawTiles.set(t.id, t); }
		var links:Array<Dynamic> = json.LETriggers != null ? json.LETriggers : [];
		for (i in 0...links.length) {
			var l:Dynamic = links[i];
			if (l == null || l.triggerId == null || l.triggerableId == null) continue;
			var src:String = l.triggerId; var list = linksBySource.get(src);
			if (list == null) { list = []; linksBySource.set(src, list); }
			list.push(l.triggerableId);
		}
	}

	public function getTile(tileId:String, lookup:NpcLookup):Array<Hazard> {
		if (tileId == null) return EMPTY;
		var cached = tileCache.get(tileId);
		if (cached != null) return cached;
		var rawTile = rawTiles.get(tileId);
		if (rawTile == null) { tileCache.set(tileId, EMPTY); return EMPTY; }
		var defs = Ring.analyzeTile(rawTile, linksBySource, lookup);
		tileCache.set(tileId, defs);
		return defs;
	}
}

/** Cold-path per-tile 2-phase parity BFS analyzer, GameMaster normalizer, and floor hazard builder. */
class Ring {
	public static final TYPE:String = "LETrigger"; public static final NPC_TYPE:String = "LENPC";
	public static final GEN_TYPE:String = "LENPCGenerator"; public static final GEN_DEAD_TYPE:String = "LENPCGeneratorWithAllSpawnsDeadTrigger";
	public static final CONSTANT:String = "PROXIMITY_TRIGGER"; public static final CONSTANT_ALL_HERO:String = "PROXIMITY_ALL_HERO";
	public static final LIFE_TRIGGER:String = "NPC_LIFE_TRIGGER"; public static final DAMAGE_TRIGGER:String = "NPC_DAMAGE_TRIGGER";
	public static final SUICIDE:String = "NPC_SUICIDE_TRIGGER"; public static final GATE_TYPE:String = "LETriggerGate";
	public static final NOT_GATE:String = "NOT_GATE"; public static final AUTO_TIMER:String = "AUTO_TIMER_TRIGGER";
	public static final ASYM_AUTO_TIMER:String = "ASYM_AUTO_TIMER_TRIGGER"; public static final LOCAL_BARREL_FUSE_DIST_SQ:Float = 2025.0;

	public static function prepareLibrary(json:Dynamic, _:Null<NpcLookup> = null):LibraryAnalysis return new LibraryAnalysis(json);

	/** Builds world-space `Hazard`s (rings first, then props), reusing matching existing instances across secret-room reveals. */
	public static function buildFloor(tiles:Array<TileInfo>, analysis:LibraryAnalysis, lookup:NpcLookup, existing:Null<Array<Hazard>> = null):Array<Hazard> {
		var oldByKey = new Map<String, Array<Hazard>>();
		if (existing != null) {
			var prevList:Array<Hazard> = existing;
			for (i in 0...prevList.length) {
				var h:Hazard = prevList[i]; var bk = (h.isProp ? "P|" : "R|") + h.key;
				var bucket = oldByKey.get(bk);
				if (bucket == null) { bucket = []; oldByKey.set(bk, bucket); }
				bucket.push(h);
			}
		}
		var out:Array<Hazard> = [];
		for (pass in 0...2) {
			var wantProp = pass == 1;
			for (ti in 0...tiles.length) {
				var tile:TileInfo = tiles[ti];
				if (tile == null || tile.id == null) continue;
				var defs:Array<Hazard> = analysis.getTile(tile.id, lookup);
				var tx:Float = tile.x; var ty:Float = tile.y;
				for (di in 0...defs.length) {
					var tmpl:Hazard = defs[di];
					if (tmpl.isProp != wantProp) continue;
					var wx = tx + tmpl.x; var wy = ty + tmpl.y;
					var wKey = wantProp ? posKey(tmpl.constant, wx, wy) : ringKey(wx, wy, tmpl.radius, tmpl.summary);
					var reused:Null<Hazard> = null;
					var bucket = oldByKey.get((wantProp ? "P|" : "R|") + wKey);
					if (bucket != null && bucket.length > 0) reused = bucket.shift();
					out.push(reused != null ? reused : tmpl.instantiateAt(tx, ty, wKey));
				}
			}
		}
		return out;
	}

	/** Analyzes one tile's non-decor objects using plain maps and 2-phase parity BFS. */
	public static function analyzeTile(rawTile:Dynamic, linksBySource:Map<String, Array<String>>, lookup:NpcLookup):Array<Hazard> {
		var rawObjs:Array<Dynamic> = (rawTile == null || rawTile.LEObjects == null) ? [] : (rawTile.LEObjects : Array<Dynamic>);
		var objs = new Map<String, Dynamic>(); var order:Array<String> = [];
		var lifeByNpc = new Map<String, Array<String>>();
		for (i in 0...rawObjs.length) {
			var o:Dynamic = rawObjs[i];
			if (o == null || o.id == null) continue;
			var tp = strOf(o.type); var id:String = o.id;
			if (tp == "LEProp" || tp == "LECollectable" || tp == "LEHeroSpawnProp" || objs.exists(id)) continue;
			objs.set(id, o); order.push(id);
			if (tp == TYPE && strOf(o.constant) == LIFE_TRIGGER && o.npcId != null && o.npcId != "") {
				var nid:String = o.npcId; var arr = lifeByNpc.get(nid);
				if (arr == null) { arr = []; lifeByNpc.set(nid, arr); }
				arr.push(id);
			}
		}
		// Detect Arena Gauntlet lock-until-dead AND_GATE latches: NOT(dead_gen) -> AND_GATE.
		var notFromDead = new Map<String, Bool>(); var lockLatches = new Map<String, Bool>();
		for (i in 0...order.length) {
			var sid = order[i]; var so:Dynamic = objs.get(sid);
			if (strOf(so.type) != GEN_DEAD_TYPE) continue;
			var rawOuts = linksBySource.get(sid);
			if (rawOuts == null) continue;
			var outs:Array<String> = rawOuts;
			for (j in 0...outs.length) {
				var dst:Dynamic = objs.get(outs[j]);
				if (dst != null && strOf(dst.type) == GATE_TYPE && strOf(dst.constant) == NOT_GATE) notFromDead.set(outs[j], true);
			}
		}
		for (nid in notFromDead.keys()) {
			var rawOuts = linksBySource.get(nid);
			if (rawOuts == null) continue;
			var outs:Array<String> = rawOuts;
			for (j in 0...outs.length) {
				var dst:Dynamic = objs.get(outs[j]);
				if (dst != null && strOf(dst.type) == GATE_TYPE && strOf(dst.constant) == "AND_GATE") lockLatches.set(outs[j], true);
			}
		}

		var defs:Array<Hazard> = []; var propIdxByNpc = new Map<String, Int>();
		for (i in 0...order.length) {
			var id = order[i]; var o:Dynamic = objs.get(id);
			var tp = strOf(o.type); var co = strOf(o.constant);
			if (tp != TYPE) continue;
			if (co == CONSTANT || co == CONSTANT_ALL_HERO) {
				var r = safeFloat(o.radius);
				if (r <= 0.0) continue;
				var hits = collectSinks(id, 1, false, objs, linksBySource, lifeByNpc, lockLatches, lookup);
				if (hits.length == 0) continue;
				var allHero = co == CONSTANT_ALL_HERO;
				var extra = (o.triggerOnce == true ? Hazard.HF_ONCE : 0) | (allHero ? Hazard.HF_ALL_HERO : 0);
				defs.push(summarizeHits(hits, false, safeFloat(o.x), safeFloat(o.y), r, "", allHero ? "Floor Ring (All Hero)" : "Floor Ring",
					extra, objs, linksBySource, lifeByNpc, lockLatches, lookup));
			} else if (co == LIFE_TRIGGER || co == DAMAGE_TRIGGER) {
				var nid = strOf(o.npcId); var npc:Dynamic = nid == "" ? null : objs.get(nid);
				if (npc == null || strOf(npc.type) != NPC_TYPE) continue;
				var npcConst = strOf(npc.constant);
				if (npcConst == "" || !lookup.resolve(npcConst).has(NpcMeta.MF_PROP_CONTAINER)) continue;
				var isDmg = co == DAMAGE_TRIGGER;
				var hits = collectSinks(id, isDmg ? 1 : 0, true, objs, linksBySource, lifeByNpc, lockLatches, lookup);
				if (hits.length == 0) continue;
				var prop = summarizeHits(hits, true, safeFloat(npc.x), safeFloat(npc.y), 0.0, npcConst, lookup.resolve(npcConst).name,
					Hazard.HF_PROP | (isDmg ? Hazard.HF_PROP_HIT : 0), objs, linksBySource, lifeByNpc, lockLatches, lookup);
				var prevIdx = propIdxByNpc.get(nid);
				if (prevIdx == null) { propIdxByNpc.set(nid, defs.length); defs.push(prop); }
				else {
					var ex:Hazard = defs[prevIdx];
					if ((isDmg && !ex.has(Hazard.HF_PROP_HIT)) || prop.effect > ex.effect) defs[prevIdx] = prop;
				}
			}
		}
		return defs;
	}

	static function recordSink(sid:String, act:Int, sinkState:Map<String, Int>, sinkOrder:Array<String>):Void {
		var cur = sinkState.get(sid);
		if (cur == null) { sinkOrder.push(sid); sinkState.set(sid, act); } else if (act == 1 && cur == 0) sinkState.set(sid, 1);
	}

	static function pushVisit(nid:String, st:Int, visited:Map<String, Bool>, qIds:Array<String>, qStates:Array<Int>):Void {
		var k = nid + ":" + st;
		if (!visited.exists(k)) { visited.set(k, true); qIds.push(nid); qStates.push(st); }
	}

	/** 2-bit parity BFS (`bit0 = active`, `bit1 = timer-oscillating`) over one tile's wiring graph. */
	static function collectSinks(startId:String, startState:Int, onlyActivated:Bool, objs:Map<String, Dynamic>,
			linksBySource:Map<String, Array<String>>, lifeByNpc:Map<String, Array<String>>, lockLatches:Map<String, Bool>,
			lookup:NpcLookup):Array<SinkHit> {
		var visited = new Map<String, Bool>(); var sinkState = new Map<String, Int>(); var sinkOrder:Array<String> = [];
		var qIds:Array<String> = [startId]; var qStates:Array<Int> = [startState]; var head = 0;
		visited.set(startId + ":" + startState, true);
		var barrelSuicides:Array<String> = []; var barrelTargets = new Map<String, Bool>(); var chainedSuicides:Array<String> = [];

		while (head < qIds.length) {
			var cur = qIds[head]; var st = qStates[head]; head++;
			var rawOuts = linksBySource.get(cur);
			if (rawOuts == null) continue;
			var outs:Array<String> = rawOuts;
			for (i in 0...outs.length) {
				var nb = outs[i]; var no:Dynamic = objs.get(nb);
				if (no == null) continue;
				var tp = strOf(no.type); var co = strOf(no.constant);
				var isTimer = tp == TYPE && (co == AUTO_TIMER || co == ASYM_AUTO_TIMER);
				var isInv = (tp == GATE_TYPE && co == NOT_GATE) || lockLatches.exists(nb);
				var nextSt = isTimer ? (st | 2) : (isInv && (st & 2) == 0 ? (st ^ 1) : st);

				if (isTimer || tp == GATE_TYPE || (tp == TYPE && (co == CONSTANT || co == CONSTANT_ALL_HERO))
					|| (!onlyActivated && tp == TYPE && co == LIFE_TRIGGER && st == 1)) {
					pushVisit(nb, nextSt, visited, qIds, qStates);
				} else if (tp == TYPE && co == SUICIDE) {
					if ((nextSt & 1) != 1) continue;
					var nid = strOf(no.npcId); var npc:Dynamic = nid == "" ? null : objs.get(nid);
					if (npc == null || strOf(npc.constant) == "") continue;
					var isExp = lookup.resolve(strOf(npc.constant)).has(NpcMeta.MF_EXPLODING);
					var rawLives = lifeByNpc.get(nid);
					if (rawLives != null && rawLives.length > 0) {
						var lives:Array<String> = rawLives;
						for (li in 0...lives.length) pushVisit(lives[li], 0, visited, qIds, qStates);
						if (!isExp) chainedSuicides.push(nb);
					} else if (!isExp) recordSink(nb, 1, sinkState, sinkOrder);
					if (isExp && !onlyActivated && !barrelTargets.exists(nid)) { barrelTargets.set(nid, true); barrelSuicides.push(nb); }
				} else if (tp == GEN_TYPE || tp == GEN_DEAD_TYPE || (tp != TYPE && tp != NPC_TYPE && !isIgnoredSink(tp, co, lookup))) {
					var act = nextSt & 1;
					if (!onlyActivated || act == 1) recordSink(nb, act, sinkState, sinkOrder);
				}
			}
		}

		if (barrelSuicides.length > 0) {
			var keep = barrelSuicides.length > 1;
			if (!keep) {
				var a:Dynamic = objs.get(startId); var s0:Dynamic = objs.get(barrelSuicides[0]);
				var b:Dynamic = objs.get(strOf(s0.npcId));
				var dx = safeFloat(a.x) - safeFloat(b.x); var dy = safeFloat(a.y) - safeFloat(b.y);
				if (dx * dx + dy * dy > LOCAL_BARREL_FUSE_DIST_SQ) keep = true;
			}
			if (keep) for (i in 0...barrelSuicides.length) recordSink(barrelSuicides[i], 1, sinkState, sinkOrder);
		}
		if (sinkOrder.length == 0 && chainedSuicides.length > 0) for (i in 0...chainedSuicides.length) recordSink(chainedSuicides[i], 1, sinkState, sinkOrder);
		var hits:Array<SinkHit> = [];
		for (i in 0...sinkOrder.length) { var sid = sinkOrder[i]; hits.push(new SinkHit(sid, sinkState.get(sid))); }
		return hits;
	}

	/** Combines Phase 1 sinks with Phase 2 (`LENPCGeneratorWithAllSpawnsDeadTrigger` -> Gate) into one `Hazard`. */
	static function summarizeHits(p1Hits:Array<SinkHit>, isProp:Bool, x:Float, y:Float, radius:Float, constant:String, label:String, extraFlags:Int,
			objs:Map<String, Dynamic>, linksBySource:Map<String, Array<String>>, lifeByNpc:Map<String, Array<String>>, lockLatches:Map<String, Bool>,
			lookup:NpcLookup):Hazard {
		var p1Locked = new Map<String, Bool>();
		for (hi in 0...p1Hits.length) if (p1Hits[hi].active == 1) p1Locked.set(p1Hits[hi].id, true);
		var gateGenSet = new Map<String, Bool>(); var unlockTargets:Array<TargetRef> = []; var seenUnlock = new Map<String, Bool>();
		var hasGateUnlock = false;
		if (!isProp) {
			for (hi in 0...p1Hits.length) {
				var h:SinkHit = p1Hits[hi]; var go:Dynamic = objs.get(h.id);
				if (h.active != 1 || strOf(go.type) != GEN_DEAD_TYPE || strOf(go.spawnConstant) == "") continue;
				var p2 = collectSinks(h.id, 1, false, objs, linksBySource, lifeByNpc, lockLatches, lookup);
				var opensGate = false;
				for (pi in 0...p2.length) {
					var s:SinkHit = p2[pi]; if (s.active != 0) continue;
					var so:Dynamic = objs.get(s.id); var sc = strOf(so.constant); var sm = lookup.resolve(sc);
					if (sm.has(NpcMeta.MF_GATE_SINK) || sm.has(NpcMeta.MF_WALL_SINK)) {
						opensGate = true;
						if (strOf(so.type) == "LETriggerable" && sc != "" && !p1Locked.exists(s.id) && !seenUnlock.exists(s.id)) {
							seenUnlock.set(s.id, true); unlockTargets.push(new TargetRef(safeFloat(so.x), safeFloat(so.y), sc, 0));
						}
					}
				}
				if (opensGate) { gateGenSet.set(h.id, true); hasGateUnlock = true; }
			}
		}

		var clauses:Array<Clause> = []; var generators:Array<SpawnRef> = []; var targets:Array<TargetRef> = [];
		var maxEffect = -1; var allOpenGate = true; var hasNonGen = false; var hasSpawnText = false;

		for (hi in 0...p1Hits.length) {
			var h:SinkHit = p1Hits[hi]; var obj:Dynamic = objs.get(h.id); var tp = strOf(obj.type);
			if ((tp == GEN_TYPE || tp == GEN_DEAD_TYPE) && strOf(obj.spawnConstant) != "") {
				if (h.active == 0) continue;
				allOpenGate = false;
				var sc = strOf(obj.spawnConstant); var cnt:Int = (obj.maxSpawns != null && obj.maxSpawns > 0) ? Std.int(obj.maxSpawns) : 1;
				var isReq = !hasGateUnlock || gateGenSet.exists(h.id);
				if (isReq) generators.push(new SpawnRef(safeFloat(obj.x), safeFloat(obj.y), sc));
				var c = makeSpawnClause(sc, cnt, lookup);
				maxEffect = maxEffect < 0 ? c.effect : EffectKind.join(maxEffect, c.effect); hasSpawnText = true;
				if (!isReq) continue;
				var exIdx = findClause(clauses, sc, true);
				if (exIdx >= 0) { var ex:Clause = clauses[exIdx]; ex.count = ex.count + cnt; } else clauses.push(c);
			} else {
				var c = makeNonGenClause(obj, h.active, objs, lookup);
				if (hasGateUnlock && (c.flags & Clause.CF_OPENS_GATE) != 0) continue;
				hasNonGen = true;
				maxEffect = maxEffect < 0 ? c.effect : EffectKind.join(maxEffect, c.effect);
				if ((c.flags & Clause.CF_OPENS_GATE) == 0) allOpenGate = false;
				if (findClause(clauses, c.label, false) < 0) clauses.push(c);
				var oc = strOf(obj.constant);
				if (!hasGateUnlock && tp == "LETriggerable" && oc != "") targets.push(new TargetRef(safeFloat(obj.x), safeFloat(obj.y), oc, h.active));
			}
		}
		if (hasGateUnlock) targets = unlockTargets;

		for (i in 1...clauses.length) {
			var cur:Clause = clauses[i]; var j = i - 1;
			while (j >= 0 && compareClauses(clauses[j], cur) > 0) { clauses[j + 1] = clauses[j]; j--; }
			clauses[j + 1] = cur;
		}
		var spawnParts:Array<String> = [];
		for (i in 0...clauses.length) {
			var c:Clause = clauses[i]; if (!c.isSpawn()) continue;
			if (c.effect == EffectKind.GATE) spawnParts.push(c.count > 1 ? c.count + "x Loot Chest" : "Loot Chest");
			else if (c.effect == EffectKind.BOSS) {
				if (c.key == "MINIBOSS" || c.label == "") spawnParts.push(c.count > 1 ? c.count + "x Mini-Boss" : "Mini-Boss");
				else spawnParts.push((hasGateUnlock ? "" : "BOSS: ") + (c.count > 1 ? c.count + "x " : "") + c.label);
			} else spawnParts.push((c.count > 1 ? c.count + "x " : "") + c.label);
		}
		var combined:Array<String> = [];
		if (spawnParts.length > 0) {
			var spText = spawnParts.length > 1 ? (spawnParts[0] + " + " + spawnParts[1]) : spawnParts[0];
			combined.push(hasGateUnlock ? ("Kill " + spText + " -> Gate") : spText);
		}
		for (i in 0...clauses.length) {
			if (combined.length >= 2) break;
			var c:Clause = clauses[i];
			if (!c.isSpawn() && (spawnParts.length == 0 || (c.flags & Clause.CF_SECONDARY) == 0)) combined.push(c.label);
		}
		var flags = extraFlags | (generators.length > 0 ? Hazard.HF_HAS_GEN : 0)
			| (hasNonGen && generators.length == 0 && allOpenGate ? Hazard.HF_OPENS_GATE : 0)
			| (hasGateUnlock ? Hazard.HF_UNLOCKS_GATE : 0) | (hasSpawnText ? Hazard.HF_SPAWN_TEXT : 0);
		return new Hazard(isProp, x, y, radius, maxEffect >= 0 ? maxEffect : EffectKind.GATE, flags, constant,
			combined.length > 0 ? combined.join(" + ") : "Trap Trigger", label, "", generators, targets);
	}

	static function findClause(clauses:Array<Clause>, key:String, isSpawn:Bool):Int {
		for (i in 0...clauses.length) { var c:Clause = clauses[i]; if (c.isSpawn() == isSpawn && c.key == key) return i; }
		return -1;
	}

	static function compareClauses(l:Clause, r:Clause):Int {
		var ls = l.isSpawn(); var rs = r.isSpawn();
		if (ls != rs) return ls ? -1 : 1;
		if (l.effect != r.effect) return r.effect - l.effect;
		if (ls) { if (l.roleRank != r.roleRank) return r.roleRank - l.roleRank; if (l.count != r.count) return r.count - l.count; }
		return l.label < r.label ? -1 : (l.label > r.label ? 1 : 0);
	}

	static function makeSpawnClause(sc:String, count:Int, lookup:NpcLookup):Clause {
		var meta = lookup.resolve(sc);
		if (meta.has(NpcMeta.MF_CHEST)) return new Clause(sc, "Loot Chest", EffectKind.GATE, 1, count, Clause.CF_SPAWN);
		var rank = meta.roleMask == NpcMeta.ROLE_BRUISER ? 2 : (meta.roleMask == NpcMeta.ROLE_FODDER ? 0 : 1);
		return new Clause(sc, meta.name != "" ? meta.name : humanizeConstant(sc), meta.has(NpcMeta.MF_BOSS) ? EffectKind.BOSS : EffectKind.AMBUSH, rank, count, Clause.CF_SPAWN);
	}

	static function nonGenClause(label:String, effect:Int, flags:Int = 0):Clause return new Clause(label, label, effect, 0, 1, flags);

	static function makeNonGenClause(obj:Dynamic, active:Int, objs:Map<String, Dynamic>, lookup:NpcLookup):Clause {
		var tp = strOf(obj.type); var co = strOf(obj.constant);
		if (tp == TYPE && co == SUICIDE) {
			var npc:Dynamic = objs.get(strOf(obj.npcId));
			var isExp = npc != null && lookup.resolve(strOf(npc.constant)).has(NpcMeta.MF_EXPLODING);
			return isExp ? nonGenClause("Exploding Barrels", EffectKind.TRAP) : nonGenClause("Breaks Wall/Cage", EffectKind.GATE, Clause.CF_SECONDARY);
		}
		var upper = co.toUpperCase();
		if (upper.indexOf("FLOOR_FAILURE") >= 0) return nonGenClause("Mission Failure", EffectKind.BOSS);
		if (upper.indexOf("FLOOR_COMPLETE") >= 0 || upper.indexOf("FLOOR_COMPLETION") >= 0) return nonGenClause("Completes Floor", EffectKind.GATE);
		if (upper.indexOf("FLOOR_KILL_ALL") >= 0) return nonGenClause("Clears Enemies", EffectKind.GATE);

		var meta = lookup.resolve(co);
		if (meta.has(NpcMeta.MF_WALL_SINK)) return nonGenClause(active == 0 ? "Opens Wall" : "Raises Wall", EffectKind.GATE, active == 0 ? Clause.CF_OPENS_GATE : 0);
		if (meta.has(NpcMeta.MF_GATE_SINK)) return nonGenClause(active == 0 ? "Opens Gate" : "Locks Gate", EffectKind.GATE, active == 0 ? Clause.CF_OPENS_GATE : 0);
		if (active == 0) return nonGenClause("Disarms Trap", EffectKind.DISARM);
		return nonGenClause(meta.name != "" ? meta.name : "Floor Trap", EffectKind.TRAP);
	}

	public static function isIgnoredSink(objType:String, constant:String, lookup:NpcLookup):Bool {
		var code = constant == null ? "" : constant;
		if (objType == "LETriggerableCamera" || code == "FLOOR_MESSAGE_TRIGGERABLE" || code == "PLAY_SOUND_TRIGGERABLE"
			|| code == "TIMELINE_TRIGGERABLE" || code == "SEND_LOCAL_CLIENT_EVENT") return true;
		return code != "" && lookup.resolve(code).has(NpcMeta.MF_IGNORED_SINK);
	}

	/** Zero-hardcoding display-name normalizer using camelCase, repeated-word trimming, and GameMaster self-dictionary splitting. */
	public static function cleanDisplayName(rawName:String, fallbackConst:String, isTrap:Bool, vocabFreq:Null<Map<String, Int>> = null,
			spacedPairs:Null<Map<String, String>> = null):String {
		var text = rawName != null && rawName != "" ? rawName : humanizeConstant(fallbackConst);
		if (StringTools.startsWith(text, "Smashable ")) text = text.substr(10) else if (StringTools.startsWith(text, "Trap ")) text = text.substr(5);
		if (isTrap && StringTools.endsWith(text, " Tile")) text = text.substr(0, text.length - 5);
		var buf = new StringBuf();
		for (i in 0...text.length) {
			var ch = text.charCodeAt(i);
			if (i > 0 && ch >= 65 && ch <= 90 && text.charCodeAt(i - 1) >= 97 && text.charCodeAt(i - 1) <= 122) buf.addChar(32);
			buf.addChar(ch);
		}
		var words:Array<String> = buf.toString().split(" "); var out:Array<String> = [];
		for (i in 0...words.length) {
			var w = words[i]; if (w.length <= 1) continue;
			var wl = w.toLowerCase();
			if (out.length > 0 && out[out.length - 1].toLowerCase() == wl) break;
			var pair = spacedPairs == null ? null : spacedPairs.get(wl);
			if (pair != null) { var sp = pair.indexOf(" "); out.push(pair.substr(0, sp)); out.push(pair.substr(sp + 1)); }
			else {
				var splitAt = findCompoundSplit(w, wl, vocabFreq);
				if (splitAt > 0) { out.push(capWord(wl.substr(0, splitAt))); out.push(capWord(wl.substr(splitAt))); }
				else out.push(w.charAt(0).toUpperCase() + w.substr(1));
			}
		}
		var res = out.join(" ");
		if (isTrap && out.length == 1 && res != "")
			return (StringTools.endsWith(res, "s") && res.length > 3 ? res.substr(0, res.length - 1) : res) + " Trap";
		return res != "" ? res : (isTrap ? "Floor Trap" : "Trap Object");
	}

	public static function isAlpha(w:String):Bool {
		for (i in 0...w.length) { var ch = w.charCodeAt(i); if (!((ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122))) return false; }
		return w.length > 0;
	}

	static function findCompoundSplit(w:String, wl:String, freq:Null<Map<String, Int>>):Int {
		if (freq == null || wl.length < 7 || !isAlpha(w)) return -1;
		var selfF = freq.get(wl); if (selfF != null && selfF > 3) return -1;
		var bestIdx = -1; var bestScore = 0;
		for (k in 3...(wl.length - 2)) {
			var fl = freq.get(wl.substr(0, k)); var fr = freq.get(wl.substr(k));
			if (fl != null && fr != null && fl >= 2 && fr >= 2) { var sc = fl < fr ? fl : fr; if (sc > bestScore) { bestScore = sc; bestIdx = k; } }
		}
		return bestIdx;
	}

	static function capWord(s:String):String return s.charAt(0).toUpperCase() + s.substr(1);
	public static function posKey(c:String, x:Float, y:Float):String return c + ":" + Math.round(x) + ":" + Math.round(y);
	public static function ringKey(x:Float, y:Float, r:Float, s:String):String return Math.round(x) + ":" + Math.round(y) + ":" + Math.round(r) + ":" + s;
	static function strOf(v:Dynamic):String return v == null ? "" : Std.string(v);
	static function safeFloat(v:Dynamic):Float { if (v == null) return 0.0; var n:Float = v; return Math.isNaN(n) ? 0.0 : n; }

	public static function humanizeConstant(constant:String):String {
		var parts:Array<String> = constant.split("_"); var words:Array<String> = [];
		for (i in 0...parts.length) if (parts[i].length > 1) words.push(parts[i].charAt(0).toUpperCase() + parts[i].substr(1).toLowerCase());
		return words.join(" ");
	}
}

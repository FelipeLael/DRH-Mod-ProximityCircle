package mods.proximity_circle;

/** Ordered severity lattice: DISARM (0) < GATE (1) < TRAP (2) < AMBUSH (3) < BOSS (4). */
class EffectKind {
	public static final DISARM:Int = 0; public static final GATE:Int = 1; public static final TRAP:Int = 2;
	public static final AMBUSH:Int = 3; public static final BOSS:Int = 4; public static final COUNT:Int = 5;
	public static function join(left:Int, right:Int):Int return left > right ? left : right;
	public static function isBoss(kind:Int):Bool return kind >= BOSS;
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
		// Seed abstract generator role tokens so Ring & Main share one role-lookup path without string ladders.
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

	/** Builds exact typed & pre-cleaned metadata from DRH's `mGameMasterJson` (Npc + Prop + Attack + Weapon + DungeonEnemy). */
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
			var isComb = (ct == "ENEMY" && sp != "DOOR") || (ct == "BEAST" && sp != "TRAP") || (ct == "HERO" && bossFlag);
			var f = isCont ? NpcMeta.MF_PROP_CONTAINER : 0;
			if (isComb) { f |= NpcMeta.MF_COMBATANT; if (bossFlag || isTruthy(n.HasHealthbar) || code.indexOf("BOSS") >= 0) f |= NpcMeta.MF_BOSS; }
			if (isCont && da != "") {
				var team = atkTeam.get(da);
				if (team == "HOSTILE") f |= NpcMeta.MF_EXPLODING;
				else if (team == "FRIENDLY" && isTruthy(n.IsAttackable)) f |= NpcMeta.MF_CHEST;
			}
			var isTrap = false;
			if (sp == "TRIGGER" && snd != "") f |= NpcMeta.MF_IGNORED_SINK;
			else if (w1 != "" && !isCont) { f |= NpcMeta.MF_ATTACK_TRAP; isTrap = true; }
			else if (!isCont) f |= NpcMeta.MF_GATE_SINK;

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

class LibraryObj {
	public var id:String; public var type:String; public var constant:String;
	public var x:Float; public var y:Float; public var radius:Float;
	public var npcId:String; public var spawnConstant:String; public var maxSpawns:Int; public var triggerOnce:Bool;
	public function new(id:String, type:String, constant:String, x:Float, y:Float, radius:Float, npcId:String, spawnConstant:String, maxSpawns:Int,
			triggerOnce:Bool) {
		this.id = id; this.type = type; this.constant = constant; this.x = x; this.y = y; this.radius = radius;
		this.npcId = npcId; this.spawnConstant = spawnConstant; this.maxSpawns = maxSpawns; this.triggerOnce = triggerOnce;
	}
}

class Link {
	public var triggerId:String; public var triggerableId:String;
	public function new(triggerId:String, triggerableId:String) { this.triggerId = triggerId; this.triggerableId = triggerableId; }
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

/** Compact per-tile compiled hazard (carries pre-packed `FloorRuntime.HF_*` flags directly). */
class Outcome {
	public var x:Float = 0.0; public var y:Float = 0.0; public var radius:Float = 0.0; public var constant:String = "";
	public var summary:String; public var effect:Int; public var flags:Int;
	public var generators:Array<SpawnRef>; public var targets:Array<TargetRef>;
	public function new(summary:String, effect:Int, flags:Int, generators:Array<SpawnRef>, targets:Array<TargetRef>) {
		this.summary = summary; this.effect = effect; this.flags = flags; this.generators = generators; this.targets = targets;
	}
	public function place(x:Float, y:Float, radius:Float, constant:String, extraFlags:Int):Outcome {
		this.x = x; this.y = y; this.radius = radius; this.constant = constant; this.flags = this.flags | extraFlags; return this;
	}
}

private class Clause {
	public static final CF_SPAWN:Int = 1; public static final CF_OPENS_GATE:Int = 2; public static final CF_SECONDARY:Int = 4;
	public var key:String; public var label:String; public var effect:Int; public var roleRank:Int; public var count:Int; public var flags:Int;
	public function new(key:String, label:String, effect:Int, roleRank:Int, count:Int, flags:Int) {
		this.key = key; this.label = label; this.effect = effect; this.roleRank = roleRank; this.count = count; this.flags = flags;
	}
	public function isSpawn():Bool return (flags & CF_SPAWN) != 0;
}

/** Reusable ephemeral per-tile 1D CSR trigger graph (`<= 184` nodes) with generation-stamped 2-bit parity BFS. */
class TileGraph {
	public static final NF_ZONE:Int = 1 << 0; public static final NF_WATCH:Int = 1 << 1;
	public static final NF_LIFE_TRIG:Int = 1 << 2; public static final NF_DAMAGE_TRIG:Int = 1 << 3;
	public static final NF_SUICIDE:Int = 1 << 4; public static final NF_TIMER:Int = 1 << 5;
	public static final NF_GENERATOR:Int = 1 << 6; public static final NF_TRIGGERABLE:Int = 1 << 7;
	public static final NF_EXPLODING_TARGET:Int = 1 << 8; public static final NF_PROP_CONTAINER:Int = 1 << 9;
	public static final NF_ALL_HERO:Int = 1 << 10; public static final NF_PASS:Int = 1 << 11;
	public static final NF_INVERT:Int = 1 << 12; public static final NF_SINK:Int = 1 << 13;

	static final STATE_OFF:Int = 0; static final STATE_ON:Int = 1; static final STATE_TIMED_BIT:Int = 2;

	public var nodeCount:Int = 0; public var objects:Array<LibraryObj> = [];
	public var flags:Array<Int> = []; public var targetNpcIdx:Array<Int> = [];
	public var fwdHead:Array<Int> = [0]; public var fwdEdges:Array<Int> = [];
	public var lifeHead:Array<Int> = [0]; public var lifeEdges:Array<Int> = [];

	var visitStamp:Array<Int> = []; var sinkStamp:Array<Int> = []; var bfsGen:Int = 0;
	var hitNodes:Array<Int> = []; var hitCount:Int = 0;
	var queueNode:Array<Int> = []; var queueState:Array<Int> = [];
	var barrelSuicides:Array<Int> = []; var barrelTargets:Array<Int> = []; var barrelCount:Int = 0;
	var chainedSuicides:Array<Int> = []; var chainedCount:Int = 0;

	public function new() {}
	static function isUnwiredDecor(t:String):Bool return t == "LEProp" || t == "LECollectable" || t == "LEHeroSpawnProp";
	public function releaseObjects():Void objects.resize(0);

	/** Parses ONLY a single placed tile's non-decor `LEObjects` and local links into this reusable scratchpad. */
	public function loadTile(rawTile:Dynamic, linkHead:Map<String, Int>, linkDst:Array<String>, linkNext:Array<Int>, lookup:NpcLookup):Void {
		objects.resize(0);
		var idToNode = new Map<String, Int>(); var edgeFrom:Array<Int> = []; var edgeTo:Array<Int> = [];
		var rawObjs:Array<Dynamic> = (rawTile == null || rawTile.LEObjects == null) ? [] : (rawTile.LEObjects : Array<Dynamic>);
		for (oi in 0...rawObjs.length) {
			var raw:Dynamic = rawObjs[oi];
			if (raw == null || raw.id == null) continue;
			var objType:String = raw.type == null ? "" : Std.string(raw.type);
			var id:String = raw.id;
			if (isUnwiredDecor(objType) || idToNode.exists(id)) continue;
			idToNode.set(id, objects.length); objects.push(Ring.parseRawObject(raw, objType));
		}
		for (src in 0...objects.length) {
			var li = linkHead.get(objects[src].id);
			if (li == null) continue;
			var idx:Int = li;
			while (idx >= 0) {
				var dst = idToNode.get(linkDst[idx]);
				if (dst != null) { edgeFrom.push(src); edgeTo.push(dst); }
				idx = linkNext[idx];
			}
		}
		finalizeGraph(idToNode, edgeFrom, edgeTo, lookup);
	}

	public static function fromObjects(inputObjects:Array<LibraryObj>, links:Array<Link>, lookup:NpcLookup):TileGraph {
		var graph = new TileGraph(); var idToNode = new Map<String, Int>(); var edgeFrom:Array<Int> = []; var edgeTo:Array<Int> = [];
		for (i in 0...inputObjects.length) {
			var obj:LibraryObj = inputObjects[i];
			if (obj == null || obj.id == null || obj.id == "" || isUnwiredDecor(obj.type) || idToNode.exists(obj.id)) continue;
			idToNode.set(obj.id, graph.objects.length); graph.objects.push(obj);
		}
		for (i in 0...links.length) {
			var l:Link = links[i];
			if (l == null || l.triggerId == null || l.triggerableId == null) continue;
			var src = idToNode.get(l.triggerId); var dst = idToNode.get(l.triggerableId);
			if (src != null && dst != null) { edgeFrom.push(src); edgeTo.push(dst); }
		}
		graph.finalizeGraph(idToNode, edgeFrom, edgeTo, lookup);
		return graph;
	}

	static function buildCsr(count:Int, srcNodes:Array<Int>, dstNodes:Array<Int>, head:Array<Int>, edges:Array<Int>):Void {
		var degree:Array<Int> = []; var cursor:Array<Int> = [];
		for (node in 0...count) degree.push(0);
		var edgeCount = srcNodes.length;
		for (i in 0...edgeCount) { var src = srcNodes[i]; degree[src] = degree[src] + 1; }
		head.resize(0); edges.resize(0); var offset = 0;
		for (node in 0...count) { head.push(offset); cursor.push(offset); offset += degree[node]; }
		head.push(offset);
		for (i in 0...edgeCount) edges.push(0);
		for (i in 0...edgeCount) { var src = srcNodes[i]; var pos = cursor[src]; edges[pos] = dstNodes[i]; cursor[src] = pos + 1; }
	}

	function finalizeGraph(idToNode:Map<String, Int>, edgeFrom:Array<Int>, edgeTo:Array<Int>, lookup:NpcLookup):Void {
		nodeCount = objects.length; flags.resize(0); targetNpcIdx.resize(0);
		var lifeNpc:Array<Int> = []; var lifeTrig:Array<Int> = [];
		for (node in 0...nodeCount) {
			var obj:LibraryObj = objects[node]; var objType = obj.type; var constant = obj.constant; var nf = 0;
			var linkedNpc = obj.npcId != "" && idToNode.exists(obj.npcId) ? idToNode.get(obj.npcId) : -1;
			if (objType == Ring.TYPE) {
				if (constant == Ring.CONSTANT || constant == Ring.CONSTANT_ALL_HERO)
					nf |= NF_ZONE | NF_PASS | (constant == Ring.CONSTANT_ALL_HERO ? NF_ALL_HERO : 0);
				else if (constant == Ring.LIFE_TRIGGER) {
					nf |= NF_LIFE_TRIG;
					if (linkedNpc >= 0) { nf |= NF_WATCH; lifeNpc.push(linkedNpc); lifeTrig.push(node); }
				} else if (constant == Ring.DAMAGE_TRIGGER && linkedNpc >= 0) nf |= NF_WATCH | NF_DAMAGE_TRIG;
				else if (constant == Ring.SUICIDE) {
					nf |= NF_SUICIDE | NF_SINK;
					if (linkedNpc >= 0 && objects[linkedNpc].constant != "" && lookup.resolve(objects[linkedNpc].constant).has(NpcMeta.MF_EXPLODING))
						nf |= NF_EXPLODING_TARGET;
				} else if (constant == Ring.AUTO_TIMER || constant == Ring.ASYM_AUTO_TIMER) nf |= NF_TIMER | NF_PASS;
			} else if (objType == Ring.GATE_TYPE) nf |= (constant == Ring.NOT_GATE ? NF_INVERT : NF_PASS);
			else if (objType == Ring.GEN_TYPE || objType == Ring.GEN_DEAD_TYPE) nf |= NF_GENERATOR | NF_SINK;
			else if (objType == Ring.NPC_TYPE) {
				if (constant != "" && lookup.resolve(constant).has(NpcMeta.MF_PROP_CONTAINER)) nf |= NF_PROP_CONTAINER;
			} else if (!Ring.isIgnoredSink(objType, constant, lookup)) {
				nf |= NF_SINK | (objType == "LETriggerable" ? NF_TRIGGERABLE : 0);
			}
			flags.push(nf); targetNpcIdx.push(linkedNpc);
		}
		buildCsr(nodeCount, lifeNpc, lifeTrig, lifeHead, lifeEdges);
		buildCsr(nodeCount, edgeFrom, edgeTo, fwdHead, fwdEdges);
		while (visitStamp.length < nodeCount * 4) visitStamp.push(0);
		while (sinkStamp.length < nodeCount * 2) sinkStamp.push(0);
	}

	static function writeSlot(buf:Array<Int>, idx:Int, val:Int):Int { if (idx < buf.length) buf[idx] = val else buf.push(val); return idx + 1; }
	function enqueue(node:Int, state:Int, qLen:Int):Int { writeSlot(queueNode, qLen, node); return writeSlot(queueState, qLen, state); }

	function markVisited(node:Int, state:Int):Bool {
		var slot = node * 4 + state;
		if (visitStamp[slot] == bfsGen) return false;
		visitStamp[slot] = bfsGen; return true;
	}

	function recordSink(node:Int, active:Int):Void {
		var base = node * 2;
		if (sinkStamp[base + active] == bfsGen) return;
		if (sinkStamp[base] != bfsGen && sinkStamp[base + 1] != bfsGen) hitCount = writeSlot(hitNodes, hitCount, node);
		sinkStamp[base + active] = bfsGen;
	}

	public function sinkActive(node:Int):Int return sinkStamp[node * 2 + 1] == bfsGen ? 1 : 0;
	public function hitNodeAt(idx:Int):Int return hitNodes[idx];

	/** O(1)-reset generation-stamped 2-bit parity BFS over the tile's forward CSR graph. */
	public function collectSinks(startNode:Int, startState:Int, onlyActivated:Bool):Int {
		bfsGen = bfsGen + 1; hitCount = 0; barrelCount = 0; chainedCount = 0;
		markVisited(startNode, startState);
		var queueLen = enqueue(startNode, startState, 0); var head = 0;

		while (head < queueLen) {
			var cur = queueNode[head]; var state = queueState[head]; head++;
			for (edge in fwdHead[cur]...fwdHead[cur + 1]) {
				var neighbor = fwdEdges[edge]; var nFlags = flags[neighbor];
				var nextState = (nFlags & NF_TIMER) != 0 ? (state | STATE_TIMED_BIT)
					: ((nFlags & NF_INVERT) != 0 && (state & STATE_TIMED_BIT) == 0 ? (state ^ 1) : state);

				if ((nFlags & (NF_PASS | NF_INVERT)) != 0 || (!onlyActivated && (nFlags & NF_LIFE_TRIG) != 0 && state == STATE_ON)) {
					if (markVisited(neighbor, nextState)) queueLen = enqueue(neighbor, nextState, queueLen);
				} else if ((nFlags & NF_SINK) != 0) {
					var active = nextState & 1;
					if ((nFlags & NF_SUICIDE) != 0) {
						if (active != 1) continue;
						var npcIdx = targetNpcIdx[neighbor];
						if (npcIdx < 0 || objects[npcIdx].constant == "") continue;
						var isExp = (nFlags & NF_EXPLODING_TARGET) != 0;
						var lStart = lifeHead[npcIdx]; var lEnd = lifeHead[npcIdx + 1];
						if (lStart < lEnd) {
							for (le in lStart...lEnd) if (markVisited(lifeEdges[le], STATE_OFF)) queueLen = enqueue(lifeEdges[le], STATE_OFF, queueLen);
							if (!isExp) chainedCount = writeSlot(chainedSuicides, chainedCount, neighbor);
						} else if (!isExp) recordSink(neighbor, 1);
						if (isExp && !onlyActivated) {
							var seen = false;
							for (i in 0...barrelCount) if (barrelTargets[i] == npcIdx) { seen = true; break; }
							if (!seen) { writeSlot(barrelSuicides, barrelCount, neighbor); barrelCount = writeSlot(barrelTargets, barrelCount, npcIdx); }
						}
					} else if (!onlyActivated || active == 1) recordSink(neighbor, active);
				}
			}
		}

		// Keep remote or multi-barrel bomb traps; suppress single local self-fuses.
		if (barrelCount > 0) {
			var keep = barrelCount > 1;
			if (!keep) {
				var a:LibraryObj = objects[startNode]; var b:LibraryObj = objects[barrelTargets[0]];
				var dx = a.x - b.x; var dy = a.y - b.y;
				if (dx * dx + dy * dy > Ring.LOCAL_BARREL_FUSE_DIST_SQ) keep = true;
			}
			if (keep) for (i in 0...barrelCount) recordSink(barrelSuicides[i], 1);
		}
		if (hitCount == 0 && chainedCount > 0) for (i in 0...chainedCount) recordSink(chainedSuicides[i], 1);
		return hitCount;
	}
}

/** Lazy per-tile compiler cache: parses & compiles ONLY tiles placed on a floor using one tiny reusable `TileGraph`. */
class LibraryAnalysis {
	static final EMPTY:Array<Outcome> = [];
	public var json:Dynamic;
	var rawTiles:Map<String, Dynamic> = new Map();
	var linkHead:Map<String, Int> = new Map(); var linkDst:Array<String> = []; var linkNext:Array<Int> = [];
	var tileCache:Map<String, Array<Outcome>> = new Map();
	var scratch:TileGraph = new TileGraph();

	public function new(json:Dynamic) {
		this.json = json;
		if (json == null) return;
		var tiles:Array<Dynamic> = json.LETiles != null ? json.LETiles : [];
		for (i in 0...tiles.length) {
			var t:Dynamic = tiles[i];
			if (t != null && t.id != null && !rawTiles.exists(t.id)) rawTiles.set(t.id, t);
		}
		var links:Array<Dynamic> = json.LETriggers != null ? json.LETriggers : [];
		for (i in 0...links.length) {
			var l:Dynamic = links[i];
			if (l == null || l.triggerId == null || l.triggerableId == null) continue;
			var slot = linkDst.length; linkDst.push(l.triggerableId);
			FloorRuntime.linkPush(linkHead, linkNext, l.triggerId, slot);
		}
	}

	public static function fromGraph(graph:TileGraph, lookup:NpcLookup, tileId:String = "default"):LibraryAnalysis {
		var a = new LibraryAnalysis(null); a.tileCache.set(tileId, Ring.compileTileGraph(graph, lookup)); return a;
	}

	public function getTile(tileId:String, lookup:NpcLookup):Array<Outcome> {
		if (tileId == null) return EMPTY;
		var cached = tileCache.get(tileId);
		if (cached != null) return cached;
		var rawTile = rawTiles.get(tileId);
		if (rawTile == null) { tileCache.set(tileId, EMPTY); return EMPTY; }
		scratch.loadTile(rawTile, linkHead, linkDst, linkNext, lookup);
		var defs = scratch.nodeCount > 0 ? Ring.compileTileGraph(scratch, lookup) : EMPTY;
		scratch.releaseObjects(); tileCache.set(tileId, defs); return defs;
	}
}

/** Cold-path trigger graph analyzer and GameMaster-driven `EffectKind` classifier. */
class Ring {
	public static final TYPE:String = "LETrigger"; public static final NPC_TYPE:String = "LENPC";
	public static final GEN_TYPE:String = "LENPCGenerator"; public static final GEN_DEAD_TYPE:String = "LENPCGeneratorWithAllSpawnsDeadTrigger";
	public static final CONSTANT:String = "PROXIMITY_TRIGGER"; public static final CONSTANT_ALL_HERO:String = "PROXIMITY_ALL_HERO";
	public static final LIFE_TRIGGER:String = "NPC_LIFE_TRIGGER"; public static final DAMAGE_TRIGGER:String = "NPC_DAMAGE_TRIGGER";
	public static final SUICIDE:String = "NPC_SUICIDE_TRIGGER"; public static final GATE_TYPE:String = "LETriggerGate";
	public static final NOT_GATE:String = "NOT_GATE"; public static final AUTO_TIMER:String = "AUTO_TIMER_TRIGGER";
	public static final ASYM_AUTO_TIMER:String = "ASYM_AUTO_TIMER_TRIGGER"; public static final LOCAL_BARREL_FUSE_DIST_SQ:Float = 2025.0;

	public static function parseRawObject(raw:Dynamic, objType:String):LibraryObj {
		var maxSpawns:Int = (raw.maxSpawns != null && raw.maxSpawns > 0) ? Std.int(raw.maxSpawns) : 1;
		return new LibraryObj(raw.id == null ? "" : Std.string(raw.id), objType, raw.constant == null ? "" : Std.string(raw.constant),
			safeFloat(raw.x), safeFloat(raw.y), safeFloat(raw.radius), raw.npcId == null ? "" : Std.string(raw.npcId),
			raw.spawnConstant == null ? "" : Std.string(raw.spawnConstant), maxSpawns, raw.triggerOnce == true);
	}

	public static function prepareLibrary(json:Dynamic, _:Null<NpcLookup> = null):LibraryAnalysis return new LibraryAnalysis(json);

	/** Compiles one tile's ephemeral `TileGraph` into compact placed `Outcome`s (rings + deduplicated props). */
	public static function compileTileGraph(graph:TileGraph, lookup:NpcLookup):Array<Outcome> {
		var defs:Array<Outcome> = []; var propSlotByNode:Array<Int> = [];
		for (i in 0...graph.nodeCount) propSlotByNode.push(-1);

		for (node in 0...graph.nodeCount) {
			var nFlags = graph.flags[node];
			if ((nFlags & TileGraph.NF_ZONE) != 0) {
				var obj:LibraryObj = graph.objects[node];
				if (obj.radius <= 0.0) continue;
				var hits = graph.collectSinks(node, 1, false);
				if (hits > 0) defs.push(summarizeHits(graph, hits, lookup).place(obj.x, obj.y, obj.radius, "",
					(obj.triggerOnce ? FloorRuntime.HF_ONCE : 0) | ((nFlags & TileGraph.NF_ALL_HERO) != 0 ? FloorRuntime.HF_ALL_HERO : 0)));
			} else if ((nFlags & TileGraph.NF_WATCH) != 0) {
				var isDmg = (nFlags & TileGraph.NF_DAMAGE_TRIG) != 0;
				var hits = graph.collectSinks(node, isDmg ? 1 : 0, true);
				if (hits == 0) continue;
				var npcIdx = graph.targetNpcIdx[node];
				if (npcIdx < 0 || (graph.flags[npcIdx] & TileGraph.NF_PROP_CONTAINER) == 0) continue;
				var npcObj:LibraryObj = graph.objects[npcIdx];
				if (npcObj.constant == "") continue;
				var out = summarizeHits(graph, hits, lookup).place(npcObj.x, npcObj.y, 0.0, npcObj.constant,
					FloorRuntime.HF_PROP | (isDmg ? FloorRuntime.HF_PROP_HIT : 0));
				var exSlot = propSlotByNode[npcIdx];
				if (exSlot < 0) { propSlotByNode[npcIdx] = defs.length; defs.push(out); }
				else {
					var ex:Outcome = defs[exSlot];
					if ((isDmg && (ex.flags & FloorRuntime.HF_PROP_HIT) == 0) || out.effect > ex.effect) defs[exSlot] = out;
				}
			}
		}
		return defs;
	}

	static function summarizeHits(graph:TileGraph, hitCount:Int, lookup:NpcLookup):Outcome {
		var clauses:Array<Clause> = []; var generators:Array<SpawnRef> = []; var targets:Array<TargetRef> = [];
		var maxEffect = -1; var allOpenGate = true; var hasNonGen = false; var hasSpawnText = false;

		for (hi in 0...hitCount) {
			var node = graph.hitNodeAt(hi); var active = graph.sinkActive(node);
			var obj:LibraryObj = graph.objects[node]; var nFlags = graph.flags[node];
			if ((nFlags & TileGraph.NF_GENERATOR) != 0 && obj.spawnConstant != "") {
				if (active == 0) continue;
				allOpenGate = false;
				var sc = obj.spawnConstant; var cnt = obj.maxSpawns > 0 ? obj.maxSpawns : 1;
				generators.push(new SpawnRef(obj.x, obj.y, sc));
				var exIdx = findClause(clauses, sc, true);
				if (exIdx >= 0) { var ex:Clause = clauses[exIdx]; ex.count = ex.count + cnt; }
				else {
					var c = makeSpawnClause(sc, cnt, lookup); clauses.push(c);
					maxEffect = maxEffect < 0 ? c.effect : EffectKind.join(maxEffect, c.effect); hasSpawnText = true;
				}
			} else {
				hasNonGen = true;
				var c = makeNonGenClause(graph, node, active, lookup);
				maxEffect = maxEffect < 0 ? c.effect : EffectKind.join(maxEffect, c.effect);
				if ((c.flags & Clause.CF_OPENS_GATE) == 0) allOpenGate = false;
				if (findClause(clauses, c.label, false) < 0) clauses.push(c);
				if ((nFlags & TileGraph.NF_TRIGGERABLE) != 0 && obj.constant != "") targets.push(new TargetRef(obj.x, obj.y, obj.constant, active));
			}
		}

		for (i in 1...clauses.length) {
			var cur:Clause = clauses[i]; var j = i - 1;
			while (j >= 0 && compareClauses(clauses[j], cur) > 0) { clauses[j + 1] = clauses[j]; j--; }
			clauses[j + 1] = cur;
		}
		var spawnParts:Array<String> = [];
		for (i in 0...clauses.length) {
			var c:Clause = clauses[i];
			if (!c.isSpawn()) continue;
			if (c.effect == EffectKind.GATE) spawnParts.push(c.count > 1 ? c.count + "x Loot Chest" : "Loot Chest");
			else if (c.effect == EffectKind.BOSS) {
				spawnParts.push((c.key == "MINIBOSS" || c.label == "") ? (c.count > 1 ? c.count + "x Mini-Boss" : "Mini-Boss")
					: (c.count > 1 ? "BOSS: " + c.count + "x " + c.label : "BOSS: " + c.label));
			} else spawnParts.push((c.count > 1 ? c.count + "x " : "") + c.label);
		}
		var combined:Array<String> = [];
		if (spawnParts.length > 0) combined.push(spawnParts.length > 1 ? (spawnParts[0] + " + " + spawnParts[1]) : spawnParts[0]);
		for (i in 0...clauses.length) {
			if (combined.length >= 2) break;
			var c:Clause = clauses[i];
			if (!c.isSpawn() && (spawnParts.length == 0 || (c.flags & Clause.CF_SECONDARY) == 0)) combined.push(c.label);
		}
		var oFlags = (generators.length > 0 ? FloorRuntime.HF_HAS_GEN : 0)
			| (hasNonGen && generators.length == 0 && allOpenGate ? FloorRuntime.HF_OPENS_GATE : 0)
			| (hasSpawnText ? FloorRuntime.HF_SPAWN_TEXT : 0);
		return new Outcome(combined.length > 0 ? combined.join(" + ") : "Trap Trigger", maxEffect >= 0 ? maxEffect : EffectKind.GATE, oFlags, generators, targets);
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

	static function makeNonGenClause(graph:TileGraph, node:Int, active:Int, lookup:NpcLookup):Clause {
		var nFlags = graph.flags[node];
		if ((nFlags & TileGraph.NF_SUICIDE) != 0)
			return (nFlags & TileGraph.NF_EXPLODING_TARGET) != 0 ? nonGenClause("Exploding Barrels", EffectKind.TRAP)
				: nonGenClause("Breaks Wall/Cage", EffectKind.GATE, Clause.CF_SECONDARY);
		var constant = graph.objects[node].constant; var upper = constant.toUpperCase();
		if (upper.indexOf("FLOOR_FAILURE") >= 0) return nonGenClause("Mission Failure", EffectKind.BOSS);
		if (upper.indexOf("FLOOR_COMPLETE") >= 0 || upper.indexOf("FLOOR_COMPLETION") >= 0) return nonGenClause("Completes Floor", EffectKind.GATE);
		if (upper.indexOf("FLOOR_KILL_ALL") >= 0) return nonGenClause("Clears Enemies", EffectKind.GATE);

		var meta = lookup.resolve(constant);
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

	/** Zero-hardcoding display-name normalizer using camelCase, adjacent-duplicate trimming, and GameMaster self-dictionary splitting. */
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
			var w = words[i];
			if (w.length <= 1) continue;
			var wl = w.toLowerCase();
			if (out.length > 0 && out[out.length - 1].toLowerCase() == wl) break;
			var pair = spacedPairs == null ? null : spacedPairs.get(wl);
			if (pair != null) {
				var sp = pair.indexOf(" "); out.push(pair.substr(0, sp)); out.push(pair.substr(sp + 1));
			} else {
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
		var selfF = freq.get(wl);
		if (selfF != null && selfF > 3) return -1;
		var bestIdx = -1; var bestScore = 0;
		for (k in 3...(wl.length - 2)) {
			var fl = freq.get(wl.substr(0, k)); var fr = freq.get(wl.substr(k));
			if (fl != null && fr != null && fl >= 2 && fr >= 2) { var sc = fl < fr ? fl : fr; if (sc > bestScore) { bestScore = sc; bestIdx = k; } }
		}
		return bestIdx;
	}

	static function capWord(s:String):String return s.charAt(0).toUpperCase() + s.substr(1);

	public static function humanizeConstant(constant:String):String {
		var parts:Array<String> = constant.split("_"); var words:Array<String> = [];
		for (i in 0...parts.length) if (parts[i].length > 1) words.push(parts[i].charAt(0).toUpperCase() + parts[i].substr(1).toLowerCase());
		return words.join(" ");
	}

	static function safeFloat(v:Dynamic):Float { if (v == null) return 0.0; var n:Float = v; return Math.isNaN(n) ? 0.0 : n; }
}

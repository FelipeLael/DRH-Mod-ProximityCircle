package mods.proximity_circle;

/** Ordered severity lattice: DISARM (0) < GATE (1) < TRAP (2) < AMBUSH (3) < BOSS (4). */
class EffectKind {
	public static final DISARM:Int = 0; public static final GATE:Int = 1; public static final TRAP:Int = 2;
	public static final AMBUSH:Int = 3; public static final BOSS:Int = 4; public static final COUNT:Int = 5;

	public static function join(a:Int, b:Int):Int return a > b ? a : b;
	public static function isUtility(kind:Int):Bool return kind <= GATE;
	public static function isBoss(kind:Int):Bool return kind >= BOSS;
}

class TierSpec {
	public var kind:Int; public var color:UInt; public var pitch:Float; public var fraction:Float;
	public var coreW:Float; public var inkW:Float; public var washW:Float;
	public var teethCount:Int; public var teethDepth:Float; public var isUtility:Bool;
	public var inkAlpha:Float; public var coreAlpha:Float; public var accentColor:UInt; public var accentAlpha:Float;

	public function new(kind:Int, color:UInt, pitch:Float, fraction:Float, coreW:Float, inkW:Float, washW:Float, teethCount:Int, teethDepth:Float,
			isUtility:Bool, inkAlpha:Float, coreAlpha:Float, accentColor:UInt, accentAlpha:Float) {
		this.kind = kind; this.color = color; this.pitch = pitch; this.fraction = fraction;
		this.coreW = coreW; this.inkW = inkW; this.washW = washW;
		this.teethCount = teethCount; this.teethDepth = teethDepth; this.isUtility = isUtility;
		this.inkAlpha = inkAlpha; this.coreAlpha = coreAlpha; this.accentColor = accentColor; this.accentAlpha = accentAlpha;
	}
}

/** O(1) visual & geometric lookup table indexed by `EffectKind` (0..4). */
class Tiers {
	public static final COLOR_GATE:UInt = 0x6E9E9A;
	public static final COLOR_TRAP:UInt = 0xC26B54;
	public static final COLOR_AMBUSH:UInt = 0xC99A4E;
	public static final COLOR_BOSS:UInt = 0xA34E68;
	public static final COLOR_BOSS_ACCENT:UInt = 0xD4A94A;
	public static final COLOR_ACTIVE:UInt = 0xD96248;
	public static final COLOR_CLEARED:UInt = 0x8C877E;

	public static final BY_KIND:Array<TierSpec> = [
		new TierSpec(0, 0x6E9E9A, 14.0, 0.28, 1.7, 3.9, 0.0, 0, 0.0, true, 0.40, 0.60, 0x6E9E9A, 0.0),
		new TierSpec(1, 0x6E9E9A, 14.0, 0.28, 1.7, 3.9, 0.0, 0, 0.0, true, 0.40, 0.60, 0x6E9E9A, 0.0),
		new TierSpec(2, 0xC26B54, 20.0, 0.50, 2.0, 4.4, 9.0, 0, 0.0, false, 0.46, 0.72, 0xC26B54, 0.0),
		new TierSpec(3, 0xC99A4E, 26.0, 0.58, 2.2, 4.8, 10.0, 4, 7.5, false, 0.46, 0.74, 0xC99A4E, 0.72),
		new TierSpec(4, 0xA34E68, 24.0, 0.72, 2.6, 5.4, 12.0, 4, 9.0, false, 0.50, 0.80, 0xD4A94A, 0.82)
	];

	public static function of(kind:Int):TierSpec return BY_KIND[kind < 0 ? 0 : (kind >= 5 ? 4 : kind)];
}

class NodeRole {
	public static final IGNORE:Int = 0; public static final PASS:Int = 1;
	public static final INVERT:Int = 2; public static final SINK:Int = 3;
}

class DashPattern {
	public var count:Int; public var step:Float; public var sweep:Float;
	public function new(count:Int, step:Float, sweep:Float) { this.count = count; this.step = step; this.sweep = sweep; }
}

class NpcMeta {
	public var isProp:Bool; public var name:String; public var isBoss:Bool; public var isExploding:Bool; public var isCombatant:Bool;
	public function new(isProp:Bool, name:String, isBoss:Bool, isExploding:Bool, isCombatant:Bool) {
		this.isProp = isProp; this.name = name; this.isBoss = isBoss; this.isExploding = isExploding; this.isCombatant = isCombatant;
	}
}

class NpcLookup {
	public function new() {}
	public function resolve(constant:String):NpcMeta {
		var c = constant == null ? "" : constant;
		return new NpcMeta(false, Ring.humanizeConstant(c), c.indexOf("BOSS") >= 0 || c.indexOf("JUGGERNAUT") >= 0,
			c.indexOf("EXPLODING_BARREL") >= 0, false);
	}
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
	public var x:Float; public var y:Float; public var spawnConstant:String; public var maxSpawns:Int;
	public function new(x:Float, y:Float, spawnConstant:String, maxSpawns:Int) {
		this.x = x; this.y = y; this.spawnConstant = spawnConstant; this.maxSpawns = maxSpawns;
	}
}

class TargetRef {
	public var x:Float; public var y:Float; public var constant:String;
	public var expectedActive:Int; public var isPlate:Bool; public var sinkNode:Int;
	public function new(x:Float, y:Float, constant:String, expectedActive:Int, isPlate:Bool, sinkNode:Int) {
		this.x = x; this.y = y; this.constant = constant; this.expectedActive = expectedActive; this.isPlate = isPlate; this.sinkNode = sinkNode;
	}
}

class TriggerCause {
	public static final KIND_ZONE:Int = 0;
	public static final KIND_PROP_BREAK:Int = 1;
	public static final KIND_PROP_HIT:Int = 2;

	public var kind:Int; public var radius:Float; public var isOnce:Bool; public var isAllHero:Bool;
	public var constant:String; public var propName:String;

	public function new(kind:Int, radius:Float, isOnce:Bool, isAllHero:Bool, constant:String, propName:String) {
		this.kind = kind; this.radius = radius; this.isOnce = isOnce; this.isAllHero = isAllHero; this.constant = constant; this.propName = propName;
	}

	public function isZone():Bool return kind == KIND_ZONE;
	public function isProp():Bool return kind != KIND_ZONE;
	public function isHitProp():Bool return kind == KIND_PROP_HIT;
}

class Outcome {
	public static final FLAG_OPENS_GATE:Int = 1;
	public static final FLAG_SPAWN_TEXT:Int = 2;

	public var summary:String; public var effect:Int; public var flags:Int;
	public var generators:Array<SpawnRef>; public var targets:Array<TargetRef>;

	public function new(summary:String, effect:Int, flags:Int, generators:Array<SpawnRef>, targets:Array<TargetRef>) {
		this.summary = summary; this.effect = effect; this.flags = flags; this.generators = generators; this.targets = targets;
	}

	public function hasGenerator():Bool return generators.length > 0;
	public function isDisarmOnly():Bool return effect == EffectKind.DISARM;
	public function isGateOpenOnly():Bool return effect == EffectKind.GATE && (flags & FLAG_OPENS_GATE) != 0;
	public function isSpawnText():Bool return (flags & FLAG_SPAWN_TEXT) != 0;
}

class Hazard {
	public var x:Float; public var y:Float; public var cause:TriggerCause; public var outcome:Outcome; public var disarmCount:Int;
	public function new(x:Float, y:Float, cause:TriggerCause, outcome:Outcome, disarmCount:Int) {
		this.x = x; this.y = y; this.cause = cause; this.outcome = outcome; this.disarmCount = disarmCount;
	}
}

private class Clause {
	public var key:String; public var label:String; public var effect:Int; public var roleRank:Int;
	public var count:Int; public var isSpawn:Bool; public var isBoss:Bool; public var isChest:Bool;

	public function new(key:String, label:String, effect:Int, roleRank:Int, count:Int, isSpawn:Bool, isBoss:Bool, isChest:Bool) {
		this.key = key; this.label = label; this.effect = effect; this.roleRank = roleRank;
		this.count = count; this.isSpawn = isSpawn; this.isBoss = isBoss; this.isChest = isChest;
	}
}

/** 1D CSR integer trigger graph with forward/transpose adjacency and reusable bitset parity BFS. */
class TileGraph {
	public static final NF_ZONE:Int = 1 << 0; public static final NF_WATCH:Int = 1 << 1; public static final NF_LIFE_TRIG:Int = 1 << 2;
	public static final NF_DAMAGE_TRIG:Int = 1 << 3; public static final NF_SUICIDE:Int = 1 << 4; public static final NF_TIMER:Int = 1 << 5;
	public static final NF_GENERATOR:Int = 1 << 6; public static final NF_TRIGGERABLE:Int = 1 << 7; public static final NF_EXPLODING_TARGET:Int = 1 << 8;
	public static final NF_SECRET_WALL:Int = 1 << 9; public static final NF_PROP_NPC:Int = 1 << 10; public static final NF_ALL_HERO:Int = 1 << 11;
	public static final NF_TRAP_SINK:Int = 1 << 12;

	static final STATE_OFF:Int = 0; static final STATE_ON:Int = 1; static final STATE_TIMER_ON:Int = 2; static final STATE_TIMER_OFF:Int = 3;

	public var nodeCount:Int = 0;
	public var objs:Array<LibraryObj> = [];
	public var roles:Array<Int> = []; public var flags:Array<Int> = []; public var targetNpcIdx:Array<Int> = [];
	public var fwdHead:Array<Int> = [0]; public var fwdEdges:Array<Int> = [];
	public var revHead:Array<Int> = [0]; public var revEdges:Array<Int> = [];
	public var lifeHead:Array<Int> = [0]; public var lifeEdges:Array<Int> = [];
	public var tileIdToIdx:Map<String, Int> = new Map();
	public var tileObjStart:Array<Int> = []; public var tileObjEnd:Array<Int> = [];
	public var zoneNodes:Array<Int> = []; public var watchNodes:Array<Int> = [];
	public var sinkDisarmCount:Array<Int> = [];
	public var disarmHead:Array<Int> = [0]; public var disarmEdges:Array<Int> = [];

	var visitBits:Array<Int> = []; var touchedVisitWords:Array<Int> = []; var touchedVisitCount:Int = 0;
	var sinkBits:Array<Int> = []; var touchedSinkWords:Array<Int> = []; var touchedSinkCount:Int = 0;
	var hitNodes:Array<Int> = []; var hitNodeCount:Int = 0;
	var qNode:Array<Int> = []; var qState:Array<Int> = [];
	var barrelSuicides:Array<Int> = []; var barrelTargets:Array<Int> = []; var barrelCount:Int = 0;
	var chainedSuicides:Array<Int> = []; var chainedCount:Int = 0;

	public function new() {}

	public static function fromLibraryJson(json:Dynamic, lookup:NpcLookup):TileGraph {
		var g = new TileGraph();
		var idToNode = new Map<String, Int>();
		var rawTiles:Array<Dynamic> = json == null || json.LETiles == null ? [] : (json.LETiles : Array<Dynamic>);
		for (ti in 0...rawTiles.length) {
			var tile:Dynamic = rawTiles[ti];
			if (tile == null || tile.id == null || tile.LEObjects == null) continue;
			var tileId:String = tile.id;
			var list:Array<Dynamic> = tile.LEObjects;
			var startIdx = g.objs.length;
			for (oi in 0...list.length) {
				var raw:Dynamic = list[oi];
				if (raw == null || raw.id == null) continue;
				var id:String = raw.id;
				if (idToNode.exists(id)) continue;
				idToNode.set(id, g.objs.length);
				g.objs.push(Ring.parseRawObject(raw));
			}
			if (!g.tileIdToIdx.exists(tileId)) {
				g.tileIdToIdx.set(tileId, g.tileObjStart.length);
				g.tileObjStart.push(startIdx);
				g.tileObjEnd.push(g.objs.length);
			}
		}
		var rawLinks:Array<Dynamic> = json == null || json.LETriggers == null ? [] : (json.LETriggers : Array<Dynamic>);
		var edgeFrom:Array<Int> = []; var edgeTo:Array<Int> = [];
		for (li in 0...rawLinks.length) {
			var link:Dynamic = rawLinks[li];
			if (link == null || link.triggerId == null || link.triggerableId == null) continue;
			var u = idToNode.get(link.triggerId); var v = idToNode.get(link.triggerableId);
			if (u != null && v != null) { edgeFrom.push(u); edgeTo.push(v); }
		}
		g.finalizeGraph(idToNode, edgeFrom, edgeTo, lookup);
		return g;
	}

	public static function fromObjects(objects:Array<LibraryObj>, links:Array<Link>, lookup:NpcLookup, tileId:String = "default"):TileGraph {
		var g = new TileGraph();
		var idToNode = new Map<String, Int>();
		for (i in 0...objects.length) {
			var obj:LibraryObj = objects[i];
			if (obj == null || obj.id == null || obj.id == "" || idToNode.exists(obj.id)) continue;
			idToNode.set(obj.id, g.objs.length);
			g.objs.push(obj);
		}
		g.tileIdToIdx.set(tileId, 0);
		g.tileObjStart.push(0);
		g.tileObjEnd.push(g.objs.length);
		var edgeFrom:Array<Int> = []; var edgeTo:Array<Int> = [];
		for (i in 0...links.length) {
			var link:Link = links[i];
			if (link == null || link.triggerId == null || link.triggerableId == null) continue;
			var u = idToNode.get(link.triggerId); var v = idToNode.get(link.triggerableId);
			if (u != null && v != null) { edgeFrom.push(u); edgeTo.push(v); }
		}
		g.finalizeGraph(idToNode, edgeFrom, edgeTo, lookup);
		return g;
	}

	public function tileIndex(tileId:String):Int {
		if (tileId == null) return -1;
		var idx = tileIdToIdx.get(tileId);
		return idx == null ? -1 : idx;
	}

	static function buildCsr(n:Int, src:Array<Int>, dst:Array<Int>, head:Array<Int>, edges:Array<Int>):Void {
		var deg:Array<Int> = []; var cur:Array<Int> = [];
		for (u in 0...n) deg.push(0);
		var m = src.length;
		for (i in 0...m) { var u = src[i]; deg[u] = deg[u] + 1; }
		head.resize(0); edges.resize(0);
		var sum = 0;
		for (u in 0...n) { head.push(sum); cur.push(sum); sum += deg[u]; }
		head.push(sum);
		for (i in 0...m) edges.push(0);
		for (i in 0...m) { var u = src[i]; var p = cur[u]; edges[p] = dst[i]; cur[u] = p + 1; }
	}

	function finalizeGraph(idToNode:Map<String, Int>, edgeFrom:Array<Int>, edgeTo:Array<Int>, lookup:NpcLookup):Void {
		var n = objs.length;
		nodeCount = n;
		var lifeNpc:Array<Int> = []; var lifeTrig:Array<Int> = [];

		for (u in 0...n) {
			var obj:LibraryObj = objs[u];
			var t = obj.type; var c = obj.constant;
			var f = 0; var role = NodeRole.IGNORE;
			var target = obj.npcId != "" && idToNode.exists(obj.npcId) ? idToNode.get(obj.npcId) : -1;

			if (t == Ring.TYPE) {
				if (c == Ring.CONSTANT || c == Ring.CONSTANT_ALL_HERO) {
					f |= NF_ZONE | (c == Ring.CONSTANT_ALL_HERO ? NF_ALL_HERO : 0);
					role = NodeRole.PASS;
					zoneNodes.push(u);
				} else if (c == Ring.LIFE_TRIGGER && target >= 0) {
					f |= NF_WATCH | NF_LIFE_TRIG;
					watchNodes.push(u); lifeNpc.push(target); lifeTrig.push(u);
				} else if (c == Ring.DAMAGE_TRIGGER && target >= 0) {
					f |= NF_WATCH | NF_DAMAGE_TRIG;
					watchNodes.push(u);
				} else if (c == Ring.SUICIDE) {
					f |= NF_SUICIDE;
					role = NodeRole.SINK;
					if (target >= 0 && objs[target].constant != "" && lookup.resolve(objs[target].constant).isExploding)
						f |= NF_EXPLODING_TARGET;
				} else if (c == Ring.AUTO_TIMER || c == Ring.ASYM_AUTO_TIMER) {
					f |= NF_TIMER; role = NodeRole.PASS;
				}
			} else if (t == Ring.GATE_TYPE) {
				role = c == Ring.NOT_GATE ? NodeRole.INVERT : NodeRole.PASS;
			} else if (t == Ring.GEN_TYPE || t == Ring.GEN_DEAD_TYPE) {
				f |= NF_GENERATOR; role = NodeRole.SINK;
			} else if (t == Ring.NPC_TYPE) {
				if (c.indexOf("WALL_SECRET") >= 0) f |= NF_SECRET_WALL;
				if (c != "" && lookup.resolve(c).isProp) f |= NF_PROP_NPC;
			} else if (!Ring.isIgnoredSinkObj(t, c)) {
				role = NodeRole.SINK;
				if (t == "LETriggerable") f |= NF_TRIGGERABLE | (Ring.isDisarmableTrapConstant(c) ? NF_TRAP_SINK : 0);
			}
			roles.push(role); flags.push(f); targetNpcIdx.push(target);
		}

		buildCsr(n, lifeNpc, lifeTrig, lifeHead, lifeEdges);
		buildCsr(n, edgeFrom, edgeTo, fwdHead, fwdEdges);
		buildCsr(n, edgeTo, edgeFrom, revHead, revEdges);
		for (i in 0...((n + 7) >> 3)) visitBits.push(0);
		for (i in 0...((n + 15) >> 4)) sinkBits.push(0);
		computeDisarms();
	}

	static function putInt(arr:Array<Int>, idx:Int, val:Int):Int {
		if (idx < arr.length) arr[idx] = val; else arr.push(val);
		return idx + 1;
	}

	function pushQ(u:Int, st:Int, qLen:Int):Int {
		putInt(qNode, qLen, u);
		return putInt(qState, qLen, st);
	}

	function markVisit(u:Int, state:Int):Bool {
		var wIdx = u >> 3;
		var bit = 1 << (((u & 7) << 2) | state);
		var prev = visitBits[wIdx];
		if ((prev & bit) != 0) return false;
		if (prev == 0) touchedVisitCount = putInt(touchedVisitWords, touchedVisitCount, wIdx);
		visitBits[wIdx] = prev | bit;
		return true;
	}

	function markSink(u:Int, active:Int):Void {
		var wIdx = u >> 4;
		var shift = (u & 15) << 1;
		var bit = 1 << (shift | active);
		var prev = sinkBits[wIdx];
		if ((prev & bit) != 0) return;
		if (prev == 0) touchedSinkCount = putInt(touchedSinkWords, touchedSinkCount, wIdx);
		if (((prev >> shift) & 3) == 0) hitNodeCount = putInt(hitNodes, hitNodeCount, u);
		sinkBits[wIdx] = prev | bit;
	}

	public function sinkActive(u:Int):Int return (((sinkBits[u >> 4] >> ((u & 15) << 1)) & 3) & 2) != 0 ? 1 : 0;
	public function hitNodeAt(index:Int):Int return hitNodes[index];

	function resetBfs():Void {
		for (i in 0...touchedVisitCount) visitBits[touchedVisitWords[i]] = 0;
		for (i in 0...touchedSinkCount) sinkBits[touchedSinkWords[i]] = 0;
		touchedVisitCount = 0; touchedSinkCount = 0; hitNodeCount = 0; barrelCount = 0; chainedCount = 0;
	}

	/** Reusable bitset parity BFS over the forward CSR graph. */
	public function collectSinks(startIdx:Int, startState:Int, onlyActivated:Bool):Int {
		resetBfs();
		markVisit(startIdx, startState);
		var qLen = pushQ(startIdx, startState, 0);
		var head = 0;

		while (head < qLen) {
			var u = qNode[head]; var state = qState[head];
			head++;

			for (e in fwdHead[u]...fwdHead[u + 1]) {
				var v = fwdEdges[e]; var vRole = roles[v]; var vFlags = flags[v];
				var nextState = state;
				if ((vFlags & NF_TIMER) != 0)
					nextState = (state == STATE_ON || state == STATE_TIMER_ON) ? STATE_TIMER_ON : STATE_TIMER_OFF;
				else if (vRole == NodeRole.INVERT)
					nextState = state == STATE_ON ? STATE_OFF : (state == STATE_OFF ? STATE_ON : state);

				if (vRole == NodeRole.PASS || vRole == NodeRole.INVERT || (!onlyActivated && (vFlags & NF_LIFE_TRIG) != 0 && state == STATE_ON)) {
					if (markVisit(v, nextState)) qLen = pushQ(v, nextState, qLen);
				} else if (vRole == NodeRole.SINK) {
					var active = (nextState == STATE_ON || nextState == STATE_TIMER_ON) ? 1 : 0;
					if ((vFlags & NF_SUICIDE) != 0) {
						if (active != 1) continue;
						var npcIdx = targetNpcIdx[v];
						if (npcIdx < 0 || objs[npcIdx].constant == "") continue;
						var isExp = (vFlags & NF_EXPLODING_TARGET) != 0;
						var lStart = lifeHead[npcIdx]; var lEnd = lifeHead[npcIdx + 1];
						if (lStart < lEnd) {
							for (li in lStart...lEnd) {
								var ltIdx = lifeEdges[li];
								if (markVisit(ltIdx, STATE_OFF)) qLen = pushQ(ltIdx, STATE_OFF, qLen);
							}
							if (!isExp) chainedCount = putInt(chainedSuicides, chainedCount, v);
						} else if (!isExp) {
							markSink(v, 1);
						}
						if (isExp && !onlyActivated) {
							var dup = false;
							for (bi in 0...barrelCount) if (barrelTargets[bi] == npcIdx) { dup = true; break; }
							if (!dup) { putInt(barrelSuicides, barrelCount, v); barrelCount = putInt(barrelTargets, barrelCount, npcIdx); }
						}
					} else if (!onlyActivated || active == 1) markSink(v, active);
				}
			}
		}

		// Keep remote or multi-barrel bomb traps; suppress single local self-fuses.
		if (barrelCount > 0) {
			var keep = barrelCount > 1;
			if (!keep) {
				var sObj:LibraryObj = objs[startIdx]; var bObj:LibraryObj = objs[barrelTargets[0]];
				var dx = sObj.x - bObj.x; var dy = sObj.y - bObj.y;
				if (dx * dx + dy * dy > Ring.LOCAL_BARREL_FUSE_DIST_SQ) keep = true;
			}
			if (keep) for (bi in 0...barrelCount) markSink(barrelSuicides[bi], 1);
		}
		if (hitNodeCount == 0 && chainedCount > 0) for (ci in 0...chainedCount) markSink(chainedSuicides[ci], 1);
		return hitNodeCount;
	}

	/** Transpose reverse BFS from every trap sink to find upstream disarm sources. */
	function computeDisarms():Void {
		var n = nodeCount;
		sinkDisarmCount = []; disarmHead = []; disarmEdges = [];
		for (u in 0...n) sinkDisarmCount.push(0);
		for (s in 0...n) {
			disarmHead.push(disarmEdges.length);
			if ((flags[s] & NF_TRAP_SINK) == 0) continue;
			resetBfs();
			markVisit(s, STATE_OFF);
			var qLen = pushQ(s, STATE_OFF, 0);
			var head = 0;
			while (head < qLen) {
				var v = qNode[head]; var want = qState[head];
				head++;
				for (e in revHead[v]...revHead[v + 1]) {
					var u = revEdges[e]; var uRole = roles[u]; var uFlags = flags[u];
					if ((uFlags & NF_ZONE) != 0) {
						if (want == STATE_ON) markSink(u, 1);
					} else if (((uFlags & NF_LIFE_TRIG) != 0 && want == STATE_OFF) || ((uFlags & NF_DAMAGE_TRIG) != 0 && want == STATE_ON)) {
						var npc = targetNpcIdx[u];
						if (npc >= 0 && (flags[npc] & NF_PROP_NPC) != 0) markSink(npc, 1);
					} else if (uRole == NodeRole.INVERT || uRole == NodeRole.PASS) {
						var prevWant = uRole == NodeRole.INVERT
							? (want == STATE_OFF ? STATE_ON : (want == STATE_ON ? STATE_OFF : want))
							: ((uFlags & NF_TIMER) != 0 ? STATE_OFF : want);
						if (markVisit(u, prevWant)) qLen = pushQ(u, prevWant, qLen);
					}
				}
			}
			sinkDisarmCount[s] = hitNodeCount;
			for (i in 0...hitNodeCount) disarmEdges.push(hitNodes[i]);
		}
		disarmHead.push(disarmEdges.length);
	}

	public function disarmSourcesOf(sinkNode:Int, out:Array<Int>):Void {
		if (sinkNode < 0 || sinkNode >= nodeCount) return;
		for (i in disarmHead[sinkNode]...disarmHead[sinkNode + 1]) out.push(disarmEdges[i]);
	}

	public function countDisarmsForOutcome(outcome:Outcome):Int {
		var targets = outcome.targets;
		if (targets.length == 0) return 0;
		resetBfs();
		for (ti in 0...targets.length) {
			var t:TargetRef = targets[ti]; var s = t.sinkNode;
			if (t.expectedActive != 1 || s < 0 || s >= nodeCount) continue;
			for (i in disarmHead[s]...disarmHead[s + 1]) markSink(disarmEdges[i], 1);
		}
		return hitNodeCount;
	}
}

class LibraryAnalysis {
	public var json:Dynamic; public var graph:TileGraph;
	public var zoneOutcomes:Array<Null<Outcome>> = []; public var propOutcomes:Array<Null<Outcome>> = [];
	public var propCauseKinds:Array<Int> = [];
	public var zoneCount:Int = 0; public var propCount:Int = 0;

	public function new(json:Dynamic, graph:TileGraph) {
		this.json = json; this.graph = graph;
		for (i in 0...graph.nodeCount) { zoneOutcomes.push(null); propOutcomes.push(null); propCauseKinds.push(0); }
	}
}

/** Cold-path trigger graph analyzer, `EffectKind` classifier, `Hazard` materializer, and `DashPattern` helper. */
class Ring {
	public static final TYPE:String = "LETrigger"; public static final NPC_TYPE:String = "LENPC";
	public static final GEN_TYPE:String = "LENPCGenerator"; public static final GEN_DEAD_TYPE:String = "LENPCGeneratorWithAllSpawnsDeadTrigger";
	public static final CONSTANT:String = "PROXIMITY_TRIGGER"; public static final CONSTANT_ALL_HERO:String = "PROXIMITY_ALL_HERO";
	public static final LIFE_TRIGGER:String = "NPC_LIFE_TRIGGER"; public static final DAMAGE_TRIGGER:String = "NPC_DAMAGE_TRIGGER";
	public static final SUICIDE:String = "NPC_SUICIDE_TRIGGER";
	public static final GATE_TYPE:String = "LETriggerGate"; public static final NOT_GATE:String = "NOT_GATE";
	public static final AUTO_TIMER:String = "AUTO_TIMER_TRIGGER"; public static final ASYM_AUTO_TIMER:String = "ASYM_AUTO_TIMER_TRIGGER";
	public static final LOCAL_BARREL_FUSE_DIST:Float = 45.0; public static final LOCAL_BARREL_FUSE_DIST_SQ:Float = 2025.0;
	public static final DASH_PITCH:Float = 22.0; public static final MIN_DASHES:Int = 8; public static final DASH_FRACTION:Float = 0.48;

	static final TWO_PI:Float = 6.283185307179586;
	static final DEFAULT_LOOKUP:NpcLookup = new NpcLookup();
	static final TRAP_KEYS:Array<String> = [
		"FLAMESPIKE", "FLAME", "SPIKE", "SPEAR", "ARROW", "MINE_", "FIREBOMB", "BURNING_FIRE", "GARLIC", "BLADE", "SLICER", "CRUSHER", "MACE",
		"BOULDER", "LOG", "LAVA", "EMITTER", "LOKI", "THOR"
	];
	static final TRAP_LABELS:Array<String> = [
		"Flame Spikes", "Flame Jet", "Spike Trap", "Spear Trap", "Arrow Trap", "Proximity Mines", "Firebombs", "Fire Trap", "Garlic Trap",
		"Blade Trap", "Blade Trap", "Crusher Trap", "Swinging Mace", "Boulder Trap", "Rolling Log", "Lava Trap", "Magic Trap", "Statue Trap",
		"Statue Trap"
	];

	public static function dashPattern(radius:Float, pitch:Float = 22.0, fraction:Float = 0.48):DashPattern {
		var out = new DashPattern(0, 0.0, 0.0);
		fillDashPattern(radius, pitch, fraction, out);
		return out;
	}

	public static function fillDashPattern(radius:Float, pitch:Float, fraction:Float, out:DashPattern):Void {
		var raw = Math.round(TWO_PI * radius / pitch);
		var count = raw < MIN_DASHES ? MIN_DASHES : raw;
		var step = TWO_PI / count;
		out.count = count; out.step = step; out.sweep = step * fraction;
	}

	public static function parseRawObject(raw:Dynamic):LibraryObj {
		var maxSpawns:Int = (raw.maxSpawns != null && raw.maxSpawns > 0) ? Std.int(raw.maxSpawns) : 1;
		return new LibraryObj(raw.id == null ? "" : Std.string(raw.id), raw.type == null ? "" : Std.string(raw.type),
			raw.constant == null ? "" : Std.string(raw.constant), safeFloat(raw.x), safeFloat(raw.y), safeFloat(raw.radius),
			raw.npcId == null ? "" : Std.string(raw.npcId), raw.spawnConstant == null ? "" : Std.string(raw.spawnConstant), maxSpawns,
			raw.triggerOnce == true);
	}

	public static function analyzeLibrary(json:Dynamic, lookup:Null<NpcLookup>):LibraryAnalysis {
		var res:NpcLookup = lookup == null ? DEFAULT_LOOKUP : lookup;
		return analyzeGraph(json, TileGraph.fromLibraryJson(json, res), res);
	}

	public static function analyzeGraph(json:Dynamic, graph:TileGraph, lookup:Null<NpcLookup>):LibraryAnalysis {
		var res:NpcLookup = lookup == null ? DEFAULT_LOOKUP : lookup;
		var analysis = new LibraryAnalysis(json, graph);

		for (i in 0...graph.zoneNodes.length) {
			var u = graph.zoneNodes[i];
			var hitCount = graph.collectSinks(u, 1, false);
			if (hitCount > 0) {
				analysis.zoneOutcomes[u] = summarizeHits(graph, hitCount, res);
				analysis.zoneCount = analysis.zoneCount + 1;
			}
		}

		for (i in 0...graph.watchNodes.length) {
			var u = graph.watchNodes[i];
			var isDamage = (graph.flags[u] & TileGraph.NF_DAMAGE_TRIG) != 0;
			var hitCount = graph.collectSinks(u, isDamage ? 1 : 0, true);
			if (hitCount == 0) continue;
			var npcIdx = graph.targetNpcIdx[u];
			if (npcIdx < 0) continue;
			var npcFlags = graph.flags[npcIdx];
			if ((npcFlags & TileGraph.NF_SECRET_WALL) != 0 || (npcFlags & TileGraph.NF_PROP_NPC) == 0) continue;

			var outcome = summarizeHits(graph, hitCount, res);
			var kind = isDamage ? TriggerCause.KIND_PROP_HIT : TriggerCause.KIND_PROP_BREAK;
			var existing = analysis.propOutcomes[npcIdx];
			if (existing == null || (kind == TriggerCause.KIND_PROP_HIT && analysis.propCauseKinds[npcIdx] != TriggerCause.KIND_PROP_HIT)
				|| outcome.effect > existing.effect) {
				if (existing == null) analysis.propCount = analysis.propCount + 1;
				analysis.propOutcomes[npcIdx] = outcome;
				analysis.propCauseKinds[npcIdx] = kind;
			}
		}
		return analysis;
	}

	public static function hazardsOf(tiles:Array<TileInfo>, analysis:LibraryAnalysis, lookup:Null<NpcLookup>):Array<Hazard> {
		var res:NpcLookup = lookup == null ? DEFAULT_LOOKUP : lookup;
		var graph = analysis.graph; var objs = graph.objs;
		var out:Array<Hazard> = [];

		for (ti in 0...tiles.length) {
			var tile:TileInfo = tiles[ti];
			if (tile == null || tile.id == null) continue;
			var tIdx = graph.tileIndex(tile.id);
			if (tIdx < 0) continue;
			var tx:Float = tile.x; var ty:Float = tile.y;

			for (u in graph.tileObjStart[tIdx]...graph.tileObjEnd[tIdx]) {
				var obj:LibraryObj = objs[u];
				var zOut = analysis.zoneOutcomes[u];
				if (zOut != null && obj.radius > 0.0) {
					var cause = new TriggerCause(TriggerCause.KIND_ZONE, obj.radius, obj.triggerOnce, (graph.flags[u] & TileGraph.NF_ALL_HERO) != 0, "", "");
					out.push(new Hazard(tx + obj.x, ty + obj.y, cause, translateOutcome(zOut, tx, ty), graph.countDisarmsForOutcome(zOut)));
				}
				var pOut = analysis.propOutcomes[u];
				if (pOut != null && obj.constant != "") {
					var cause = new TriggerCause(analysis.propCauseKinds[u], 0.0, false, false, obj.constant,
						cleanPropName(res.resolve(obj.constant).name, obj.constant));
					out.push(new Hazard(tx + obj.x, ty + obj.y, cause, translateOutcome(pOut, tx, ty), graph.countDisarmsForOutcome(pOut)));
				}
			}
		}
		return out;
	}

	static function translateOutcome(src:Outcome, tx:Float, ty:Float):Outcome {
		var gens:Array<SpawnRef> = []; var tgts:Array<TargetRef> = [];
		for (i in 0...src.generators.length) { var g:SpawnRef = src.generators[i]; gens.push(new SpawnRef(tx + g.x, ty + g.y, g.spawnConstant, g.maxSpawns)); }
		for (i in 0...src.targets.length) { var t:TargetRef = src.targets[i]; tgts.push(new TargetRef(tx + t.x, ty + t.y, t.constant, t.expectedActive, t.isPlate, t.sinkNode)); }
		return new Outcome(src.summary, src.effect, src.flags, gens, tgts);
	}

	static function summarizeHits(graph:TileGraph, hitCount:Int, lookup:NpcLookup):Outcome {
		var clauses:Array<Clause> = []; var generators:Array<SpawnRef> = []; var targets:Array<TargetRef> = [];
		var maxEffect = -1; var allOpenGate = true; var hasNonGen = false; var hasSpawnText = false;

		for (hi in 0...hitCount) {
			var u = graph.hitNodeAt(hi); var active = graph.sinkActive(u);
			var obj:LibraryObj = graph.objs[u]; var f = graph.flags[u];

			if ((f & TileGraph.NF_GENERATOR) != 0 && obj.spawnConstant != "") {
				if (active == 0) continue;
				allOpenGate = false;
				var sc = obj.spawnConstant;
				var count = obj.maxSpawns > 0 ? obj.maxSpawns : 1;
				generators.push(new SpawnRef(obj.x, obj.y, sc, count));
				var idx = findClause(clauses, sc, true);
				if (idx >= 0) {
					var existing:Clause = clauses[idx];
					existing.count = existing.count + count;
				} else {
					var scClause = makeSpawnClause(sc, count, lookup);
					clauses.push(scClause);
					maxEffect = maxEffect < 0 ? scClause.effect : EffectKind.join(maxEffect, scClause.effect);
					hasSpawnText = true;
				}
			} else {
				hasNonGen = true;
				var clause = makeNonGenClause(graph, u, active);
				maxEffect = maxEffect < 0 ? clause.effect : EffectKind.join(maxEffect, clause.effect);
				if (clause.label != "Opens Gate" && clause.label != "Opens Wall") allOpenGate = false;
				if (findClause(clauses, clause.label, false) < 0) clauses.push(clause);
				if ((f & TileGraph.NF_TRIGGERABLE) != 0 && obj.constant != "")
					targets.push(new TargetRef(obj.x, obj.y, obj.constant, active, obj.constant.indexOf("TRAP_TRIGGER") >= 0, u));
			}
		}

		sortClauses(clauses);
		var spawnParts:Array<String> = [];
		var firstBossOrChest = false;
		for (i in 0...clauses.length) {
			var c:Clause = clauses[i];
			if (!c.isSpawn) continue;
			if (spawnParts.length == 0) firstBossOrChest = c.isBoss || c.isChest;
			if (c.isChest) spawnParts.push(c.count > 1 ? c.count + "x Loot Chest" : "Loot Chest");
			else if (c.isBoss) {
				var bossName = stripBossPrefix(c.label);
				if (c.key == "MINIBOSS" || bossName == "") spawnParts.push(c.count > 1 ? c.count + "x Mini-Boss" : "Mini-Boss");
				else spawnParts.push(c.count > 1 ? "Mini-Boss: " + c.count + "x " + bossName : "Mini-Boss: " + bossName);
			} else spawnParts.push((c.count > 1 ? c.count + "x " : "") + c.label);
		}

		var combined:Array<String> = [];
		if (spawnParts.length > 0)
			combined.push((firstBossOrChest ? "" : "Spawns ") + (spawnParts.length > 1 ? (spawnParts[0] + " + " + spawnParts[1]) : spawnParts[0]));
		for (i in 0...clauses.length) {
			if (combined.length >= 2) break;
			var c:Clause = clauses[i];
			if (c.isSpawn || (spawnParts.length > 0 && c.label == "Breaks Wall/Cage")) continue;
			combined.push(c.label);
		}

		var outFlags = (hasNonGen && generators.length == 0 && allOpenGate ? Outcome.FLAG_OPENS_GATE : 0) | (hasSpawnText ? Outcome.FLAG_SPAWN_TEXT : 0);
		return new Outcome(combined.length > 0 ? combined.join(" + ") : "Trap Trigger", maxEffect >= 0 ? maxEffect : EffectKind.GATE, outFlags, generators, targets);
	}

	static function findClause(clauses:Array<Clause>, key:String, isSpawn:Bool):Int {
		for (i in 0...clauses.length) {
			var c:Clause = clauses[i];
			if (c.isSpawn == isSpawn && c.key == key) return i;
		}
		return -1;
	}

	static function sortClauses(clauses:Array<Clause>):Void {
		for (i in 1...clauses.length) {
			var cur:Clause = clauses[i];
			var j = i - 1;
			while (j >= 0 && compareClauses(clauses[j], cur) > 0) { clauses[j + 1] = clauses[j]; j--; }
			clauses[j + 1] = cur;
		}
	}

	static function compareClauses(a:Clause, b:Clause):Int {
		if (a.isSpawn != b.isSpawn) return a.isSpawn ? -1 : 1;
		if (a.effect != b.effect) return b.effect - a.effect;
		if (a.isSpawn) {
			if (a.roleRank != b.roleRank) return b.roleRank - a.roleRank;
			if (a.count != b.count) return b.count - a.count;
		}
		return a.label < b.label ? -1 : (a.label > b.label ? 1 : 0);
	}

	static function makeSpawnClause(sc:String, count:Int, lookup:NpcLookup):Clause {
		if (sc == "MINIBOSS") return new Clause(sc, "Mini-Boss", EffectKind.BOSS, 1, count, true, true, false);
		if (sc == "BRUISER") return new Clause(sc, "Bruiser", EffectKind.AMBUSH, 2, count, true, false, false);
		if (sc == "FODDER") return new Clause(sc, "Fodder", EffectKind.AMBUSH, 0, count, true, false, false);
		if (sc == "REWARD_CHEST_A") return new Clause(sc, "Loot Chest", EffectKind.GATE, 1, count, true, false, true);
		var meta = lookup.resolve(sc);
		return new Clause(sc, meta.name != "" ? meta.name : humanizeConstant(sc), meta.isBoss ? EffectKind.BOSS : EffectKind.AMBUSH, 1, count, true,
			meta.isBoss, false);
	}

	static function nonGen(label:String, effect:Int):Clause return new Clause(label, label, effect, 0, 1, false, false, false);

	static function makeNonGenClause(graph:TileGraph, u:Int, active:Int):Clause {
		var f = graph.flags[u];
		if ((f & TileGraph.NF_SUICIDE) != 0)
			return (f & TileGraph.NF_EXPLODING_TARGET) != 0 ? nonGen("Exploding Barrels", EffectKind.TRAP) : nonGen("Breaks Wall/Cage", EffectKind.GATE);
		var c = graph.objs[u].constant.toUpperCase();
		if (c.indexOf("FLOOR_FAILURE") >= 0) return nonGen("Mission Failure", EffectKind.BOSS);
		if (c.indexOf("FLOOR_COMPLETE") >= 0 || c.indexOf("FLOOR_COMPLETION") >= 0) return nonGen("Completes Floor", EffectKind.GATE);
		if (c.indexOf("FLOOR_KILL_ALL") >= 0) return nonGen("Clears Enemies", EffectKind.GATE);
		if (c.indexOf("EXITGATE") >= 0 || c.indexOf("EXIT_GATE") >= 0 || c.indexOf("GATE") >= 0 || c.indexOf("JAIL") >= 0 || c.indexOf("WALL") >= 0) {
			if (active == 0) return nonGen(c.indexOf("WALL") >= 0 ? "Opens Wall" : "Opens Gate", EffectKind.GATE);
			if (c.indexOf("JAIL") >= 0) return nonGen("Jail Trap", EffectKind.TRAP);
			return nonGen(c.indexOf("WALL") >= 0 ? "Raises Wall" : "Locks Gate", EffectKind.GATE);
		}
		return active == 0 ? nonGen("Disarms Trap", EffectKind.DISARM) : nonGen(trapLabelForUpper(c), EffectKind.TRAP);
	}

	public static function isDisarmableTrapConstant(rawConst:String):Bool {
		if (rawConst == null || rawConst == "") return false;
		var c = rawConst.toUpperCase();
		if (c.indexOf("FLOOR_FAILURE") >= 0 || c.indexOf("FLOOR_COMPLETE") >= 0 || c.indexOf("FLOOR_COMPLETION") >= 0 || c.indexOf("FLOOR_KILL_ALL") >= 0)
			return false;
		return c.indexOf("EXITGATE") < 0 && c.indexOf("EXIT_GATE") < 0 && c.indexOf("GATE") < 0 && c.indexOf("WALL") < 0;
	}

	static function trapLabelForUpper(c:String):String {
		for (i in 0...TRAP_KEYS.length) if (c.indexOf(TRAP_KEYS[i]) >= 0) return TRAP_LABELS[i];
		return "Floor Trap";
	}

	public static function isIgnoredSinkObj(type:String, constant:String):Bool {
		var c = constant == null ? "" : constant;
		return type == "LETriggerableCamera" || c == "FLOOR_MESSAGE_TRIGGERABLE" || c == "PLAY_SOUND_TRIGGERABLE" || c == "TIMELINE_TRIGGERABLE"
			|| c.indexOf("SOUNDOBJ") >= 0 || c.indexOf("TRAP_TRIGGER") >= 0;
	}

	static function stripBossPrefix(name:String):String {
		if (name == null) return "";
		if (StringTools.startsWith(name, "Mini-Boss: ") || StringTools.startsWith(name, "Mini Boss: ")) return name.substr(11);
		if (StringTools.startsWith(name, "Mini-Boss ") || StringTools.startsWith(name, "Mini Boss ")) return name.substr(10);
		return name;
	}

	public static function cleanPropName(rawName:String, fallbackConst:String):String {
		var s = rawName != null && rawName != "" ? rawName : humanizeConstant(fallbackConst);
		if (StringTools.startsWith(s, "Smashable ")) s = s.substr(10);
		else if (StringTools.startsWith(s, "Trap ")) s = s.substr(5);
		var words:Array<String> = s.split(" ");
		var out:Array<String> = [];
		for (i in 0...words.length) {
			var w = words[i];
			if (w == "" || w == "A" || w == "B" || w == "C" || w == "D") continue;
			var cap = w.charAt(0).toUpperCase() + w.substr(1);
			if (cap == "Ironcage") cap = "Iron Cage";
			else if (cap == "Kingstatue") cap = "King Statue";
			out.push(cap);
		}
		return out.length > 0 ? out.join(" ") : "Trap Object";
	}

	public static function humanizeConstant(c:String):String {
		var parts:Array<String> = c.split("_");
		var out:Array<String> = [];
		for (i in 0...parts.length) {
			var p = parts[i];
			if (p != "" && p.length > 1) out.push(p.charAt(0).toUpperCase() + p.substr(1).toLowerCase());
		}
		return out.join(" ");
	}

	static function safeFloat(value:Dynamic):Float {
		if (value == null) return 0.0;
		var f:Float = value;
		return Math.isNaN(f) ? 0.0 : f;
	}
}

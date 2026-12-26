package mods.proximity_circle;

import mods.proximity_circle.Ring;

/** Pure-Haxe SoA floor runtime with 1D CSR generators/targets, Triangle-Inequality safe bubbles, and dirty bitmask. */
class FloorRuntime {
	public static final STATUS_ARMED:Int = 0;
	public static final STATUS_SPAWNED_ALIVE:Int = 1;
	public static final STATUS_TRIGGERED:Int = 2;

	public static final DIRTY_FLOOR:Int = 1;
	public static final DIRTY_RINGS:Int = 2;
	public static final DIRTY_HUD:Int = 4;
	public static final DIRTY_PROPS:Int = 8;
	public static final DIRTY_ALL:Int = 15;

	public static final ZF_ONCE:Int = 1;
	public static final ZF_ALL_HERO:Int = 2;
	public static final ZF_HAS_GEN:Int = 4;
	public static final ZF_OPENS_GATE:Int = 8;
	public static final ZF_SPAWN_TEXT:Int = 16;

	public static final HERO_TRIGGER_DELAY_MS:Int = 1500;
	static final HUGE_DIST:Float = 1.0e9;

	public var dirty:Int = 0;
	public var zoneCount:Int = 0;

	public var x:Array<Float> = []; public var y:Array<Float> = []; public var r:Array<Float> = []; public var rSq:Array<Float> = [];
	public var effect:Array<Int> = []; public var flags:Array<Int> = []; public var status:Array<Int> = []; public var insideNow:Array<Int> = [];
	public var hadHero:Array<Int> = []; public var enterMs:Array<Int> = []; public var hadSpawn:Array<Int> = []; public var hadTarget:Array<Int> = [];
	public var liveSpawns:Array<Int> = []; public var disarms:Array<Int> = [];
	public var hazards:Array<Hazard> = []; public var keys:Array<String> = [];
	public var hasNonPlate:Array<Int> = []; public var allNonPlateTriggered:Array<Int> = []; public var anyNonPlateTransitioned:Array<Int> = [];
	public var propHazards:Array<Hazard> = [];

	public var genHead:Array<Int> = [0]; public var genX:Array<Float> = []; public var genY:Array<Float> = []; public var genConst:Array<String> = [];
	public var tgtHead:Array<Int> = [0]; public var tgtX:Array<Float> = []; public var tgtY:Array<Float> = [];
	public var tgtConst:Array<String> = []; public var tgtWant:Array<Int> = []; public var tgtPlate:Array<Int> = [];

	public var anchorX:Float = 0.0; public var anchorY:Float = 0.0;
	public var safeRadius:Float = 0.0; public var safeRadiusSq:Float = 0.0;
	public var bubbleValid:Bool = false; public var bubbleSkips:Int = 0;

	public var hudAnchorX:Float = 0.0; public var hudAnchorY:Float = 0.0;
	public var hudSafeRadius:Float = 0.0; public var hudSafeRadiusSq:Float = 0.0;
	public var hudBubbleValid:Bool = false; public var hudBubbleSkips:Int = 0;

	public function new() {}

	public function markDirty(bits:Int):Void dirty = dirty | bits;
	public function hasDirty(bits:Int):Bool return (dirty & bits) != 0;
	public function clearDirty(bits:Int):Void dirty = dirty & ~bits;

	public function invalidateBubble():Void { bubbleValid = false; safeRadius = 0.0; safeRadiusSq = 0.0; }
	public function invalidateHudBubble():Void { hudBubbleValid = false; hudSafeRadius = 0.0; hudSafeRadiusSq = 0.0; }
	public function invalidateAllBubbles():Void { invalidateBubble(); invalidateHudBubble(); }

	function resetBuffers():Void {
		zoneCount = 0;
		x.resize(0); y.resize(0); r.resize(0); rSq.resize(0);
		effect.resize(0); flags.resize(0); status.resize(0); insideNow.resize(0);
		hadHero.resize(0); enterMs.resize(0); hadSpawn.resize(0); hadTarget.resize(0);
		liveSpawns.resize(0); disarms.resize(0); hazards.resize(0); keys.resize(0);
		hasNonPlate.resize(0); allNonPlateTriggered.resize(0); anyNonPlateTransitioned.resize(0);
		propHazards.resize(0);
		genHead.resize(0); genX.resize(0); genY.resize(0); genConst.resize(0);
		tgtHead.resize(0); tgtX.resize(0); tgtY.resize(0); tgtConst.resize(0); tgtWant.resize(0); tgtPlate.resize(0);
	}

	public function clear():Void {
		resetBuffers();
		genHead.push(0);
		tgtHead.push(0);
		invalidateAllBubbles();
		dirty = dirty | DIRTY_FLOOR | DIRTY_RINGS | DIRTY_HUD | DIRTY_PROPS;
	}

	public function loadHazards(inHazards:Array<Hazard>, preserveExisting:Bool, oldToNewOut:Null<Array<Int>> = null):Void {
		var oldCount = zoneCount;
		var keepOld = preserveExisting && oldCount > 0;
		var oldKeys:Array<String> = keepOld ? keys.copy() : [];
		var oldStatus:Array<Int> = keepOld ? status.copy() : [];
		var oldInside:Array<Int> = keepOld ? insideNow.copy() : [];
		var oldHadHero:Array<Int> = keepOld ? hadHero.copy() : [];
		var oldEnterMs:Array<Int> = keepOld ? enterMs.copy() : [];
		var oldHadSpawn:Array<Int> = keepOld ? hadSpawn.copy() : [];
		var oldHadTarget:Array<Int> = keepOld ? hadTarget.copy() : [];
		var oldLiveSpawns:Array<Int> = keepOld ? liveSpawns.copy() : [];
		var oldUsed:Array<Int> = [];
		if (keepOld) for (i in 0...oldCount) oldUsed.push(0);

		var hasRemap = oldToNewOut != null;
		var remap:Array<Int> = hasRemap ? oldToNewOut : oldUsed;
		if (hasRemap) {
			remap.resize(0);
			for (i in 0...oldCount) remap.push(-1);
		}

		resetBuffers();

		for (hi in 0...inHazards.length) {
			var h:Hazard = inHazards[hi];
			var cause = h.cause;
			if (cause.isProp()) { propHazards.push(h); continue; }

			var out = h.outcome;
			var rad = cause.radius;
			var zf = (cause.isOnce ? ZF_ONCE : 0)
				| (cause.isAllHero ? ZF_ALL_HERO : 0)
				| (out.generators.length > 0 ? ZF_HAS_GEN : 0)
				| ((out.flags & Outcome.FLAG_OPENS_GATE) != 0 ? ZF_OPENS_GATE : 0)
				| ((out.flags & Outcome.FLAG_SPAWN_TEXT) != 0 ? ZF_SPAWN_TEXT : 0);

			var key = hazardZoneKey(h.x, h.y, rad, out.summary);
			var newIdx = zoneCount;
			zoneCount = zoneCount + 1;

			x.push(h.x); y.push(h.y); r.push(rad); rSq.push(rad * rad);
			effect.push(out.effect); flags.push(zf); disarms.push(h.disarmCount);
			hazards.push(h); keys.push(key);
			hasNonPlate.push(0); allNonPlateTriggered.push(0); anyNonPlateTransitioned.push(0);

			var matched = -1;
			if (keepOld) {
				for (oi in 0...oldCount) {
					if (oldUsed[oi] == 0 && oldKeys[oi] == key) { oldUsed[oi] = 1; matched = oi; break; }
				}
			}

			if (matched >= 0) {
				status.push(oldStatus[matched]); insideNow.push(oldInside[matched]);
				hadHero.push(oldHadHero[matched]); enterMs.push(oldEnterMs[matched]);
				hadSpawn.push(oldHadSpawn[matched]); hadTarget.push(oldHadTarget[matched]);
				liveSpawns.push(oldLiveSpawns[matched]);
				if (hasRemap) remap[matched] = newIdx;
			} else {
				status.push(STATUS_ARMED); insideNow.push(0); hadHero.push(0);
				enterMs.push(0); hadSpawn.push(0); hadTarget.push(0); liveSpawns.push(0);
			}

			genHead.push(genX.length);
			for (gi in 0...out.generators.length) {
				var g:SpawnRef = out.generators[gi];
				genX.push(g.x); genY.push(g.y); genConst.push(g.spawnConstant);
			}

			tgtHead.push(tgtX.length);
			for (ti in 0...out.targets.length) {
				var t:TargetRef = out.targets[ti];
				tgtX.push(t.x); tgtY.push(t.y); tgtConst.push(t.constant);
				tgtWant.push(t.expectedActive); tgtPlate.push(t.isPlate ? 1 : 0);
			}
		}

		genHead.push(genX.length);
		tgtHead.push(tgtX.length);
		invalidateAllBubbles();
		dirty = dirty | DIRTY_FLOOR | DIRTY_RINGS | DIRTY_HUD | DIRTY_PROPS;
	}

	public function stepZones(nowMs:Int, hasOwner:Bool, ox:Float, oy:Float, remoteX:Array<Float>, remoteY:Array<Float>, remoteCount:Int,
			hasActiveTargets:Bool):Bool {
		var n = zoneCount;
		if (n == 0) return false;

		var solo = hasOwner && remoteCount == 0;
		var skipped = false;
		if (solo && bubbleValid) {
			var mdx = ox - anchorX; var mdy = oy - anchorY;
			if (mdx * mdx + mdy * mdy < safeRadiusSq) { skipped = true; bubbleSkips = bubbleSkips + 1; }
		}

		var stateChanged = false;
		if (!skipped) {
			var minBound = HUGE_DIST;
			var liveCount = (hasOwner ? 1 : 0) + remoteCount;

			for (i in 0...n) {
				var zx = x[i]; var zy = y[i]; var zr = r[i]; var zr2 = rSq[i];
				var isIn = 0;

				if (solo) {
					var dx = ox - zx; var dy = oy - zy;
					var d2 = dx * dx + dy * dy;
					if (d2 <= zr2) isIn = 1;
					var bound = Math.abs(Math.sqrt(d2) - zr);
					if (bound < minBound) minBound = bound;
				} else {
					var hits = 0;
					if (hasOwner) {
						var dx = ox - zx; var dy = oy - zy;
						if (dx * dx + dy * dy <= zr2) hits++;
					}
					for (ri in 0...remoteCount) {
						var dx = remoteX[ri] - zx; var dy = remoteY[ri] - zy;
						if (dx * dx + dy * dy <= zr2) hits++;
					}
					var allHero = (flags[i] & ZF_ALL_HERO) != 0;
					if (allHero ? (liveCount > 0 && hits == liveCount) : (hits > 0)) isIn = 1;
				}

				if (isIn != insideNow[i]) { insideNow[i] = isIn; stateChanged = true; }
				if (isIn == 1 && hadHero[i] == 0) { hadHero[i] = 1; enterMs[i] = nowMs; stateChanged = true; }
			}

			if (solo) {
				anchorX = ox; anchorY = oy;
				safeRadius = minBound < HUGE_DIST ? minBound : 0.0;
				safeRadiusSq = safeRadius * safeRadius;
				bubbleValid = true;
			} else {
				invalidateBubble();
			}
		}

		if (!skipped || hasActiveTargets || hasPendingDelaysOrSpawns()) {
			for (i in 0...n) {
				var zf = flags[i];
				var isOnce = (zf & ZF_ONCE) != 0;
				var hasGen = (zf & ZF_HAS_GEN) != 0;
				var nextSt = STATUS_ARMED;

				if (liveSpawns[i] > 0) {
					nextSt = STATUS_SPAWNED_ALIVE;
				} else if (!isOnce && !hasGen) {
					nextSt = (hasNonPlate[i] != 0 && (anyNonPlateTransitioned[i] != 0 || allNonPlateTriggered[i] != 0)) ? STATUS_SPAWNED_ALIVE : STATUS_ARMED;
				} else if (hadSpawn[i] != 0 || hadTarget[i] != 0 || (hasNonPlate[i] != 0 && allNonPlateTriggered[i] != 0 && hadHero[i] != 0)
					|| (isOnce && hadHero[i] != 0 && (!hasGen || nowMs - enterMs[i] >= HERO_TRIGGER_DELAY_MS))) {
					nextSt = STATUS_TRIGGERED;
				}

				if (nextSt != status[i]) { status[i] = nextSt; stateChanged = true; }
			}
		}

		if (stateChanged) {
			dirty = dirty | DIRTY_RINGS | DIRTY_HUD;
			invalidateHudBubble();
		}
		return !skipped;
	}

	function hasPendingDelaysOrSpawns():Bool {
		for (i in 0...zoneCount)
			if (liveSpawns[i] > 0 || (status[i] == STATUS_ARMED && hadHero[i] != 0 && (flags[i] & ZF_ONCE) != 0)) return true;
		return false;
	}

	public function canSkipHudScan(hx:Float, hy:Float):Bool {
		if (!hudBubbleValid || (dirty & (DIRTY_FLOOR | DIRTY_HUD | DIRTY_PROPS)) != 0) return false;
		var dx = hx - hudAnchorX; var dy = hy - hudAnchorY;
		if (dx * dx + dy * dy < hudSafeRadiusSq) { hudBubbleSkips = hudBubbleSkips + 1; return true; }
		return false;
	}

	public function commitHudBubble(hx:Float, hy:Float, minDist:Float):Void {
		hudAnchorX = hx; hudAnchorY = hy;
		hudSafeRadius = minDist > 0.0 && minDist < HUGE_DIST ? minDist : 0.0;
		hudSafeRadiusSq = hudSafeRadius * hudSafeRadius;
		hudBubbleValid = hudSafeRadius > 0.0;
	}

	public static function hazardZoneKey(x:Float, y:Float, radius:Float, summary:String):String {
		return Math.round(x) + ":" + Math.round(y) + ":" + Math.round(radius) + ":" + summary;
	}
}

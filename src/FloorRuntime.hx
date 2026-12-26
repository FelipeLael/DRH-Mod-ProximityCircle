package mods.proximity_circle;

import mods.proximity_circle.Ring;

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

/** Shared color palette and O(1) ring geometry lookup table indexed by `EffectKind` (0..4). */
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

/** 3-number arithmetic descriptor for uniform dashed rings (`count`, angular `step`, dash `sweep`). */
class DashPattern {
	public static final MIN_DASHES:Int = 8; static final TWO_PI:Float = 6.283185307179586;
	public var count:Int; public var step:Float; public var sweep:Float;
	public function new(count:Int, step:Float, sweep:Float) { this.count = count; this.step = step; this.sweep = sweep; }
	public static function fill(radius:Float, pitch:Float, fraction:Float, out:DashPattern):Void {
		var raw = Math.round(TWO_PI * radius / pitch); var count = raw < MIN_DASHES ? MIN_DASHES : raw;
		var step = TWO_PI / count; out.count = count; out.step = step; out.sweep = step * fraction;
	}
}

/** Unified pure-Haxe SoA hazard table (`0..ringCount-1` rings, `ringCount..hazardCount-1` props) with per-hero safe bubbles & O(1) placement indices. */
class FloorRuntime {
	public static final STATUS_ARMED:Int = 0; public static final STATUS_ACTIVE:Int = 1; public static final STATUS_CLEARED:Int = 2;
	public static final DIRTY_FLOOR:Int = 1; public static final DIRTY_RINGS:Int = 2; public static final DIRTY_HUD:Int = 4;
	public static final DIRTY_PROPS:Int = 8; public static final DIRTY_ALL:Int = 15;
	public static final HF_ONCE:Int = 1; public static final HF_ALL_HERO:Int = 2; public static final HF_HAS_GEN:Int = 4;
	public static final HF_OPENS_GATE:Int = 8; public static final HF_SPAWN_TEXT:Int = 16;
	public static final HF_PROP:Int = 32; public static final HF_PROP_HIT:Int = 64;
	public static final HB_INSIDE:Int = 1; public static final HB_HAD_HERO:Int = 2; public static final HB_HAD_SPAWN:Int = 4;
	public static final HB_HAD_TARGET:Int = 8; public static final HB_ANY_TRANS:Int = 16;
	public static final HB_PROP_LIVE:Int = 32; public static final HB_PROP_BROKEN:Int = 64;
	static final HB_RING_PERSIST:Int = 1 | 2 | 4 | 8 | 16;
	public static final MAX_HEROES:Int = 4;
	public static final HERO_TRIGGER_DELAY_MS:Int = 1500; public static final BROKEN_MEMORY_MS:Int = 6500;
	static final HUGE_DIST:Float = 1.0e9;

	public var dirty:Int = 0; public var ringCount:Int = 0; public var hazardCount:Int = 0;
	public var hx:Array<Float> = []; public var hy:Array<Float> = [];
	public var hradius:Array<Float> = []; public var hradiusSq:Array<Float> = [];
	public var heffect:Array<Int> = []; public var hflags:Array<Int> = [];
	public var hstatus:Array<Int> = []; public var hbits:Array<Int> = []; public var hheroMask:Array<Int> = [];
	public var henterMs:Array<Int> = []; public var hliveSpawns:Array<Int> = [];
	public var htargetTotal:Array<Int> = []; public var htargetMatched:Array<Int> = [];
	public var hsummary:Array<String> = []; public var hlabel:Array<String> = []; public var hkey:Array<String> = [];

	public var genHead:Array<Int> = [0]; public var genX:Array<Float> = []; public var genY:Array<Float> = []; public var genConstant:Array<String> = [];
	public var targetZone:Array<Int> = []; public var targetX:Array<Float> = []; public var targetY:Array<Float> = [];
	public var targetExpectedActive:Array<Int> = []; public var targetNextByPos:Array<Int> = [];
	public var propNextByPos:Array<Int> = [];
	var targetHeadByPos:Map<String, Int> = new Map(); var propHeadByPos:Map<String, Int> = new Map();

	public var heroAnchorX:Array<Float> = [0.0, 0.0, 0.0, 0.0]; public var heroAnchorY:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	public var heroSafeR:Array<Float> = [0.0, 0.0, 0.0, 0.0]; public var heroSafeRSq:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	public var heroBubbleValid:Array<Int> = [0, 0, 0, 0];
	public var lastHeroCount:Int = -1; public var lastHeroSig:Int = 0; public var bubbleSkips:Int = 0;

	public var hudAnchorX:Float = 0.0; public var hudAnchorY:Float = 0.0; public var hudSafeRadius:Float = 0.0; public var hudSafeRadiusSq:Float = 0.0;
	public var hudBubbleValid:Bool = false; public var hudBubbleSkips:Int = 0;
	public var nextDelayMs:Int = 0; public var nextExpireMs:Int = 0;

	public function new() {}
	public function markDirty(bits:Int):Void dirty = dirty | bits;
	public function hasDirty(bits:Int):Bool return (dirty & bits) != 0;
	public function clearDirty(bits:Int):Void dirty = dirty & ~bits;
	public function isRingInside(idx:Int):Bool return (hbits[idx] & HB_INSIDE) != 0;
	public function hasBrokenMemory():Bool return nextExpireMs > 0;
	public function touch(bits:Int):Void { dirty = dirty | bits; invalidateHudBubble(); }
	public function invalidateHudBubble():Void { hudBubbleValid = false; hudSafeRadius = 0.0; hudSafeRadiusSq = 0.0; }
	public function invalidateAllBubbles():Void { invalidateBubble(); invalidateHudBubble(); }
	public function invalidateBubble():Void { for (h in 0...MAX_HEROES) { heroBubbleValid[h] = 0; heroSafeR[h] = 0.0; heroSafeRSq[h] = 0.0; } lastHeroCount = -1; }
	public function findTargetHead(constant:String, x:Float, y:Float):Int { var h = targetHeadByPos.get(posKey(constant, x, y)); return h == null ? -1 : h; }
	public function findPropHead(constant:String, x:Float, y:Float):Int { var h = propHeadByPos.get(posKey(constant, x, y)); return h == null ? -1 : h; }

	/** Shared O(1) intrusive linked-list prepend used by `Ring`, `FloorRuntime`, and `Main`. */
	public static function linkPush(heads:Map<String, Int>, next:Array<Int>, key:String, slot:Int):Void {
		var prev = heads.get(key); var p = prev == null ? -1 : prev;
		if (slot < next.length) next[slot] = p else next.push(p);
		heads.set(key, slot);
	}

	function resetBuffers():Void {
		ringCount = 0; hazardCount = 0; nextDelayMs = 0; nextExpireMs = 0;
		hx.resize(0); hy.resize(0); hradius.resize(0); hradiusSq.resize(0); heffect.resize(0); hflags.resize(0);
		hstatus.resize(0); hbits.resize(0); hheroMask.resize(0); henterMs.resize(0); hliveSpawns.resize(0);
		htargetTotal.resize(0); htargetMatched.resize(0); hsummary.resize(0); hlabel.resize(0); hkey.resize(0);
		genHead.resize(0); genX.resize(0); genY.resize(0); genConstant.resize(0);
		targetZone.resize(0); targetX.resize(0); targetY.resize(0); targetExpectedActive.resize(0);
		targetNextByPos.resize(0); propNextByPos.resize(0);
		targetHeadByPos = new Map(); propHeadByPos = new Map();
	}

	public function clear():Void { resetBuffers(); genHead.push(0); invalidateAllBubbles(); dirty = dirty | DIRTY_ALL; }

	/** Lazily compiles placed tiles, lowers rings + props into one SoA table, and builds O(1) placement & remap indices. */
	public function loadAnalysis(tiles:Array<TileInfo>, analysis:LibraryAnalysis, lookup:NpcLookup, preserveExisting:Bool,
			oldToNewOut:Null<Array<Int>> = null):Void {
		var oldRings = ringCount; var oldTotal = hazardCount; var keepOld = preserveExisting && oldTotal > 0;
		var oldStatus:Array<Int> = keepOld ? hstatus.copy() : []; var oldBits:Array<Int> = keepOld ? hbits.copy() : [];
		var oldEnterMs:Array<Int> = keepOld ? henterMs.copy() : []; var oldLive:Array<Int> = keepOld ? hliveSpawns.copy() : [];
		var oldHead:Map<String, Int> = new Map(); var oldNext:Array<Int> = [];
		if (keepOld) {
			for (i in 0...oldTotal) oldNext.push(-1);
			var i = oldTotal - 1;
			while (i >= 0) {
				linkPush(oldHead, oldNext, i >= oldRings ? ("P|" + posKey(hkey[i], hx[i], hy[i])) : ("R|" + hkey[i]), i);
				i--;
			}
		}
		if (oldToNewOut != null) { oldToNewOut.resize(0); for (i in 0...oldTotal) oldToNewOut.push(-1); }

		resetBuffers();
		for (pass in 0...2) {
			var isPropPass = pass == 1;
			for (ti in 0...tiles.length) {
				var tile:TileInfo = tiles[ti];
				if (tile == null || tile.id == null) continue;
				var defs:Array<Outcome> = analysis.getTile(tile.id, lookup);
				var tileX:Float = tile.x; var tileY:Float = tile.y;

				for (di in 0...defs.length) {
					var out:Outcome = defs[di];
					var isProp = (out.flags & HF_PROP) != 0;
					if (isProp != isPropPass) continue;
					var wx = tileX + out.x; var wy = tileY + out.y;
					var key = isProp ? out.constant : ringKey(wx, wy, out.radius, out.summary);
					var label = isProp ? lookup.resolve(out.constant).name : ((out.flags & HF_ALL_HERO) != 0 ? "Floor Ring (All Hero)" : "Floor Ring");
					var newIdx = hazardCount; hazardCount = hazardCount + 1;
					if (!isProp) ringCount = hazardCount;

					hx.push(wx); hy.push(wy); hradius.push(out.radius); hradiusSq.push(out.radius * out.radius);
					heffect.push(out.effect); hflags.push(out.flags); hheroMask.push(0);
					htargetTotal.push(0); htargetMatched.push(0); hsummary.push(out.summary); hlabel.push(label); hkey.push(key);
					if (isProp) linkPush(propHeadByPos, propNextByPos, posKey(key, wx, wy), newIdx) else propNextByPos.push(-1);

					var matched = -1;
					if (keepOld) {
						var lk = isProp ? ("P|" + posKey(key, wx, wy)) : ("R|" + key);
						var head = oldHead.get(lk);
						if (head != null && head >= 0) { matched = head; oldHead.set(lk, oldNext[head]); }
					}
					if (matched >= 0) {
						hstatus.push(oldStatus[matched]); hbits.push(isProp ? oldBits[matched] : (oldBits[matched] & HB_RING_PERSIST));
						henterMs.push(oldEnterMs[matched]); hliveSpawns.push(isProp ? 0 : oldLive[matched]);
						if (oldToNewOut != null) { var remap:Array<Int> = oldToNewOut; remap[matched] = newIdx; }
					} else { hstatus.push(STATUS_ARMED); hbits.push(0); henterMs.push(0); hliveSpawns.push(0); }

					if (!isProp) {
						genHead.push(genX.length);
						for (i in 0...out.generators.length) {
							var g:SpawnRef = out.generators[i]; genX.push(tileX + g.x); genY.push(tileY + g.y); genConstant.push(g.spawnConstant);
						}
						for (i in 0...out.targets.length) {
							var t:TargetRef = out.targets[i]; var tx = tileX + t.x; var ty = tileY + t.y;
							var tSlot = targetX.length; targetZone.push(newIdx); targetX.push(tx); targetY.push(ty);
							targetExpectedActive.push(t.expectedActive);
							linkPush(targetHeadByPos, targetNextByPos, posKey(t.constant, tx, ty), tSlot);
						}
					}
				}
			}
			if (!isPropPass) genHead.push(genX.length);
		}
		refreshSchedule(); invalidateAllBubbles(); dirty = dirty | DIRTY_ALL;
	}

	public function recomputeRingStatus(idx:Int, nowMs:Int):Bool {
		var flags = hflags[idx]; var bits = hbits[idx];
		var isOnce = (flags & HF_ONCE) != 0; var hasGen = (flags & HF_HAS_GEN) != 0;
		var totalTgt = htargetTotal[idx]; var allMatched = totalTgt > 0 && htargetMatched[idx] == totalTgt;
		var next = STATUS_ARMED;
		if (hliveSpawns[idx] > 0) next = STATUS_ACTIVE;
		else if (!isOnce && !hasGen) next = (totalTgt > 0 && ((bits & HB_ANY_TRANS) != 0 || allMatched)) ? STATUS_ACTIVE : STATUS_ARMED;
		else if ((bits & (HB_HAD_SPAWN | HB_HAD_TARGET)) != 0
			|| (allMatched && ((bits & HB_HAD_HERO) != 0 || (isOnce && !hasGen && (flags & HF_OPENS_GATE) != 0)))
			|| (isOnce && (bits & HB_HAD_HERO) != 0 && (!hasGen || nowMs - henterMs[idx] >= HERO_TRIGGER_DELAY_MS))) next = STATUS_CLEARED;
		if (next == hstatus[idx]) return false;
		hstatus[idx] = next; touch(DIRTY_RINGS | DIRTY_HUD); return true;
	}

	public function markPropLive(idx:Int, x:Float, y:Float):Void {
		hx[idx] = x; hy[idx] = y; hbits[idx] = (hbits[idx] | HB_PROP_LIVE) & ~HB_PROP_BROKEN; touch(DIRTY_PROPS | DIRTY_HUD);
	}
	public function markPropHit(idx:Int):Void { if (hstatus[idx] != STATUS_ACTIVE) { hstatus[idx] = STATUS_ACTIVE; touch(DIRTY_PROPS | DIRTY_HUD); } }
	public function markPropGone(idx:Int):Void { hbits[idx] = hbits[idx] & ~HB_PROP_LIVE; touch(DIRTY_PROPS | DIRTY_HUD); }
	public function markPropBroken(idx:Int, x:Float, y:Float, nowMs:Int):Void {
		hx[idx] = x; hy[idx] = y; hbits[idx] = (hbits[idx] & ~HB_PROP_LIVE) | HB_PROP_BROKEN; hstatus[idx] = STATUS_ACTIVE;
		var exp = nowMs + BROKEN_MEMORY_MS; henterMs[idx] = exp;
		if (nextExpireMs == 0 || exp < nextExpireMs) nextExpireMs = exp;
		touch(DIRTY_PROPS | DIRTY_HUD);
	}

	public function refreshSchedule():Void {
		var minDelay = 0; var minExp = 0;
		for (i in 0...ringCount)
			if (hstatus[i] == STATUS_ARMED && (hbits[i] & HB_HAD_HERO) != 0 && (hflags[i] & (HF_ONCE | HF_HAS_GEN)) == (HF_ONCE | HF_HAS_GEN)) {
				var readyAt = henterMs[i] + HERO_TRIGGER_DELAY_MS; if (minDelay == 0 || readyAt < minDelay) minDelay = readyAt;
			}
		for (i in ringCount...hazardCount)
			if ((hbits[i] & HB_PROP_BROKEN) != 0 && (minExp == 0 || henterMs[i] < minExp)) minExp = henterMs[i];
		nextDelayMs = minDelay; nextExpireMs = minExp;
	}

	/** Per-hero O(K) <= 4 safe-bubble spatial update: skips ring scans in BOTH solo and 4-player co-op when no hero exits their bubble. */
	public function step(nowMs:Int, heroX:Array<Float>, heroY:Array<Float>, heroCount:Int, heroSig:Int = 0):Bool {
		if (nextExpireMs > 0 && nowMs >= nextExpireMs) {
			var minExp = 0;
			for (i in ringCount...hazardCount) if ((hbits[i] & HB_PROP_BROKEN) != 0) {
				if (nowMs >= henterMs[i]) { hbits[i] = hbits[i] & ~HB_PROP_BROKEN; touch(DIRTY_PROPS | DIRTY_HUD); }
				else if (minExp == 0 || henterMs[i] < minExp) minExp = henterMs[i];
			}
			nextExpireMs = minExp;
		}
		if (ringCount == 0) return false;
		var hCount = heroCount > MAX_HEROES ? MAX_HEROES : (heroCount < 0 ? 0 : heroCount);
		var rosterChanged = hCount != lastHeroCount || heroSig != lastHeroSig;
		if (rosterChanged) { invalidateBubble(); lastHeroCount = hCount; lastHeroSig = heroSig; for (i in 0...ringCount) hheroMask[i] = 0; }
		var dirtyMask = 0;
		for (h in 0...hCount) {
			if (heroBubbleValid[h] != 0) {
				var dx = heroX[h] - heroAnchorX[h]; var dy = heroY[h] - heroAnchorY[h];
				if (dx * dx + dy * dy < heroSafeRSq[h]) continue;
			}
			dirtyMask |= (1 << h);
		}
		var stateChanged = false;
		if (dirtyMask == 0 && !rosterChanged) {
			bubbleSkips = bubbleSkips + 1;
			if (nextDelayMs > 0 && nowMs >= nextDelayMs) {
				for (i in 0...ringCount) if (recomputeRingStatus(i, nowMs)) stateChanged = true;
				refreshSchedule();
			}
			if (stateChanged) touch(DIRTY_RINGS | DIRTY_HUD);
			return false;
		}

		for (h in 0...hCount) {
			var hBit = 1 << h;
			if ((dirtyMask & hBit) == 0) continue;
			var px = heroX[h]; var py = heroY[h]; var minDist = HUGE_DIST;
			for (i in 0...ringCount) {
				var dx = px - hx[i]; var dy = py - hy[i]; var dSq = dx * dx + dy * dy;
				hheroMask[i] = dSq <= hradiusSq[i] ? (hheroMask[i] | hBit) : (hheroMask[i] & ~hBit);
				var bDist = Math.abs(Math.sqrt(dSq) - hradius[i]); if (bDist < minDist) minDist = bDist;
			}
			var sr = minDist < HUGE_DIST ? minDist : 0.0;
			heroAnchorX[h] = px; heroAnchorY[h] = py; heroSafeR[h] = sr; heroSafeRSq[h] = sr * sr; heroBubbleValid[h] = 1;
		}
		var allLiveMask = hCount > 0 ? ((1 << hCount) - 1) : 0;
		for (i in 0...ringCount) {
			var mask = hheroMask[i];
			var isInside = (hflags[i] & HF_ALL_HERO) != 0 ? (allLiveMask != 0 && mask == allLiveMask) : (mask != 0);
			var bits = hbits[i];
			if (isInside != ((bits & HB_INSIDE) != 0)) { bits = isInside ? (bits | HB_INSIDE) : (bits & ~HB_INSIDE); stateChanged = true; }
			if (isInside && (bits & HB_HAD_HERO) == 0) {
				bits = bits | HB_HAD_HERO; henterMs[i] = nowMs; stateChanged = true;
				if ((hflags[i] & (HF_ONCE | HF_HAS_GEN)) == (HF_ONCE | HF_HAS_GEN)) {
					var readyAt = nowMs + HERO_TRIGGER_DELAY_MS; if (nextDelayMs == 0 || readyAt < nextDelayMs) nextDelayMs = readyAt;
				}
			}
			hbits[i] = bits;
			if (recomputeRingStatus(i, nowMs)) stateChanged = true;
		}
		if (stateChanged) touch(DIRTY_RINGS | DIRTY_HUD);
		return true;
	}

	public function canSkipHudScan(heroX:Float, heroY:Float):Bool {
		if (!hudBubbleValid || (dirty & (DIRTY_FLOOR | DIRTY_HUD | DIRTY_PROPS)) != 0) return false;
		var dx = heroX - hudAnchorX; var dy = heroY - hudAnchorY;
		if (dx * dx + dy * dy < hudSafeRadiusSq) { hudBubbleSkips = hudBubbleSkips + 1; return true; }
		return false;
	}

	public function commitHudBubble(heroX:Float, heroY:Float, minDist:Float):Void {
		hudAnchorX = heroX; hudAnchorY = heroY; hudSafeRadius = minDist > 0.0 && minDist < HUGE_DIST ? minDist : 0.0;
		hudSafeRadiusSq = hudSafeRadius * hudSafeRadius; hudBubbleValid = hudSafeRadius > 0.0;
	}

	public static function posKey(constant:String, x:Float, y:Float):String return constant + ":" + Math.round(x) + ":" + Math.round(y);
	public static function ringKey(x:Float, y:Float, radius:Float, summary:String):String return Math.round(x) + ":" + Math.round(y) + ":" + Math.round(radius) + ":" + summary;
}

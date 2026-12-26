package mods.proximity_circle.ui;

import actor.ActorRenderer;
import brain.camera.Camera;
import brain.starling.StarlingLayer;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.NPCGameObject;
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Ring;
import openfl.Lib;
import starling.display.MeshBatch;
import starling.display.Quad;
import starling.styles.MeshStyle;

class TrackedProp {
	public var idInt:Int; public var npc:NPCGameObject; public var hazard:Hazard;
	public var renderer:Null<ActorRenderer>; public var phaseMs:Int; public var initialHp:UInt;
	public var maxDim:Float = 220.0; public var badgeLift:Float = 86.0;
	public var wasHitTriggered:Bool = false; public var lastGlint:Float = -1.0;
	public var badgeBatch:Null<MeshBatch> = null;

	public function new(idInt:Int, npc:NPCGameObject, hazard:Hazard, renderer:Null<ActorRenderer>, phaseMs:Int, initialHp:UInt) {
		this.idInt = idInt; this.npc = npc; this.hazard = hazard;
		this.renderer = renderer; this.phaseMs = phaseMs; this.initialHp = initialHp;
	}
}

class BrokenProp {
	public var x:Float; public var y:Float; public var hazard:Hazard; public var expiresAtMs:Int;
	public function new(x:Float, y:Float, hazard:Hazard, expiresAtMs:Int) { this.x = x; this.y = y; this.hazard = hazard; this.expiresAtMs = expiresAtMs; }
}

/** Destructible trap prop signifiers: overhead prohibition badges (layer 36), crimson/boss rim glow, and glint tint. */
class PropHighlight {
	public static final GLOW_COLOR:UInt = 0xC9544D;
	public static final SHIMMER_COLOR:UInt = 0xE8DFD1;

	static final RIM_ENEMY_COLOR:UInt = 0xB84A44; static final RIM_BOSS_COLOR:UInt = 0xA34E68;
	static final TINT_ENEMY_COLOR:UInt = 0xD95B52; static final TINT_BOSS_COLOR:UInt = 0xC95A7E;
	static final BOSS_CROWN_COLOR:UInt = 0xD4A94A; static final BADGE_BG_COLOR:UInt = 0x161210;
	static final BADGE_RIM_COLOR:UInt = 0x2E2723; static final SPENT_GLOW_COLOR:UInt = 0x7A736A;
	static final MAX_TINT_AMOUNT:Float = 0.24; static final LARGE_PROP_PX:Float = 360.0;
	static final BREAK_PERIOD_MS:Int = 2200; static final HIT_PERIOD_MS:Int = 1650;
	static final REST_GLINT:Float = 0.03; static final GLINT_EPS:Float = 0.02;
	static final RATTLE_DIST_SQ:Float = 48400.0; static final RATTLE_PERIOD_MS:Int = 1200; static final RATTLE_BURST_MS:Int = 180;
	static final POS_TOLERANCE:Float = 0.5; static final CAMERA_CULL_MARGIN:Float = 350.0;
	static final BROKEN_MEMORY_MS:Int = 6500; static final TWO_PI:Float = 6.283185307179586;

	public var entries:Array<TrackedProp> = [];
	public var recentBroken:Array<BrokenProp> = [];

	var floorProps:Array<Hazard> = [];
	var trackedIds:Map<Int, Bool> = new Map();
	var overlayLayer:Null<StarlingLayer> = null;
	var isVisible:Bool = true;

	public function new() {}

	public function hasActive():Bool return entries.length > 0 || recentBroken.length > 0;

	public function setFloorTraps(traps:Array<Hazard>, visible:Bool, overlay:Null<StarlingLayer> = null):Void {
		clear(); isVisible = visible; overlayLayer = overlay; floorProps = traps;
	}

	public function mergeFloorTraps(traps:Array<Hazard>, visible:Bool, overlay:Null<StarlingLayer> = null):Void {
		overlayLayer = overlay; floorProps = traps;
		if (overlay != null) {
			for (i in 0...entries.length) {
				var e:TrackedProp = entries[i];
				if (isAliveProp(e.npc) && (e.badgeBatch == null || e.badgeBatch.parent == null)) {
					buildWorldSignifiers(e);
					if (e.wasHitTriggered && e.badgeBatch != null) e.badgeBatch.alpha = 0.28;
				}
			}
		}
		if (visible != isVisible) setVisible(visible);
	}

	public function tryTrack(npc:Null<NPCGameObject>, runtime:Null<FloorRuntime> = null):Bool {
		if (!isAliveProp(npc)) return false;
		var idInt:Int = (npc.id : Int);
		if (trackedIds.exists(idInt)) return true;
		var constant = npc.actorData == null ? null : npc.actorData.constant;
		if (constant == null) return false;

		var px = npc.positionX; var py = npc.positionY;
		var matched:Null<Hazard> = null;
		for (i in 0...floorProps.length) {
			var h:Hazard = floorProps[i];
			if (h.cause.constant == constant && Math.abs(px - h.x) < POS_TOLERANCE && Math.abs(py - h.y) < POS_TOLERANCE) { matched = h; break; }
		}
		if (matched == null) return false;

		var rawPhase = (idInt * 347) % BREAK_PERIOD_MS;
		if (rawPhase < 0) rawPhase += BREAK_PERIOD_MS;
		var entry = new TrackedProp(idInt, npc, matched, propRenderer(npc), rawPhase, npc.hitPoints);
		measureProp(entry);
		buildWorldSignifiers(entry);
		entries.push(entry);
		trackedIds.set(idInt, true);
		if (isVisible) applyEntry(entry, Lib.getTimer());
		else if (entry.badgeBatch != null && entry.badgeBatch.parent != null) entry.badgeBatch.visible = false;
		markHudDirty(runtime);
		return true;
	}

	public function untrack(id:UInt, nowMs:Int, runtime:Null<FloorRuntime> = null):Void {
		var idInt:Int = (id : Int);
		if (!trackedIds.exists(idInt)) return;
		trackedIds.remove(idInt);
		var i = entries.length - 1;
		while (i >= 0) {
			var entry:TrackedProp = entries[i];
			if (entry.idInt == idInt) { recordBroken(entry, nowMs); cleanupEntry(entry); entries.splice(i, 1); }
			i--;
		}
		markHudDirty(runtime);
	}

	public function setVisible(on:Bool):Void {
		isVisible = on;
		var now = Lib.getTimer();
		for (i in 0...entries.length) {
			var entry:TrackedProp = entries[i];
			var batch = entry.badgeBatch;
			if (on && isAliveProp(entry.npc)) {
				syncRenderer(entry);
				entry.lastGlint = -1.0;
				if (batch != null && batch.parent != null) batch.visible = true;
				applyEntry(entry, now);
			} else {
				clearRenderer(entry.renderer);
				if (batch != null && batch.parent != null) batch.visible = false;
			}
		}
	}

	public function update(nowMs:Int, camera:Null<Camera>, game:Null<DistributedDungeonFloor>, runtime:FloorRuntime):Void {
		var hudChanged = false;
		var bi = recentBroken.length - 1;
		while (bi >= 0) {
			if (nowMs >= recentBroken[bi].expiresAtMs) { recentBroken.splice(bi, 1); hudChanged = true; }
			bi--;
		}

		var avatar = (game == null || game.isDestroyed) ? null : game.activeOwnerAvatar;
		var hasHero = avatar != null && !avatar.isDestroyed && !avatar.isDead() && avatar.hasPosition;
		var hx = hasHero ? avatar.positionX : 0.0; var hy = hasHero ? avatar.positionY : 0.0;

		var i = entries.length - 1;
		while (i >= 0) {
			var entry:TrackedProp = entries[i];
			if (!isAliveProp(entry.npc)) {
				recordBroken(entry, nowMs); cleanupEntry(entry); trackedIds.remove(entry.idInt); entries.splice(i, 1);
				hudChanged = true; i--; continue;
			}
			var rChanged = syncRenderer(entry);
			var r = entry.renderer;
			if (rChanged && isVisible && r != null) applyGlow(entry, r);

			if (entry.hazard.cause.isHitProp() && isDamaged(entry) && !entry.wasHitTriggered) {
				entry.wasHitTriggered = true; entry.lastGlint = -1.0; hudChanged = true;
				if (isVisible) {
					if (r != null) { applyGlow(entry, r); r.clearStatusTint(); }
					var hitBatch = entry.badgeBatch;
					if (hitBatch != null && hitBatch.parent != null) { hitBatch.alpha = 0.28; hitBatch.x = entry.npc.positionX; }
				}
			} else if (isVisible && !entry.wasHitTriggered) {
				var px = entry.npc.hasPosition ? entry.npc.positionX : entry.hazard.x;
				var py = entry.npc.hasPosition ? entry.npc.positionY : entry.hazard.y;
				var offScreen = (r != null && r.isCulled) || (camera != null && !camera.isInCullView(px, py, CAMERA_CULL_MARGIN));
				if (!offScreen) {
					if (r != null) {
						var g = glintAmount(nowMs, entry);
						if (entry.lastGlint < 0.0 || Math.abs(g - entry.lastGlint) >= GLINT_EPS) {
							entry.lastGlint = g;
							r.applyStatusTint(EffectKind.isBoss(entry.hazard.outcome.effect) ? TINT_BOSS_COLOR : TINT_ENEMY_COLOR, MAX_TINT_AMOUNT * g);
						}
					}
					var batch = entry.badgeBatch;
					if (batch != null && batch.parent != null) {
						var near = hasHero && (hx - px) * (hx - px) + (hy - py) * (hy - py) <= RATTLE_DIST_SQ;
						batch.alpha = near ? 0.96 : 0.65; batch.y = py - entry.badgeLift;
						if (near) {
							var cyc = (nowMs + entry.phaseMs) % RATTLE_PERIOD_MS;
							if (cyc < 0) cyc += RATTLE_PERIOD_MS;
							if (cyc < RATTLE_BURST_MS) {
								var p = cyc / RATTLE_BURST_MS;
								batch.x = px + Math.sin(p * Math.PI * 4.0) * 1.8 * (1.0 - p);
							} else batch.x = px;
						} else batch.x = px;
					}
				}
			}
			i--;
		}
		if (hudChanged) markHudDirty(runtime);
	}

	function syncRenderer(entry:TrackedProp):Bool {
		var r = propRenderer(entry.npc);
		if (r == entry.renderer) return false;
		clearRenderer(entry.renderer); entry.renderer = r; measureProp(entry); entry.lastGlint = -1.0;
		return true;
	}

	static function markHudDirty(runtime:Null<FloorRuntime>):Void {
		if (runtime != null) { runtime.markDirty(FloorRuntime.DIRTY_PROPS | FloorRuntime.DIRTY_HUD); runtime.invalidateHudBubble(); }
	}

	public function clear():Void {
		for (i in 0...entries.length) cleanupEntry(entries[i]);
		entries.resize(0); trackedIds = new Map(); floorProps = []; recentBroken.resize(0); overlayLayer = null;
	}

	public static function isAliveProp(npc:Null<NPCGameObject>):Bool {
		return npc != null && !npc.isDestroyed && !npc.isDead() && npc.hitPoints > 0 && npc.actorData != null && npc.actorData.gMActor != null && npc.isProp;
	}

	public static function isDamaged(entry:TrackedProp):Bool {
		var npc = entry.npc;
		if (npc.hitPoints < entry.initialHp) return true;
		var maxInt = Std.int(npc.maxHitPoints);
		return maxInt > 1 && npc.hitPoints < (maxInt : UInt);
	}

	static function propRenderer(npc:Null<NPCGameObject>):Null<ActorRenderer> return (npc == null || npc.actorView == null) ? null : npc.actorView.bodyAnimRenderer;

	static function measureProp(entry:TrackedProp):Void {
		var npc = entry.npc;
		var maxDim = 220.0; var badgeLift = 86.0;
		var ad:Dynamic = npc.actorData;
		if (ad != null && ad.gMActor != null) {
			var ny:Float = ad.gMActor.NametagY;
			if (!Math.isNaN(ny) && ny > 20.0) badgeLift = ny + 18.0;
		}
		var rect = npc.actorView == null ? null : npc.actorView.mouseHitRect;
		if (rect != null && rect.width > 0 && rect.height > 0) {
			maxDim = Math.max(rect.width, rect.height);
			var rectTop = -rect.y;
			if (rectTop > 30.0 && rectTop + 14.0 > badgeLift) badgeLift = Math.min(220.0, rectTop + 14.0);
		}
		entry.maxDim = maxDim; entry.badgeLift = badgeLift;
		if (entry.badgeBatch != null && entry.badgeBatch.parent != null && npc.hasPosition) entry.badgeBatch.y = npc.positionY - badgeLift;
	}

	function recordBroken(entry:TrackedProp, nowMs:Int):Void {
		var npc = entry.npc;
		if (npc == null || (!npc.isDead() && npc.hitPoints > 0)) return;
		recentBroken.push(new BrokenProp(npc.hasPosition ? npc.positionX : entry.hazard.x, npc.hasPosition ? npc.positionY : entry.hazard.y,
			entry.hazard, nowMs + BROKEN_MEMORY_MS));
	}

	function cleanupEntry(entry:TrackedProp):Void {
		clearRenderer(entry.renderer);
		if (entry.badgeBatch != null) {
			if (entry.badgeBatch.parent != null) entry.badgeBatch.removeFromParent(true);
			entry.badgeBatch = null;
		}
	}

	function buildWorldSignifiers(entry:TrackedProp):Void {
		if (overlayLayer == null) return;
		var out = entry.hazard.outcome;
		var badge = buildOverheadBadgeBatch(EffectKind.isBoss(out.effect), out.hasGenerator());
		badge.x = entry.npc.hasPosition ? entry.npc.positionX : entry.hazard.x;
		badge.y = (entry.npc.hasPosition ? entry.npc.positionY : entry.hazard.y) - entry.badgeLift;
		badge.alpha = 0.65; badge.visible = isVisible;
		overlayLayer.addChild(badge);
		entry.badgeBatch = badge;
	}

	static function buildOverheadBadgeBatch(isBoss:Bool, hasGenerator:Bool):MeshBatch {
		var batch = new MeshBatch();
		batch.touchable = false; batch.setStyle(new MeshStyle(), false);
		var quad = new Quad(1, 1, 0xFFFFFF); quad.setStyle(new MeshStyle(), false);

		var R:Float = isBoss ? 18.0 : 15.0; var s:Float = isBoss ? 1.15 : 1.0;
		emitAnnulus(batch, quad, 0, 0, 0.0, R + 1.8, BADGE_RIM_COLOR, 0.90, 20);
		emitAnnulus(batch, quad, 0, 0, 0.0, R, BADGE_BG_COLOR, 0.84, 20);

		if (hasGenerator) {
			emitAnnulus(batch, quad, 0, -1.5 * s, 0.0, 5.4 * s, SHIMMER_COLOR, 0.96, 12);
			emitRect(batch, quad, -3.2 * s, 2.2 * s, 6.4 * s, 3.6 * s, SHIMMER_COLOR, 0.96);
			emitAnnulus(batch, quad, -2.1 * s, -1.3 * s, 0.0, 1.45 * s, BADGE_BG_COLOR, 0.98, 8);
			emitAnnulus(batch, quad, 2.1 * s, -1.3 * s, 0.0, 1.45 * s, BADGE_BG_COLOR, 0.98, 8);
			emitRect(batch, quad, -0.5 * s, 3.8 * s, 1.0 * s, 2.0 * s, BADGE_BG_COLOR, 0.95);
			if (isBoss) {
				emitRect(batch, quad, -5.2 * s, -8.8 * s, 10.4 * s, 2.6 * s, BOSS_CROWN_COLOR, 0.98);
				emitQuadCol(batch, quad, -5.2 * s, -8.8 * s, -2.4 * s, -8.8 * s, -4.4 * s, -12.4 * s, -4.4 * s, -12.4 * s, BOSS_CROWN_COLOR, 0.98);
				emitQuadCol(batch, quad, -1.8 * s, -8.8 * s, 1.8 * s, -8.8 * s, 0.0, -13.2 * s, 0.0, -13.2 * s, BOSS_CROWN_COLOR, 0.98);
				emitQuadCol(batch, quad, 2.4 * s, -8.8 * s, 5.2 * s, -8.8 * s, 4.4 * s, -12.4 * s, 4.4 * s, -12.4 * s, BOSS_CROWN_COLOR, 0.98);
			} else {
				emitQuadCol(batch, quad, -4.6 * s, -4.2 * s, -2.5 * s, -6.4 * s, -7.2 * s, -8.6 * s, -7.2 * s, -8.6 * s, SHIMMER_COLOR, 0.95);
				emitQuadCol(batch, quad, 4.6 * s, -4.2 * s, 2.5 * s, -6.4 * s, 7.2 * s, -8.6 * s, 7.2 * s, -8.6 * s, SHIMMER_COLOR, 0.95);
			}
		} else {
			emitRect(batch, quad, -1.6 * s, -7.2 * s, 3.2 * s, 8.6 * s, SHIMMER_COLOR, 0.96);
			emitAnnulus(batch, quad, 0, 4.8 * s, 0.0, 1.8 * s, SHIMMER_COLOR, 0.96, 8);
		}

		emitAnnulus(batch, quad, 0, 0, Math.max(0.0, R - 2.6), R - 0.2, isBoss ? BOSS_CROWN_COLOR : GLOW_COLOR, 0.94, 20);
		var d = (R - 2.2) * 0.7071;
		emitLine(batch, quad, -d, -d, d, d, 4.2, BADGE_BG_COLOR, 0.92);
		emitLine(batch, quad, -d, -d, d, d, 2.1, GLOW_COLOR, 0.95);
		quad.dispose();
		return batch;
	}

	static function setQuadFlat(quad:Quad, col:UInt, a:Float):Void {
		for (v in 0...4) { quad.setVertexColor(v, col); quad.setVertexAlpha(v, a); }
	}

	static function emitQuad(batch:MeshBatch, quad:Quad, x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float):Void {
		quad.setVertexPosition(0, x0, y0); quad.setVertexPosition(1, x1, y1);
		quad.setVertexPosition(2, x2, y2); quad.setVertexPosition(3, x3, y3);
		batch.addMesh(quad, null, 1.0, null, true);
	}

	static function emitQuadCol(batch:MeshBatch, quad:Quad, x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float, col:UInt, a:Float):Void {
		setQuadFlat(quad, col, a); emitQuad(batch, quad, x0, y0, x1, y1, x2, y2, x3, y3);
	}

	static function emitRect(batch:MeshBatch, quad:Quad, x:Float, y:Float, w:Float, h:Float, col:UInt, a:Float):Void {
		emitQuadCol(batch, quad, x, y, x + w, y, x, y + h, x + w, y + h, col, a);
	}

	/** Unified radial primitive: solid disc when `rIn == 0`, ring when `rIn > 0`. */
	static function emitAnnulus(batch:MeshBatch, quad:Quad, cx:Float, cy:Float, rIn:Float, rOut:Float, col:UInt, a:Float, segs:Int):Void {
		setQuadFlat(quad, col, a);
		var step = TWO_PI / segs;
		var c0 = 1.0; var s0 = 0.0;
		for (k in 1...segs + 1) {
			var ang = k == segs ? 0.0 : k * step;
			var c1 = Math.cos(ang); var s1 = Math.sin(ang);
			emitQuad(batch, quad, cx + rOut * c0, cy + rOut * s0, cx + rOut * c1, cy + rOut * s1,
				cx + rIn * c0, cy + rIn * s0, cx + rIn * c1, cy + rIn * s1);
			c0 = c1; s0 = s1;
		}
	}

	static function emitLine(batch:MeshBatch, quad:Quad, x0:Float, y0:Float, x1:Float, y1:Float, w:Float, col:UInt, a:Float):Void {
		var dx = x1 - x0; var dy = y1 - y0; var len = Math.sqrt(dx * dx + dy * dy);
		if (len <= 0.001) return;
		var nx = (-dy / len) * (w * 0.5); var ny = (dx / len) * (w * 0.5);
		emitQuadCol(batch, quad, x0 + nx, y0 + ny, x1 + nx, y1 + ny, x0 - nx, y0 - ny, x1 - nx, y1 - ny, col, a);
	}

	static function applyEntry(entry:TrackedProp, nowMs:Int):Void {
		var r = entry.renderer;
		if (entry.hazard.cause.isHitProp() && isDamaged(entry)) entry.wasHitTriggered = true;
		if (r != null) {
			applyGlow(entry, r);
			if (entry.wasHitTriggered) { r.clearStatusTint(); entry.lastGlint = -1.0; }
			else {
				var g = glintAmount(nowMs, entry);
				entry.lastGlint = g;
				r.applyStatusTint(EffectKind.isBoss(entry.hazard.outcome.effect) ? TINT_BOSS_COLOR : TINT_ENEMY_COLOR, MAX_TINT_AMOUNT * g);
			}
		}
		if (entry.wasHitTriggered && entry.badgeBatch != null && entry.badgeBatch.parent != null) entry.badgeBatch.alpha = 0.28;
	}

	static function applyGlow(entry:TrackedProp, r:ActorRenderer):Void {
		if (entry.wasHitTriggered) r.setPersistentGlowFilter(SPENT_GLOW_COLOR, 2.2, 1.4);
		else if (EffectKind.isBoss(entry.hazard.outcome.effect)) r.setPersistentGlowFilter(RIM_BOSS_COLOR, 6.0, 2.5);
		else if (entry.maxDim >= LARGE_PROP_PX) r.setPersistentGlowFilter(RIM_ENEMY_COLOR, 5.2, 2.2);
		else r.setPersistentGlowFilter(RIM_ENEMY_COLOR, 4.8, 1.8);
	}

	static function glintAmount(nowMs:Int, entry:TrackedProp):Float {
		var isBoss = EffectKind.isBoss(entry.hazard.outcome.effect);
		var period = (!isBoss && entry.hazard.cause.isHitProp()) ? HIT_PERIOD_MS : BREAK_PERIOD_MS;
		var u = ((nowMs + entry.phaseMs) % period) / period;
		if (u < 0.0) u += 1.0;
		var wave = 0.0;
		if (isBoss) {
			if (u >= 0.56 && u < 0.77) wave = asymmetricPulse((u - 0.56) / 0.21);
			else if (u >= 0.78 && u < 0.98) wave = 0.62 * asymmetricPulse((u - 0.78) / 0.20);
		} else if (u >= 0.70) wave = asymmetricPulse((u - 0.70) / 0.30);
		return REST_GLINT + (1.0 - REST_GLINT) * wave;
	}

	static function asymmetricPulse(p:Float):Float {
		if (p <= 0.0 || p >= 1.0) return 0.0;
		if (p < 0.27) { var t = 1.0 - (p / 0.27); return 1.0 - t * t * t; }
		return Math.pow(1.0 - (p - 0.27) / 0.73, 2.2);
	}

	static function clearRenderer(r:Null<ActorRenderer>):Void {
		if (r != null) { r.clearPersistentGlowFilter(); r.clearStatusTint(); }
	}
}

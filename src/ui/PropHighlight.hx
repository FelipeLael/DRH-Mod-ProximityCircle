package mods.proximity_circle.ui;

import actor.ActorRenderer;
import brain.camera.Camera;
import brain.starling.StarlingLayer;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.NPCGameObject;
import mods.proximity_circle.Main;
import mods.proximity_circle.Ring;
import mods.proximity_circle.ui.Circles;
import openfl.Lib;
import starling.display.MeshBatch;
import starling.display.Quad;
import starling.styles.MeshStyle;

private class TrackedProp {
	public var idInt:Int; public var hazard:Hazard; public var npc:NPCGameObject;
	public var renderer:Null<ActorRenderer>; public var phaseMs:Int; public var initialHp:UInt;
	public var maxDim:Float = 220.0; public var badgeLift:Float = 86.0;
	public var wasHitTriggered:Bool = false; public var lastGlint:Float = -1.0; public var badgeBatch:Null<MeshBatch> = null;
	public function new(idInt:Int, hazard:Hazard, npc:NPCGameObject, renderer:Null<ActorRenderer>, phaseMs:Int, initialHp:UInt) {
		this.idInt = idInt; this.hazard = hazard; this.npc = npc; this.renderer = renderer; this.phaseMs = phaseMs; this.initialHp = initialHp;
	}
}

/** Visual renderer for destructible trap props (direct `Hazard` reference, O(1) `byNpc` dispatch, zero index remapping). */
class PropHighlight {
	static final RIM_ENEMY_COLOR:UInt = 0xB84A44; static final TINT_ENEMY_COLOR:UInt = 0xD95B52;
	static final TINT_BOSS_COLOR:UInt = 0xC95A7E; static final BADGE_RIM_COLOR:UInt = 0x2E2723;
	static final SPENT_GLOW_COLOR:UInt = 0x7A736A; static final MAX_TINT_AMOUNT:Float = 0.24;
	static final LARGE_PROP_PX:Float = 360.0; static final BREAK_PERIOD_MS:Int = 2200; static final HIT_PERIOD_MS:Int = 1650;
	static final REST_GLINT:Float = 0.03; static final GLINT_EPS:Float = 0.02;
	static final RATTLE_DIST_SQ:Float = 48400.0; static final RATTLE_PERIOD_MS:Int = 1200; static final RATTLE_BURST_MS:Int = 180;
	static final POS_TOLERANCE:Float = 0.5; static final CAMERA_CULL_MARGIN:Float = 350.0;

	var entries:Array<TrackedProp> = []; var byNpc:Map<Int, TrackedProp> = new Map();
	var animCount:Int = 0; var overlayLayer:Null<StarlingLayer> = null; var isVisible:Bool = true;

	public function new() {}
	public function hasActive():Bool return animCount > 0;
	public function resetForFloor(visible:Bool, overlay:Null<StarlingLayer> = null):Void { clear(); isVisible = visible; overlayLayer = overlay; }

	public function onFloorReload(visible:Bool, overlay:Null<StarlingLayer>):Void {
		overlayLayer = overlay; var i = entries.length - 1;
		while (i >= 0) {
			var e:TrackedProp = entries[i];
			if (isAliveProp(e.npc)) {
				if (overlay != null && (e.badgeBatch == null || e.badgeBatch.parent == null)) {
					buildWorldSignifiers(e); if (e.wasHitTriggered && e.badgeBatch != null) e.badgeBatch.alpha = 0.28;
				}
			} else dropEntry(i);
			i--;
		}
		if (visible != isVisible) setVisible(visible);
	}

	public function tryTrack(npc:Null<NPCGameObject>, hazards:Array<Hazard>, ringCount:Int):Bool {
		if (!isAliveProp(npc)) return false;
		var npcId:Int = (npc.id : Int);
		if (byNpc.exists(npcId)) return true;
		var constant = npc.actorData == null ? null : npc.actorData.constant;
		if (constant == null) return false;
		var npcX = npc.positionX; var npcY = npc.positionY; var matched:Null<Hazard> = null;
		for (i in ringCount...hazards.length) {
			var h:Hazard = hazards[i];
			if (!h.propLive && h.constant == constant && Math.abs(npcX - h.x) < POS_TOLERANCE && Math.abs(npcY - h.y) < POS_TOLERANCE) { matched = h; break; }
		}
		if (matched == null) return false;

		var phaseMs = (npcId * 347) % BREAK_PERIOD_MS; if (phaseMs < 0) phaseMs += BREAK_PERIOD_MS;
		var entry = new TrackedProp(npcId, matched, npc, propRenderer(npc), phaseMs, npc.hitPoints);
		if (matched.has(Hazard.HF_PROP_HIT) && isDamaged(entry)) { entry.wasHitTriggered = true; matched.status = Hazard.STATUS_ACTIVE; }
		else animCount = animCount + 1;
		measureProp(entry); buildWorldSignifiers(entry);
		entries.push(entry); byNpc.set(npcId, entry); matched.markPropLive(npcX, npcY);
		if (isVisible) applyEntry(entry, Lib.getTimer())
		else if (entry.badgeBatch != null && entry.badgeBatch.parent != null) entry.badgeBatch.visible = false;
		return true;
	}

	public function onPropHitPoints(npcId:Int, nowMs:Int):Void {
		var entry = byNpc.get(npcId);
		if (entry == null) return;
		if (!isAliveProp(entry.npc)) { removeByRef(entry, nowMs); return; }
		if (!entry.wasHitTriggered && entry.hazard.has(Hazard.HF_PROP_HIT) && isDamaged(entry)) {
			entry.wasHitTriggered = true; if (animCount > 0) animCount = animCount - 1;
			entry.lastGlint = -1.0; entry.hazard.status = Hazard.STATUS_ACTIVE;
			if (isVisible) {
				if (entry.renderer != null) { applyGlow(entry, entry.renderer); entry.renderer.clearStatusTint(); }
				if (entry.badgeBatch != null && entry.badgeBatch.parent != null) { entry.badgeBatch.alpha = 0.28; entry.badgeBatch.x = entry.npc.positionX; }
			}
		}
	}

	public function untrack(id:UInt, nowMs:Int):Void {
		var entry = byNpc.get((id : Int));
		if (entry != null) removeByRef(entry, nowMs);
	}

	function removeByRef(entry:TrackedProp, nowMs:Int):Void {
		var npc = entry.npc; var h = entry.hazard;
		if (npc != null && (npc.isDead() || npc.hitPoints <= 0))
			h.markPropBroken(npc.hasPosition ? npc.positionX : h.x, npc.hasPosition ? npc.positionY : h.y, nowMs);
		else h.propLive = false;
		var idx = entries.indexOf(entry);
		if (idx >= 0) dropEntry(idx) else { cleanupEntry(entry); byNpc.remove(entry.idInt); }
	}

	function dropEntry(idx:Int):Void {
		var e:TrackedProp = entries[idx];
		if (!e.wasHitTriggered && animCount > 0) animCount = animCount - 1;
		cleanupEntry(e); byNpc.remove(e.idInt);
		var last = entries.length - 1;
		if (idx != last) entries[idx] = entries[last];
		entries.pop();
	}

	public function setVisible(visible:Bool):Void {
		isVisible = visible; var nowMs = Lib.getTimer();
		for (i in 0...entries.length) {
			var e:TrackedProp = entries[i]; var b = e.badgeBatch;
			if (visible && isAliveProp(e.npc)) {
				syncRenderer(e); e.lastGlint = -1.0; if (b != null && b.parent != null) b.visible = true; applyEntry(e, nowMs);
			} else { clearRenderer(e.renderer); if (b != null && b.parent != null) b.visible = false; }
		}
	}

	public function update(nowMs:Int, camera:Null<Camera>, game:Null<DistributedDungeonFloor>):Void {
		if (!isVisible || animCount == 0) return;
		var avatar = (game == null || game.isDestroyed) ? null : game.activeOwnerAvatar;
		var hasHero = Main.isLiveActor(avatar); var heroX = hasHero ? avatar.positionX : 0.0; var heroY = hasHero ? avatar.positionY : 0.0;
		var i = entries.length - 1;
		while (i >= 0) {
			var e:TrackedProp = entries[i];
			if (!isAliveProp(e.npc)) { removeByRef(e, nowMs); i--; continue; }
			if (syncRenderer(e) && e.renderer != null) applyGlow(e, e.renderer);
			if (!e.wasHitTriggered) {
				var px = e.npc.hasPosition ? e.npc.positionX : e.hazard.x; var py = e.npc.hasPosition ? e.npc.positionY : e.hazard.y;
				var off = (e.renderer != null && e.renderer.isCulled) || (camera != null && !camera.isInCullView(px, py, CAMERA_CULL_MARGIN));
				if (!off) {
					if (e.renderer != null) applyTint(e, e.renderer, nowMs, false);
					var b = e.badgeBatch;
					if (b != null && b.parent != null) {
						var dx = heroX - px; var dy = heroY - py; var near = hasHero && dx * dx + dy * dy <= RATTLE_DIST_SQ;
						b.alpha = near ? 0.96 : 0.65; b.y = py - e.badgeLift;
						if (near) {
							var cm = (nowMs + e.phaseMs) % RATTLE_PERIOD_MS; if (cm < 0) cm += RATTLE_PERIOD_MS;
							b.x = cm < RATTLE_BURST_MS ? px + Math.sin((cm / RATTLE_BURST_MS) * Math.PI * 4.0) * 1.8 * (1.0 - cm / RATTLE_BURST_MS) : px;
						} else b.x = px;
					}
				}
			}
			i--;
		}
	}

	function syncRenderer(e:TrackedProp):Bool {
		var cur = propRenderer(e.npc);
		if (cur == e.renderer) return false;
		clearRenderer(e.renderer); e.renderer = cur; measureProp(e); e.lastGlint = -1.0; return true;
	}

	public function clear():Void { for (i in 0...entries.length) cleanupEntry(entries[i]); entries.resize(0); byNpc = new Map(); animCount = 0; overlayLayer = null; }
	static function isAliveProp(npc:Null<NPCGameObject>):Bool return npc != null && !npc.isDestroyed && !npc.isDead() && npc.hitPoints > 0 && npc.actorData != null && npc.actorData.gMActor != null && npc.isProp;
	static function isDamaged(e:TrackedProp):Bool { var n = e.npc; if (n.hitPoints < e.initialHp) return true; var m = Std.int(n.maxHitPoints); return m > 1 && n.hitPoints < (m : UInt); }
	static function propRenderer(npc:Null<NPCGameObject>):Null<ActorRenderer> return (npc == null || npc.actorView == null) ? null : npc.actorView.bodyAnimRenderer;

	static function measureProp(e:TrackedProp):Void {
		var npc = e.npc; var maxDim = 220.0; var lift = 86.0; var ad:Dynamic = npc.actorData;
		if (ad != null && ad.gMActor != null) { var ny:Float = ad.gMActor.NametagY; if (!Math.isNaN(ny) && ny > 20.0) lift = ny + 18.0; }
		var hr = npc.actorView == null ? null : npc.actorView.mouseHitRect;
		if (hr != null && hr.width > 0 && hr.height > 0) { maxDim = Math.max(hr.width, hr.height); if (-hr.y > 30.0 && -hr.y + 14.0 > lift) lift = Math.min(220.0, -hr.y + 14.0); }
		e.maxDim = maxDim; e.badgeLift = lift;
		if (e.badgeBatch != null && e.badgeBatch.parent != null && npc.hasPosition) e.badgeBatch.y = npc.positionY - lift;
	}

	function cleanupEntry(e:TrackedProp):Void {
		clearRenderer(e.renderer);
		if (e.badgeBatch != null) { if (e.badgeBatch.parent != null) e.badgeBatch.removeFromParent(true); e.badgeBatch = null; }
	}

	function buildWorldSignifiers(e:TrackedProp):Void {
		if (overlayLayer == null) return;
		var h = e.hazard;
		var b = buildOverheadBadgeBatch(EffectKind.isBoss(h.effect), h.has(Hazard.HF_HAS_GEN));
		b.x = e.npc.hasPosition ? e.npc.positionX : h.x; b.y = (e.npc.hasPosition ? e.npc.positionY : h.y) - e.badgeLift;
		b.alpha = 0.65; b.visible = isVisible; overlayLayer.addChild(b); e.badgeBatch = b;
	}

	static function buildOverheadBadgeBatch(isBoss:Bool, hasGen:Bool):MeshBatch {
		var b = new MeshBatch(); b.touchable = false; b.setStyle(new MeshStyle(), false);
		var q = new Quad(1, 1, 0xFFFFFF); q.setStyle(new MeshStyle(), false);
		var r:Float = isBoss ? 18.0 : 15.0; var s:Float = isBoss ? 1.15 : 1.0;
		emitRing(b, q, 0, 0, 0.0, r + 1.8, BADGE_RIM_COLOR, 0.90, 20);
		emitRing(b, q, 0, 0, 0.0, r, Tiers.COLOR_INK, 0.84, 20);
		if (hasGen) {
			emitRing(b, q, 0, -1.5 * s, 0.0, 5.4 * s, Tiers.COLOR_SHIMMER, 0.96, 12);
			emitRect(b, q, -3.2 * s, 2.2 * s, 6.4 * s, 3.6 * s, Tiers.COLOR_SHIMMER, 0.96);
			emitRing(b, q, -2.1 * s, -1.3 * s, 0.0, 1.45 * s, Tiers.COLOR_INK, 0.98, 8);
			emitRing(b, q, 2.1 * s, -1.3 * s, 0.0, 1.45 * s, Tiers.COLOR_INK, 0.98, 8);
			emitRect(b, q, -0.5 * s, 3.8 * s, 1.0 * s, 2.0 * s, Tiers.COLOR_INK, 0.95);
			if (isBoss) {
				emitRect(b, q, -5.2 * s, -8.8 * s, 10.4 * s, 2.6 * s, Tiers.COLOR_BOSS_ACCENT, 0.98);
				emitTri(b, q, -5.2 * s, -8.8 * s, -2.4 * s, -8.8 * s, -4.4 * s, -12.4 * s, Tiers.COLOR_BOSS_ACCENT, 0.98);
				emitTri(b, q, -1.8 * s, -8.8 * s, 1.8 * s, -8.8 * s, 0.0, -13.2 * s, Tiers.COLOR_BOSS_ACCENT, 0.98);
				emitTri(b, q, 2.4 * s, -8.8 * s, 5.2 * s, -8.8 * s, 4.4 * s, -12.4 * s, Tiers.COLOR_BOSS_ACCENT, 0.98);
			} else {
				emitTri(b, q, -4.6 * s, -4.2 * s, -2.5 * s, -6.4 * s, -7.2 * s, -8.6 * s, Tiers.COLOR_SHIMMER, 0.95);
				emitTri(b, q, 4.6 * s, -4.2 * s, 2.5 * s, -6.4 * s, 7.2 * s, -8.6 * s, Tiers.COLOR_SHIMMER, 0.95);
			}
		} else {
			emitRect(b, q, -1.6 * s, -7.2 * s, 3.2 * s, 8.6 * s, Tiers.COLOR_SHIMMER, 0.96);
			emitRing(b, q, 0, 4.8 * s, 0.0, 1.8 * s, Tiers.COLOR_SHIMMER, 0.96, 8);
		}
		emitRing(b, q, 0, 0, Math.max(0.0, r - 2.6), r - 0.2, isBoss ? Tiers.COLOR_BOSS_ACCENT : Tiers.COLOR_PROP_GLOW, 0.94, 20);
		var d = (r - 2.2) * 0.7071;
		emitLine(b, q, -d, -d, d, d, 4.2, Tiers.COLOR_INK, 0.92); emitLine(b, q, -d, -d, d, d, 2.1, Tiers.COLOR_PROP_GLOW, 0.95);
		q.dispose(); return b;
	}

	static function emitRing(b:MeshBatch, q:Quad, cx:Float, cy:Float, iR:Float, oR:Float, c:UInt, a:Float, segs:Int):Void { Circles.setQuadSplit(q, c, a, c, a); Circles.emitStrip(b, q, cx, cy, iR, oR, segs); }
	static function emitRect(b:MeshBatch, q:Quad, x:Float, y:Float, w:Float, h:Float, c:UInt, a:Float):Void { Circles.setQuadSplit(q, c, a, c, a); Circles.pushQuad(b, q, x, y, x + w, y, x, y + h, x + w, y + h); }
	static function emitTri(b:MeshBatch, q:Quad, x0:Float, y0:Float, x1:Float, y1:Float, ax:Float, ay:Float, c:UInt, a:Float):Void { Circles.setQuadSplit(q, c, a, c, a); Circles.pushQuad(b, q, x0, y0, x1, y1, ax, ay, ax, ay); }
	static function emitLine(b:MeshBatch, q:Quad, x0:Float, y0:Float, x1:Float, y1:Float, w:Float, c:UInt, a:Float):Void {
		var dx = x1 - x0; var dy = y1 - y0; var len = Math.sqrt(dx * dx + dy * dy); if (len <= 0.001) return;
		var nx = (-dy / len) * (w * 0.5); var ny = (dx / len) * (w * 0.5);
		Circles.setQuadSplit(q, c, a, c, a); Circles.pushQuad(b, q, x0 + nx, y0 + ny, x1 + nx, y1 + ny, x0 - nx, y0 - ny, x1 - nx, y1 - ny);
	}

	static function applyTint(e:TrackedProp, r:ActorRenderer, nowMs:Int, force:Bool):Void {
		var isBoss = EffectKind.isBoss(e.hazard.effect);
		var per = (!isBoss && e.hazard.has(Hazard.HF_PROP_HIT)) ? HIT_PERIOD_MS : BREAK_PERIOD_MS;
		var ph = ((nowMs + e.phaseMs) % per) / per; if (ph < 0.0) ph += 1.0;
		var wave = isBoss ? (ph >= 0.56 && ph < 0.77 ? pulse((ph - 0.56) / 0.21) : (ph >= 0.78 && ph < 0.98 ? 0.62 * pulse((ph - 0.78) / 0.20) : 0.0))
			: (ph >= 0.70 ? pulse((ph - 0.70) / 0.30) : 0.0);
		var glint = REST_GLINT + (1.0 - REST_GLINT) * wave;
		if (force || e.lastGlint < 0.0 || Math.abs(glint - e.lastGlint) >= GLINT_EPS) {
			e.lastGlint = glint; r.applyStatusTint(isBoss ? TINT_BOSS_COLOR : TINT_ENEMY_COLOR, MAX_TINT_AMOUNT * glint);
		}
	}

	static function applyEntry(e:TrackedProp, nowMs:Int):Void {
		if (e.renderer != null) {
			applyGlow(e, e.renderer);
			if (e.wasHitTriggered) { e.renderer.clearStatusTint(); e.lastGlint = -1.0; } else applyTint(e, e.renderer, nowMs, true);
		}
		if (e.wasHitTriggered && e.badgeBatch != null && e.badgeBatch.parent != null) e.badgeBatch.alpha = 0.28;
	}

	static function applyGlow(e:TrackedProp, r:ActorRenderer):Void {
		if (e.wasHitTriggered) r.setPersistentGlowFilter(SPENT_GLOW_COLOR, 2.2, 1.4);
		else if (EffectKind.isBoss(e.hazard.effect)) r.setPersistentGlowFilter(Tiers.COLOR_BOSS, 6.0, 2.5);
		else r.setPersistentGlowFilter(RIM_ENEMY_COLOR, e.maxDim >= LARGE_PROP_PX ? 5.2 : 4.8, e.maxDim >= LARGE_PROP_PX ? 2.2 : 1.8);
	}

	static function pulse(t:Float):Float {
		if (t <= 0.0 || t >= 1.0) return 0.0;
		if (t < 0.27) { var inv = 1.0 - t / 0.27; return 1.0 - inv * inv * inv; }
		return Math.pow(1.0 - (t - 0.27) / 0.73, 2.2);
	}

	static function clearRenderer(r:Null<ActorRenderer>):Void { if (r != null) { r.clearPersistentGlowFilter(); r.clearStatusTint(); } }
}

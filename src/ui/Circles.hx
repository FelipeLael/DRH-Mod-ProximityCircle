package mods.proximity_circle.ui;

import brain.starling.StarlingLayer;
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Ring;
import openfl.display.Graphics;
import openfl.display.Shape;
import starling.display.MeshBatch;
import starling.display.Quad;
import starling.display.Sprite;
import starling.styles.MeshStyle;

private class VertexRange {
	public var batch:MeshBatch; public var startVert:Int; public var numVerts:Int;
	public function new(batch:MeshBatch, startVert:Int, numVerts:Int) { this.batch = batch; this.startVert = startVert; this.numVerts = numVerts; }
}

private class ZoneSlice {
	public var tier:TierSpec; public var isBoss:Bool;
	public var wash:Null<VertexRange> = null; public var casing:VertexRange; public var core:VertexRange; public var accents:Null<VertexRange> = null;
	public var lastVisualState:Int = -1;

	public function new(tier:TierSpec, batch:MeshBatch) {
		this.tier = tier; this.isBoss = tier.kind >= EffectKind.BOSS;
		this.casing = new VertexRange(batch, 0, 0); this.core = new VertexRange(batch, 0, 0);
	}
}

/** Etched-mineral floor proximity rings on Starling layer 12 (with OpenFL fallback), dirty-bit patched from `FloorRuntime`. */
class Circles {
	static final INK_COLOR:UInt = 0x14110F; static final INK_ALPHA_ACTIVE:Float = 0.58; static final INK_ALPHA_CLEARED:Float = 0.18;
	static final CORE_INSIDE:UInt = 0xDF8556; static final CORE_ACTIVE:UInt = 0xD96248; static final CORE_CLEARED:UInt = 0x8C877E;
	static final PULSE_INSIDE_RAD:Float = 0.0094248; static final PULSE_ACTIVE_RAD:Float = 0.0075398;
	static final STEPS:Int = 4; static final MAX_BATCH_QUADS:Int = 16383; static final TWO_PI:Float = 6.283185307179586;
	static final CAP_T:Array<Float> = [0.0, 0.16, 0.50, 0.84, 1.0];
	static final CAP_W:Array<Float> = [0.46, 1.0, 1.0, 1.0, 0.46];

	public var shape(default, null):Shape;

	var starlingRoot:Null<Sprite> = null;
	var activeGlowBatch:Null<MeshBatch> = null;
	var slices:Array<ZoneSlice> = [];
	var usingOpenFL:Bool = false;
	var activePulseRad:Float = 0.0075398;
	var isVisible:Bool = true;
	var dashBuf:DashPattern = new DashPattern(8, 0.7853981633974483, 0.3769911184307752);

	public function new() { shape = new Shape(); }

	public function setVisible(on:Bool):Void {
		isVisible = on; shape.visible = on;
		if (starlingRoot != null && starlingRoot.parent != null) starlingRoot.visible = on;
	}

	public function needsPulse():Bool return isVisible && activeGlowBatch != null && activeGlowBatch.visible;
	public function needsRebuild(zoneCount:Int):Bool return zoneCount > 0 && !usingOpenFL && (starlingRoot == null || starlingRoot.parent == null);

	public function clear():Void {
		shape.graphics.clear(); slices.resize(0); usingOpenFL = false; activeGlowBatch = null;
		if (starlingRoot != null) {
			if (starlingRoot.parent != null) starlingRoot.removeFromParent(true);
			starlingRoot = null;
		}
	}

	public function build(runtime:FloorRuntime, starlingLayer:Null<StarlingLayer>):Void {
		clear();
		if (runtime.zoneCount == 0) return;
		if (starlingLayer != null) { buildStarling(runtime, starlingLayer); return; }
		usingOpenFL = true;
		buildOpenFL(runtime);
	}

	public function syncStates(nowMs:Int, runtime:FloorRuntime):Void {
		if (!isVisible) return;
		var needPatch = runtime.hasDirty(FloorRuntime.DIRTY_FLOOR | FloorRuntime.DIRTY_RINGS);
		if (starlingRoot != null) {
			if (starlingRoot.parent == null) { starlingRoot = null; activeGlowBatch = null; slices.resize(0); return; }
			if (needPatch) { patchStarlingStates(runtime); runtime.clearDirty(FloorRuntime.DIRTY_RINGS); }
			if (activeGlowBatch != null && activeGlowBatch.visible)
				activeGlowBatch.alpha = 0.40 + 0.60 * (0.5 + 0.5 * Math.sin(nowMs * activePulseRad));
			return;
		}
		if (usingOpenFL && runtime.zoneCount > 0 && needPatch) {
			buildOpenFL(runtime); runtime.clearDirty(FloorRuntime.DIRTY_RINGS);
		}
	}

	function buildStarling(runtime:FloorRuntime, layer:StarlingLayer):Void {
		var n = runtime.zoneCount;
		var pat = dashBuf;
		var totalQuads = 0;
		for (i in 0...n) {
			var tier = Tiers.of(runtime.effect[i]); var r = runtime.r[i];
			Ring.fillDashPattern(r, tier.pitch, tier.fraction, pat);
			var compCount = companionCount(tier.kind, (runtime.flags[i] & FloorRuntime.ZF_ALL_HERO) != 0, r, pat.count);
			totalQuads += (tier.washW > 0.0 ? pat.count : 0) + (pat.count * STEPS * 2) + (compCount * 4) + (tier.teethCount * 2);
		}
		var remainingQuads = totalQuads;

		var root = new Sprite(); root.touchable = false; root.visible = isVisible;
		var glow = newBatch(256); glow.visible = false;
		root.addChild(glow); activeGlowBatch = glow;

		var batch = newBatch(remainingQuads);
		var quad = new Quad(1, 1, 0xFFFFFF); quad.setStyle(new MeshStyle(), false);
		slices.resize(0);
		for (i in 0...n) slices.push(new ZoneSlice(Tiers.of(runtime.effect[i]), batch));

		// Pass 1: Inward radial wash slots
		for (i in 0...n) {
			var slice:ZoneSlice = slices[i]; var tier = slice.tier;
			if (tier.washW <= 0.0) continue;
			var r = runtime.r[i];
			Ring.fillDashPattern(r, tier.pitch, tier.fraction, pat);
			var segs = pat.count;
			batch = ensureCapacity(root, batch, quad, segs, remainingQuads);
			var startV = batch.numVertices;
			setQuadSplit(quad, CORE_ACTIVE, 0.0, CORE_ACTIVE, 0.0);
			emitStrip(batch, quad, runtime.x[i], runtime.y[i], Math.max(0.0, r - tier.washW), r, segs);
			remainingQuads -= segs;
			slice.wash = new VertexRange(batch, startV, batch.numVertices - startV);
		}

		// Pass 2: Warm charcoal dual-polarity under-stroke (#14110F)
		for (i in 0...n) {
			var slice:ZoneSlice = slices[i]; var tier = slice.tier;
			var x = runtime.x[i]; var y = runtime.y[i]; var r = runtime.r[i];
			Ring.fillDashPattern(r, tier.pitch, tier.fraction, pat);
			var dc = pat.count;
			var compCount = companionCount(tier.kind, (runtime.flags[i] & FloorRuntime.ZF_ALL_HERO) != 0, r, dc);
			var passQuads = dc * STEPS + compCount * 2 + tier.teethCount;
			batch = ensureCapacity(root, batch, quad, passQuads, remainingQuads);
			var startV = batch.numVertices;
			setQuadSplit(quad, INK_COLOR, tier.inkAlpha, INK_COLOR, tier.inkAlpha);

			var maxPad = pat.step * (1.0 - tier.fraction) * 0.36;
			var pad = ((tier.inkW - tier.coreW) * 0.5) / r;
			if (pad > maxPad) pad = maxPad;
			for (k in 0...dc) { var from = k * pat.step; emitTaperedArc(batch, quad, x, y, r, tier.inkW, from - pad, from + pat.sweep + pad); }
			if (compCount > 0) emitCompanionDots(batch, quad, x, y, r, dc, compCount, slice.isBoss ? 3.2 : 3.6, slice.isBoss ? 0.42 : 0.16, slice.isBoss ? 5.0 : (r < 48.0 ? 5.5 : 7.5));
			if (tier.teethCount > 0) emitTeeth(batch, quad, x, y, r, tier.coreW, tier.teethCount, tier.teethDepth + 1.8, true);

			remainingQuads -= passQuads;
			slice.casing = new VertexRange(batch, startV, batch.numVertices - startV);
		}

		// Pass 3: Restrained mineral pigment cores
		for (i in 0...n) {
			var slice:ZoneSlice = slices[i]; var tier = slice.tier;
			var x = runtime.x[i]; var y = runtime.y[i]; var r = runtime.r[i];
			Ring.fillDashPattern(r, tier.pitch, tier.fraction, pat);
			var dc = pat.count;
			var compCount = companionCount(tier.kind, (runtime.flags[i] & FloorRuntime.ZF_ALL_HERO) != 0, r, dc);
			var passQuads = dc * STEPS + compCount * 2;
			batch = ensureCapacity(root, batch, quad, passQuads, remainingQuads);
			var startV = batch.numVertices;
			setQuadSplit(quad, tier.color, tier.coreAlpha, tier.color, tier.coreAlpha);

			for (k in 0...dc) { var from = k * pat.step; emitTaperedArc(batch, quad, x, y, r, tier.coreW, from, from + pat.sweep); }
			if (compCount > 0) emitCompanionDots(batch, quad, x, y, r, dc, compCount, slice.isBoss ? 1.2 : 1.5, slice.isBoss ? 0.36 : 0.11, slice.isBoss ? 5.0 : (r < 48.0 ? 5.5 : 7.5));

			remainingQuads -= passQuads;
			slice.core = new VertexRange(batch, startV, batch.numVertices - startV);
		}

		// Pass 4: Cardinal inward ticks (Boss tarnished gold / Ambush tarnished brass)
		for (i in 0...n) {
			var slice:ZoneSlice = slices[i]; var tier = slice.tier;
			if (tier.teethCount <= 0) continue;
			batch = ensureCapacity(root, batch, quad, tier.teethCount, remainingQuads);
			var startV = batch.numVertices;
			setQuadSplit(quad, tier.accentColor, tier.accentAlpha, tier.accentColor, tier.accentAlpha);
			emitTeeth(batch, quad, runtime.x[i], runtime.y[i], runtime.r[i], tier.coreW, tier.teethCount, tier.teethDepth, false);
			remainingQuads -= tier.teethCount;
			slice.accents = new VertexRange(batch, startV, batch.numVertices - startV);
		}

		if (batch.numVertices > 0) root.addChild(batch);
		quad.dispose();
		layer.addChild(root);
		starlingRoot = root;
	}

	function patchStarlingStates(runtime:FloorRuntime):Void {
		var count = slices.length < runtime.zoneCount ? slices.length : runtime.zoneCount;
		var anyActive = false; var anyInside = false;

		for (i in 0...count) {
			var s:ZoneSlice = slices[i]; var tier = s.tier;
			var st = runtime.status[i];
			var inside = st == FloorRuntime.STATUS_ARMED && runtime.insideNow[i] != 0;
			var packed = (st << 1) | (inside ? 1 : 0);
			if (st == FloorRuntime.STATUS_SPAWNED_ALIVE || inside) { anyActive = true; if (inside) anyInside = true; }
			if (packed == s.lastVisualState) continue;
			s.lastVisualState = packed;

			if (st == FloorRuntime.STATUS_TRIGGERED)
				applySliceColors(s, INK_ALPHA_CLEARED, CORE_CLEARED, 0.24, CORE_CLEARED, 0.0, CORE_CLEARED, 0.0);
			else if (st == FloorRuntime.STATUS_SPAWNED_ALIVE)
				applySliceColors(s, INK_ALPHA_ACTIVE, CORE_ACTIVE, 0.90, CORE_ACTIVE, 0.10, Tiers.COLOR_BOSS_ACCENT, 0.92);
			else if (inside)
				applySliceColors(s, INK_ALPHA_ACTIVE, CORE_INSIDE, 0.88, CORE_INSIDE, 0.09, s.isBoss ? Tiers.COLOR_BOSS_ACCENT : CORE_INSIDE, 0.90);
			else
				applySliceColors(s, tier.inkAlpha, tier.color, tier.coreAlpha, CORE_ACTIVE, 0.0, tier.accentColor, tier.accentAlpha);
		}

		if (activeGlowBatch == null) return;
		activeGlowBatch.clear();
		if (!anyActive) { activeGlowBatch.visible = false; return; }

		activePulseRad = anyInside ? PULSE_INSIDE_RAD : PULSE_ACTIVE_RAD;
		var quad = new Quad(1, 1, 0xFFFFFF); quad.setStyle(new MeshStyle(), false);
		for (i in 0...count) {
			var st = runtime.status[i];
			var inside = st == FloorRuntime.STATUS_ARMED && runtime.insideNow[i] != 0;
			if (st != FloorRuntime.STATUS_SPAWNED_ALIVE && !inside) continue;
			var r = runtime.r[i];
			var segs = Std.int(Math.max(16, Math.min(48, Math.round(r * 0.32))));
			if (!activeGlowBatch.canAddMesh(quad, segs * 8)) break;
			var col = st == FloorRuntime.STATUS_SPAWNED_ALIVE ? CORE_ACTIVE : CORE_INSIDE;
			setQuadSplit(quad, col, 0.24, col, 0.0);
			emitStrip(activeGlowBatch, quad, runtime.x[i], runtime.y[i], Math.max(0.0, r - 10.0), r, segs);
			setQuadSplit(quad, col, 0.0, col, 0.24);
			emitStrip(activeGlowBatch, quad, runtime.x[i], runtime.y[i], r, r + 7.0, segs);
		}
		quad.dispose();
		activeGlowBatch.visible = activeGlowBatch.numVertices > 0;
	}

	static function applySliceColors(s:ZoneSlice, inkA:Float, coreCol:UInt, coreA:Float, washCol:UInt, washA:Float, accCol:UInt, accA:Float):Void {
		colorizeFlat(s.casing, INK_COLOR, inkA);
		colorizeFlat(s.core, coreCol, coreA);
		if (s.wash != null) colorizeSplit(s.wash, washCol, washA, washCol, 0.0);
		if (s.accents != null) colorizeFlat(s.accents, accCol, accA);
	}

	static function colorizeFlat(range:VertexRange, rgb:UInt, alpha:Float):Void {
		var b = range.batch; var end = range.startVert + range.numVerts;
		if (end > b.numVertices) return;
		for (v in range.startVert...end) { b.setVertexColor(v, rgb); b.setVertexAlpha(v, alpha); }
	}

	static function colorizeSplit(range:VertexRange, oRgb:UInt, oA:Float, iRgb:UInt, iA:Float):Void {
		var b = range.batch; var end = range.startVert + range.numVerts;
		if (end > b.numVertices) return;
		var v = range.startVert;
		while (v + 3 < end) {
			b.setVertexColor(v, oRgb); b.setVertexAlpha(v, oA);
			b.setVertexColor(v + 1, oRgb); b.setVertexAlpha(v + 1, oA);
			b.setVertexColor(v + 2, iRgb); b.setVertexAlpha(v + 2, iA);
			b.setVertexColor(v + 3, iRgb); b.setVertexAlpha(v + 3, iA);
			v += 4;
		}
	}

	static function companionCount(effect:Int, isAllHero:Bool, radius:Float, outerDashes:Int):Int {
		if (effect >= EffectKind.BOSS) return radius < 48.0 ? 8 : (outerDashes > 8 ? outerDashes : 8);
		if (!isAllHero) return 0;
		var half = Std.int(Math.floor(outerDashes * 0.5));
		return radius < 48.0 ? 4 : (half > 4 ? half : 4);
	}

	static function ensureCapacity(root:Sprite, batch:MeshBatch, quad:Quad, neededQuads:Int, remainingQuads:Int):MeshBatch {
		if (batch.canAddMesh(quad, neededQuads * 4)) return batch;
		if (batch.numVertices > 0) root.addChild(batch);
		return newBatch(remainingQuads > neededQuads ? remainingQuads : neededQuads);
	}

	static function newBatch(remainingQuads:Int):MeshBatch {
		var batch = new MeshBatch(); batch.touchable = false; batch.setStyle(new MeshStyle(), false);
		var cap = remainingQuads > MAX_BATCH_QUADS ? MAX_BATCH_QUADS : remainingQuads;
		if (cap > 0) { batch.numVertices = cap * 4; batch.numVertices = 0; }
		return batch;
	}

	static function setQuadSplit(quad:Quad, oCol:UInt, oA:Float, iCol:UInt, iA:Float):Void {
		quad.setVertexColor(0, oCol); quad.setVertexAlpha(0, oA);
		quad.setVertexColor(1, oCol); quad.setVertexAlpha(1, oA);
		quad.setVertexColor(2, iCol); quad.setVertexAlpha(2, iA);
		quad.setVertexColor(3, iCol); quad.setVertexAlpha(3, iA);
	}

	static function pushQuad(batch:MeshBatch, quad:Quad, x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float):Void {
		quad.setVertexPosition(0, x0, y0); quad.setVertexPosition(1, x1, y1);
		quad.setVertexPosition(2, x2, y2); quad.setVertexPosition(3, x3, y3);
		batch.addMesh(quad, null, 1.0, null, true);
	}

	static function emitTaperedArc(batch:MeshBatch, quad:Quad, cx:Float, cy:Float, radius:Float, thickness:Float, from:Float, to:Float):Void {
		var span = to - from; var halfBase = thickness * 0.5;
		var c0 = Math.cos(from); var s0 = Math.sin(from);
		var hw0 = halfBase * CAP_W[0]; var ro0 = radius + hw0; var ri0 = Math.max(0.0, radius - hw0);
		for (step in 1...STEPS + 1) {
			var a1 = from + span * CAP_T[step];
			var c1 = Math.cos(a1); var s1 = Math.sin(a1);
			var hw1 = halfBase * CAP_W[step]; var ro1 = radius + hw1; var ri1 = Math.max(0.0, radius - hw1);
			pushQuad(batch, quad, cx + ro0 * c0, cy + ro0 * s0, cx + ro1 * c1, cy + ro1 * s1, cx + ri0 * c0, cy + ri0 * s0, cx + ri1 * c1, cy + ri1 * s1);
			c0 = c1; s0 = s1; ro0 = ro1; ri0 = ri1;
		}
	}

	static function emitStrip(batch:MeshBatch, quad:Quad, cx:Float, cy:Float, rIn:Float, rOut:Float, segs:Int):Void {
		var step = TWO_PI / segs; var c0 = 1.0; var s0 = 0.0;
		for (k in 1...segs + 1) {
			var a1 = k == segs ? 0.0 : k * step;
			var c1 = Math.cos(a1); var s1 = Math.sin(a1);
			pushQuad(batch, quad, cx + rOut * c0, cy + rOut * s0, cx + rOut * c1, cy + rOut * s1, cx + rIn * c0, cy + rIn * s0, cx + rIn * c1, cy + rIn * s1);
			c0 = c1; s0 = s1;
		}
	}

	static function emitCompanionDots(batch:MeshBatch, quad:Quad, cx:Float, cy:Float, radius:Float, outerDashes:Int, count:Int, thickness:Float, duty:Float,
			inset:Float):Void {
		var r = Math.max(8.0, radius - inset);
		var slot = TWO_PI / count; var phase = Math.PI / outerDashes; var halfSpan = slot * duty * 0.5;
		var rOut = r + thickness * 0.5; var rIn = Math.max(0.0, r - thickness * 0.5);
		for (k in 0...count) {
			var mid = k * slot + phase;
			var c0 = Math.cos(mid - halfSpan); var s0 = Math.sin(mid - halfSpan);
			var cm = Math.cos(mid); var sm = Math.sin(mid);
			var c2 = Math.cos(mid + halfSpan); var s2 = Math.sin(mid + halfSpan);
			pushQuad(batch, quad, cx + rOut * c0, cy + rOut * s0, cx + rOut * cm, cy + rOut * sm, cx + rIn * c0, cy + rIn * s0, cx + rIn * cm, cy + rIn * sm);
			pushQuad(batch, quad, cx + rOut * cm, cy + rOut * sm, cx + rOut * c2, cy + rOut * s2, cx + rIn * cm, cy + rIn * sm, cx + rIn * c2, cy + rIn * s2);
		}
	}

	static function emitTeeth(batch:MeshBatch, quad:Quad, cx:Float, cy:Float, radius:Float, coreW:Float, count:Int, depth:Float, isCasing:Bool):Void {
		var rBase = Math.max(4.0, radius - coreW * (isCasing ? 0.15 : 0.35));
		var rApex = Math.max(2.0, radius - depth);
		var dAng = (isCasing ? 5.2 : 3.2) / rBase;
		var step = TWO_PI / count;
		for (k in 0...count) {
			var a = k * step - Math.PI * 0.5;
			var ax = cx + rApex * Math.cos(a); var ay = cy + rApex * Math.sin(a);
			pushQuad(batch, quad, cx + rBase * Math.cos(a - dAng), cy + rBase * Math.sin(a - dAng),
				cx + rBase * Math.cos(a + dAng), cy + rBase * Math.sin(a + dAng), ax, ay, ax, ay);
		}
	}

	function buildOpenFL(runtime:FloorRuntime):Void {
		var g = shape.graphics; g.clear(); shape.visible = isVisible;
		var pat = dashBuf;
		for (i in 0...runtime.zoneCount) {
			var st = runtime.status[i]; var cleared = st == FloorRuntime.STATUS_TRIGGERED; var spawned = st == FloorRuntime.STATUS_SPAWNED_ALIVE;
			var tier = Tiers.of(runtime.effect[i]); var x = runtime.x[i]; var y = runtime.y[i]; var r = runtime.r[i];
			Ring.fillDashPattern(r, tier.pitch, tier.fraction, pat);
			g.lineStyle(tier.inkW, INK_COLOR, cleared ? INK_ALPHA_CLEARED : tier.inkAlpha);
			drawOpenFLPattern(g, x, y, r, pat);
			g.lineStyle(tier.coreW, cleared ? CORE_CLEARED : (spawned ? CORE_ACTIVE : tier.color), cleared ? 0.24 : (spawned ? 0.90 : tier.coreAlpha));
			drawOpenFLPattern(g, x, y, r, pat);
		}
	}

	static function drawOpenFLPattern(g:Graphics, cx:Float, cy:Float, radius:Float, pat:DashPattern):Void {
		for (k in 0...pat.count) {
			var from = k * pat.step;
			for (s in 0...STEPS + 1) {
				var a = from + pat.sweep * s / STEPS;
				var px = cx + radius * Math.cos(a); var py = cy + radius * Math.sin(a);
				if (s == 0) g.moveTo(px, py); else g.lineTo(px, py);
			}
		}
	}
}

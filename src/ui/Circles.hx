package mods.proximity_circle.ui;

import brain.starling.StarlingLayer;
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
	public var tier:TierSpec; public var isBoss:Bool; public var wash:Null<VertexRange> = null;
	public var casing:VertexRange; public var core:VertexRange; public var accents:Null<VertexRange> = null; public var lastState:Int = -1;
	public function new(tier:TierSpec, batch:MeshBatch) {
		this.tier = tier; this.isBoss = tier.kind >= EffectKind.BOSS;
		this.casing = new VertexRange(batch, 0, 0); this.core = new VertexRange(batch, 0, 0);
	}
}

/** Etched-mineral floor proximity rings on Starling layer 12 (with OpenFL fallback), driven directly by `Array<Hazard>`. */
class Circles {
	static final INK_ALPHA_ACTIVE:Float = 0.58; static final INK_ALPHA_CLEARED:Float = 0.18;
	static final PULSE_INSIDE_RAD:Float = 0.0094248; static final PULSE_ACTIVE_RAD:Float = 0.0075398;
	static final ARC_STEPS:Int = 4; static final MAX_BATCH_QUADS:Int = 16383; static final TWO_PI:Float = 6.283185307179586;
	static final CAP_T:Array<Float> = [0.0, 0.16, 0.50, 0.84, 1.0];
	static final CAP_WIDTH:Array<Float> = [0.46, 1.0, 1.0, 1.0, 0.46];

	public var shape(default, null):Shape;
	var starlingRoot:Null<Sprite> = null; var activeGlowBatch:Null<MeshBatch> = null; var slices:Array<ZoneSlice> = [];
	var usingOpenFL:Bool = false; var activePulseRad:Float = 0.0075398; var isVisible:Bool = true;
	var dashScratch:DashPattern = new DashPattern(8, 0.7853981633974483, 0.3769911184307752);

	public function new() shape = new Shape();
	public function setVisible(visible:Bool):Void { isVisible = visible; shape.visible = visible; if (starlingRoot != null && starlingRoot.parent != null) starlingRoot.visible = visible; }
	public function needsPulse():Bool return isVisible && activeGlowBatch != null && activeGlowBatch.visible;
	public function needsRebuild(ringCount:Int):Bool return ringCount > 0 && !usingOpenFL && (starlingRoot == null || starlingRoot.parent == null);

	public function clear():Void {
		shape.graphics.clear(); slices.resize(0); usingOpenFL = false; activeGlowBatch = null;
		if (starlingRoot != null) { if (starlingRoot.parent != null) starlingRoot.removeFromParent(true); starlingRoot = null; }
	}

	public function build(hazards:Array<Hazard>, ringCount:Int, starlingLayer:Null<StarlingLayer>):Void {
		clear();
		if (ringCount == 0) return;
		if (starlingLayer != null) { buildStarling(hazards, ringCount, starlingLayer); return; }
		usingOpenFL = true; buildOpenFL(hazards, ringCount);
	}

	public function syncStates(nowMs:Int, hazards:Array<Hazard>, ringCount:Int, dirty:Bool):Void {
		if (!isVisible) return;
		if (starlingRoot != null) {
			if (starlingRoot.parent == null) { starlingRoot = null; activeGlowBatch = null; slices.resize(0); return; }
			if (dirty) patchStarlingStates(hazards, ringCount);
			if (activeGlowBatch != null && activeGlowBatch.visible) activeGlowBatch.alpha = 0.40 + 0.60 * (0.5 + 0.5 * Math.sin(nowMs * activePulseRad));
			return;
		}
		if (usingOpenFL && ringCount > 0 && dirty) buildOpenFL(hazards, ringCount);
	}

	function buildStarling(hazards:Array<Hazard>, count:Int, layer:StarlingLayer):Void {
		var pat = dashScratch;
		var root = new Sprite(); root.touchable = false; root.visible = isVisible;
		var glow = newBatch(256); glow.visible = false; root.addChild(glow); activeGlowBatch = glow;
		var batch = newBatch(count * 96); var quad = new Quad(1, 1, 0xFFFFFF); quad.setStyle(new MeshStyle(), false);
		slices.resize(0); for (i in 0...count) slices.push(new ZoneSlice(Tiers.of(hazards[i].effect), batch));

		for (i in 0...count) { // Pass 1: Inward radial wash slots
			var s:ZoneSlice = slices[i]; var tier = s.tier; if (tier.washWidth <= 0.0) continue;
			var z:Hazard = hazards[i]; DashPattern.fill(z.radius, tier.pitch, tier.fraction, pat);
			batch = ensureCapacity(root, batch, quad, pat.count); var v0 = batch.numVertices;
			setQuadSplit(quad, Tiers.COLOR_ACTIVE, 0.0, Tiers.COLOR_ACTIVE, 0.0);
			emitStrip(batch, quad, z.x, z.y, Math.max(0.0, z.radius - tier.washWidth), z.radius, pat.count);
			s.wash = new VertexRange(batch, v0, batch.numVertices - v0);
		}
		for (pass in 0...2) { // Passes 2 & 3: Warm charcoal under-stroke, then mineral cores
			var isCasing = pass == 0;
			for (i in 0...count) {
				var s:ZoneSlice = slices[i]; var tier = s.tier; var z:Hazard = hazards[i];
				DashPattern.fill(z.radius, tier.pitch, tier.fraction, pat);
				var dots = companionCount(tier.kind, z.has(Hazard.HF_ALL_HERO), z.radius, pat.count);
				batch = ensureCapacity(root, batch, quad, pat.count * ARC_STEPS + dots * 2 + (isCasing ? tier.teethCount : 0));
				var v0 = batch.numVertices;
				var col = isCasing ? Tiers.COLOR_INK : tier.color; var alp = isCasing ? tier.inkAlpha : tier.coreAlpha;
				setQuadSplit(quad, col, alp, col, alp);
				var pad = 0.0;
				if (isCasing) { var maxP = pat.step * (1.0 - tier.fraction) * 0.36; pad = ((tier.inkWidth - tier.coreWidth) * 0.5) / z.radius; if (pad > maxP) pad = maxP; }
				var w = isCasing ? tier.inkWidth : tier.coreWidth;
				for (d in 0...pat.count) { var a = d * pat.step; emitTaperedArc(batch, quad, z.x, z.y, z.radius, w, a - pad, a + pat.sweep + pad); }
				if (dots > 0) emitCompanionDots(batch, quad, z.x, z.y, z.radius, pat.count, dots, isCasing ? (s.isBoss ? 3.2 : 3.6) : (s.isBoss ? 1.2 : 1.5),
					isCasing ? (s.isBoss ? 0.42 : 0.16) : (s.isBoss ? 0.36 : 0.11), s.isBoss ? 5.0 : (z.radius < 48.0 ? 5.5 : 7.5));
				if (isCasing && tier.teethCount > 0) emitTeeth(batch, quad, z.x, z.y, z.radius, tier.coreWidth, tier.teethCount, tier.teethDepth + 1.8, true);
				var range = new VertexRange(batch, v0, batch.numVertices - v0);
				if (isCasing) s.casing = range else s.core = range;
			}
		}
		for (i in 0...count) { // Pass 4: Cardinal inward ticks
			var s:ZoneSlice = slices[i]; var tier = s.tier; if (tier.teethCount <= 0) continue;
			var z:Hazard = hazards[i]; batch = ensureCapacity(root, batch, quad, tier.teethCount); var v0 = batch.numVertices;
			setQuadSplit(quad, tier.accentColor, tier.accentAlpha, tier.accentColor, tier.accentAlpha);
			emitTeeth(batch, quad, z.x, z.y, z.radius, tier.coreWidth, tier.teethCount, tier.teethDepth, false);
			s.accents = new VertexRange(batch, v0, batch.numVertices - v0);
		}
		if (batch.numVertices > 0) root.addChild(batch);
		quad.dispose(); layer.addChild(root); starlingRoot = root;
	}

	function patchStarlingStates(hazards:Array<Hazard>, ringCount:Int):Void {
		var count = slices.length < ringCount ? slices.length : ringCount;
		var anyActive = false; var anyInside = false;
		for (i in 0...count) {
			var s:ZoneSlice = slices[i]; var tier = s.tier; var z:Hazard = hazards[i];
			var st = z.status; var inside = st == Hazard.STATUS_ARMED && z.inside;
			var packed = (st << 1) | (inside ? 1 : 0);
			if (st == Hazard.STATUS_ACTIVE || inside) { anyActive = true; if (inside) anyInside = true; }
			if (packed == s.lastState) continue;
			s.lastState = packed;
			if (st == Hazard.STATUS_CLEARED) applySliceColors(s, INK_ALPHA_CLEARED, Tiers.COLOR_CLEARED, 0.24, Tiers.COLOR_CLEARED, 0.0, Tiers.COLOR_CLEARED, 0.0);
			else if (st == Hazard.STATUS_ACTIVE) applySliceColors(s, INK_ALPHA_ACTIVE, Tiers.COLOR_ACTIVE, 0.90, Tiers.COLOR_ACTIVE, 0.10, Tiers.COLOR_BOSS_ACCENT, 0.92);
			else if (inside) applySliceColors(s, INK_ALPHA_ACTIVE, Tiers.COLOR_INSIDE, 0.88, Tiers.COLOR_INSIDE, 0.09, s.isBoss ? Tiers.COLOR_BOSS_ACCENT : Tiers.COLOR_INSIDE, 0.90);
			else applySliceColors(s, tier.inkAlpha, tier.color, tier.coreAlpha, Tiers.COLOR_ACTIVE, 0.0, tier.accentColor, tier.accentAlpha);
		}
		if (activeGlowBatch == null) return;
		activeGlowBatch.clear();
		if (!anyActive) { activeGlowBatch.visible = false; return; }
		activePulseRad = anyInside ? PULSE_INSIDE_RAD : PULSE_ACTIVE_RAD;
		var quad = new Quad(1, 1, 0xFFFFFF); quad.setStyle(new MeshStyle(), false);
		for (i in 0...count) {
			var z:Hazard = hazards[i]; var st = z.status; var inside = st == Hazard.STATUS_ARMED && z.inside;
			if (st != Hazard.STATUS_ACTIVE && !inside) continue;
			var segs = Std.int(Math.max(16, Math.min(48, Math.round(z.radius * 0.32))));
			if (!activeGlowBatch.canAddMesh(quad, segs * 8)) break;
			var col = st == Hazard.STATUS_ACTIVE ? Tiers.COLOR_ACTIVE : Tiers.COLOR_INSIDE;
			setQuadSplit(quad, col, 0.24, col, 0.0); emitStrip(activeGlowBatch, quad, z.x, z.y, Math.max(0.0, z.radius - 10.0), z.radius, segs);
			setQuadSplit(quad, col, 0.0, col, 0.24); emitStrip(activeGlowBatch, quad, z.x, z.y, z.radius, z.radius + 7.0, segs);
		}
		quad.dispose(); activeGlowBatch.visible = activeGlowBatch.numVertices > 0;
	}

	static function applySliceColors(s:ZoneSlice, inkA:Float, coreC:UInt, coreA:Float, washC:UInt, washA:Float, accC:UInt, accA:Float):Void {
		colorizeRange(s.casing, Tiers.COLOR_INK, inkA, Tiers.COLOR_INK, inkA);
		colorizeRange(s.core, coreC, coreA, coreC, coreA);
		if (s.wash != null) colorizeRange(s.wash, washC, washA, washC, 0.0);
		if (s.accents != null) colorizeRange(s.accents, accC, accA, accC, accA);
	}

	static function colorizeRange(range:VertexRange, outC:UInt, outA:Float, inC:UInt, inA:Float):Void {
		var b = range.batch; var endV = range.startVert + range.numVerts;
		if (endV > b.numVertices) return;
		var v = range.startVert;
		while (v + 3 < endV) {
			b.setVertexColor(v, outC); b.setVertexAlpha(v, outA); b.setVertexColor(v + 1, outC); b.setVertexAlpha(v + 1, outA);
			b.setVertexColor(v + 2, inC); b.setVertexAlpha(v + 2, inA); b.setVertexColor(v + 3, inC); b.setVertexAlpha(v + 3, inA);
			v += 4;
		}
	}

	static function companionCount(effect:Int, isAllHero:Bool, radius:Float, outerDashes:Int):Int {
		if (effect >= EffectKind.BOSS) return radius < 48.0 ? 8 : (outerDashes > 8 ? outerDashes : 8);
		if (!isAllHero) return 0;
		var half = Std.int(Math.floor(outerDashes * 0.5));
		return radius < 48.0 ? 4 : (half > 4 ? half : 4);
	}

	static function ensureCapacity(root:Sprite, batch:MeshBatch, quad:Quad, neededQuads:Int):MeshBatch {
		if (batch.canAddMesh(quad, neededQuads * 4)) return batch;
		if (batch.numVertices > 0) root.addChild(batch);
		return newBatch(neededQuads > 512 ? neededQuads : 512);
	}

	static function newBatch(initialQuads:Int):MeshBatch {
		var b = new MeshBatch(); b.touchable = false; b.setStyle(new MeshStyle(), false);
		var cap = initialQuads > MAX_BATCH_QUADS ? MAX_BATCH_QUADS : initialQuads;
		if (cap > 0) { b.numVertices = cap * 4; b.numVertices = 0; }
		return b;
	}

	public static function setQuadSplit(q:Quad, outC:UInt, outA:Float, inC:UInt, inA:Float):Void {
		q.setVertexColor(0, outC); q.setVertexAlpha(0, outA); q.setVertexColor(1, outC); q.setVertexAlpha(1, outA);
		q.setVertexColor(2, inC); q.setVertexAlpha(2, inA); q.setVertexColor(3, inC); q.setVertexAlpha(3, inA);
	}

	public static function pushQuad(b:MeshBatch, q:Quad, x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float):Void {
		q.setVertexPosition(0, x0, y0); q.setVertexPosition(1, x1, y1); q.setVertexPosition(2, x2, y2); q.setVertexPosition(3, x3, y3);
		b.addMesh(q, null, 1.0, null, true);
	}

	static function emitTaperedArc(b:MeshBatch, q:Quad, cx:Float, cy:Float, r:Float, thick:Float, fromA:Float, toA:Float):Void {
		var span = toA - fromA; var half = thick * 0.5;
		var c0 = Math.cos(fromA); var s0 = Math.sin(fromA); var w0 = half * CAP_WIDTH[0]; var o0 = r + w0; var i0 = Math.max(0.0, r - w0);
		for (step in 1...ARC_STEPS + 1) {
			var a = fromA + span * CAP_T[step]; var c1 = Math.cos(a); var s1 = Math.sin(a);
			var w1 = half * CAP_WIDTH[step]; var o1 = r + w1; var i1 = Math.max(0.0, r - w1);
			pushQuad(b, q, cx + o0 * c0, cy + o0 * s0, cx + o1 * c1, cy + o1 * s1, cx + i0 * c0, cy + i0 * s0, cx + i1 * c1, cy + i1 * s1);
			c0 = c1; s0 = s1; o0 = o1; i0 = i1;
		}
	}

	public static function emitStrip(b:MeshBatch, q:Quad, cx:Float, cy:Float, inR:Float, outR:Float, segs:Int):Void {
		var step = TWO_PI / segs; var c0 = 1.0; var s0 = 0.0;
		for (i in 1...segs + 1) {
			var a = i == segs ? 0.0 : i * step; var c1 = Math.cos(a); var s1 = Math.sin(a);
			pushQuad(b, q, cx + outR * c0, cy + outR * s0, cx + outR * c1, cy + outR * s1, cx + inR * c0, cy + inR * s0, cx + inR * c1, cy + inR * s1);
			c0 = c1; s0 = s1;
		}
	}

	static function emitCompanionDots(b:MeshBatch, q:Quad, cx:Float, cy:Float, r:Float, outerDashes:Int, dots:Int, thick:Float, duty:Float, inset:Float):Void {
		var rr = Math.max(8.0, r - inset); var slot = TWO_PI / dots; var phase = Math.PI / outerDashes; var hs = slot * duty * 0.5;
		var oR = rr + thick * 0.5; var iR = Math.max(0.0, rr - thick * 0.5);
		for (i in 0...dots) {
			var mid = i * slot + phase;
			for (k in 0...2) {
				var a0 = k == 0 ? mid - hs : mid; var a1 = k == 0 ? mid : mid + hs;
				var c0 = Math.cos(a0); var s0 = Math.sin(a0); var c1 = Math.cos(a1); var s1 = Math.sin(a1);
				pushQuad(b, q, cx + oR * c0, cy + oR * s0, cx + oR * c1, cy + oR * s1, cx + iR * c0, cy + iR * s0, cx + iR * c1, cy + iR * s1);
			}
		}
	}

	static function emitTeeth(b:MeshBatch, q:Quad, cx:Float, cy:Float, r:Float, coreW:Float, count:Int, depth:Float, isCasing:Bool):Void {
		var baseR = Math.max(4.0, r - coreW * (isCasing ? 0.15 : 0.35)); var apexR = Math.max(2.0, r - depth);
		var halfA = (isCasing ? 5.2 : 3.2) / baseR; var step = TWO_PI / count;
		for (i in 0...count) {
			var a = i * step - Math.PI * 0.5; var ax = cx + apexR * Math.cos(a); var ay = cy + apexR * Math.sin(a);
			pushQuad(b, q, cx + baseR * Math.cos(a - halfA), cy + baseR * Math.sin(a - halfA),
				cx + baseR * Math.cos(a + halfA), cy + baseR * Math.sin(a + halfA), ax, ay, ax, ay);
		}
	}

	function buildOpenFL(hazards:Array<Hazard>, count:Int):Void {
		var g = shape.graphics; g.clear(); shape.visible = isVisible; var pat = dashScratch;
		for (i in 0...count) {
			var z:Hazard = hazards[i]; var cleared = z.status == Hazard.STATUS_CLEARED; var active = z.status == Hazard.STATUS_ACTIVE;
			var tier = Tiers.of(z.effect); DashPattern.fill(z.radius, tier.pitch, tier.fraction, pat);
			g.lineStyle(tier.inkWidth, Tiers.COLOR_INK, cleared ? INK_ALPHA_CLEARED : tier.inkAlpha); drawOpenFLPattern(g, z.x, z.y, z.radius, pat);
			g.lineStyle(tier.coreWidth, cleared ? Tiers.COLOR_CLEARED : (active ? Tiers.COLOR_ACTIVE : tier.color), cleared ? 0.24 : (active ? 0.90 : tier.coreAlpha));
			drawOpenFLPattern(g, z.x, z.y, z.radius, pat);
		}
	}

	static function drawOpenFLPattern(g:Graphics, cx:Float, cy:Float, r:Float, pat:DashPattern):Void {
		for (d in 0...pat.count) {
			var a0 = d * pat.step;
			for (step in 0...ARC_STEPS + 1) {
				var a = a0 + pat.sweep * step / ARC_STEPS; var px = cx + r * Math.cos(a); var py = cy + r * Math.sin(a);
				if (step == 0) g.moveTo(px, py) else g.lineTo(px, py);
			}
		}
	}
}

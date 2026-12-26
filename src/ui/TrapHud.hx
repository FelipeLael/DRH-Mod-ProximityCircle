package mods.proximity_circle.ui;

import distributedObjects.DistributedDungeonFloor;
import facade.DBFacade;
import mods.api.Context;
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Main;
import mods.proximity_circle.Ring;
import openfl.display.DisplayObject;
import openfl.display.GradientType;
import openfl.display.Graphics;
import openfl.display.MovieClip;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.filters.GlowFilter;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;

private class CardStyle {
	public var pill:String; public var header:String; public var hdrCol:UInt; public var pill0:UInt; public var pill1:UInt;
	public var pillRim:UInt; public var alpha:Float; public var borderCol:UInt; public var borderWidth:Float;
	public function new(pill:String, header:String, hdrCol:UInt, pill0:UInt, pill1:UInt, pillRim:UInt, alpha:Float, borderCol:UInt, borderWidth:Float) {
		this.pill = pill; this.header = header; this.hdrCol = hdrCol; this.pill0 = pill0; this.pill1 = pill1;
		this.pillRim = pillRim; this.alpha = alpha; this.borderCol = borderCol; this.borderWidth = borderWidth;
	}
}

private class ChipStyle {
	public var top:UInt; public var bot:UInt; public var rim:UInt; public var text:UInt;
	public function new(top:UInt, bot:UInt, rim:UInt, text:UInt) { this.top = top; this.bot = bot; this.rim = rim; this.text = text; }
}

private class IconDef {
	public var swf:String; public var sym:String;
	public function new(swf:String, sym:String) { this.swf = swf; this.sym = sym; }
}

private class ThreatItem {
	public var isProp:Bool; public var inDanger:Bool; public var status:Int; public var effect:Int;
	public var dist:Float; public var count:Int = 1; public var liveSpawns:Int;
	public var source:String; public var outcome:String; public var chipText:String; public var chipKind:Int; public var key:String;
	public function new(isProp:Bool, inDanger:Bool, status:Int, effect:Int, dist:Float, liveSpawns:Int, source:String, outcome:String,
			chipText:String, chipKind:Int, key:String) {
		this.isProp = isProp; this.inDanger = inDanger; this.status = status; this.effect = effect;
		this.dist = dist; this.liveSpawns = liveSpawns; this.source = source; this.outcome = outcome;
		this.chipText = chipText; this.chipKind = chipKind; this.key = key;
	}
}

private class RowView {
	public var outcome:TextField; public var source:TextField; public var chip:TextField;
	public var badgeRoot:Sprite; public var slots:Array<Null<MovieClip>> = [null, null, null];
	public var icons:Array<Null<MovieClip>> = [null, null, null, null, null, null, null];
	public function new(outcome:TextField, source:TextField, chip:TextField, badgeRoot:Sprite) {
		this.outcome = outcome; this.source = source; this.chip = chip; this.badgeRoot = badgeRoot;
	}
}

/** DRH-native Trap Inspector HUD on `ctx.overlay`, reading directly from `FloorRuntime`'s unified hazard table. */
class TrapHud {
	static final TOWN_SWF:String = "Resources/Art2D/UI/db_UI_town.swf";
	static final SLOT_SYMS:Array<String> = ["inv_empty_slot_basic", "inv_empty_slot_rare", "inv_empty_slot_legendary"];
	// Indices 0..4 align 1:1 with EffectKind (DISARM..BOSS); 5 = breakable prop, 6 = cleared.
	static final ICON_DEFS:Array<IconDef> = [
		new IconDef("Resources/Art2D/Icons/Buff/db_icons_buff.swf", "icon_buff_defense"),
		new IconDef("Resources/Art2D/Icons/Items/db_icons_items.swf", "db_items_keys_basic"),
		new IconDef("Resources/Art2D/Icons/Weapons/db_icons_weapon_traps.swf", "weapon_mines_001"),
		new IconDef("Resources/Art2D/Icons/Modifier/db_icons_modifier.swf", "icon_modInfinite_deadlyDamage"),
		new IconDef("Resources/Art2D/Icons/Modifier/db_icons_modifier.swf", "icon_modInfinite_minibossMayhem"),
		new IconDef("Resources/Art2D/Icons/Modifier/db_icons_modifier.swf", "icon_modInfinite_dangerousFodder"),
		new IconDef("Resources/Art2D/UI/db_UI_screens.swf", "tutorial_check")
	];

	static final CHIP_ARMED:Int = 0; static final CHIP_STEP_OFF:Int = 1; static final CHIP_AVOID_PROP:Int = 2;
	static final CHIP_SPAWNED:Int = 3; static final CHIP_FIRING:Int = 4; static final CHIP_CLEARED:Int = 5;
	static final CHIP_STYLES:Array<ChipStyle> = [
		new ChipStyle(0x6B3B14, 0x3D1E08, 0x9C7732, 0xF2C14E), new ChipStyle(0xE82428, 0x96070B, 0x35000A, 0xFFFFFF),
		new ChipStyle(0xD61868, 0x82083B, 0x350016, 0xFFFFFF), new ChipStyle(0xD47A10, 0x7A3C06, 0x3A1900, 0xFFF1D0),
		new ChipStyle(0xE0620B, 0x8F2604, 0x350F00, 0xFFF1D0), new ChipStyle(0x332419, 0x221710, 0x523E29, 0x9E886B)
	];
	// Card states: 0=ARMED, 1=LIVE, 2=CLEARED, 3=PROP_DANGER, 4=RING_DANGER
	static final CARD_STYLES:Array<CardStyle> = [
		new CardStyle("ARMED", "TRAP AHEAD", 0xFFF3D6, 0x6E3810, 0x452006, 0xC79844, 0.95, 0, 0.0),
		new CardStyle("LIVE", "TRAP TRIGGERED", 0xFFE082, 0xD47A10, 0x7A3C06, 0xC79844, 0.95, 0xE69C24, 2.0),
		new CardStyle("SAFE", "TRAP CLEARED", 0xC8B294, 0x3D2C1E, 0x291D14, 0x523E29, 0.62, 0, 0.0),
		new CardStyle("AVOID", "TRAP OBJECT NEAR!", 0xFFCC00, 0xE0166C, 0x8A083E, 0x35000A, 1.0, 0xFF3333, 2.5),
		new CardStyle("DANGER", "STEPPING ON TRAP!", 0xFFCC00, 0xFF2B2B, 0xA8060B, 0x35000A, 1.0, 0xFF3333, 2.5)
	];

	static final CARD_WIDTH:Float = 336.0; static final RIGHT_MARGIN:Float = 92.0; static final ANCHOR_Y:Float = 184.0;
	static final EDGE_MARGIN:Float = 12.0; static final PANEL_TOP:Float = 10.0; static final HEADER_H:Float = 30.0;
	static final ROW_H:Float = 38.0; static final ROW_GAP:Float = 4.0; static final FOOTER_H:Float = 15.0;
	static final PAD_X:Float = 13.0; static final PAD_BOTTOM:Float = 11.0; static final MAX_ROWS:Int = 3;
	static final RING_NEAR_ENTER:Float = 300.0; static final RING_NEAR_EXIT:Float = 330.0;
	static final PROP_NEAR_ENTER:Float = 320.0; static final PROP_NEAR_EXIT:Float = 350.0; static final PROP_DANGER_DIST:Float = 80.0;
	static final VIS_IN_SPEED:Float = 0.0077; static final VIS_OUT_SPEED:Float = 0.0059;
	static final DANGER_PULSE_RAD:Float = 0.0091106; static final ONSET_MS:Int = 180; static final HUGE_DIST:Float = 1.0e9;
	static final RATIOS_2:Array<Int> = [0, 255];

	var ctx:Null<Context>;
	var root:Sprite; var bgShape:Shape; var chromeLayer:Sprite; var rowsShape:Shape; var bannerLayer:Sprite;
	var pillShape:Shape; var dangerBorder:Shape; var onsetFlash:Shape;
	var badgesLayer:Sprite; var fallbackBadgesShape:Shape; var primaryLabelsLayer:Sprite; var metaLabelsLayer:Sprite;
	var panelBase:Null<DisplayObject> = null; var panelBounds:Null<Rectangle> = null;
	var bannerClip:Null<DisplayObject> = null; var bannerBounds:Null<Rectangle> = null;
	var alertIcon:Null<MovieClip> = null; var alertIconPlaying:Bool = false;
	var headerLabel:TextField; var pillLabel:TextField; var moreLabel:TextField; var rowViews:Array<RowView> = [];
	var gradMatrix:Matrix = new Matrix(); var gradCols:Array<UInt> = [0, 0]; var gradAlphas:Array<Float> = [0.98, 0.98];
	var disposed:Bool = false; var titleFont:String = "_sans"; var bodyFont:String = "_sans"; var embedded:Bool = false;
	var visibilityT:Float = 0.0; var currentAlpha:Float = 0.0; var targetAlpha:Float = 0.95; var lastFrameMs:Int = 0;
	var wasShown:Bool = false; var lastHitCount:Int = 0; var lastCardHeight:Float = 96.0; var lastDanger:Bool = false;
	var lastHasActive:Bool = false; var onsetStartMs:Int = -1; var lastViewW:Float = 0.0; var lastViewH:Float = 0.0; var lastHudAllowed:Bool = false;
	var lastRenderSig:String = "";

	public function new(context:Context) {
		ctx = context;
		root = makeLayer(null); root.tabEnabled = false; root.visible = false; root.alpha = 0.0;
		bgShape = new Shape(); chromeLayer = makeLayer(null); rowsShape = new Shape(); bannerLayer = makeLayer(null); pillShape = new Shape();
		dangerBorder = new Shape(); dangerBorder.visible = false; dangerBorder.filters = [new GlowFilter(0xFF1A24, 0.85, 8.0, 8.0, 2.2, 2)];
		onsetFlash = new Shape(); onsetFlash.visible = false;
		badgesLayer = makeLayer(null); fallbackBadgesShape = new Shape(); badgesLayer.addChild(fallbackBadgesShape);
		primaryLabelsLayer = makeLayer(new GlowFilter(0x2D1600, 1.0, 3.0, 3.0, 3.5, 2));
		metaLabelsLayer = makeLayer(new GlowFilter(0x180902, 0.90, 2.0, 2.0, 2.6, 2));
		root.addChild(bgShape); root.addChild(chromeLayer); root.addChild(rowsShape); root.addChild(bannerLayer); root.addChild(pillShape);
		root.addChild(dangerBorder); root.addChild(onsetFlash); root.addChild(badgesLayer); root.addChild(primaryLabelsLayer); root.addChild(metaLabelsLayer);

		headerLabel = makeField(true, 13, 0xFFF3D6, CARD_WIDTH - 110, TextFormatAlign.LEFT, 18, 8); primaryLabelsLayer.addChild(headerLabel);
		pillLabel = makeField(false, 10, 0xFFFFFF, 68, TextFormatAlign.CENTER, CARD_WIDTH - 86, 9); metaLabelsLayer.addChild(pillLabel);

		for (rowIdx in 0...MAX_ROWS) {
			var rowY = HEADER_H + 8 + rowIdx * (ROW_H + ROW_GAP);
			var badgeRoot = makeLayer(null); var slotLayer = makeLayer(null); var iconLayer = makeLayer(null);
			badgeRoot.addChild(slotLayer); badgeRoot.addChild(iconLayer); badgeRoot.x = 32; badgeRoot.y = rowY + ROW_H * 0.5; badgeRoot.visible = false;
			badgesLayer.addChild(badgeRoot);
			var oField = makeField(false, 12, 0xFFF3D6, 186, TextFormatAlign.LEFT, 52, rowY + 4);
			var sField = makeField(false, 10, 0xD6BA92, 186, TextFormatAlign.LEFT, 52, rowY + 20);
			var cField = makeField(false, 10, 0xFFFFFF, 74, TextFormatAlign.CENTER, CARD_WIDTH - PAD_X - 78, rowY + 11);
			oField.visible = false; sField.visible = false; cField.visible = false;
			primaryLabelsLayer.addChild(oField); metaLabelsLayer.addChild(sField); metaLabelsLayer.addChild(cField);
			var rv = new RowView(oField, sField, cField, badgeRoot); rowViews.push(rv);
			if (ctx != null) {
				for (i in 0...SLOT_SYMS.length) loadRowClip(slotLayer, rv.slots, i, TOWN_SWF, SLOT_SYMS[i], 28.0, false);
				for (i in 0...ICON_DEFS.length) { var def:IconDef = ICON_DEFS[i]; loadRowClip(iconLayer, rv.icons, i, def.swf, def.sym, 21.0, true); }
			}
		}
		moreLabel = makeField(false, 10, 0xD4B88A, CARD_WIDTH - PAD_X * 2, TextFormatAlign.RIGHT, PAD_X, 0);
		moreLabel.visible = false; metaLabelsLayer.addChild(moreLabel);
		if (context != null && context.overlay != null) context.overlay.addChild(root);
		if (ctx != null) { ctx.art(TOWN_SWF, "popup", onPopupArt); ctx.art(TOWN_SWF, "exclaimation_icon", onAlertIconArt); }
	}

	function loadRowClip(layer:Sprite, slots:Array<Null<MovieClip>>, index:Int, swf:String, symbol:String, size:Float, stopFrame:Bool):Void {
		ctx.art(swf, symbol, function(clip:Null<MovieClip>) {
			if (disposed || clip == null) return;
			if (stopFrame) clip.gotoAndStop(1);
			fitCentered(clip, size); clip.visible = false; clip.mouseEnabled = false; clip.mouseChildren = false;
			layer.addChild(clip); slots[index] = clip; lastHudAllowed = false; lastRenderSig = "";
		});
	}

	public function isAnimating():Bool
		return (wasShown && (visibilityT < 1.0 || Math.abs(currentAlpha - targetAlpha) > 0.002 || lastDanger || onsetStartMs >= 0)) || (!wasShown && visibilityT > 0.0);

	static function mountChromeClip(clip:Null<DisplayObject>, layer:Sprite):Null<Rectangle> {
		if (clip == null) return null;
		clip.scaleX = 1.0; clip.scaleY = 1.0; clip.x = 0.0; clip.y = 0.0;
		var b = clip.getBounds(clip);
		if (b == null || b.width <= 10 || b.height <= 10) return null;
		layer.addChild(clip); return b;
	}

	function onPopupArt(sample:Null<MovieClip>):Void {
		if (disposed || sample == null) return;
		if (panelBase == null) { var c = sample.getChildByName("popup_base"); var b = mountChromeClip(c, chromeLayer); if (b != null) { panelBase = c; panelBounds = b; } }
		if (bannerClip == null) { var c = sample.getChildByName("banner_title_label"); var b = mountChromeClip(c, bannerLayer); if (b != null) { bannerClip = c; bannerBounds = b; } }
		var tf = Std.downcast(sample.getChildByName("title_label"), TextField);
		var bf = Std.downcast(sample.getChildByName("message_label"), TextField);
		if (tf != null && bf != null) {
			titleFont = tf.defaultTextFormat.font; bodyFont = bf.defaultTextFormat.font; embedded = tf.embedFonts;
			applyFont(headerLabel, true); applyFont(pillLabel, false); applyFont(moreLabel, false);
			for (i in 0...rowViews.length) { var r:RowView = rowViews[i]; applyFont(r.outcome, false); applyFont(r.source, false); applyFont(r.chip, false); }
		}
		lastHudAllowed = false; lastRenderSig = "";
	}

	function onAlertIconArt(icon:Null<MovieClip>):Void {
		if (disposed || icon == null) return;
		if (alertIcon != null && alertIcon.parent != null) alertIcon.parent.removeChild(alertIcon);
		icon.gotoAndStop(1); fitCentered(icon, 16.0); icon.x = icon.x + 22.0; icon.y = icon.y + 16.5;
		icon.visible = false; icon.mouseEnabled = false; icon.mouseChildren = false;
		alertIcon = icon; alertIconPlaying = false; root.addChild(icon); lastHudAllowed = false; lastRenderSig = "";
	}

	static function fitCentered(clip:DisplayObject, size:Float):Void {
		clip.scaleX = 1.0; clip.scaleY = 1.0; clip.x = 0.0; clip.y = 0.0;
		var b = clip.getBounds(clip); if (b == null) return;
		var m = Math.max(b.width, b.height); var s = m > 0 ? (size / m) : 1.0;
		clip.scaleX = s; clip.scaleY = s; clip.x = -(b.x + b.width * 0.5) * s; clip.y = -(b.y + b.height * 0.5) * s;
	}

	static function fitRect(clip:DisplayObject, b:Rectangle, x:Float, y:Float, w:Float, h:Float):Void {
		var sx = w / b.width; var sy = h / b.height; clip.scaleX = sx; clip.scaleY = sy; clip.x = x - b.x * sx; clip.y = y - b.y * sy;
	}

	function hideCard():Void { root.visible = false; dangerBorder.visible = false; onsetFlash.visible = false; }

	public function reset():Void {
		wasShown = false; lastHitCount = 0; lastHudAllowed = false; visibilityT = 0.0; currentAlpha = 0.0; targetAlpha = 0.95;
		lastDanger = false; lastHasActive = false; onsetStartMs = -1; lastRenderSig = ""; root.alpha = 0.0; hideCard(); setAlertIconActive(false);
	}

	public function dispose():Void { disposed = true; reset(); if (root.parent != null) root.parent.removeChild(root); ctx = null; }

	public function update(nowMs:Int, viewW:Float, viewH:Float, facade:Null<DBFacade>, game:Null<DistributedDungeonFloor>, hudVisible:Bool,
			runtime:FloorRuntime):Void {
		var dt = lastFrameMs == 0 ? 16 : (nowMs - lastFrameMs);
		dt = dt < 0 ? 16 : (dt > 100 ? 100 : dt); lastFrameMs = nowMs;
		var allow = hudVisible && viewW > 0 && viewH > 0 && game != null && !game.isDestroyed && game.isAlive() && facade != null
			&& (facade.uiHideToggle == null || !facade.uiHideToggle.hidden)
			&& (facade.mainStateMachine == null || facade.mainStateMachine.currentStateName == "RunState");
		var avatar = allow ? game.activeOwnerAvatar : null;
		if (!allow || !Main.isLiveActor(avatar)) {
			setAlertIconActive(false); wasShown = false; lastHitCount = 0; lastDanger = false; lastHudAllowed = false;
			runtime.invalidateHudBubble(); fadeOut(dt, viewW, viewH); return;
		}
		if (viewW != lastViewW || viewH != lastViewH || !lastHudAllowed) {
			lastViewW = viewW; lastViewH = viewH; lastHudAllowed = true; runtime.touch(FloorRuntime.DIRTY_HUD);
		}
		var heroX = avatar.positionX; var heroY = avatar.positionY;
		if (!runtime.canSkipHudScan(heroX, heroY)) {
			var wasDanger = lastDanger;
			lastHitCount = scanAndRender(heroX, heroY, runtime);
			runtime.clearDirty(FloorRuntime.DIRTY_HUD | FloorRuntime.DIRTY_PROPS);
			if (lastHitCount == 0) { wasShown = false; lastDanger = false; setAlertIconActive(false); fadeOut(dt, viewW, viewH); return; }
			wasShown = true; if (lastDanger && !wasDanger) onsetStartMs = nowMs;
		} else if (lastHitCount == 0) { fadeOut(dt, viewW, viewH); return; }

		visibilityT = Math.min(1.0, visibilityT + dt * VIS_IN_SPEED);
		var desired = visibilityT * targetAlpha; var step = dt * (desired > currentAlpha ? 0.0085 : 0.0055);
		currentAlpha = Math.abs(desired - currentAlpha) <= step ? desired : currentAlpha + (desired > currentAlpha ? step : -step);
		var invV = 1.0 - visibilityT; var nudgeX = 0.0;
		if (lastDanger && onsetStartMs >= 0) {
			var el = nowMs - onsetStartMs;
			if (el >= 0 && el < ONSET_MS) { var p = el / ONSET_MS; nudgeX = -3.0 * Math.sin(p * Math.PI); onsetFlash.visible = true; onsetFlash.alpha = 0.75 * (1.0 - p); }
			else { onsetStartMs = -1; onsetFlash.visible = false; }
		} else onsetFlash.visible = false;

		root.visible = true; root.alpha = currentAlpha;
		positionCard(viewW, viewH, invV * invV * invV * 12.0 + nudgeX);
		if (lastDanger) { dangerBorder.visible = true; dangerBorder.alpha = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(nowMs * DANGER_PULSE_RAD)); }
		else if (lastHasActive) { dangerBorder.visible = true; dangerBorder.alpha = 0.75; }
		else dangerBorder.visible = false;
	}

	/** Single unified spatial pass over ALL hazards (rings, live props, and recently broken props). */
	function scanAndRender(heroX:Float, heroY:Float, runtime:FloorRuntime):Int {
		var ringTh = wasShown ? RING_NEAR_EXIT : RING_NEAR_ENTER; var propTh = wasShown ? PROP_NEAR_EXIT : PROP_NEAR_ENTER;
		var minDist = HUGE_DIST; var groupMap = new Map<String, ThreatItem>(); var groups:Array<ThreatItem> = []; var total = 0;

		for (h in 0...runtime.hazardCount) {
			var flags = runtime.hflags[h]; var bits = runtime.hbits[h];
			var isProp = (flags & FloorRuntime.HF_PROP) != 0; var isBroken = isProp && (bits & FloorRuntime.HB_PROP_BROKEN) != 0;
			if (isProp && !isBroken && (bits & FloorRuntime.HB_PROP_LIVE) == 0) continue;

			var r = runtime.hradius[h]; var dx = heroX - runtime.hx[h]; var dy = heroY - runtime.hy[h]; var dist = Math.sqrt(dx * dx + dy * dy);
			var reach = isProp ? propTh : (r + ringTh);
			var nb = Math.abs(dist - reach); if (nb < minDist) minDist = nb;
			if (!isBroken) { var db = Math.abs(dist - (isProp ? PROP_DANGER_DIST : r)); if (db < minDist) minDist = db; }
			if (dist > reach) continue;
			total++;

			var st = runtime.hstatus[h]; var eff = runtime.heffect[h]; var live = runtime.hliveSpawns[h]; var sum = runtime.hsummary[h];
			var isSpawn = live > 0 || (flags & FloorRuntime.HF_SPAWN_TEXT) != 0;
			var danger = false; var ck = CHIP_ARMED; var ct = "ARMED"; var src = runtime.hlabel[h]; var pfx = "";
			if (isBroken) { st = FloorRuntime.STATUS_ACTIVE; ck = CHIP_SPAWNED; ct = isSpawn ? "SPAWNED" : "BROKEN"; src = src + " (Broken)"; pfx = "B"; }
			else if (isProp) {
				var hit = (flags & FloorRuntime.HF_PROP_HIT) != 0; var fired = st == FloorRuntime.STATUS_ACTIVE;
				danger = !fired && dist <= PROP_DANGER_DIST; ck = fired ? CHIP_SPAWNED : (danger ? CHIP_AVOID_PROP : CHIP_ARMED);
				ct = fired ? "SPAWNED" : (danger ? (hit ? "DON'T HIT" : "NO BREAK") : "ARMED");
				src = src + (hit ? " (Hit)" : " (Break)"); pfx = "P";
			} else {
				var edge = dist - r;
				danger = edge <= 0.0 && (st == FloorRuntime.STATUS_ARMED || (st == FloorRuntime.STATUS_ACTIVE && !isSpawn));
				if (danger) { ck = CHIP_STEP_OFF; ct = "STEP OFF!"; }
				else if (st == FloorRuntime.STATUS_ACTIVE) { ck = isSpawn ? CHIP_SPAWNED : CHIP_FIRING; ct = live > 0 ? (live + " ALIVE") : (isSpawn ? "SPAWNED" : "FIRING!"); }
				else if (st == FloorRuntime.STATUS_CLEARED) {
					ck = CHIP_CLEARED; ct = isSpawn ? "CLEARED" : (eff == EffectKind.GATE && (flags & FloorRuntime.HF_OPENS_GATE) != 0 ? "OPENED" : (eff == EffectKind.DISARM ? "SAFE" : "CLEARED"));
				}
				dist = edge < 0.0 ? 0.0 : edge; pfx = "R";
			}
			var key = pfx + "|" + st + "|" + ck + "|" + src + "|" + sum;
			var ex:Null<ThreatItem> = groupMap.get(key);
			if (ex == null) { var it = new ThreatItem(isProp, danger, st, eff, dist, live, src, sum, ct, ck, key); groupMap.set(key, it); groups.push(it); }
			else {
				var m:ThreatItem = ex; m.count = m.count + 1; m.liveSpawns = m.liveSpawns + live;
				if (danger) m.inDanger = true; if (dist < m.dist) m.dist = dist;
				if (m.chipKind == CHIP_SPAWNED && m.liveSpawns > 0) m.chipText = m.liveSpawns + " ALIVE";
			}
		}
		runtime.commitHudBubble(heroX, heroY, minDist);
		if (groups.length > 0) { sortItems(groups); renderCard(groups, total); } else lastRenderSig = "";
		return total;
	}

	function fadeOut(dt:Int, viewW:Float, viewH:Float):Void {
		if (visibilityT <= 0.0) { hideCard(); return; }
		visibilityT = Math.max(0.0, visibilityT - dt * VIS_OUT_SPEED);
		currentAlpha = visibilityT * visibilityT * targetAlpha; root.alpha = currentAlpha;
		var invV = 1.0 - visibilityT; positionCard(viewW, viewH, invV * invV * invV * 12.0);
		if (visibilityT <= 0.0) hideCard();
	}

	function positionCard(viewW:Float, viewH:Float, slideX:Float):Void {
		if (viewW <= 0 || viewH <= 0) return;
		root.x = Math.round(Math.max(EDGE_MARGIN, viewW - CARD_WIDTH - RIGHT_MARGIN + slideX));
		root.y = Math.round(Math.min(ANCHOR_Y, Math.max(EDGE_MARGIN, viewH - lastCardHeight - 120.0)));
	}

	function setAlertIconActive(active:Bool):Void {
		if (alertIcon == null) return;
		alertIcon.visible = active;
		if (active && !alertIconPlaying) { alertIcon.play(); alertIconPlaying = true; }
		else if (!active && alertIconPlaying) { alertIcon.gotoAndStop(1); alertIconPlaying = false; }
	}

	function renderCard(groups:Array<ThreatItem>, totalNearby:Int):Void {
		var visCount = groups.length > MAX_ROWS ? MAX_ROWS : groups.length; var extra = groups.length - visCount;
		var ringD = false; var propD = false; var hasAct = false; var allClr = true;
		for (i in 0...groups.length) {
			var g:ThreatItem = groups[i];
			if (g.status != FloorRuntime.STATUS_CLEARED) allClr = false;
			if (g.status == FloorRuntime.STATUS_ACTIVE) hasAct = true;
			if (g.inDanger) { if (g.isProp) propD = true else ringD = true; }
		}
		var hasDanger = ringD || propD; var cs = ringD ? 4 : (propD ? 3 : (allClr ? 2 : (hasAct ? 1 : 0)));
		var st:CardStyle = CARD_STYLES[cs]; lastDanger = hasDanger; lastHasActive = hasAct; targetAlpha = st.alpha;
		var hdr = (ringD && propD) ? "WATCH OUT!" : (cs == 0 && totalNearby > 1 ? (totalNearby + " TRAPS AHEAD") : st.header);
		var cardH = Math.max(104.0, HEADER_H + 8 + visCount * ROW_H + (visCount > 1 ? (visCount - 1) * ROW_GAP : 0) + (extra > 0 ? FOOTER_H + 2 : 0) + PAD_BOTTOM);
		lastCardHeight = cardH;

		setAlertIconActive(hasDanger);
		var sig = cs + "|" + hdr + "|" + extra + "|" + (allClr ? 1 : 0);
		for (ri in 0...visCount) {
			var it:ThreatItem = groups[ri];
			sig = sig + ";" + it.key + ":" + it.count + ":" + it.liveSpawns + ":" + (it.inDanger ? 1 : 0);
		}
		if (sig == lastRenderSig) return;
		lastRenderSig = sig;
		headerLabel.x = (alertIcon != null && hasDanger) ? 34 : 18;
		fitText(headerLabel, hdr, st.hdrCol, CARD_WIDTH - headerLabel.x - 90);
		setFieldText(pillLabel, st.pill, allClr ? 0xC8B294 : 0xFFFFFF);

		var bg = bgShape.graphics; bg.clear();
		fillSolid(bg, 3, PANEL_TOP + 3, CARD_WIDTH, cardH - PANEL_TOP, 10, 0x140701, 0.50, 0, 0, 0);
		if (panelBase != null && panelBounds != null) { fitRect(panelBase, panelBounds, 0.0, PANEL_TOP, CARD_WIDTH, cardH - PANEL_TOP); chromeLayer.alpha = allClr ? 0.80 : 1.0; }
		else fillSolid(bg, 0, PANEL_TOP, CARD_WIDTH, cardH - PANEL_TOP, 10, hasDanger ? 0x7D080A : 0x5A2A0A, 0.96, 3.0, 0x351700, 1.0);

		var pg = pillShape.graphics; pg.clear();
		if (bannerClip != null && bannerBounds != null) { fitRect(bannerClip, bannerBounds, -10.0, 0.0, CARD_WIDTH + 20.0, HEADER_H + 3.0); bannerLayer.alpha = allClr ? 0.68 : 1.0; }
		else fillSolid(pg, 2, 2, CARD_WIDTH - 4, HEADER_H - 2, 7, hasDanger ? 0xB81014 : 0x7E1414, 0.98, 1.4, 0xE6A03C, 0.90);
		fillGrad(pg, CARD_WIDTH - 86, 9, 68, 16, 5, st.pill0, st.pill1, 0.98, 1.2, st.pillRim, 0.95);

		var dg = dangerBorder.graphics; dg.clear();
		if (st.borderWidth > 0.0) { dg.lineStyle(st.borderWidth, st.borderCol, 1.0); dg.drawRoundRect(1, PANEL_TOP + 1, CARD_WIDTH - 2, cardH - PANEL_TOP - 2, 9, 9); }
		var fg = onsetFlash.graphics; fg.clear();
		if (hasDanger) { fg.lineStyle(2.0, 0xFFD24C, 1.0); fg.drawRoundRect(3, PANEL_TOP + 3, CARD_WIDTH - 6, cardH - PANEL_TOP - 6, 8, 8); }

		var rg = rowsShape.graphics; rg.clear(); var fb = fallbackBadgesShape.graphics; fb.clear();
		if (hasDanger && panelBase != null) fillSolid(rg, 8, PANEL_TOP + 6, CARD_WIDTH - 16, cardH - PANEL_TOP - 12, 6, 0x7A0909, 0.24, 0, 0, 0);

		for (ri in 0...MAX_ROWS) {
			var row:RowView = rowViews[ri];
			if (ri >= visCount) { row.outcome.visible = false; row.source.visible = false; row.chip.visible = false; row.badgeRoot.visible = false; continue; }
			var item:ThreatItem = groups[ri]; var rowY = HEADER_H + 8 + ri * (ROW_H + ROW_GAP);
			var clr = item.status == FloorRuntime.STATUS_CLEARED; var act = item.status == FloorRuntime.STATUS_ACTIVE;
			var boss = EffectKind.isBoss(item.effect); var rAlp = (clr && !allClr) ? 0.56 : 1.0;

			if (item.inDanger) fillGrad(rg, PAD_X, rowY, CARD_WIDTH - PAD_X * 2, ROW_H, 6, 0x6B1510, 0x420B07, 0.84, 1.2, 0xC93024, 0.90);
			else fillSolid(rg, PAD_X, rowY, CARD_WIDTH - PAD_X * 2, ROW_H, 6, clr ? 0x1E120A : 0x1C0C04, clr ? 0.50 : 0.64, 1.0, clr ? 0x423020 : 0x120702, clr ? 0.65 : 0.85);

			var stripe = clr ? 0x6E5334 : (boss ? Tiers.COLOR_BOSS_ACCENT : (item.isProp ? Tiers.COLOR_PROP_GLOW : Tiers.of(item.effect).color));
			fillSolid(rg, PAD_X + 2, rowY + 5, 3, ROW_H - 10, 2, stripe, clr ? 0.55 : 0.96, 0, 0, 0);

			var slotIdx = clr ? 0 : (boss ? 2 : ((item.inDanger || item.isProp || item.effect >= EffectKind.AMBUSH || act) ? 1 : 0));
			var iconIdx = clr ? 6 : (boss ? 4 : (item.isProp ? 5 : item.effect));
			row.badgeRoot.y = rowY + ROW_H * 0.5; row.badgeRoot.alpha = rAlp;
			var hasSlot = selectClip(row.slots, slotIdx); var hasIcon = selectClip(row.icons, iconIdx);
			row.badgeRoot.visible = hasSlot || hasIcon;
			if (!(hasSlot && hasIcon)) {
				fillSolid(fb, 19.0, rowY + 6.0, 26, 26, 5, 0x1A0B04, 0.92 * rAlp, 1.2, clr ? 0x4D3824 : stripe, rAlp);
				fb.lineStyle(0, 0, 0); fb.beginFill(clr ? 0xB59C7A : stripe, 0.95 * rAlp); fb.drawCircle(32.0, rowY + 19.0, 5.5); fb.endFill();
			}

			var chipSt:ChipStyle = CHIP_STYLES[item.chipKind];
			fillGrad(rg, CARD_WIDTH - PAD_X - 78, rowY + 9, 74, 20, 5, chipSt.top, chipSt.bot, 0.98 * rAlp, 1.1, chipSt.rim, 0.95 * rAlp);
			row.outcome.visible = true; row.source.visible = true; row.chip.visible = true;
			row.outcome.y = rowY + 4; row.source.y = rowY + 20; row.chip.y = rowY + 11;
			row.outcome.alpha = rAlp; row.source.alpha = rAlp; row.chip.alpha = rAlp;
			fitText(row.outcome, item.outcome, clr ? 0xB59C7A : (boss ? 0xFFCC00 : 0xFFF3D6), 186);
			fitText(row.source, (item.count > 1 ? item.count + "x " : "") + item.source, clr ? 0x8D775C : (item.isProp ? 0xE6A199 : 0xD6BA92), 186);
			setFieldText(row.chip, item.chipText, chipSt.text);
		}
		moreLabel.visible = extra > 0;
		if (extra > 0) { moreLabel.y = HEADER_H + 8 + visCount * (ROW_H + ROW_GAP); setFieldText(moreLabel, "+" + extra + " more nearby", 0xD4B88A); }
	}

	static function selectClip(clips:Array<Null<MovieClip>>, activeIdx:Int):Bool {
		var shown = false;
		for (i in 0...clips.length) { var c = clips[i]; if (c != null) { var a = i == activeIdx; c.visible = a; if (a) shown = true; } }
		return shown;
	}

	function fillGrad(g:Graphics, x:Float, y:Float, w:Float, h:Float, r:Float, c0:UInt, c1:UInt, a:Float, sw:Float, sc:UInt, sa:Float):Void {
		gradCols[0] = c0; gradCols[1] = c1; gradAlphas[0] = a; gradAlphas[1] = a; g.lineStyle(sw, sc, sa);
		gradMatrix.createGradientBox(w, h, Math.PI * 0.5, x, y);
		g.beginGradientFill(GradientType.LINEAR, gradCols, gradAlphas, RATIOS_2, gradMatrix); g.drawRoundRect(x, y, w, h, r, r); g.endFill();
	}

	static function fillSolid(g:Graphics, x:Float, y:Float, w:Float, h:Float, r:Float, c:UInt, a:Float, sw:Float, sc:UInt, sa:Float):Void {
		g.lineStyle(sw, sc, sa); g.beginFill(c, a); g.drawRoundRect(x, y, w, h, r, r); g.endFill();
	}

	static function makeLayer(filter:Null<GlowFilter>):Sprite {
		var l = new Sprite(); l.mouseEnabled = false; l.mouseChildren = false; if (filter != null) l.filters = [filter]; return l;
	}

	static function sortItems(items:Array<ThreatItem>):Void {
		for (i in 1...items.length) {
			var cur:ThreatItem = items[i]; var j = i - 1;
			while (j >= 0 && compareItems(items[j], cur) > 0) { items[j + 1] = items[j]; j--; }
			items[j + 1] = cur;
		}
	}

	static function compareItems(l:ThreatItem, r:ThreatItem):Int {
		if (l.inDanger != r.inDanger) return l.inDanger ? -1 : 1;
		var lc = l.status == FloorRuntime.STATUS_CLEARED; var rc = r.status == FloorRuntime.STATUS_CLEARED;
		if (lc != rc) return lc ? 1 : -1;
		if (l.status != r.status) return l.status - r.status;
		if (l.effect != r.effect) return r.effect - l.effect;
		var dd = l.dist - r.dist; if (Math.abs(dd) > 12.0) return dd < 0 ? -1 : 1;
		return l.key < r.key ? -1 : (l.key > r.key ? 1 : 0);
	}

	function makeField(isTitle:Bool, size:Int, color:UInt, width:Float, align:TextFormatAlign, x:Float, y:Float):TextField {
		var f = new TextField(); f.selectable = false; f.mouseEnabled = false; f.tabEnabled = false; f.multiline = false; f.wordWrap = false;
		f.width = width; f.height = size + 8; f.x = x; f.y = y; f.embedFonts = embedded;
		var fmt = new TextFormat(isTitle ? titleFont : bodyFont, size, color, null, null, null, null, null, align);
		f.defaultTextFormat = fmt; f.setTextFormat(fmt); return f;
	}

	function applyFont(f:TextField, isTitle:Bool):Void {
		f.embedFonts = embedded; var fmt = f.defaultTextFormat; if (fmt == null) return;
		fmt.font = isTitle ? titleFont : bodyFont; f.defaultTextFormat = fmt;
		if (f.text != null && f.text.length > 0) f.setTextFormat(fmt);
	}

	function setFieldText(f:TextField, text:String, color:UInt):Void {
		var fmt = f.defaultTextFormat; if (fmt != null) { fmt.color = color; f.defaultTextFormat = fmt; }
		f.text = text; if (fmt != null) f.setTextFormat(fmt);
	}

	function fitText(f:TextField, raw:String, color:UInt, maxW:Float):Void {
		setFieldText(f, raw, color);
		if (f.textWidth <= maxW - 4 || raw.length <= 4) return;
		var lo = 3; var hi = raw.length - 1;
		while (lo < hi) {
			var mid = (lo + hi + 1) >> 1; setFieldText(f, raw.substr(0, mid) + "...", color);
			if (f.textWidth <= maxW - 4) lo = mid else hi = mid - 1;
		}
		setFieldText(f, raw.substr(0, lo) + "...", color);
	}
}

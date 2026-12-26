package mods.proximity_circle.ui;

import distributedObjects.DistributedDungeonFloor;
import facade.DBFacade;
import mods.api.Context;
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Ring;
import mods.proximity_circle.ui.PropHighlight;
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

private class ThreatItem {
	public var isProp:Bool; public var inDanger:Bool; public var runtimeState:Int; public var effect:Int;
	public var dist:Float; public var count:Int = 1; public var liveSpawns:Int;
	public var sourceLabel:String; public var outcome:String; public var chipText:String; public var chipKind:Int; public var key:String;

	public function new(isProp:Bool, inDanger:Bool, runtimeState:Int, effect:Int, dist:Float, liveSpawns:Int, sourceLabel:String, outcome:String,
			chipText:String, chipKind:Int, key:String) {
		this.isProp = isProp; this.inDanger = inDanger; this.runtimeState = runtimeState; this.effect = effect;
		this.dist = dist; this.liveSpawns = liveSpawns; this.sourceLabel = sourceLabel; this.outcome = outcome;
		this.chipText = chipText; this.chipKind = chipKind; this.key = key;
	}
}

private class RowView {
	public var outcome:TextField; public var source:TextField; public var chip:TextField;
	public var badgeRoot:Sprite; public var slotLayer:Sprite; public var iconLayer:Sprite;
	public var slots:Array<Null<MovieClip>> = [null, null, null];
	public var icons:Array<Null<MovieClip>> = [null, null, null, null, null, null, null];

	public function new(outcome:TextField, source:TextField, chip:TextField, badgeRoot:Sprite, slotLayer:Sprite, iconLayer:Sprite) {
		this.outcome = outcome; this.source = source; this.chip = chip;
		this.badgeRoot = badgeRoot; this.slotLayer = slotLayer; this.iconLayer = iconLayer;
	}
}

/**
 * DRH-native Trap Inspector HUD on `ctx.overlay` built from live in-game SWF art (`popup_base` wood/iron
 * 9-slice board, `banner_title_label` heraldic ribbon, `inv_empty_slot_*` octagonal sockets, `exclaimation_icon`,
 * `tutorial_check`, and hand-painted modifier/trap icons) with automatic fallback while SWFs load.
 */
class TrapHud {
	static final TOWN_SWF:String = "Resources/Art2D/UI/db_UI_town.swf";
	static final SCREENS_SWF:String = "Resources/Art2D/UI/db_UI_screens.swf";
	static final MOD_SWF:String = "Resources/Art2D/Icons/Modifier/db_icons_modifier.swf";
	static final TRAPS_SWF:String = "Resources/Art2D/Icons/Weapons/db_icons_weapon_traps.swf";
	static final ITEMS_SWF:String = "Resources/Art2D/Icons/Items/db_icons_items.swf";
	static final BUFF_SWF:String = "Resources/Art2D/Icons/Buff/db_icons_buff.swf";

	static final SLOT_SYMS:Array<String> = ["inv_empty_slot_basic", "inv_empty_slot_rare", "inv_empty_slot_legendary"];
	static final ICON_SWFS:Array<String> = [BUFF_SWF, ITEMS_SWF, TRAPS_SWF, MOD_SWF, MOD_SWF, MOD_SWF, SCREENS_SWF];
	static final ICON_SYMS:Array<String> = [
		"icon_buff_defense",
		"db_items_keys_basic",
		"weapon_mines_001",
		"icon_modInfinite_deadlyDamage",
		"icon_modInfinite_minibossMayhem",
		"icon_modInfinite_dangerousFodder",
		"tutorial_check"
	];

	static final ICON_DISARM:Int = 0; static final ICON_GATE:Int = 1; static final ICON_TRAP:Int = 2;
	static final ICON_AMBUSH:Int = 3; static final ICON_BOSS:Int = 4; static final ICON_PROP:Int = 5; static final ICON_CLEARED:Int = 6;

	static final CARD_WIDTH:Float = 336.0; static final RIGHT_MARGIN:Float = 92.0; static final ANCHOR_Y:Float = 184.0;
	static final EDGE_MARGIN:Float = 12.0; static final PANEL_TOP:Float = 10.0; static final HEADER_H:Float = 30.0;
	static final ROW_H:Float = 38.0; static final ROW_GAP:Float = 4.0; static final FOOTER_H:Float = 15.0;
	static final PAD_X:Float = 13.0; static final PAD_BOTTOM:Float = 11.0; static final MAX_ROWS:Int = 3;
	static final SLOT_SIZE:Float = 28.0; static final ICON_SIZE:Float = 21.0;

	static final RING_NEAR_ENTER:Float = 300.0; static final RING_NEAR_EXIT:Float = 330.0;
	static final PROP_NEAR_ENTER:Float = 320.0; static final PROP_NEAR_EXIT:Float = 350.0;
	static final PROP_DANGER_DIST:Float = 80.0;

	static final VIS_IN_SPEED:Float = 0.0077; static final VIS_OUT_SPEED:Float = 0.0059;
	static final DANGER_PULSE_RAD_PER_MS:Float = 0.0091106; static final ONSET_DURATION_MS:Int = 180;
	static final HUGE_DIST:Float = 1.0e9;

	static final CHIP_ARMED:Int = 0; static final CHIP_STEP_OFF:Int = 1; static final CHIP_AVOID_PROP:Int = 2;
	static final CHIP_SPAWNED:Int = 3; static final CHIP_FIRING:Int = 4; static final CHIP_CLEARED:Int = 5;

	static final CHIP_TOP:Array<UInt> = [0x6B3B14, 0xE82428, 0xD61868, 0xD47A10, 0xE0620B, 0x332419];
	static final CHIP_BOT:Array<UInt> = [0x3D1E08, 0x96070B, 0x82083B, 0x7A3C06, 0x8F2604, 0x221710];
	static final CHIP_RIM:Array<UInt> = [0x9C7732, 0x35000A, 0x350016, 0x3A1900, 0x350F00, 0x523E29];
	static final CHIP_TEXT:Array<UInt> = [0xF2C14E, 0xFFFFFF, 0xFFFFFF, 0xFFF1D0, 0xFFF1D0, 0x9E886B];

	// Card states: 0=ARMED, 1=LIVE, 2=CLEARED, 3=PROP_DANGER, 4=RING_DANGER
	static final CARD_PILL:Array<String> = ["ARMED", "LIVE", "SAFE", "AVOID", "DANGER"];
	static final CARD_HDR_COL:Array<UInt> = [0xFFF3D6, 0xFFE082, 0xC8B294, 0xFFCC00, 0xFFCC00];
	static final CARD_FRAME_0:Array<UInt> = [0xA85716, 0xA85716, 0x59402A, 0xB81818, 0xB81818];
	static final CARD_FRAME_1:Array<UInt> = [0x7A3608, 0x7A3608, 0x3E2B1C, 0x7D080A, 0x7D080A];
	static final CARD_FRAME_2:Array<UInt> = [0x4E2104, 0x4E2104, 0x2B1D12, 0x450406, 0x450406];
	static final CARD_HDR_0:Array<UInt> = [0x9E1919, 0xA84B0E, 0x4A3424, 0xD41418, 0xD41418];
	static final CARD_HDR_1:Array<UInt> = [0x630C0C, 0x662705, 0x302116, 0x870508, 0x870508];
	static final CARD_PILL_0:Array<UInt> = [0x6E3810, 0xD47A10, 0x3D2C1E, 0xE0166C, 0xFF2B2B];
	static final CARD_PILL_1:Array<UInt> = [0x452006, 0x7A3C06, 0x291D14, 0x8A083E, 0xA8060B];

	static final COL_INK_WOOD:UInt = 0x351700; static final COL_INK_DANGER:UInt = 0x35000A;
	static final COL_GOLD_RIM:UInt = 0xE6A03C; static final COL_BRONZE_DARK:UInt = 0x6E5334;
	static final COL_SHADOW:UInt = 0x140701;

	static final RATIOS_2:Array<Int> = [0, 255];
	static final RATIOS_3:Array<Int> = [0, 115, 255];
	static final ALPHAS_3:Array<Float> = [0.98, 0.98, 0.98];

	var ctx:Null<Context>;
	var root:Sprite; var bgShape:Shape; var chromeLayer:Sprite; var rowsShape:Shape;
	var bannerLayer:Sprite; var pillShape:Shape; var dangerBorder:Shape; var onsetFlash:Shape;
	var badgesLayer:Sprite; var badgesShape:Shape;
	var primaryLabelsLayer:Sprite; var metaLabelsLayer:Sprite;

	var panelBase:Null<DisplayObject> = null; var panelBounds:Null<Rectangle> = null;
	var bannerClip:Null<DisplayObject> = null; var bannerBounds:Null<Rectangle> = null;
	var alertIcon:Null<MovieClip> = null; var alertIconPlaying:Bool = false;

	var headerLabel:TextField; var pillLabel:TextField; var moreLabel:TextField;
	var rowViews:Array<RowView> = [];
	var gradMatrix:Matrix = new Matrix();
	var cols2:Array<UInt> = [0, 0]; var alphas2:Array<Float> = [0.98, 0.98]; var cols3:Array<UInt> = [0, 0, 0];
	var disposed:Bool = false;
	var titleFont:String = "_sans"; var bodyFont:String = "_sans"; var embedded:Bool = false;

	var visT:Float = 0.0; var currentAlpha:Float = 0.0; var targetAlpha:Float = 0.95;
	var lastFrameMs:Int = 0; var wasShown:Bool = false; var lastHitCount:Int = 0; var lastCardHeight:Float = 96.0;
	var lastDanger:Bool = false; var lastHasActiveSpawn:Bool = false; var onsetStartMs:Int = -1;
	var lastViewW:Float = 0.0; var lastViewH:Float = 0.0; var lastHudAllowed:Bool = false;

	public function new(context:Context) {
		ctx = context;
		root = makeLayer(null);
		root.tabEnabled = false; root.visible = false; root.alpha = 0.0;

		bgShape = new Shape();
		chromeLayer = makeLayer(null);
		rowsShape = new Shape();
		bannerLayer = makeLayer(null);
		pillShape = new Shape();
		dangerBorder = new Shape();
		dangerBorder.visible = false;
		dangerBorder.filters = [new GlowFilter(0xFF1A24, 0.85, 8.0, 8.0, 2.2, 2)];
		onsetFlash = new Shape();
		onsetFlash.visible = false;
		badgesLayer = makeLayer(null);
		badgesShape = new Shape();
		badgesLayer.addChild(badgesShape);
		primaryLabelsLayer = makeLayer(new GlowFilter(0x2D1600, 1.0, 3.0, 3.0, 3.5, 2));
		metaLabelsLayer = makeLayer(new GlowFilter(0x180902, 0.90, 2.0, 2.0, 2.6, 2));

		root.addChild(bgShape); root.addChild(chromeLayer); root.addChild(rowsShape);
		root.addChild(bannerLayer); root.addChild(pillShape); root.addChild(dangerBorder);
		root.addChild(onsetFlash); root.addChild(badgesLayer);
		root.addChild(primaryLabelsLayer); root.addChild(metaLabelsLayer);

		headerLabel = makeField(true, 13, 0xFFF3D6, CARD_WIDTH - 110, TextFormatAlign.LEFT, 18, 8);
		primaryLabelsLayer.addChild(headerLabel);
		pillLabel = makeField(false, 10, 0xFFFFFF, 68, TextFormatAlign.CENTER, CARD_WIDTH - 86, 9);
		metaLabelsLayer.addChild(pillLabel);

		for (i in 0...MAX_ROWS) {
			var rowY = HEADER_H + 8 + i * (ROW_H + ROW_GAP);
			var badgeRoot = makeLayer(null);
			var slotLayer = makeLayer(null);
			var iconLayer = makeLayer(null);
			badgeRoot.addChild(slotLayer); badgeRoot.addChild(iconLayer);
			badgeRoot.x = 32; badgeRoot.y = rowY + ROW_H * 0.5; badgeRoot.visible = false;
			badgesLayer.addChild(badgeRoot);
			var out = makeField(false, 12, 0xFFF3D6, 186, TextFormatAlign.LEFT, 52, rowY + 4);
			var src = makeField(false, 10, 0xD6BA92, 186, TextFormatAlign.LEFT, 52, rowY + 20);
			var chp = makeField(false, 10, 0xFFFFFF, 74, TextFormatAlign.CENTER, CARD_WIDTH - PAD_X - 78, rowY + 11);
			out.visible = false; src.visible = false; chp.visible = false;
			primaryLabelsLayer.addChild(out); metaLabelsLayer.addChild(src); metaLabelsLayer.addChild(chp);
			var rv = new RowView(out, src, chp, badgeRoot, slotLayer, iconLayer);
			rowViews.push(rv);
			loadRowAssets(rv);
		}

		moreLabel = makeField(false, 10, 0xD4B88A, CARD_WIDTH - PAD_X * 2, TextFormatAlign.RIGHT, PAD_X, 0);
		moreLabel.visible = false;
		metaLabelsLayer.addChild(moreLabel);

		if (context != null && context.overlay != null) context.overlay.addChild(root);
		if (ctx != null) {
			ctx.art(TOWN_SWF, "popup", onPopupArt);
			ctx.art(TOWN_SWF, "exclaimation_icon", onAlertIconArt);
		}
	}

	function loadRowAssets(rv:RowView):Void {
		if (ctx == null) return;
		for (si in 0...SLOT_SYMS.length) loadRowSlot(rv, si, SLOT_SYMS[si]);
		for (ii in 0...ICON_SYMS.length) loadRowIcon(rv, ii, ICON_SWFS[ii], ICON_SYMS[ii]);
	}

	function loadRowSlot(rv:RowView, idx:Int, sym:String):Void {
		ctx.art(TOWN_SWF, sym, function(clip:Null<MovieClip>) {
			if (disposed || clip == null) return;
			fitCentered(clip, SLOT_SIZE);
			clip.visible = false; clip.mouseEnabled = false; clip.mouseChildren = false;
			rv.slotLayer.addChild(clip);
			rv.slots[idx] = clip;
			lastHudAllowed = false;
		});
	}

	function loadRowIcon(rv:RowView, idx:Int, swf:String, sym:String):Void {
		ctx.art(swf, sym, function(clip:Null<MovieClip>) {
			if (disposed || clip == null) return;
			clip.gotoAndStop(1);
			fitCentered(clip, ICON_SIZE);
			clip.visible = false; clip.mouseEnabled = false; clip.mouseChildren = false;
			rv.iconLayer.addChild(clip);
			rv.icons[idx] = clip;
			lastHudAllowed = false;
		});
	}

	public function isAnimating():Bool {
		if (wasShown && (visT < 1.0 || Math.abs(currentAlpha - targetAlpha) > 0.002 || lastDanger || onsetStartMs >= 0)) return true;
		return !wasShown && visT > 0.0;
	}

	function onPopupArt(sample:Null<MovieClip>):Void {
		if (disposed || sample == null) return;
		var base = sample.getChildByName("popup_base");
		if (base != null && panelBase == null) {
			base.scaleX = 1.0; base.scaleY = 1.0; base.x = 0.0; base.y = 0.0;
			var b = base.getBounds(base);
			if (b != null && b.width > 10 && b.height > 10) {
				panelBase = base; panelBounds = b;
				chromeLayer.addChild(base);
			}
		}
		var banner = sample.getChildByName("banner_title_label");
		if (banner != null && bannerClip == null) {
			banner.scaleX = 1.0; banner.scaleY = 1.0; banner.x = 0.0; banner.y = 0.0;
			var bb = banner.getBounds(banner);
			if (bb != null && bb.width > 10 && bb.height > 10) {
				bannerClip = banner; bannerBounds = bb;
				bannerLayer.addChild(banner);
			}
		}
		var title = Std.downcast(sample.getChildByName("title_label"), TextField);
		var body = Std.downcast(sample.getChildByName("message_label"), TextField);
		if (title != null && body != null) {
			titleFont = title.defaultTextFormat.font; bodyFont = body.defaultTextFormat.font; embedded = title.embedFonts;
			reformat(headerLabel, true, 13, 0xFFF3D6, TextFormatAlign.LEFT, true);
			reformat(pillLabel, false, 10, 0xFFFFFF, TextFormatAlign.CENTER, true);
			reformat(moreLabel, false, 10, 0xD4B88A, TextFormatAlign.RIGHT, true);
			for (i in 0...rowViews.length) {
				var rv:RowView = rowViews[i];
				reformat(rv.outcome, false, 12, 0xFFF3D6, TextFormatAlign.LEFT, true);
				reformat(rv.source, false, 10, 0xD6BA92, TextFormatAlign.LEFT, true);
				reformat(rv.chip, false, 10, 0xFFFFFF, TextFormatAlign.CENTER, true);
			}
		}
		lastHudAllowed = false;
	}

	function onAlertIconArt(icon:Null<MovieClip>):Void {
		if (disposed || icon == null) return;
		if (alertIcon != null && alertIcon.parent != null) alertIcon.parent.removeChild(alertIcon);
		icon.gotoAndStop(1);
		fitCentered(icon, 16.0);
		icon.x = icon.x + 22.0; icon.y = icon.y + 16.5;
		icon.visible = false; icon.mouseEnabled = false; icon.mouseChildren = false;
		alertIcon = icon; alertIconPlaying = false;
		root.addChild(icon);
		lastHudAllowed = false;
	}

	static function fitCentered(clip:DisplayObject, targetSize:Float):Void {
		clip.scaleX = 1.0; clip.scaleY = 1.0; clip.x = 0.0; clip.y = 0.0;
		var b = clip.getBounds(clip);
		if (b == null) return;
		var maxDim = Math.max(b.width, b.height);
		var s = maxDim > 0 ? (targetSize / maxDim) : 1.0;
		clip.scaleX = s; clip.scaleY = s;
		clip.x = -(b.x + b.width * 0.5) * s;
		clip.y = -(b.y + b.height * 0.5) * s;
	}

	static function fitRect(clip:DisplayObject, b:Rectangle, x:Float, y:Float, w:Float, h:Float):Void {
		var sx = w / b.width; var sy = h / b.height;
		clip.scaleX = sx; clip.scaleY = sy;
		clip.x = x - b.x * sx; clip.y = y - b.y * sy;
	}

	public function reset():Void {
		wasShown = false; lastHitCount = 0; lastHudAllowed = false;
		visT = 0.0; currentAlpha = 0.0; targetAlpha = 0.95;
		lastDanger = false; lastHasActiveSpawn = false; onsetStartMs = -1;
		root.visible = false; root.alpha = 0.0;
		dangerBorder.visible = false; onsetFlash.visible = false;
		setAlertIconActive(false);
	}

	public function dispose():Void {
		disposed = true;
		reset();
		if (root.parent != null) root.parent.removeChild(root);
		ctx = null;
	}

	public function update(nowMs:Int, viewW:Float, viewH:Float, facade:Null<DBFacade>, game:Null<DistributedDungeonFloor>, hudVisible:Bool,
			runtime:FloorRuntime, highlights:PropHighlight):Void {
		var dt = lastFrameMs == 0 ? 16 : (nowMs - lastFrameMs);
		dt = dt < 0 ? 16 : (dt > 100 ? 100 : dt);
		lastFrameMs = nowMs;

		var allowHud = hudVisible && viewW > 0 && viewH > 0 && game != null && !game.isDestroyed && game.isAlive() && facade != null
			&& (facade.uiHideToggle == null || !facade.uiHideToggle.hidden)
			&& (facade.mainStateMachine == null || facade.mainStateMachine.currentStateName == "RunState");
		var avatar = allowHud ? game.activeOwnerAvatar : null;
		if (!allowHud || avatar == null || avatar.isDestroyed || avatar.isDead() || avatar.isInReviveState() || avatar.hitPoints <= 0 || !avatar.hasPosition) {
			setAlertIconActive(false);
			wasShown = false; lastHitCount = 0; lastDanger = false; lastHudAllowed = false;
			runtime.invalidateHudBubble();
			fadeOut(dt, viewW, viewH);
			return;
		}

		if (viewW != lastViewW || viewH != lastViewH || !lastHudAllowed) {
			lastViewW = viewW; lastViewH = viewH; lastHudAllowed = true;
			runtime.markDirty(FloorRuntime.DIRTY_HUD);
			runtime.invalidateHudBubble();
		}

		var hx = avatar.positionX; var hy = avatar.positionY;
		if (!runtime.canSkipHudScan(hx, hy)) {
			var prevDanger = lastDanger;
			lastHitCount = scanAndRender(hx, hy, runtime, highlights);
			runtime.clearDirty(FloorRuntime.DIRTY_HUD | FloorRuntime.DIRTY_PROPS);
			if (lastHitCount == 0) {
				wasShown = false; lastDanger = false; setAlertIconActive(false);
				fadeOut(dt, viewW, viewH);
				return;
			}
			wasShown = true;
			if (lastDanger && !prevDanger) onsetStartMs = nowMs;
		} else if (lastHitCount == 0) {
			fadeOut(dt, viewW, viewH);
			return;
		}

		visT = Math.min(1.0, visT + dt * VIS_IN_SPEED);
		var desiredAlpha = visT * targetAlpha;
		var lerpStep = dt * (desiredAlpha > currentAlpha ? 0.0085 : 0.0055);
		currentAlpha = Math.abs(desiredAlpha - currentAlpha) <= lerpStep ? desiredAlpha : currentAlpha + (desiredAlpha > currentAlpha ? lerpStep : -lerpStep);

		var invVis = 1.0 - visT;
		var nudgeX = 0.0;
		if (lastDanger && onsetStartMs >= 0) {
			var elapsed = nowMs - onsetStartMs;
			if (elapsed >= 0 && elapsed < ONSET_DURATION_MS) {
				var p = elapsed / ONSET_DURATION_MS;
				nudgeX = -3.0 * Math.sin(p * Math.PI);
				onsetFlash.visible = true; onsetFlash.alpha = 0.75 * (1.0 - p);
			} else { onsetStartMs = -1; onsetFlash.visible = false; }
		} else onsetFlash.visible = false;

		root.visible = true; root.alpha = currentAlpha;
		positionCard(viewW, viewH, invVis * invVis * invVis * 12.0 + nudgeX);

		if (lastDanger) {
			dangerBorder.visible = true;
			dangerBorder.alpha = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(nowMs * DANGER_PULSE_RAD_PER_MS));
		} else if (lastHasActiveSpawn) {
			dangerBorder.visible = true; dangerBorder.alpha = 0.75;
		} else dangerBorder.visible = false;
	}

	function scanAndRender(hx:Float, hy:Float, runtime:FloorRuntime, highlights:PropHighlight):Int {
		var ringThreshold = wasShown ? RING_NEAR_EXIT : RING_NEAR_ENTER;
		var propThreshold = wasShown ? PROP_NEAR_EXIT : PROP_NEAR_ENTER;
		var minBound = HUGE_DIST;
		var groupMap = new Map<String, ThreatItem>();
		var groups:Array<ThreatItem> = [];
		var totalNearby = 0;

		for (i in 0...runtime.zoneCount) {
			var r = runtime.r[i];
			var d = distTo(hx, hy, runtime.x[i], runtime.y[i]);
			var reach = r + ringThreshold;
			minBound = min3(minBound, Math.abs(d - reach), Math.abs(d - r));
			if (d > reach) continue;
			totalNearby++;

			var edge = d - r; var inside = edge <= 0.0;
			var st = runtime.status[i]; var zf = runtime.flags[i]; var eff = runtime.effect[i]; var liveSp = runtime.liveSpawns[i];
			var summary = runtime.hazards[i].outcome.summary;
			var isAllHero = (zf & FloorRuntime.ZF_ALL_HERO) != 0;
			var isSpawn = liveSp > 0 || (zf & FloorRuntime.ZF_SPAWN_TEXT) != 0;
			var inDanger = inside && (st == FloorRuntime.STATUS_ARMED || (st == FloorRuntime.STATUS_SPAWNED_ALIVE && !isSpawn));

			var chipKind = CHIP_ARMED; var chipText = "ARMED";
			if (inDanger) { chipKind = CHIP_STEP_OFF; chipText = "STEP OFF!"; }
			else if (st == FloorRuntime.STATUS_SPAWNED_ALIVE) {
				chipKind = isSpawn ? CHIP_SPAWNED : CHIP_FIRING;
				chipText = liveSp > 0 ? (liveSp + " ALIVE") : (isSpawn ? "SPAWNED" : "FIRING!");
			} else if (st == FloorRuntime.STATUS_TRIGGERED) {
				chipKind = CHIP_CLEARED;
				chipText = isSpawn ? "CLEARED" : (eff == EffectKind.GATE && (zf & FloorRuntime.ZF_OPENS_GATE) != 0 ? "OPENED"
					: (eff == EffectKind.DISARM ? "SAFE" : "CLEARED"));
			}

			addOrMerge(groupMap, groups, "R|" + st + "|" + chipKind + "|" + (isAllHero ? "A" : "S") + "|" + summary, false, inDanger, st, eff,
				edge < 0.0 ? 0.0 : edge, liveSp, isAllHero ? "Floor Ring (All Hero)" : "Floor Ring", summary, chipText, chipKind);
		}

		for (i in 0...highlights.entries.length) {
			var p:TrackedProp = highlights.entries[i];
			if (!PropHighlight.isAliveProp(p.npc) || !p.npc.hasPosition) continue;
			var d = distTo(hx, hy, p.npc.positionX, p.npc.positionY);
			minBound = min3(minBound, Math.abs(d - propThreshold), Math.abs(d - PROP_DANGER_DIST));
			if (d > propThreshold) continue;
			totalNearby++;
			var cause = p.hazard.cause; var out = p.hazard.outcome;
			var hitFired = cause.isHitProp() && PropHighlight.isDamaged(p);
			var st = hitFired ? FloorRuntime.STATUS_SPAWNED_ALIVE : FloorRuntime.STATUS_ARMED;
			var inDanger = !hitFired && d <= PROP_DANGER_DIST;
			var chipKind = hitFired ? CHIP_SPAWNED : (inDanger ? CHIP_AVOID_PROP : CHIP_ARMED);
			var chipText = hitFired ? "SPAWNED" : (inDanger ? (cause.isHitProp() ? "DON'T HIT" : "NO BREAK") : "ARMED");
			addOrMerge(groupMap, groups, "P|" + st + "|" + chipKind + "|" + cause.propName + "|" + out.summary, true, inDanger, st, out.effect, d, 0,
				cause.propName + (cause.isHitProp() ? " (Hit)" : " (Break)"), out.summary, chipText, chipKind);
		}

		for (i in 0...highlights.recentBroken.length) {
			var bp:BrokenProp = highlights.recentBroken[i];
			var d = distTo(hx, hy, bp.x, bp.y);
			var bBroken = Math.abs(d - propThreshold);
			if (bBroken < minBound) minBound = bBroken;
			if (d > propThreshold) continue;
			totalNearby++;
			var out = bp.hazard.outcome; var propName = bp.hazard.cause.propName;
			addOrMerge(groupMap, groups, "B|" + propName + "|" + out.summary, true, false, FloorRuntime.STATUS_SPAWNED_ALIVE, out.effect, d, 0,
				propName + " (Broken)", out.summary, out.isSpawnText() ? "SPAWNED" : "BROKEN", CHIP_SPAWNED);
		}

		runtime.commitHudBubble(hx, hy, minBound);
		if (groups.length > 0) { sortItems(groups); renderCard(groups, totalNearby); }
		return totalNearby;
	}

	static function distTo(ax:Float, ay:Float, bx:Float, by:Float):Float { var dx = ax - bx; var dy = ay - by; return Math.sqrt(dx * dx + dy * dy); }
	static function min3(a:Float, b:Float, c:Float):Float { var m = b < a ? b : a; return c < m ? c : m; }

	static function addOrMerge(groupMap:Map<String, ThreatItem>, groups:Array<ThreatItem>, key:String, isProp:Bool, inDanger:Bool, st:Int, eff:Int,
			dist:Float, liveSp:Int, sourceLabel:String, summary:String, chipText:String, chipKind:Int):Void {
		var existing:Null<ThreatItem> = groupMap.get(key);
		if (existing == null) {
			var item = new ThreatItem(isProp, inDanger, st, eff, dist, liveSp, sourceLabel, condenseOutcome(summary), chipText, chipKind, key);
			groupMap.set(key, item); groups.push(item);
			return;
		}
		var ex:ThreatItem = existing;
		ex.count = ex.count + 1; ex.liveSpawns = ex.liveSpawns + liveSp;
		if (inDanger) ex.inDanger = true;
		if (dist < ex.dist) ex.dist = dist;
		if (ex.chipKind == CHIP_SPAWNED && ex.liveSpawns > 0) ex.chipText = ex.liveSpawns + " ALIVE";
	}

	function fadeOut(dt:Int, viewW:Float, viewH:Float):Void {
		if (visT <= 0.0) { root.visible = false; dangerBorder.visible = false; onsetFlash.visible = false; return; }
		visT = Math.max(0.0, visT - dt * VIS_OUT_SPEED);
		currentAlpha = visT * visT * targetAlpha;
		root.alpha = currentAlpha;
		var invVis = 1.0 - visT;
		positionCard(viewW, viewH, invVis * invVis * invVis * 12.0);
		if (visT <= 0.0) { root.visible = false; dangerBorder.visible = false; onsetFlash.visible = false; }
	}

	function positionCard(viewW:Float, viewH:Float, slideOffset:Float):Void {
		if (viewW <= 0 || viewH <= 0) return;
		root.x = Math.round(Math.max(EDGE_MARGIN, viewW - CARD_WIDTH - RIGHT_MARGIN + slideOffset));
		root.y = Math.round(Math.min(ANCHOR_Y, Math.max(EDGE_MARGIN, viewH - lastCardHeight - 120.0)));
	}

	function setAlertIconActive(active:Bool):Void {
		if (alertIcon == null) return;
		alertIcon.visible = active;
		if (active && !alertIconPlaying) { alertIcon.play(); alertIconPlaying = true; }
		else if (!active && alertIconPlaying) { alertIcon.gotoAndStop(1); alertIconPlaying = false; }
	}

	function renderCard(groups:Array<ThreatItem>, totalNearby:Int):Void {
		var visibleCount = groups.length > MAX_ROWS ? MAX_ROWS : groups.length;
		var extraCount = groups.length - visibleCount;

		var hasRingDanger = false; var hasPropDanger = false; var hasActiveSpawn = false; var allCleared = true;
		for (i in 0...groups.length) {
			var g:ThreatItem = groups[i];
			if (g.runtimeState != FloorRuntime.STATUS_TRIGGERED) allCleared = false;
			if (g.runtimeState == FloorRuntime.STATUS_SPAWNED_ALIVE) hasActiveSpawn = true;
			if (g.inDanger) { if (g.isProp) hasPropDanger = true; else hasRingDanger = true; }
		}
		var hasDanger = hasRingDanger || hasPropDanger;
		var cs = hasRingDanger ? 4 : (hasPropDanger ? 3 : (allCleared ? 2 : (hasActiveSpawn ? 1 : 0)));

		lastDanger = hasDanger; lastHasActiveSpawn = hasActiveSpawn;
		targetAlpha = hasDanger ? 1.0 : (allCleared ? 0.62 : 0.95);

		var headerText = if (hasRingDanger && hasPropDanger) "WATCH OUT!";
			else if (cs == 4) "STEPPING ON TRAP!";
			else if (cs == 3) "TRAP OBJECT NEAR!";
			else if (cs == 2) "TRAP CLEARED";
			else if (cs == 1) "TRAP TRIGGERED";
			else (totalNearby > 1 ? (totalNearby + " TRAPS AHEAD") : "TRAP AHEAD");

		var contentH = visibleCount * ROW_H + (visibleCount > 1 ? (visibleCount - 1) * ROW_GAP : 0) + (extraCount > 0 ? FOOTER_H + 2 : 0);
		var cardH = Math.max(104.0, HEADER_H + 8 + contentH + PAD_BOTTOM);
		lastCardHeight = cardH;

		setAlertIconActive(hasDanger);
		headerLabel.x = (alertIcon != null && hasDanger) ? 34 : 18;
		fitText(headerLabel, headerText, CARD_HDR_COL[cs], CARD_WIDTH - headerLabel.x - 90);
		setFieldText(pillLabel, CARD_PILL[cs], allCleared ? 0xC8B294 : 0xFFFFFF);

		var bg = bgShape.graphics; bg.clear();
		fillSolidRect(bg, 3, PANEL_TOP + 3, CARD_WIDTH, cardH - PANEL_TOP, 10, COL_SHADOW, 0.50, 0, 0, 0);

		if (panelBase != null && panelBounds != null) {
			fitRect(panelBase, panelBounds, 0.0, PANEL_TOP, CARD_WIDTH, cardH - PANEL_TOP);
			chromeLayer.alpha = allCleared ? 0.80 : 1.0;
		} else {
			fillGrad3(bg, 0, PANEL_TOP, CARD_WIDTH, cardH - PANEL_TOP, 10, CARD_FRAME_0[cs], CARD_FRAME_1[cs], CARD_FRAME_2[cs], 3.0,
				hasDanger ? COL_INK_DANGER : COL_INK_WOOD, 1.0);
		}

		var pg = pillShape.graphics; pg.clear();
		if (bannerClip != null && bannerBounds != null) {
			fitRect(bannerClip, bannerBounds, -10.0, 0.0, CARD_WIDTH + 20.0, HEADER_H + 3.0);
			bannerLayer.alpha = allCleared ? 0.68 : 1.0;
		} else {
			fillGrad2(pg, 2, 2, CARD_WIDTH - 4, HEADER_H - 2, 7, CARD_HDR_0[cs], CARD_HDR_1[cs], 0.98, 1.4, hasDanger ? COL_INK_DANGER : COL_GOLD_RIM, 0.90);
		}
		fillGrad2(pg, CARD_WIDTH - 86, 9, 68, 16, 5, CARD_PILL_0[cs], CARD_PILL_1[cs], 0.98, 1.2,
			hasDanger ? COL_INK_DANGER : (allCleared ? 0x523E29 : 0xC79844), 0.95);

		var db = dangerBorder.graphics; db.clear();
		if (hasDanger || hasActiveSpawn) {
			db.lineStyle(hasDanger ? 2.5 : 2.0, hasDanger ? 0xFF3333 : 0xE69C24, 1.0);
			db.drawRoundRect(1, PANEL_TOP + 1, CARD_WIDTH - 2, cardH - PANEL_TOP - 2, 9, 9);
		}
		var fl = onsetFlash.graphics; fl.clear();
		if (hasDanger) { fl.lineStyle(2.0, 0xFFD24C, 1.0); fl.drawRoundRect(3, PANEL_TOP + 3, CARD_WIDTH - 6, cardH - PANEL_TOP - 6, 8, 8); }

		var rg = rowsShape.graphics; rg.clear();
		var bdg = badgesShape.graphics; bdg.clear();
		if (hasDanger && panelBase != null)
			fillSolidRect(rg, 8, PANEL_TOP + 6, CARD_WIDTH - 16, cardH - PANEL_TOP - 12, 6, 0x7A0909, 0.24, 0, 0, 0);

		for (i in 0...MAX_ROWS) {
			var rv:RowView = rowViews[i];
			if (i >= visibleCount) {
				rv.outcome.visible = false; rv.source.visible = false; rv.chip.visible = false; rv.badgeRoot.visible = false;
				continue;
			}
			var item:ThreatItem = groups[i];
			var rowY = HEADER_H + 8 + i * (ROW_H + ROW_GAP);
			var cleared = item.runtimeState == FloorRuntime.STATUS_TRIGGERED;
			var spawned = item.runtimeState == FloorRuntime.STATUS_SPAWNED_ALIVE;
			var isBoss = EffectKind.isBoss(item.effect);
			var rowAlpha = (cleared && !allCleared) ? 0.56 : 1.0;

			if (item.inDanger) fillGrad2(rg, PAD_X, rowY, CARD_WIDTH - PAD_X * 2, ROW_H, 6, 0x6B1510, 0x420B07, 0.84, 1.2, 0xC93024, 0.90);
			else if (cleared) fillSolidRect(rg, PAD_X, rowY, CARD_WIDTH - PAD_X * 2, ROW_H, 6, 0x1E120A, 0.50, 1.0, 0x423020, 0.65);
			else fillSolidRect(rg, PAD_X, rowY, CARD_WIDTH - PAD_X * 2, ROW_H, 6, 0x1C0C04, 0.64, 1.0, 0x120702, 0.85);

			var tierCol = Tiers.of(item.effect).color;
			var stripeCol = cleared ? COL_BRONZE_DARK : (isBoss ? Tiers.COLOR_BOSS_ACCENT : (item.isProp ? PropHighlight.GLOW_COLOR : tierCol));
			fillSolidRect(rg, PAD_X + 2, rowY + 5, 3, ROW_H - 10, 2, stripeCol, cleared ? 0.55 : 0.96, 0, 0, 0);

			var slotIdx = cleared ? 0 : (isBoss ? 2 : ((item.inDanger || item.isProp || item.effect >= EffectKind.AMBUSH || spawned) ? 1 : 0));
			var iconIdx = iconForItem(item, cleared, isBoss);
			var hasNativeBadge = showRowBadge(rv, rowY, rowAlpha, slotIdx, iconIdx);
			if (!hasNativeBadge) {
				fillSolidRect(bdg, 19.0, rowY + 6.0, 26, 26, 5, 0x1A0B04, 0.92 * rowAlpha, 1.2, cleared ? 0x4D3824 : stripeCol, rowAlpha);
				bdg.lineStyle(0, 0, 0); bdg.beginFill(cleared ? 0xB59C7A : stripeCol, 0.95 * rowAlpha); bdg.drawCircle(32.0, rowY + 19.0, 5.5); bdg.endFill();
			}

			var ck = item.chipKind;
			fillGrad2(rg, CARD_WIDTH - PAD_X - 78, rowY + 9, 74, 20, 5, CHIP_TOP[ck], CHIP_BOT[ck], 0.98 * rowAlpha, 1.1, CHIP_RIM[ck], 0.95 * rowAlpha);

			rv.outcome.visible = true; rv.source.visible = true; rv.chip.visible = true;
			rv.outcome.y = rowY + 4; rv.source.y = rowY + 20; rv.chip.y = rowY + 11;
			rv.outcome.alpha = rowAlpha; rv.source.alpha = rowAlpha; rv.chip.alpha = rowAlpha;
			fitText(rv.outcome, item.outcome, cleared ? 0xB59C7A : (isBoss ? 0xFFCC00 : 0xFFF3D6), 186);
			fitText(rv.source, (item.count > 1 ? item.count + "x " : "") + item.sourceLabel, cleared ? 0x8D775C : (item.isProp ? 0xE6A199 : 0xD6BA92), 186);
			setFieldText(rv.chip, item.chipText, CHIP_TEXT[ck]);
		}

		moreLabel.visible = extraCount > 0;
		if (extraCount > 0) {
			moreLabel.y = HEADER_H + 8 + visibleCount * (ROW_H + ROW_GAP);
			setFieldText(moreLabel, "+" + extraCount + " more nearby", 0xD4B88A);
		}
	}

	static function iconForItem(item:ThreatItem, cleared:Bool, isBoss:Bool):Int {
		if (cleared) return ICON_CLEARED;
		if (isBoss) return ICON_BOSS;
		if (item.isProp) return ICON_PROP;
		if (item.effect == EffectKind.AMBUSH) return ICON_AMBUSH;
		if (item.effect == EffectKind.TRAP) return ICON_TRAP;
		if (item.effect == EffectKind.GATE) return ICON_GATE;
		return ICON_DISARM;
	}

	static function showRowBadge(rv:RowView, rowY:Float, alpha:Float, slotIdx:Int, iconIdx:Int):Bool {
		rv.badgeRoot.y = rowY + ROW_H * 0.5;
		rv.badgeRoot.alpha = alpha;
		var gotSlot = false;
		for (si in 0...rv.slots.length) {
			var sl = rv.slots[si];
			if (sl != null) { var on = si == slotIdx; sl.visible = on; if (on) gotSlot = true; }
		}
		var gotIcon = false;
		for (ii in 0...rv.icons.length) {
			var ic = rv.icons[ii];
			if (ic != null) { var on = ii == iconIdx; ic.visible = on; if (on) gotIcon = true; }
		}
		rv.badgeRoot.visible = gotSlot || gotIcon;
		return gotSlot && gotIcon;
	}

	function fillGrad2(g:Graphics, x:Float, y:Float, w:Float, h:Float, r:Float, top:UInt, bot:UInt, a:Float, sw:Float, sc:UInt, sa:Float):Void {
		cols2[0] = top; cols2[1] = bot; alphas2[0] = a; alphas2[1] = a;
		g.lineStyle(sw, sc, sa);
		gradMatrix.createGradientBox(w, h, Math.PI * 0.5, x, y);
		g.beginGradientFill(GradientType.LINEAR, cols2, alphas2, RATIOS_2, gradMatrix);
		g.drawRoundRect(x, y, w, h, r, r); g.endFill();
	}

	function fillGrad3(g:Graphics, x:Float, y:Float, w:Float, h:Float, r:Float, c0:UInt, c1:UInt, c2:UInt, sw:Float, sc:UInt, sa:Float):Void {
		cols3[0] = c0; cols3[1] = c1; cols3[2] = c2;
		g.lineStyle(sw, sc, sa);
		gradMatrix.createGradientBox(w, h, Math.PI * 0.5, x, y);
		g.beginGradientFill(GradientType.LINEAR, cols3, ALPHAS_3, RATIOS_3, gradMatrix);
		g.drawRoundRect(x, y, w, h, r, r); g.endFill();
	}

	static function fillSolidRect(g:Graphics, x:Float, y:Float, w:Float, h:Float, r:Float, col:UInt, a:Float, sw:Float, sc:UInt, sa:Float):Void {
		g.lineStyle(sw, sc, sa); g.beginFill(col, a); g.drawRoundRect(x, y, w, h, r, r); g.endFill();
	}

	static function makeLayer(filter:Null<GlowFilter>):Sprite {
		var s = new Sprite(); s.mouseEnabled = false; s.mouseChildren = false;
		if (filter != null) s.filters = [filter];
		return s;
	}

	static function sortItems(items:Array<ThreatItem>):Void {
		for (i in 1...items.length) {
			var cur:ThreatItem = items[i]; var j = i - 1;
			while (j >= 0 && compareItems(items[j], cur) > 0) { items[j + 1] = items[j]; j--; }
			items[j + 1] = cur;
		}
	}

	static function compareItems(a:ThreatItem, b:ThreatItem):Int {
		if (a.inDanger != b.inDanger) return a.inDanger ? -1 : 1;
		var aCleared = a.runtimeState == FloorRuntime.STATUS_TRIGGERED;
		var bCleared = b.runtimeState == FloorRuntime.STATUS_TRIGGERED;
		if (aCleared != bCleared) return aCleared ? 1 : -1;
		if (a.runtimeState != b.runtimeState) return a.runtimeState - b.runtimeState;
		if (a.effect != b.effect) return b.effect - a.effect;
		var diff = a.dist - b.dist;
		if (Math.abs(diff) > 12.0) return diff < 0 ? -1 : 1;
		return a.key < b.key ? -1 : (a.key > b.key ? 1 : 0);
	}

	static function condenseOutcome(summary:String):String {
		if (summary == null) return "Trap Trigger";
		var s = StringTools.startsWith(summary, "Spawns ") ? summary.substr(7) : summary;
		return StringTools.startsWith(s, "Mini-Boss: ") ? ("BOSS: " + s.substr(11)) : s;
	}

	function makeField(isTitle:Bool, size:Int, color:UInt, width:Float, align:TextFormatAlign, x:Float, y:Float):TextField {
		var tf = new TextField();
		tf.selectable = false; tf.mouseEnabled = false; tf.tabEnabled = false; tf.multiline = false; tf.wordWrap = false;
		tf.width = width; tf.height = size + 8; tf.x = x; tf.y = y;
		reformat(tf, isTitle, size, color, align, false);
		return tf;
	}

	function reformat(tf:TextField, isTitle:Bool, size:Int, fallbackColor:UInt, align:TextFormatAlign, keepColor:Bool):Void {
		var col:UInt = keepColor && tf.defaultTextFormat != null && tf.defaultTextFormat.color != null ? tf.defaultTextFormat.color : fallbackColor;
		tf.embedFonts = embedded;
		var fmt = new TextFormat(isTitle ? titleFont : bodyFont, size, col, null, null, null, null, null, align);
		tf.defaultTextFormat = fmt;
		if (!keepColor || (tf.text != null && tf.text.length > 0)) tf.setTextFormat(fmt);
	}

	function setFieldText(tf:TextField, text:String, color:UInt):Void {
		var fmt = tf.defaultTextFormat;
		if (fmt != null) { fmt.color = color; tf.defaultTextFormat = fmt; }
		tf.text = text;
		if (fmt != null) tf.setTextFormat(fmt);
	}

	function fitText(tf:TextField, raw:String, color:UInt, maxWidth:Float):Void {
		setFieldText(tf, raw, color);
		if (tf.textWidth <= maxWidth - 4 || raw.length <= 4) return;
		var lo = 3; var hi = raw.length - 1;
		while (lo < hi) {
			var mid = (lo + hi + 1) >> 1;
			setFieldText(tf, raw.substr(0, mid) + "...", color);
			if (tf.textWidth <= maxWidth - 4) lo = mid; else hi = mid - 1;
		}
		setFieldText(tf, raw.substr(0, lo) + "...", color);
	}
}

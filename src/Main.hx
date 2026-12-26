package mods.proximity_circle;

import actor.ActorGameObject;
import brain.gameObject.GameObject;
import brain.sceneGraph.SceneGraphManager;
import brain.starling.StarlingLayer;
import brain.starling.StarlingLayerManager;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.NPCGameObject;
import facade.DBFacade;
import modding.ModSubscription;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.api.Mod;
import mods.api.Subscription;
import mods.api.dungeon.Floor;
import mods.api.dungeon.Hero;
import mods.api.dungeon.Monster;
import mods.api.dungeon.Tile;
import mods.proximity_circle.Ring;
import mods.proximity_circle.ui.Circles;
import mods.proximity_circle.ui.PropHighlight;
import mods.proximity_circle.ui.TrapHud;
import openfl.Lib;
import openfl.events.Event;

private class TargetWatch {
	public var hazard:Hazard; public var expectedActive:Int; public var initialActive:Int; public var lastActive:Int;
	public function new(hazard:Hazard, expectedActive:Int, initialActive:Int) {
		this.hazard = hazard; this.expectedActive = expectedActive; this.initialActive = initialActive; this.lastActive = initialActive;
	}
}

/** Event-driven mod coordinator with stable `Hazard` identity (zero index remapping across secret-room reveals). */
class Main extends Mod {
	static final STARLING_RING_LAYER:Int = 12; static final FALLBACK_RING_LAYER:Int = 70;
	static final MAX_WAIT_FRAMES:Int = 300; static final TOGGLE_KEY:UInt = 82; static final HIDDEN_TRACK_INTERVAL_MS:Int = 250;
	static final TILES_FIELD:String = "DistributedDungeonFloor.tiles";
	static final TRIGGER_STATE_FIELD:String = "DistributedNPCGameObject.remoteTriggerState";
	static final HIT_POINTS_FIELD:String = "DistributedNPCGameObject.hitPoints";
	static final TARGET_TOLERANCE:Float = 0.5; static final SPAWN_RADIUS_SQ:Float = 16900.0; static final SPAWN_HERO_MARGIN:Float = 90.0;

	var ctx:Context; var rings:Circles; var highlights:PropHighlight; var hud:Null<TrapHud> = null;
	var currentFloor:Null<Floor> = null; var waitFrames:Int = -1; var currentGame:Null<DistributedDungeonFloor> = null;
	var visible:Bool = true; var hasBuiltFloor:Bool = false; var builtFloorId:UInt = 0;
	var frameHooked:Bool = false; var overlayLayerWarned:Bool = false; var ringsDirty:Bool = false; var lastHiddenTrackMs:Int = 0;

	var hazards:Array<Hazard> = []; var ringCount:Int = 0;
	var remoteHeroes:Array<Hero> = []; var heroX:Array<Float> = [0.0, 0.0, 0.0, 0.0]; var heroY:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	var spawnByNpc:Map<Int, Hazard> = new Map(); var targetsByNpc:Map<Int, Array<TargetWatch>> = new Map();
	var cachedAnalysis:Null<LibraryAnalysis> = null; var npcLookup:Null<NpcLookup> = null; var cachedGmJson:Dynamic = null;
	var subscriptions:Array<Subscription> = []; var coreSubscriptions:Array<ModSubscription> = []; var frameListener:Event->Void;

	override public function init(context:Context):Void {
		ctx = context; rings = new Circles(); highlights = new PropHighlight(); frameListener = onFrame;
		subscriptions.push(ctx.keys.action("toggle", "Show or hide", "Shows or hides proximity rings, trap object markers, and the Trap HUD.", TOGGLE_KEY)
			.onPress(function() {
				visible = !visible; rings.setVisible(visible); highlights.setVisible(visible);
				if (!visible) { if (hud != null) hud.reset(); } else {
					ringsDirty = true;
					if (currentGame != null && !currentGame.isDestroyed) {
						var nowMs = Lib.getTimer(); stepRings(nowMs, currentGame); rings.syncStates(nowMs, hazards, ringCount, true); ringsDirty = false;
					}
				}
				syncListener();
			}));
		subscriptions.push(ctx.onFloorEnter(function(floor:Floor) { removeMarkers(); currentFloor = floor; waitFrames = 0; syncListener(); }));
		subscriptions.push(ctx.onFloorExit(function(_:Floor) leaveFloor()));
		subscriptions.push(ctx.onTownEnter(function() { leaveFloor(); cachedAnalysis = null; }));
		subscriptions.push(ctx.onHeroSpawned(onHeroSpawned));
		subscriptions.push(ctx.onHeroDespawned(onHeroDespawned));
		subscriptions.push(ctx.onMonsterDespawned(function(m:Monster) { if (m != null && dropSpawn((m.id : Int), Lib.getTimer())) syncListener(); }));
		coreSubscriptions.push(ctx.core.onFieldReceived(onFieldReceived));
		coreSubscriptions.push(ctx.core.onObjectReady(onObjectReady));
		coreSubscriptions.push(ctx.core.onObjectGone(onObjectGone));
	}

	override public function ready(context:Context):Void {
		if (sceneGraph() == null) throw "the game's scene graph is missing (facade.sceneGraphManager): the rings cannot be placed";
		if (hud == null && ctx.overlay != null) hud = new TrapHud(ctx);
	}

	override public function dispose():Void {
		leaveFloor(); if (hud != null) { hud.dispose(); hud = null; }
		cachedAnalysis = null; npcLookup = null; cachedGmJson = null;
		for (i in 0...subscriptions.length) subscriptions[i].cancel(); subscriptions.resize(0);
		for (i in 0...coreSubscriptions.length) coreSubscriptions[i].cancel(); coreSubscriptions.resize(0);
	}

	function leaveFloor():Void { currentFloor = null; waitFrames = -1; removeMarkers(); syncListener(); }

	function onHeroSpawned(hero:Hero):Void {
		if (hero == null || hero.local) return;
		for (i in 0...remoteHeroes.length) if (remoteHeroes[i].id == hero.id) return;
		remoteHeroes.push(hero);
	}

	function onHeroDespawned(hero:Hero):Void {
		if (hero == null || hero.local) return;
		var i = remoteHeroes.length - 1;
		while (i >= 0) { if (remoteHeroes[i].id == hero.id) remoteHeroes.splice(i, 1); i--; }
	}

	function onFieldReceived(object:GameObject, _:UInt, fieldName:String):Void {
		if (object == null) return;
		if (fieldName == TILES_FIELD) {
			if (currentFloor != null && object.id == currentFloor.id) { waitFrames = 0; syncListener(); }
			return;
		}
		var npc = Std.downcast(object, NPCGameObject);
		if (npc == null) return;
		if (fieldName == TRIGGER_STATE_FIELD) onTargetTriggerChanged(npc, Lib.getTimer());
		else if (fieldName == HIT_POINTS_FIELD) {
			var npcId:Int = (npc.id : Int); var nowMs = Lib.getTimer();
			if (highlights != null) highlights.onPropHitPoints(npcId, nowMs);
			if (npc.hitPoints <= 0 || npc.isDead()) dropSpawn(npcId, nowMs);
			syncListener();
		}
	}

	function onObjectReady(object:GameObject):Void {
		if (currentFloor == null || object == null) return;
		var npc = Std.downcast(object, NPCGameObject);
		if (npc == null) return;
		var facade = ctx == null ? null : ctx.core.facade;
		if (facade != null) observeNpc(npc, ensureNpcLookup(facade), true, currentGame);
		if (highlights != null && highlights.tryTrack(npc, hazards, ringCount)) syncListener();
	}

	function onObjectGone(object:GameObject):Void {
		if (object == null) return;
		var nowMs = Lib.getTimer();
		if (highlights != null) highlights.untrack(object.id, nowMs);
		onActorGone(object.id, nowMs); syncListener();
	}

	function removeMarkers():Void {
		currentGame = null; hasBuiltFloor = false; builtFloorId = 0; ringCount = 0; ringsDirty = false;
		hazards.resize(0); remoteHeroes.resize(0); spawnByNpc = new Map(); targetsByNpc = new Map();
		if (hud != null) hud.reset();
		if (highlights != null) highlights.clear();
		if (rings != null) { rings.clear(); var layers = sceneGraph(); if (layers != null) layers.removeChild(rings.shape); }
	}

	function hasBrokenMemory(nowMs:Int):Bool {
		for (i in ringCount...hazards.length) if (hazards[i].isBrokenMemory(nowMs)) return true;
		return false;
	}

	function syncListener():Void {
		if (ctx == null || ctx.overlay == null || frameListener == null || highlights == null) return;
		var onFloor = currentGame != null && !currentGame.isDestroyed;
		var needsFrame = waitFrames >= 0 || (onFloor && (ringCount > 0 || highlights.hasActive() || hasBrokenMemory(Lib.getTimer())))
			|| (hud != null && hud.isAnimating());
		if (needsFrame == frameHooked) return;
		frameHooked = needsFrame;
		if (needsFrame) ctx.overlay.addEventListener(Event.ENTER_FRAME, frameListener);
		else ctx.overlay.removeEventListener(Event.ENTER_FRAME, frameListener);
	}

	function onFrame(_:Event):Void {
		if (waitFrames >= 0 && currentFloor != null) {
			if (buildFloor(currentFloor)) waitFrames = -1;
			else {
				waitFrames = waitFrames + 1;
				if (waitFrames > MAX_WAIT_FRAMES) {
					ctx.log("Proximity Circle: the game gave no data for floor " + currentFloor.map + " in time; no rings on it.");
					currentFloor = null; waitFrames = -1;
				}
			}
		}
		var nowMs = Lib.getTimer();
		if (visible) {
			var facade = ctx.core.facade;
			if (stepRings(nowMs, currentGame)) ringsDirty = true;
			if (rings.needsRebuild(ringCount)) waitFrames = 0;
			else if (ringsDirty || rings.needsPulse()) { rings.syncStates(nowMs, hazards, ringCount, ringsDirty); ringsDirty = false; }
			if (highlights.hasActive()) highlights.update(nowMs, facade == null ? null : facade.camera, currentGame);
			if (hud != null) hud.update(nowMs, ctx.viewWidth, ctx.viewHeight, facade, currentGame, true, hazards);
		} else if (currentGame != null && nowMs - lastHiddenTrackMs >= HIDDEN_TRACK_INTERVAL_MS) {
			lastHiddenTrackMs = nowMs; if (stepRings(nowMs, currentGame)) ringsDirty = true;
		}
		syncListener();
	}

	function buildFloor(floor:Floor):Bool {
		var facade = ctx.core.facade;
		var objMgr = facade == null ? null : facade.gameObjectManager;
		var game = objMgr == null ? null : Std.downcast(objMgr.getReferenceFromId(floor.id), DistributedDungeonFloor);
		var layers = sceneGraph();
		if (game == null || game.isDestroyed || layers == null) return false;
		var tileFactory = game.dungeonFloorFactory == null ? null : game.dungeonFloorFactory.tileFactory;
		if (tileFactory == null) return false;
		var libraryJson:Dynamic = @:privateAccess tileFactory.mTileLibraryJson;
		if (libraryJson == null || libraryJson.LETiles == null) return false;
		var layerMgr:Null<StarlingLayerManager> = facade == null ? null : facade.starlingLayerManager;
		if (layerMgr != null && !layerMgr.isReady()) return false;

		var starlingFloor = ringStarlingLayer(layerMgr); var lookup = ensureNpcLookup(facade);
		var analysis = cachedAnalysis;
		if (analysis == null || analysis.json != libraryJson) { analysis = Ring.prepareLibrary(libraryJson); cachedAnalysis = analysis; }

		var tiles:Array<TileInfo> = []; var floorTiles:Array<Tile> = floor.tiles;
		for (i in 0...floorTiles.length) tiles.push(new TileInfo(floorTiles[i].id, floorTiles[i].x, floorTiles[i].y));

		var isSameFloor = hasBuiltFloor && builtFloorId == floor.id;
		currentGame = game; hasBuiltFloor = true; builtFloorId = floor.id;
		hazards = Ring.buildFloor(tiles, analysis, lookup, isSameFloor ? hazards : null);
		ringCount = 0; while (ringCount < hazards.length && !hazards[ringCount].isProp) ringCount++;
		if (!isSameFloor) { spawnByNpc = new Map(); targetsByNpc = new Map(); }

		layers.removeChild(rings.shape); rings.build(hazards, ringCount, starlingFloor); rings.setVisible(visible);
		if (starlingFloor == null && ringCount > 0) layers.addChild(rings.shape, FALLBACK_RING_LAYER);

		var overlayLayer = layerMgr == null ? null : layerMgr.starlingOverlayLayer;
		if (isSameFloor) highlights.onFloorReload(visible, overlayLayer) else highlights.resetForFloor(visible, overlayLayer);

		if (game.remoteActors != null) {
			var actors:Array<Dynamic> = Dictionaries.values(game.remoteActors);
			for (i in 0...actors.length) {
				var npc = Std.downcast(actors[i], NPCGameObject);
				if (npc != null) { observeNpc(npc, lookup, false, game); highlights.tryTrack(npc, hazards, ringCount); }
			}
		}
		ringsDirty = true;
		if (isSameFloor && visible) { rings.syncStates(Lib.getTimer(), hazards, ringCount, true); ringsDirty = false; }
		ctx.log("Proximity Circle: " + ringCount + " ring(s), " + (hazards.length - ringCount) + " prop trap(s) on " + floor.map);
		return true;
	}

	function stepRings(nowMs:Int, game:Null<DistributedDungeonFloor>):Bool {
		if (game == null || game.isDestroyed || ringCount == 0) return false;
		var hCount = fillLiveHeroes(game); var changed = false;
		for (i in 0...ringCount) {
			var z:Hazard = hazards[i]; var insideCount = 0;
			for (k in 0...hCount) {
				var dx = heroX[k] - z.x; var dy = heroY[k] - z.y;
				if (dx * dx + dy * dy <= z.radiusSq) insideCount++;
			}
			var isIn = z.has(Hazard.HF_ALL_HERO) ? (hCount > 0 && insideCount == hCount) : (insideCount > 0);
			if (isIn != z.inside) { z.inside = isIn; changed = true; }
			if (isIn && !z.hadHero) { z.hadHero = true; z.enterMs = nowMs; changed = true; }
			if (z.recomputeStatus(nowMs)) changed = true;
		}
		return changed;
	}

	function observeNpc(npc:Null<NPCGameObject>, lookup:NpcLookup, allowSpawns:Bool, game:Null<DistributedDungeonFloor>):Void {
		if (npc == null || npc.isDestroyed || !npc.hasPosition || npc.actorData == null || ringCount == 0) return;
		var constant = npc.actorData.constant;
		if (constant == null) return;
		var npcId:Int = (npc.id : Int); var npcX = npc.positionX; var npcY = npc.positionY; var nowMs = Lib.getTimer();
		var meta = lookup.resolve(constant);
		var canClaim = allowSpawns && !npc.isDead() && npc.hitPoints > 0 && (meta.has(NpcMeta.MF_COMBATANT) || meta.has(NpcMeta.MF_CHEST)) && !spawnByNpc.exists(npcId);
		var hCount = canClaim ? fillLiveHeroes(game) : 0;
		var bestZone:Null<Hazard> = null; var bestDistSq:Float = SPAWN_RADIUS_SQ + 1.0;

		for (i in 0...ringCount) {
			var z:Hazard = hazards[i];
			for (ti in 0...z.targets.length) {
				var t:TargetRef = z.targets[ti];
				if (t.constant == constant && Math.abs(npcX - t.x) < TARGET_TOLERANCE && Math.abs(npcY - t.y) < TARGET_TOLERANCE) {
					var rawList = targetsByNpc.get(npcId); var dup = false;
					if (rawList != null) {
						var list:Array<TargetWatch> = rawList;
						for (wi in 0...list.length) if (list[wi].hazard == z) { dup = true; break; }
					}
					if (!dup) {
						var list:Array<TargetWatch> = rawList != null ? rawList : [];
						if (rawList == null) targetsByNpc.set(npcId, list);
						var initA = npc.triggerState ? 1 : 0; var expA = t.expectedActive > 0 ? 1 : 0;
						list.push(new TargetWatch(z, expA, initA));
						z.targetTotal = z.targetTotal + 1;
						if (initA == expA) z.targetMatched = z.targetMatched + 1;
						if (z.recomputeStatus(nowMs)) ringsDirty = true;
					}
					break;
				}
			}
			if (canClaim && z.generators.length > 0 && (z.hadHero || isHeroNear(hCount, z.x, z.y, z.radius + SPAWN_HERO_MARGIN))) {
				for (gi in 0...z.generators.length) {
					var g:SpawnRef = z.generators[gi];
					if (!spawnMatches(g.spawnConstant, constant, meta, lookup)) continue;
					var dx = npcX - g.x; var dy = npcY - g.y; var dSq = dx * dx + dy * dy;
					if (dSq <= SPAWN_RADIUS_SQ && dSq < bestDistSq) { bestDistSq = dSq; bestZone = z; }
				}
			}
		}

		if (bestZone != null) {
			spawnByNpc.set(npcId, bestZone);
			bestZone.hadSpawn = true; bestZone.liveSpawns = bestZone.liveSpawns + 1;
			bestZone.recomputeStatus(nowMs); ringsDirty = true;
		}
	}

	function onTargetTriggerChanged(npc:NPCGameObject, nowMs:Int):Void {
		var rawList = targetsByNpc.get((npc.id : Int));
		if (rawList == null) return;
		var list:Array<TargetWatch> = rawList;
		var nowA = npc.triggerState ? 1 : 0;
		for (i in 0...list.length) {
			var w:TargetWatch = list[i]; if (w.lastActive == nowA) continue;
			var z = w.hazard;
			if (w.lastActive == w.expectedActive && z.targetMatched > 0) z.targetMatched = z.targetMatched - 1;
			w.lastActive = nowA;
			if (nowA == w.expectedActive) z.targetMatched = z.targetMatched + 1;
			if (nowA != w.initialActive && nowA == w.expectedActive) { z.anyTransition = true; z.hadTarget = true; }
			if (z.recomputeStatus(nowMs)) ringsDirty = true;
		}
	}

	function dropSpawn(npcId:Int, nowMs:Int):Bool {
		var z = spawnByNpc.get(npcId);
		if (z == null) return false;
		spawnByNpc.remove(npcId);
		if (z.liveSpawns > 0) { z.liveSpawns = z.liveSpawns - 1; z.recomputeStatus(nowMs); }
		ringsDirty = true; return true;
	}

	function onActorGone(id:UInt, nowMs:Int):Void {
		var npcId:Int = (id : Int); dropSpawn(npcId, nowMs);
		var rawList = targetsByNpc.get(npcId);
		if (rawList == null) return;
		var list:Array<TargetWatch> = rawList;
		targetsByNpc.remove(npcId);
		for (i in 0...list.length) {
			var w:TargetWatch = list[i]; var z = w.hazard;
			if (z.targetTotal > 0) z.targetTotal = z.targetTotal - 1;
			if (w.lastActive == w.expectedActive && z.targetMatched > 0) z.targetMatched = z.targetMatched - 1;
			if (z.hadHero) z.hadTarget = true;
			if (z.recomputeStatus(nowMs)) ringsDirty = true;
		}
	}

	function fillLiveHeroes(game:Null<DistributedDungeonFloor>):Int {
		var count = 0;
		var owner = (game != null && !game.isDestroyed) ? game.activeOwnerAvatar : null;
		if (isLiveActor(owner)) { heroX[0] = owner.positionX; heroY[0] = owner.positionY; count = 1; }
		for (i in 0...remoteHeroes.length) {
			if (count >= 4) break;
			var h:Hero = remoteHeroes[i];
			if (h.hp > 0) { heroX[count] = h.x; heroY[count] = h.y; count++; }
		}
		return count;
	}

	function isHeroNear(hCount:Int, zx:Float, zy:Float, radius:Float):Bool {
		var rSq = radius * radius;
		for (i in 0...hCount) { var dx = heroX[i] - zx; var dy = heroY[i] - zy; if (dx * dx + dy * dy <= rSq) return true; }
		return false;
	}

	function ensureNpcLookup(facade:Null<DBFacade>):NpcLookup {
		var gmJson:Dynamic = (facade == null || facade.gameMaster == null) ? null : facade.gameMaster.mGameMasterJson;
		if (npcLookup == null || cachedGmJson != gmJson) { cachedGmJson = gmJson; npcLookup = NpcLookup.fromGameMasterJson(gmJson); }
		return npcLookup;
	}

	function sceneGraph():Null<SceneGraphManager> return (ctx == null || ctx.core.facade == null) ? null : ctx.core.facade.sceneGraphManager;

	function ringStarlingLayer(manager:Null<StarlingLayerManager>):Null<StarlingLayer> {
		if (manager == null) return null;
		var overlayFn:Dynamic = Reflect.field(manager, "overlayLayer"); var errText:Null<String> = null;
		if (overlayFn != null) {
			try {
				var layer = Std.downcast(Reflect.callMethod(manager, overlayFn, [STARLING_RING_LAYER, "proximityRings", null, false]), StarlingLayer);
				if (layer != null) return layer;
			} catch (err:Dynamic) errText = "failed (" + Std.string(err) + ")";
		}
		if (!overlayLayerWarned) {
			overlayLayerWarned = true;
			ctx.log("Proximity Circle: StarlingLayerManager.overlayLayer " + (errText == null ? "unavailable" : errText) + "; using OpenFL fallback.");
		}
		return null;
	}

	static function spawnMatches(expected:String, actual:String, meta:NpcMeta, lookup:NpcLookup):Bool {
		if (expected == actual) return true;
		if (meta.has(NpcMeta.MF_CHEST)) return false;
		var expRole = lookup.resolve(expected).roleMask;
		if (expRole == 0) return false;
		if ((meta.roleMask & expRole) != 0) return true;
		return (expRole & NpcMeta.ROLE_MINIBOSS) != 0 ? meta.has(NpcMeta.MF_BOSS) : (meta.roleMask == 0 && !meta.has(NpcMeta.MF_BOSS));
	}

	public static function isLiveActor(actor:Null<ActorGameObject>):Bool
		return actor != null && !actor.isDestroyed && !actor.isDead() && !actor.isInReviveState() && actor.hitPoints > 0 && actor.hasPosition;
}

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
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Ring;
import mods.proximity_circle.ui.Circles;
import mods.proximity_circle.ui.PropHighlight;
import mods.proximity_circle.ui.TrapHud;
import openfl.Lib;
import openfl.events.Event;

private class TargetWatch {
	public var zoneIdx:Int; public var npcId:Int; public var expectedActive:Int; public var initialActive:Int; public var lastActive:Int;
	public function new(zoneIdx:Int, npcId:Int, expectedActive:Int, initialActive:Int) {
		this.zoneIdx = zoneIdx; this.npcId = npcId; this.expectedActive = expectedActive;
		this.initialActive = initialActive; this.lastActive = initialActive;
	}
}

/** Event-driven coordinator: O(1) DRH network hooks (`remoteTriggerState`, `hitPoints`, `tiles`), `FloorRuntime`, rings, props, and HUD. */
class Main extends Mod {
	static final STARLING_RING_LAYER:Int = 12; static final FALLBACK_RING_LAYER:Int = 70;
	static final TILES_FIELD:String = "DistributedDungeonFloor.tiles";
	static final TRIGGER_STATE_FIELD:String = "DistributedNPCGameObject.remoteTriggerState";
	static final HIT_POINTS_FIELD:String = "DistributedNPCGameObject.hitPoints";
	static final TOGGLE_KEY:UInt = 82; static final HIDDEN_TRACK_INTERVAL_MS:Int = 250;
	static final TARGET_TOLERANCE:Float = 0.5; static final SPAWN_RADIUS_SQ:Float = 16900.0; static final SPAWN_HERO_MARGIN:Float = 90.0;

	var ctx:Context; var rings:Circles; var highlights:PropHighlight; var runtime:FloorRuntime;
	var hud:Null<TrapHud> = null; var state:FloorState<Floor>; var currentGame:Null<DistributedDungeonFloor> = null;
	var visible:Bool = true; var hasBuiltFloor:Bool = false; var builtFloorId:UInt = 0;
	var frameHooked:Bool = false; var overlayLayerWarned:Bool = false; var lastHiddenTrackMs:Int = 0;

	var tilesScratch:Array<TileInfo> = []; var remapScratch:Array<Int> = [];
	var remoteHeroes:Array<Hero> = []; var heroXScratch:Array<Float> = [0.0, 0.0, 0.0, 0.0]; var heroYScratch:Array<Float> = [0.0, 0.0, 0.0, 0.0]; var lastHeroSig:Int = 0;
	var spawnZoneByNpc:Map<Int, Int> = new Map();
	var targetWatches:Array<TargetWatch> = []; var targetHeadByNpc:Map<Int, Int> = new Map(); var targetNextByNpc:Array<Int> = [];
	var cachedAnalysis:Null<LibraryAnalysis> = null; var npcLookup:Null<NpcLookup> = null; var cachedGmJson:Dynamic = null;
	var subscriptions:Array<Subscription> = []; var coreSubscriptions:Array<ModSubscription> = []; var frameListener:Event->Void;

	override public function init(context:Context):Void {
		ctx = context; state = new FloorState<Floor>(); rings = new Circles(); highlights = new PropHighlight(); runtime = new FloorRuntime();
		frameListener = onFrame;
		subscriptions.push(ctx.keys.action("toggle", "Show or hide", "Shows or hides proximity rings, trap object markers, and the Trap HUD.", TOGGLE_KEY)
			.onPress(function() {
				visible = !visible; rings.setVisible(visible); highlights.setVisible(visible, runtime);
				if (!visible) { if (hud != null) hud.reset(); } else {
					runtime.touch(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD);
					if (currentGame != null && !currentGame.isDestroyed) {
						var nowMs = Lib.getTimer(); stepRuntime(nowMs, currentGame); rings.syncStates(nowMs, runtime);
					}
				}
				syncListener();
			}));
		subscriptions.push(ctx.onFloorEnter(enterFloor));
		subscriptions.push(ctx.onFloorExit(function(_:Floor) leaveFloor()));
		subscriptions.push(ctx.onTownEnter(enterTown));
		subscriptions.push(ctx.onHeroSpawned(onHeroSpawned));
		subscriptions.push(ctx.onHeroDespawned(onHeroDespawned));
		subscriptions.push(ctx.onMonsterDespawned(function(m:Monster) { if (m != null && dropSpawnByNpcId((m.id : Int), Lib.getTimer())) syncListener(); }));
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

	function enterFloor(floor:Floor):Void { removeMarkers(); state.enter(floor); syncListener(); }
	function leaveFloor():Void { if (state != null) state.leave(); removeMarkers(); syncListener(); }
	function enterTown():Void { leaveFloor(); cachedAnalysis = null; }

	function onHeroSpawned(hero:Hero):Void {
		if (hero == null || hero.local) return;
		for (i in 0...remoteHeroes.length) if (remoteHeroes[i].id == hero.id) return;
		remoteHeroes.push(hero); runtime.invalidateBubble();
	}

	function onHeroDespawned(hero:Hero):Void {
		if (hero == null || hero.local) return;
		var i = remoteHeroes.length - 1;
		while (i >= 0) { if (remoteHeroes[i].id == hero.id) remoteHeroes.splice(i, 1); i--; }
		runtime.invalidateBubble();
	}

	function onFieldReceived(object:GameObject, _:UInt, fieldName:String):Void {
		if (object == null) return;
		if (fieldName == TILES_FIELD) {
			var floor = state.currentFloor();
			if (floor != null && object.id == floor.id) { runtime.invalidateAllBubbles(); state.refresh(); syncListener(); }
			return;
		}
		var npc = Std.downcast(object, NPCGameObject);
		if (npc == null) return;
		if (fieldName == TRIGGER_STATE_FIELD) onTargetTriggerChanged(npc, Lib.getTimer());
		else if (fieldName == HIT_POINTS_FIELD) {
			var npcId:Int = (npc.id : Int); var nowMs = Lib.getTimer();
			if (highlights != null) highlights.onPropHitPoints(npcId, nowMs, runtime);
			if (npc.hitPoints <= 0 || npc.isDead()) dropSpawnByNpcId(npcId, nowMs);
			syncListener();
		}
	}

	function onObjectReady(object:GameObject):Void {
		if (state == null || state.currentFloor() == null || object == null) return;
		var npc = Std.downcast(object, NPCGameObject);
		if (npc == null) return;
		var facade = ctx == null ? null : ctx.core.facade;
		if (facade != null) observeNpc(npc, ensureNpcLookup(facade), true, currentGame);
		if (highlights != null && highlights.tryTrack(npc, runtime)) syncListener();
	}

	function onObjectGone(object:GameObject):Void {
		if (object == null) return;
		var nowMs = Lib.getTimer();
		if (highlights != null) highlights.untrack(object.id, nowMs, runtime);
		onActorGone(object.id, nowMs); syncListener();
	}

	function removeMarkers():Void {
		currentGame = null; hasBuiltFloor = false; builtFloorId = 0;
		tilesScratch.resize(0); remapScratch.resize(0); remoteHeroes.resize(0); clearWatches();
		if (runtime != null) runtime.clear();
		if (hud != null) hud.reset();
		if (highlights != null) highlights.clear();
		if (rings != null) { rings.clear(); var layers = sceneGraph(); if (layers != null) layers.removeChild(rings.shape); }
	}

	function syncListener():Void {
		if (ctx == null || ctx.overlay == null || frameListener == null || state == null || highlights == null) return;
		var onFloor = currentGame != null && !currentGame.isDestroyed;
		var needsFrame = state.isListening() || (onFloor && (runtime.ringCount > 0 || highlights.hasActive() || runtime.hasBrokenMemory()))
			|| (hud != null && hud.isAnimating());
		if (needsFrame == frameHooked) return;
		frameHooked = needsFrame;
		if (needsFrame) ctx.overlay.addEventListener(Event.ENTER_FRAME, frameListener);
		else ctx.overlay.removeEventListener(Event.ENTER_FRAME, frameListener);
	}

	function onFrame(_:Event):Void {
		switch state.frame() {
			case Nothing:
			case Build(floor): if (buildFloor(floor)) state.built();
			case GiveUp(floor): ctx.log("Proximity Circle: the game gave no data for floor " + floor.map + " in time; no rings on it.");
		}
		var nowMs = Lib.getTimer();
		if (visible) {
			var facade = ctx.core.facade;
			stepRuntime(nowMs, currentGame);
			if (rings.needsRebuild(runtime.ringCount)) state.refresh();
			else if (runtime.hasDirty(FloorRuntime.DIRTY_FLOOR | FloorRuntime.DIRTY_RINGS) || rings.needsPulse()) rings.syncStates(nowMs, runtime);
			if (highlights.hasActive()) highlights.update(nowMs, facade == null ? null : facade.camera, currentGame, runtime);
			if (hud != null) hud.update(nowMs, ctx.viewWidth, ctx.viewHeight, facade, currentGame, true, runtime);
			runtime.clearDirty(FloorRuntime.DIRTY_FLOOR);
		} else if (currentGame != null && nowMs - lastHiddenTrackMs >= HIDDEN_TRACK_INTERVAL_MS) {
			lastHiddenTrackMs = nowMs; stepRuntime(nowMs, currentGame);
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

		tilesScratch.resize(0);
		var floorTiles:Array<Tile> = floor.tiles;
		for (i in 0...floorTiles.length) tilesScratch.push(new TileInfo(floorTiles[i].id, floorTiles[i].x, floorTiles[i].y));

		var isSameFloor = hasBuiltFloor && builtFloorId == floor.id;
		currentGame = game; hasBuiltFloor = true; builtFloorId = floor.id;
		runtime.loadAnalysis(tilesScratch, analysis, lookup, isSameFloor, remapScratch);
		syncWatchesOnFloorLoad(isSameFloor, remapScratch);

		layers.removeChild(rings.shape); rings.build(runtime, starlingFloor); rings.setVisible(visible);
		if (starlingFloor == null && runtime.ringCount > 0) layers.addChild(rings.shape, FALLBACK_RING_LAYER);

		var overlayLayer = layerMgr == null ? null : layerMgr.starlingOverlayLayer;
		if (isSameFloor) highlights.onFloorReload(remapScratch, visible, overlayLayer, runtime);
		else highlights.resetForFloor(visible, overlayLayer);

		if (game.remoteActors != null) {
			var actors:Array<Dynamic> = Dictionaries.values(game.remoteActors);
			for (i in 0...actors.length) {
				var npc = Std.downcast(actors[i], NPCGameObject);
				if (npc != null) { observeNpc(npc, lookup, false, game); highlights.tryTrack(npc, runtime); }
			}
		}
		if (isSameFloor && visible) rings.syncStates(Lib.getTimer(), runtime);
		ctx.log("Proximity Circle: " + runtime.ringCount + " ring(s), " + (runtime.hazardCount - runtime.ringCount) + " prop trap(s) on " + floor.map);
		return true;
	}

	function clearWatches():Void {
		spawnZoneByNpc = new Map(); targetWatches.resize(0); targetHeadByNpc = new Map(); targetNextByNpc.resize(0); lastHeroSig = 0;
	}

	function hasTargetWatch(npcId:Int, zoneIdx:Int):Bool {
		var h = targetHeadByNpc.get(npcId);
		var wi = h == null ? -1 : h;
		while (wi >= 0) { if (targetWatches[wi].zoneIdx == zoneIdx) return true; wi = targetNextByNpc[wi]; }
		return false;
	}

	function addTargetWatch(zoneIdx:Int, npcId:Int, expA:Int, initA:Int):Void {
		var slot = targetWatches.length; targetWatches.push(new TargetWatch(zoneIdx, npcId, expA, initA));
		var prev = targetHeadByNpc.get(npcId); targetNextByNpc.push(prev == null ? -1 : prev); targetHeadByNpc.set(npcId, slot);
	}

	function syncWatchesOnFloorLoad(preserveExisting:Bool, oldToNew:Array<Int>):Void {
		if (!preserveExisting) { clearWatches(); return; }
		var live = runtime.hliveSpawns; var total = runtime.htargetTotal; var matched = runtime.htargetMatched;
		for (z in 0...runtime.ringCount) { live[z] = 0; total[z] = 0; matched[z] = 0; }
		var remappedSpawns = new Map<Int, Int>();
		for (npcId in spawnZoneByNpc.keys()) {
			var oldZ = spawnZoneByNpc.get(npcId);
			var m = (oldZ != null && oldZ >= 0 && oldZ < oldToNew.length) ? oldToNew[oldZ] : -1;
			if (m >= 0 && m < runtime.ringCount) { remappedSpawns.set(npcId, m); live[m] = live[m] + 1; }
		}
		spawnZoneByNpc = remappedSpawns;

		var kept:Array<TargetWatch> = []; targetHeadByNpc = new Map(); targetNextByNpc.resize(0);
		for (i in 0...targetWatches.length) {
			var w:TargetWatch = targetWatches[i];
			var m = (w.zoneIdx >= 0 && w.zoneIdx < oldToNew.length) ? oldToNew[w.zoneIdx] : -1;
			if (m < 0 || m >= runtime.ringCount) continue;
			w.zoneIdx = m; var slot = kept.length; kept.push(w);
			var prev = targetHeadByNpc.get(w.npcId); targetNextByNpc.push(prev == null ? -1 : prev); targetHeadByNpc.set(w.npcId, slot);
			total[m] = total[m] + 1; if (w.lastActive == w.expectedActive) matched[m] = matched[m] + 1;
		}
		targetWatches = kept;
	}

	function observeNpc(npc:Null<NPCGameObject>, lookup:NpcLookup, allowSpawns:Bool, game:Null<DistributedDungeonFloor>):Void {
		if (npc == null || npc.isDestroyed || !npc.hasPosition || npc.actorData == null || runtime.ringCount == 0) return;
		var constant = npc.actorData.constant;
		if (constant == null) return;
		var npcId:Int = (npc.id : Int); var npcX = npc.positionX; var npcY = npc.positionY;

		// O(1) target placement binding via exact coordinate hash.
		var ti = runtime.findTargetHead(constant, npcX, npcY);
		while (ti >= 0) {
			var z = runtime.targetZone[ti];
			if (Math.abs(npcX - runtime.targetX[ti]) < TARGET_TOLERANCE && Math.abs(npcY - runtime.targetY[ti]) < TARGET_TOLERANCE
				&& !hasTargetWatch(npcId, z)) {
				var initA = npc.triggerState ? 1 : 0; var expA = runtime.targetExpectedActive[ti] > 0 ? 1 : 0;
				addTargetWatch(z, npcId, expA, initA);
				runtime.htargetTotal[z] = runtime.htargetTotal[z] + 1;
				if (initA == expA) runtime.htargetMatched[z] = runtime.htargetMatched[z] + 1;
				runtime.recomputeRingStatus(z, Lib.getTimer());
			}
			ti = runtime.targetNextByPos[ti];
		}

		if (!allowSpawns || runtime.genX.length == 0 || npc.isDead() || npc.hitPoints <= 0 || spawnZoneByNpc.exists(npcId)) return;
		var meta = lookup.resolve(constant);
		if (!meta.has(NpcMeta.MF_COMBATANT) && !meta.has(NpcMeta.MF_CHEST)) return;
		var heroCount = fillLiveHeroes(game);
		var bestZone = -1; var bestDistSq:Float = SPAWN_RADIUS_SQ + 1.0;

		for (z in 0...runtime.ringCount) {
			var gStart = runtime.genHead[z]; var gEnd = runtime.genHead[z + 1];
			if (gStart >= gEnd) continue;
			if ((runtime.hbits[z] & FloorRuntime.HB_HAD_HERO) == 0 && !isHeroNear(heroCount, runtime.hx[z], runtime.hy[z], runtime.hradius[z] + SPAWN_HERO_MARGIN)) continue;
			for (gi in gStart...gEnd) {
				if (!spawnMatches(runtime.genConstant[gi], constant, meta, lookup)) continue;
				var dx = npcX - runtime.genX[gi]; var dy = npcY - runtime.genY[gi]; var dSq = dx * dx + dy * dy;
				if (dSq <= SPAWN_RADIUS_SQ && dSq < bestDistSq) { bestDistSq = dSq; bestZone = z; }
			}
		}

		if (bestZone >= 0) {
			spawnZoneByNpc.set(npcId, bestZone);
			runtime.hbits[bestZone] = runtime.hbits[bestZone] | FloorRuntime.HB_HAD_SPAWN;
			runtime.hliveSpawns[bestZone] = runtime.hliveSpawns[bestZone] + 1;
			runtime.recomputeRingStatus(bestZone, Lib.getTimer());
			runtime.touch(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD);
		}
	}

	function onTargetTriggerChanged(npc:NPCGameObject, nowMs:Int):Void {
		var npcId:Int = (npc.id : Int); var h = targetHeadByNpc.get(npcId);
		if (h == null) return;
		var nowA = npc.triggerState ? 1 : 0; var wi:Int = h;
		while (wi >= 0) {
			var w:TargetWatch = targetWatches[wi];
			if (w.zoneIdx >= 0 && w.lastActive != nowA) {
				var z = w.zoneIdx;
				if (w.lastActive == w.expectedActive && runtime.htargetMatched[z] > 0) runtime.htargetMatched[z] = runtime.htargetMatched[z] - 1;
				w.lastActive = nowA;
				if (nowA == w.expectedActive) runtime.htargetMatched[z] = runtime.htargetMatched[z] + 1;
				if (nowA != w.initialActive && nowA == w.expectedActive)
					runtime.hbits[z] = runtime.hbits[z] | FloorRuntime.HB_ANY_TRANS | FloorRuntime.HB_HAD_TARGET;
				runtime.recomputeRingStatus(z, nowMs);
			}
			wi = targetNextByNpc[wi];
		}
	}

	function dropSpawnByNpcId(npcId:Int, nowMs:Int):Bool {
		var z = spawnZoneByNpc.get(npcId);
		if (z == null) return false;
		spawnZoneByNpc.remove(npcId);
		if (z >= 0 && z < runtime.ringCount && runtime.hliveSpawns[z] > 0) {
			runtime.hliveSpawns[z] = runtime.hliveSpawns[z] - 1; runtime.recomputeRingStatus(z, nowMs);
		}
		runtime.touch(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD);
		return true;
	}

	function onActorGone(id:UInt, nowMs:Int):Void {
		var npcId:Int = (id : Int); dropSpawnByNpcId(npcId, nowMs);
		var h = targetHeadByNpc.get(npcId);
		if (h == null) return;
		targetHeadByNpc.remove(npcId); var wi:Int = h;
		while (wi >= 0) {
			var w:TargetWatch = targetWatches[wi]; var z = w.zoneIdx; w.zoneIdx = -1;
			if (z >= 0 && z < runtime.ringCount) {
				if (runtime.htargetTotal[z] > 0) runtime.htargetTotal[z] = runtime.htargetTotal[z] - 1;
				if (w.lastActive == w.expectedActive && runtime.htargetMatched[z] > 0) runtime.htargetMatched[z] = runtime.htargetMatched[z] - 1;
				if ((runtime.hbits[z] & FloorRuntime.HB_HAD_HERO) != 0) runtime.hbits[z] = runtime.hbits[z] | FloorRuntime.HB_HAD_TARGET;
				runtime.recomputeRingStatus(z, nowMs);
			}
			wi = targetNextByNpc[wi];
		}
	}

	function stepRuntime(nowMs:Int, game:Null<DistributedDungeonFloor>):Void {
		if (game == null || game.isDestroyed || (runtime.ringCount == 0 && !runtime.hasBrokenMemory())) return;
		var heroCount = fillLiveHeroes(game);
		runtime.step(nowMs, heroXScratch, heroYScratch, heroCount, lastHeroSig);
	}

	function fillLiveHeroes(game:Null<DistributedDungeonFloor>):Int {
		var count = 0; var sig = 0;
		var owner = (game != null && !game.isDestroyed) ? game.activeOwnerAvatar : null;
		if (isLiveActor(owner)) { heroXScratch[0] = owner.positionX; heroYScratch[0] = owner.positionY; count = 1; sig = (owner.id : Int); }
		for (i in 0...remoteHeroes.length) {
			if (count >= FloorRuntime.MAX_HEROES) break;
			var h:Hero = remoteHeroes[i];
			if (h.hp > 0) { heroXScratch[count] = h.x; heroYScratch[count] = h.y; count++; sig = sig * 31 + (h.id : Int); }
		}
		lastHeroSig = sig; return count;
	}

	function isHeroNear(heroCount:Int, zx:Float, zy:Float, radius:Float):Bool {
		var rSq = radius * radius;
		for (i in 0...heroCount) { var dx = heroXScratch[i] - zx; var dy = heroYScratch[i] - zy; if (dx * dx + dy * dy <= rSq) return true; }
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

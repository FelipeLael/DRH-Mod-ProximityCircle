package mods.proximity_circle;

import actor.ActorGameObject;
import brain.gameObject.GameObject;
import brain.sceneGraph.SceneGraphManager;
import brain.starling.StarlingLayer;
import brain.starling.StarlingLayerManager;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.HeroGameObject;
import distributedObjects.NPCGameObject;
import facade.DBFacade;
import gameMasterDictionary.GMNpc;
import modding.ModSubscription;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.api.Mod;
import mods.api.Subscription;
import mods.api.dungeon.Floor;
import mods.api.dungeon.Tile;
import mods.proximity_circle.FloorRuntime;
import mods.proximity_circle.Ring;
import mods.proximity_circle.ui.Circles;
import mods.proximity_circle.ui.PropHighlight;
import mods.proximity_circle.ui.TrapHud;
import openfl.Lib;
import openfl.events.Event;

private class DrhNpcLookup extends NpcLookup {
	var npcByConstant:Dynamic;

	public function new(npcByConstant:Dynamic) { super(); this.npcByConstant = npcByConstant; }

	override public function resolve(constant:String):NpcMeta {
		var c = constant == null ? "" : constant;
		var npc:Null<GMNpc> = npcByConstant == null ? null : Std.downcast(Dictionaries.get(npcByConstant, c), GMNpc);
		if (npc == null)
			return new NpcMeta(false, "", c.indexOf("BOSS") >= 0 || c.indexOf("JUGGERNAUT") >= 0, c.indexOf("EXPLODING_BARREL") >= 0, false);
		var isBoss = npc.IsBoss || npc.HasHealthbar || c.indexOf("BOSS") >= 0 || c.indexOf("MINIBOSS") >= 0;
		var isCombatant = npc.CharType == "ENEMY" || (npc.CharType == "BEAST" && npc.Species != "TRAP");
		return new NpcMeta(npc.CharType == "PROP", npc.Name == null ? "" : npc.Name, isBoss, c.indexOf("EXPLODING_BARREL") >= 0, isCombatant);
	}
}

private class SpawnWatch {
	public var zone:Int; public var npc:NPCGameObject; public var id:Int;
	public function new(zone:Int, npc:NPCGameObject, id:Int) { this.zone = zone; this.npc = npc; this.id = id; }
}

private class TargetWatch {
	public var zone:Int; public var npc:NPCGameObject; public var id:Int;
	public var want:Int; public var init:Int; public var isPlate:Int;
	public function new(zone:Int, npc:NPCGameObject, id:Int, want:Int, init:Int, isPlate:Int) {
		this.zone = zone; this.npc = npc; this.id = id; this.want = want; this.init = init; this.isPlate = isPlate;
	}
}

/** Coordinates floor lifecycle, live actor/target tracking, `FloorRuntime` SoA updates, rings, prop highlights, and HUD. */
class Main extends Mod {
	static final STARLING_RING_LAYER:Int = 12;
	static final FALLBACK_RING_LAYER:Int = 70;
	static final TILES_FIELD:String = "DistributedDungeonFloor.tiles";
	static final TOGGLE_KEY:UInt = 82;
	static final HIDDEN_TRACK_INTERVAL_MS:Int = 250;
	static final TARGET_TOLERANCE:Float = 0.5;
	static final SPAWN_RADIUS_SQ:Float = 16900.0;
	static final SPAWN_HERO_MARGIN:Float = 90.0;

	var ctx:Context;
	var rings:Circles; var highlights:PropHighlight; var runtime:FloorRuntime;
	var hud:Null<TrapHud> = null;
	var visible:Bool = true;
	var state:FloorState<Floor>;
	var currentGame:Null<DistributedDungeonFloor> = null;
	var builtFloorId:UInt = 0; var hasBuiltFloor:Bool = false;
	var frameHooked:Bool = false; var overlayLayerWarned:Bool = false; var lastHiddenTrackMs:Int = 0;

	var tilesBuf:Array<TileInfo> = []; var remapBuf:Array<Int> = [];
	var remoteXBuf:Array<Float> = []; var remoteYBuf:Array<Float> = [];
	var spawns:Array<SpawnWatch> = []; var spawnTracked:Map<Int, Bool> = new Map();
	var targets:Array<TargetWatch> = []; var tgtTracked:Map<String, Bool> = new Map();

	var analysed:Null<LibraryAnalysis> = null; var npcLookup:Null<NpcLookup> = null;
	var subscriptions:Array<Subscription> = []; var coreSubscriptions:Array<ModSubscription> = [];
	var frameListener:Event->Void;

	override public function init(context:Context):Void {
		ctx = context;
		state = new FloorState<Floor>();
		rings = new Circles();
		highlights = new PropHighlight();
		runtime = new FloorRuntime();
		frameListener = frame;
		subscriptions.push(ctx.keys.action("toggle", "Show or hide", "Shows or hides proximity rings, trap object markers, and the Trap HUD.", TOGGLE_KEY)
			.onPress(function() {
				visible = !visible;
				rings.setVisible(visible);
				highlights.setVisible(visible);
				if (!visible) {
					if (hud != null) hud.reset();
				} else {
					runtime.markDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD);
					runtime.invalidateHudBubble();
					if (currentGame != null && !currentGame.isDestroyed) {
						var nowMs = Lib.getTimer();
						stepTracking(nowMs, currentGame);
						rings.syncStates(nowMs, runtime);
					}
				}
				syncListener();
			}));
		subscriptions.push(ctx.onFloorEnter(enterFloor));
		subscriptions.push(ctx.onFloorExit(function(_:Floor) leaveFloor()));
		subscriptions.push(ctx.onTownEnter(enterTown));
		coreSubscriptions.push(ctx.core.onFieldReceived(onFieldReceived));
		coreSubscriptions.push(ctx.core.onObjectReady(onObjectReady));
		coreSubscriptions.push(ctx.core.onObjectGone(onObjectGone));
	}

	override public function ready(context:Context):Void {
		if (sceneGraph() == null)
			throw "the game's scene graph is missing (facade.sceneGraphManager): the rings cannot be placed";
		if (hud == null && ctx.overlay != null) hud = new TrapHud(ctx);
	}

	override public function dispose():Void {
		leaveFloor();
		if (hud != null) { hud.dispose(); hud = null; }
		analysed = null;
		for (i in 0...subscriptions.length) subscriptions[i].cancel();
		subscriptions.resize(0);
		for (i in 0...coreSubscriptions.length) coreSubscriptions[i].cancel();
		coreSubscriptions.resize(0);
	}

	function enterFloor(floor:Floor):Void { removeMarkers(); state.enter(floor); syncListener(); }
	function leaveFloor():Void { if (state != null) state.leave(); removeMarkers(); syncListener(); }
	function enterTown():Void { leaveFloor(); analysed = null; }

	function onFieldReceived(object:GameObject, _:UInt, name:String):Void {
		if (name != TILES_FIELD || object == null) return;
		var floor = state.currentFloor();
		if (floor == null || object.id != floor.id) return;
		runtime.invalidateAllBubbles();
		state.refresh();
		syncListener();
	}

	function onObjectReady(object:GameObject):Void {
		if (state == null || state.currentFloor() == null || object == null) return;
		var npc = Std.downcast(object, NPCGameObject);
		if (npc == null) return;
		var facade = ctx == null ? null : ctx.core.facade;
		if (facade != null) {
			if (npcLookup == null) npcLookup = makeNpcLookup(facade);
			observeNpc(npc, npcLookup, true, currentGame);
		}
		if (highlights != null && highlights.tryTrack(npc, runtime)) syncListener();
	}

	function onObjectGone(object:GameObject):Void {
		if (object == null) return;
		if (highlights != null) highlights.untrack(object.id, Lib.getTimer(), runtime);
		onActorGone(object.id);
		syncListener();
	}

	function removeMarkers():Void {
		currentGame = null; hasBuiltFloor = false; builtFloorId = 0; npcLookup = null;
		tilesBuf.resize(0); remapBuf.resize(0);
		clearWatches();
		if (runtime != null) runtime.clear();
		if (hud != null) hud.reset();
		if (highlights != null) highlights.clear();
		if (rings != null) {
			rings.clear();
			var layers = sceneGraph();
			if (layers != null) layers.removeChild(rings.shape);
		}
	}

	function syncListener():Void {
		if (ctx == null || ctx.overlay == null || frameListener == null || state == null || highlights == null) return;
		var onActiveFloor = currentGame != null && !currentGame.isDestroyed;
		var needFrame = state.isListening() || (onActiveFloor && (runtime.zoneCount > 0 || highlights.hasActive())) || (hud != null && hud.isAnimating());
		if (needFrame == frameHooked) return;
		frameHooked = needFrame;
		if (needFrame) ctx.overlay.addEventListener(Event.ENTER_FRAME, frameListener);
		else ctx.overlay.removeEventListener(Event.ENTER_FRAME, frameListener);
	}

	function frame(_:Event):Void {
		switch state.frame() {
			case Nothing:
			case Build(floor): if (build(floor)) state.built();
			case GiveUp(floor): ctx.log("Proximity Circle: the game gave no data for floor " + floor.map + " in time; no rings on it.");
		}
		var nowMs = Lib.getTimer();
		if (visible) {
			var facade = ctx.core.facade;
			stepTracking(nowMs, currentGame);
			if (rings.needsRebuild(runtime.zoneCount)) state.refresh();
			else if (runtime.hasDirty(FloorRuntime.DIRTY_FLOOR | FloorRuntime.DIRTY_RINGS) || rings.needsPulse()) rings.syncStates(nowMs, runtime);
			if (highlights.hasActive()) highlights.update(nowMs, facade == null ? null : facade.camera, currentGame, runtime);
			if (hud != null) hud.update(nowMs, ctx.viewWidth, ctx.viewHeight, facade, currentGame, true, runtime, highlights);
			runtime.clearDirty(FloorRuntime.DIRTY_FLOOR);
		} else if (currentGame != null && nowMs - lastHiddenTrackMs >= HIDDEN_TRACK_INTERVAL_MS) {
			lastHiddenTrackMs = nowMs;
			stepTracking(nowMs, currentGame);
		}
		syncListener();
	}

	function build(floor:Floor):Bool {
		var facade = ctx.core.facade;
		var gom = facade == null ? null : facade.gameObjectManager;
		var game = gom == null ? null : Std.downcast(gom.getReferenceFromId(floor.id), DistributedDungeonFloor);
		var layers = sceneGraph();
		if (game == null || game.isDestroyed || layers == null) return false;
		var factory = game.dungeonFloorFactory == null ? null : game.dungeonFloorFactory.tileFactory;
		if (factory == null) return false;
		var json:Dynamic = @:privateAccess factory.mTileLibraryJson;
		if (json == null || json.LETiles == null) return false;
		var slm:Null<StarlingLayerManager> = facade == null ? null : facade.starlingLayerManager;
		if (slm != null && !slm.isReady()) return false;

		var starlingFloor = ringStarlingLayer(slm);
		var lookup = makeNpcLookup(facade);
		npcLookup = lookup;
		var cache = analysed;
		if (cache == null || cache.json != json) { cache = Ring.analyzeLibrary(json, lookup); analysed = cache; }

		tilesBuf.resize(0);
		var floorTiles:Array<Tile> = floor.tiles;
		for (i in 0...floorTiles.length) tilesBuf.push(new TileInfo(floorTiles[i].id, floorTiles[i].x, floorTiles[i].y));

		var hazards = Ring.hazardsOf(tilesBuf, cache, lookup);
		var isSameFloor = hasBuiltFloor && builtFloorId == floor.id;
		currentGame = game; hasBuiltFloor = true; builtFloorId = floor.id;

		runtime.loadHazards(hazards, isSameFloor, remapBuf);
		syncWatchesOnFloorLoad(isSameFloor, remapBuf);

		layers.removeChild(rings.shape);
		rings.build(runtime, starlingFloor);
		rings.setVisible(visible);
		if (starlingFloor == null && runtime.zoneCount > 0) layers.addChild(rings.shape, FALLBACK_RING_LAYER);

		var overlay = slm == null ? null : slm.starlingOverlayLayer;
		if (isSameFloor) highlights.mergeFloorTraps(runtime.propHazards, visible, overlay);
		else highlights.setFloorTraps(runtime.propHazards, visible, overlay);

		if (game.remoteActors != null) {
			var vals:Array<Dynamic> = Dictionaries.values(game.remoteActors);
			for (i in 0...vals.length) {
				var npc = Std.downcast(vals[i], NPCGameObject);
				if (npc != null) { observeNpc(npc, lookup, false, game); highlights.tryTrack(npc, runtime); }
			}
		}
		if (isSameFloor && visible) rings.syncStates(Lib.getTimer(), runtime);
		ctx.log("Proximity Circle: " + runtime.zoneCount + " ring(s), " + runtime.propHazards.length + " prop trap(s) on " + floor.map);
		return true;
	}

	function clearWatches():Void {
		spawns.resize(0); spawnTracked = new Map();
		targets.resize(0); tgtTracked = new Map();
		remoteXBuf.resize(0); remoteYBuf.resize(0);
	}

	function syncWatchesOnFloorLoad(preserveExisting:Bool, oldToNew:Array<Int>):Void {
		if (!preserveExisting) { clearWatches(); return; }
		var i = spawns.length - 1;
		while (i >= 0) {
			var sw:SpawnWatch = spawns[i];
			var mapped = (sw.zone >= 0 && sw.zone < oldToNew.length) ? oldToNew[sw.zone] : -1;
			if (mapped >= 0) sw.zone = mapped;
			else { spawnTracked.remove(sw.id); swapPopSpawn(i); }
			i--;
		}
		tgtTracked = new Map();
		var ti = targets.length - 1;
		while (ti >= 0) {
			var tw:TargetWatch = targets[ti];
			var mapped = (tw.zone >= 0 && tw.zone < oldToNew.length) ? oldToNew[tw.zone] : -1;
			if (mapped >= 0) { tw.zone = mapped; tgtTracked.set(mapped + ":" + tw.id, true); }
			else swapPopTarget(ti);
			ti--;
		}
		var liveSpawns:Array<Int> = runtime.liveSpawns;
		for (zi in 0...runtime.zoneCount) liveSpawns[zi] = 0;
		for (si in 0...spawns.length) {
			var zi = spawns[si].zone;
			if (zi >= 0 && zi < runtime.zoneCount) liveSpawns[zi] = liveSpawns[zi] + 1;
		}
	}

	function observeNpc(npc:Null<NPCGameObject>, lookup:NpcLookup, allowSpawns:Bool, game:Null<DistributedDungeonFloor>):Void {
		if (npc == null || npc.isDestroyed || !npc.hasPosition || npc.actorData == null || runtime.zoneCount == 0) return;
		var constant = npc.actorData.constant;
		if (constant == null) return;
		var idInt:Int = (npc.id : Int);
		var px = npc.positionX; var py = npc.positionY;
		var meta = lookup.resolve(constant);
		var canClaim = allowSpawns && !npc.isDead() && npc.hitPoints > 0 && (meta.isCombatant || constant == "REWARD_CHEST_A") && !spawnTracked.exists(idInt);

		var owner:Null<ActorGameObject> = (canClaim && game != null && !game.isDestroyed) ? game.activeOwnerAvatar : null;
		var hasOwner = isLiveActor(owner);
		var ox = hasOwner ? owner.positionX : 0.0; var oy = hasOwner ? owner.positionY : 0.0;
		var remoteCount = (canClaim && game != null && !game.isDestroyed) ? fillRemoteHeroes(game) : 0;

		var bestZone = -1;
		var bestDistSq:Float = SPAWN_RADIUS_SQ + 1.0;

		for (zi in 0...runtime.zoneCount) {
			var tStart = runtime.tgtHead[zi]; var tEnd = runtime.tgtHead[zi + 1];
			if (tStart < tEnd) {
				var tk = zi + ":" + idInt;
				if (!tgtTracked.exists(tk)) {
					for (ti in tStart...tEnd) {
						if (runtime.tgtConst[ti] == constant && Math.abs(px - runtime.tgtX[ti]) < TARGET_TOLERANCE && Math.abs(py - runtime.tgtY[ti]) < TARGET_TOLERANCE) {
							tgtTracked.set(tk, true);
							targets.push(new TargetWatch(zi, npc, idInt, runtime.tgtWant[ti], npc.triggerState ? 1 : 0, runtime.tgtPlate[ti]));
							break;
						}
					}
				}
			}
			if (canClaim) {
				var gStart = runtime.genHead[zi]; var gEnd = runtime.genHead[zi + 1];
				if (gStart < gEnd && (runtime.hadHero[zi] != 0 || isHeroNear(hasOwner, ox, oy, remoteCount, runtime.x[zi], runtime.y[zi], runtime.r[zi] + SPAWN_HERO_MARGIN))) {
					for (gi in gStart...gEnd) {
						if (!spawnConstantMatches(runtime.genConst[gi], constant, meta.isBoss)) continue;
						var dx = px - runtime.genX[gi]; var dy = py - runtime.genY[gi];
						var d2 = dx * dx + dy * dy;
						if (d2 <= SPAWN_RADIUS_SQ && d2 < bestDistSq) { bestDistSq = d2; bestZone = zi; }
					}
				}
			}
		}

		if (bestZone >= 0) {
			var liveSpawns:Array<Int> = runtime.liveSpawns;
			spawnTracked.set(idInt, true);
			spawns.push(new SpawnWatch(bestZone, npc, idInt));
			runtime.hadSpawn[bestZone] = 1;
			liveSpawns[bestZone] = liveSpawns[bestZone] + 1;
			runtime.markDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD);
			runtime.invalidateHudBubble();
		}
	}

	function onActorGone(id:UInt):Void {
		var idInt:Int = (id : Int);
		var changed = false;
		var liveSpawns:Array<Int> = runtime.liveSpawns;
		if (spawnTracked.exists(idInt)) {
			spawnTracked.remove(idInt);
			var i = spawns.length - 1;
			while (i >= 0) {
				var sw:SpawnWatch = spawns[i];
				if (sw.id == idInt) {
					var zi = sw.zone;
					swapPopSpawn(i);
					if (zi >= 0 && zi < runtime.zoneCount && liveSpawns[zi] > 0) liveSpawns[zi] = liveSpawns[zi] - 1;
					changed = true;
				}
				i--;
			}
		}
		var ti = targets.length - 1;
		while (ti >= 0) {
			var tw:TargetWatch = targets[ti];
			if (tw.id == idInt) {
				tgtTracked.remove(tw.zone + ":" + idInt);
				if (tw.isPlate == 0 && tw.zone >= 0 && tw.zone < runtime.zoneCount && runtime.hadHero[tw.zone] != 0)
					runtime.hadTarget[tw.zone] = 1;
				swapPopTarget(ti);
				changed = true;
			}
			ti--;
		}
		if (changed) { runtime.markDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD); runtime.invalidateHudBubble(); }
	}

	function stepTracking(nowMs:Int, game:Null<DistributedDungeonFloor>):Void {
		var n = runtime.zoneCount;
		if (n == 0 || game == null || game.isDestroyed) return;
		var spawnPruned = false;
		var liveSpawns:Array<Int> = runtime.liveSpawns;
		var si = spawns.length - 1;
		while (si >= 0) {
			var sw:SpawnWatch = spawns[si];
			var s = sw.npc;
			if (s.isDestroyed || s.isDead() || s.hitPoints <= 0) {
				spawnTracked.remove(sw.id);
				var zi = sw.zone;
				swapPopSpawn(si);
				if (zi >= 0 && zi < n && liveSpawns[zi] > 0) liveSpawns[zi] = liveSpawns[zi] - 1;
				spawnPruned = true;
			}
			si--;
		}
		if (spawnPruned) { runtime.markDirty(FloorRuntime.DIRTY_RINGS | FloorRuntime.DIRTY_HUD); runtime.invalidateHudBubble(); }

		var hasTargets = targets.length > 0;
		if (hasTargets) {
			for (zi in 0...n) { runtime.hasNonPlate[zi] = 0; runtime.allNonPlateTriggered[zi] = 1; runtime.anyNonPlateTransitioned[zi] = 0; }
			var ti = targets.length - 1;
			while (ti >= 0) {
				var tw:TargetWatch = targets[ti];
				if (!tw.npc.isDestroyed && tw.zone >= 0 && tw.zone < n && tw.isPlate == 0) {
					runtime.hasNonPlate[tw.zone] = 1;
					var sv = tw.npc.triggerState ? 1 : 0;
					var want = tw.want > 0 ? 1 : 0;
					if (sv != want) runtime.allNonPlateTriggered[tw.zone] = 0;
					if (sv != tw.init && sv == want) { runtime.anyNonPlateTransitioned[tw.zone] = 1; runtime.hadTarget[tw.zone] = 1; }
				}
				ti--;
			}
		}

		var owner = game.activeOwnerAvatar;
		var hasOwner = isLiveActor(owner);
		var remoteCount = fillRemoteHeroes(game);
		runtime.stepZones(nowMs, hasOwner, hasOwner ? owner.positionX : 0.0, hasOwner ? owner.positionY : 0.0, remoteXBuf, remoteYBuf, remoteCount, hasTargets);
	}

	function fillRemoteHeroes(game:DistributedDungeonFloor):Int {
		var count = 0;
		var remoteHeroes = game.remoteHeroes;
		if (remoteHeroes == null || remoteHeroes.size == 0) return 0;
		var vals:Array<Dynamic> = Dictionaries.values(remoteHeroes);
		for (i in 0...vals.length) {
			var h = Std.downcast(vals[i], HeroGameObject);
			if (isLiveActor(h)) {
				if (count < remoteXBuf.length) { remoteXBuf[count] = h.positionX; remoteYBuf[count] = h.positionY; }
				else { remoteXBuf.push(h.positionX); remoteYBuf.push(h.positionY); }
				count++;
			}
		}
		return count;
	}

	function swapPopSpawn(idx:Int):Void { var last = spawns.length - 1; if (idx != last) spawns[idx] = spawns[last]; spawns.pop(); }
	function swapPopTarget(idx:Int):Void { var last = targets.length - 1; if (idx != last) targets[idx] = targets[last]; targets.pop(); }

	function isHeroNear(hasOwner:Bool, ox:Float, oy:Float, remoteCount:Int, zx:Float, zy:Float, radius:Float):Bool {
		var r2 = radius * radius;
		if (hasOwner) { var dx = ox - zx; var dy = oy - zy; if (dx * dx + dy * dy <= r2) return true; }
		for (i in 0...remoteCount) { var dx = remoteXBuf[i] - zx; var dy = remoteYBuf[i] - zy; if (dx * dx + dy * dy <= r2) return true; }
		return false;
	}

	function sceneGraph():Null<SceneGraphManager> return (ctx == null || ctx.core.facade == null) ? null : ctx.core.facade.sceneGraphManager;

	function ringStarlingLayer(manager:Null<StarlingLayerManager>):Null<StarlingLayer> {
		if (manager == null) return null;
		var fn:Dynamic = Reflect.field(manager, "overlayLayer");
		var err:Null<String> = null;
		if (fn != null) {
			try {
				var typed = Std.downcast(Reflect.callMethod(manager, fn, [STARLING_RING_LAYER, "proximityRings", null, false]), StarlingLayer);
				if (typed != null) return typed;
			} catch (e:Dynamic) err = "failed (" + Std.string(e) + ")";
		}
		if (!overlayLayerWarned) {
			overlayLayerWarned = true;
			ctx.log("Proximity Circle: StarlingLayerManager.overlayLayer " + (err == null ? "unavailable" : err) + "; using OpenFL fallback.");
		}
		return null;
	}

	static function makeNpcLookup(facade:Null<DBFacade>):NpcLookup {
		var gm = facade == null ? null : facade.gameMaster;
		return new DrhNpcLookup(gm == null ? null : gm.npcByConstant);
	}

	static function spawnConstantMatches(expected:String, actual:String, actualIsBoss:Bool):Bool {
		if (expected == "MINIBOSS") return actual != "REWARD_CHEST_A" && actualIsBoss;
		if (expected == "FODDER") return actual != "REWARD_CHEST_A" && !actualIsBoss;
		if (expected == "BRUISER") return actual != "REWARD_CHEST_A";
		return expected == actual;
	}

	static function isLiveActor(a:Null<ActorGameObject>):Bool {
		return a != null && !a.isDestroyed && !a.isDead() && !a.isInReviveState() && a.hitPoints > 0 && a.hasPosition;
	}
}

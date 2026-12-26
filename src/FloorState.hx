package mods.proximity_circle;

enum Phase<T> { Idle; Waiting(floor:T, frames:Int); Shown(floor:T); }
enum Step<T> { Nothing; Build(floor:T); GiveUp(floor:T); }

/** Bounded floor-loading state machine (`Idle | Waiting(floor, frames) | Shown(floor)`). */
class FloorState<T> {
	public static final MAX_WAIT_FRAMES:Int = 600;
	public var phase(default, null):Phase<T> = Idle;

	public function new() {}
	public function isListening():Bool return switch phase { case Waiting(_, _): true; case _: false; };
	public function currentFloor():Null<T> return switch phase { case Idle: null; case Waiting(f, _): f; case Shown(f): f; };
	public function enter(floor:T):Void phase = Waiting(floor, 0);
	public function leave():Void phase = Idle;
	public function refresh():Void switch phase { case Shown(f): phase = Waiting(f, 0); case _: }
	public function built():Void switch phase { case Waiting(f, _): phase = Shown(f); case _: }

	public function frame():Step<T> {
		return switch phase {
			case Waiting(f, frames) if (frames >= MAX_WAIT_FRAMES): phase = Idle; GiveUp(f);
			case Waiting(f, frames): phase = Waiting(f, frames + 1); Build(f);
			case Idle | Shown(_): Nothing;
		}
	}
}

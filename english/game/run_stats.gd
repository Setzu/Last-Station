extends RefCounted

var data := {
	"real":0.0, "sim":0.0, "pixels":0.0, "bosses":0, "earned":0, "spent":0,
	"produced":0, "sold":0, "upgrades":0, "damage":[0,0,0,0,0,0], "kills":[0,0,0,0,0,0],
	"overloads":0, "received":0, "lost":0
}
var eligible := true
var id := "%d-%d" % [int(Time.get_unix_time_from_system()), randi()]

func hit(kind: int, amount: int, killed: bool) -> void:
	if kind >= 0 and kind < 6:
		data.damage[kind] += amount
		data.kills[kind] += int(killed)

func restore(saved: Dictionary) -> void:
	id = saved.get("run_id", id)
	data.merge(saved.get("stats", {}), true)
	eligible = saved.get("eligible", false) and not saved.get("modified", false)


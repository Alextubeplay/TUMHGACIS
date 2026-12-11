extends Resource

## Version numbers and their matching keys in translations.csv.
@export var entries: Dictionary[String, String] = {}


func newest_first() -> Array[String]:
	var versions: Array[String] = []
	versions.assign(entries.keys())
	versions.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) > 0)
	return versions

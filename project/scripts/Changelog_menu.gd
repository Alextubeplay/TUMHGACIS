extends VBoxContainer

const ReleaseNotes = preload("res://scripts/Release_notes.gd")

@export var releases: ReleaseNotes
@export var card_style: StyleBox

@onready var versions: VBoxContainer = $Scroll/Versions


func _ready() -> void:
	var release_versions: Array[String] = []
	if releases != null:
		release_versions = releases.newest_first()
	$Scroll/Versions/Empty.visible = release_versions.is_empty()
	for version in release_versions:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", card_style)
		versions.add_child(card)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 8)
		card.add_child(content)

		var title := Label.new()
		title.text = version
		title.add_theme_font_size_override("font_size", 28)
		content.add_child(title)

		var changes := Label.new()
		changes.text = releases.entries[version]
		changes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		changes.add_theme_font_size_override("font_size", 20)
		content.add_child(changes)

extends SceneTree


func _initialize() -> void:
	var notice := FileAccess.open("res://THIRD_PARTY_NOTICES.txt", FileAccess.WRITE)
	if notice == null:
		push_error("Could not write third-party notices.")
		quit(1)
		return

	notice.store_line("NBA CCG %s · local M0 preview" % ProjectSettings.get_setting("application/config/version"))
	notice.store_line("")
	notice.store_line("Godot Engine 4.7.2")
	notice.store_line(Engine.get_license_text())
	notice.store_line(JSON.stringify(Engine.get_copyright_info(), "  "))
	var license_info := Engine.get_license_info()
	var license_names := license_info.keys()
	license_names.sort()
	for license_name in license_names:
		notice.store_line("\n" + license_name)
		notice.store_line(license_info[license_name])
	var bundled_font_license := "res://assets/ui/fonts/noto_sans_sc_ofl.txt"
	if FileAccess.file_exists(bundled_font_license):
		notice.store_line("\nNoto Sans SC, upstream release Sans2.004")
		notice.store_line(FileAccess.get_file_as_string(bundled_font_license))

	var local_asset_license := "res://assets/cards/shared/m0_poke_holo/LICENSE"
	if FileAccess.file_exists(local_asset_license):
		notice.store_line("\nPoke Holo reference material · local preview")
		notice.store_line(FileAccess.get_file_as_string(local_asset_license))
	notice.store_line("\nOpenPack prototype source and asset provenance: Luango/openpack, ac1688d5c273922b9ff60d653be2389ceac2086c.")
	notice.close()
	quit(0)

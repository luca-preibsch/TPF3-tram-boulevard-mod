-- Probe island stop for the Tram Boulevard (Milestone 1 probe).
-- Boulevard stubs at both ends (edgeLists) + stop body as laneLists with two terminals.
function data()
return {
	availability = {
		yearFrom = 0,
		yearTo = 0,
	},
	description = {
		name = _("TB_PROBE_STOP_NAME"),
		description = _("TB_PROBE_STOP_DESC"),
		icon = "::/stations/street/small_stops/small_new_twosided.tga",
		previewIcon = "::/stations/street/small_stops/small_new_twosided_preview.tga",
		cargoTypeSet = {
			cargoClassesExcluded = {},
			cargoClassesIncluded = { "PASSENGERS", },
			cargoTypesExcluded = {},
			cargoTypesIncluded = {},
		},
	},
	namePrefix = _("TB_STOP_NAME_PREFIX"),
	menuCategory = {
		categories = {
			{
				category = "road_buildings",
				filterCategories = { "passenger", },
				order = 9100,
			},
		},
	},
	configureLayerScript = {
		fileName = "::/gui/construction/construction_desc_layers.script@configureDefaultLayerFn",
		params = { heightmapContours = true, },
	},
	configureHudIconsScript = {
		fileName = "::/gui/construction/construction_desc_hud_icons.script@configureStationHudIconsFn",
		params = { cargo = false, },
	},
	soundConfig = {
		builderAudioRes = "::/gui/construction/sound/buildoze_construction_small.builder_audio",
	},
	snapping = { rail = false, road = true, water = false, },
	params = {
		{
			key = "tb_stub",
			name = _("TB_PARAM_STUB"),
			values = { "A", "B", "C", },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "tb_length",
			name = _("TB_PARAM_LENGTH"),
			values = { "30 m", "45 m", "60 m", "75 m", },
			defaultIndex = 2, -- 45 m
			uiType = "Button",
			displayMode = "Horizontal",
		},
	},
	updateScript = {
		fileName = "tram_boulevard::/stations/tram_boulevard/probe_stop.script@updateFn",
		params = {},
	},
}
end

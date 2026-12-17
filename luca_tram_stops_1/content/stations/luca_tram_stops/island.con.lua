-- Luca's Tram Stops: island (logic in stops.script.lua)
function data()
return {
	availability = {
		yearFrom = 1940, -- vanilla modern tram streets
		yearTo = 0,
	},
	description = {
		name = _("LTS_ISLAND_NAME"),
		description = _("LTS_ISLAND_DESC"),
		icon = "::/stations/street/small_stops/small_new_twosided.tga",
		previewIcon = "::/stations/street/small_stops/small_new_twosided_preview.tga",
		cargoTypeSet = {
			cargoClassesExcluded = {},
			cargoClassesIncluded = { "PASSENGERS", },
			cargoTypesExcluded = {},
			cargoTypesIncluded = {},
		},
	},
	namePrefix = _("LTS_NAME_PREFIX"),
	menuCategory = {
		categories = {
			{
				category = "road_buildings",
				filterCategories = { "passenger", },
				order = 9201,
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
			key = "lts_layout",
			name = _("LTS_PARAM_LAYOUT"),
			values = { _("LTS_LAYOUT_2_1"), _("LTS_LAYOUT_4_1"), _("LTS_LAYOUT_4_2"), _("LTS_LAYOUT_6_2"), _("LTS_LAYOUT_6_3"), },
			defaultIndex = 2, -- 1-based in TF3
			uiType = "ComboBox",
			displayMode = "Sparse",
		},
		{
			key = "lts_conn",
			name = _("LTS_PARAM_CONN"),
			values = { _("LTS_CONN_MIDDLE"), _("LTS_CONN_SIDE"), _("LTS_CONN_NONE"), },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "lts_tracks",
			name = _("LTS_PARAM_TRACKS"),
			values = { "1", "2", },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "lts_bus",
			name = _("LTS_PARAM_BUS"),
			values = { _("LTS_YES"), _("LTS_NO"), },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "lts_elec",
			name = _("LTS_PARAM_ELEC"),
			values = { _("LTS_YES"), _("LTS_NO"), },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "lts_length",
			name = _("LTS_PARAM_LENGTH"),
			values = { "30 m", "45 m", "60 m", "75 m", },
			defaultIndex = 2, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
	},
	isAffectedByToolScript = {
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@isAffectedByToolFn",
		params = {},
	},
	upgradeScript = {
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@upgradeFn",
		params = { },
	},
	updateScript = {
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@islandFn",
		params = {},
	},
}
end

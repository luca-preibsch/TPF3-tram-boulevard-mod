-- Luca's Tram Stops: head_terminal (logic in stops.script.lua)
function data()
return {
	availability = {
		yearFrom = 1940, -- vanilla modern tram streets
		yearTo = 0,
	},
	description = {
		attributes = {
			cost = { 30000, -1, },
			maintenanceCost = { 5000, 20000, },
		},
		name = _("LTS_HEAD_NAME"),
		description = _("LTS_HEAD_DESC"),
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
				order = 9204,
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
			key = "lts_htracks",
			name = _("LTS_PARAM_HTRACKS"),
			values = { "1", "2", "3", "4", },
			defaultIndex = 2, -- 1-based in TF3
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
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@headFn",
		params = {},
	},
}
end

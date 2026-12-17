-- Luca's Tram Stops: side_stop (logic in stops.script.lua)
function data()
return {
	availability = {
		yearFrom = 1940, -- vanilla modern tram streets
		yearTo = 0,
	},
	description = {
		name = _("LTS_SIDESTOP_NAME"),
		description = _("LTS_SIDESTOP_DESC"),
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
				order = 9203,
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
			key = "lts_side_size",
			name = _("LTS_PARAM_SIZE"),
			values = { _("LTS_SIDE_SIZE_SMALL"), _("LTS_SIDE_SIZE_MEDIUM"), },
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
		{
			key = "lts_crossing",
			name = _("LTS_PARAM_CROSSING"),
			values = { _("LTS_CROSS_ONE"), _("LTS_CROSS_BOTH"), },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
		{
			key = "lts_fence",
			name = _("LTS_PARAM_FENCE"),
			values = { _("LTS_YES"), _("LTS_NO"), },
			defaultIndex = 1, -- 1-based in TF3
			uiType = "Button",
			displayMode = "Horizontal",
		},
	},
	isAffectedByToolScript = {
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@isAffectedByToolFn",
		params = {},
	},
	updateScript = {
		fileName = "luca_tram_stops::/stations/luca_tram_stops/stops.script@sideFn",
		params = {},
	},
}
end

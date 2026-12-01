-- Tram Boulevard: row of trees in the 3 m buffer strip between the tram lane and the car lanes.
-- snapMode "Side" measures from the street's outer edge; the 38 m boulevard's edge is 19 m from the
-- centre and the buffer strip centre is 5.5 m from the centre -> offset -13.5 (negative = inwards).
function data()
return {
    availability = { yearFrom = 0, yearTo = 0, },
    cost = { price = 100, priceScale = 1, },
    maintenance = { runningCosts = 10, },
    desc = {
        icon = "::/infrastructure/edge_addons/alley.tga",
        previewIcon = "::/infrastructure/edge_addons/alley_preview.tga",
        name = _("TB_EDGE_TREES_NAME"),
        description = _("TB_EDGE_TREES_DESC"),
    },
    categoryList = { categories = { "alley" } },
    builderAudioRes = "::/gui/construction/sound/tool_edge_alley.builder_audio",
    repModel = "::/assets/vegetation/trees/mt_mpl_01/mt_mpl_01.mdl",
    length = 10.0,
    snapMode = "Side",
    offset = -13.5,
    skipSameInParallelStrip = false,
    modelRotation = "RandomXY",
    incompatibleTags = { "tunnel", "decorated", "bridge" },
    requiredTags = { "withSidewalk" },
    order = 902,
    menuCategory = { categories = { { category = "roads_tools", order = 902, }, } },
    modifiers = { noiseModifier = -0.10, pollutionModifier = -0.50, maxSpeedModifier = 0, },
    preventParcels = false,
}
end

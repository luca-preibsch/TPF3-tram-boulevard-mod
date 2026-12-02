-- Tram Boulevard: low curb along the car-lane side of the buffer strip (vanilla station curb, see tb_curb_1m.mdl).
-- snapMode "Side" measures from the street's outer edge; the 38 m boulevard's edge is 19 m from the
-- centre and the curb centre is 6.55 m from the centre (clear of the lane line at 7 m) -> offset -12.45 (negative = inwards).
function data()
return {
    availability = { yearFrom = 0, yearTo = 0, },
    cost = { price = 100, priceScale = 1, },
    maintenance = { runningCosts = 10, },
    desc = {
        icon = "::/infrastructure/edge_addons/alley.tga",
        previewIcon = "::/infrastructure/edge_addons/alley_preview.tga",
        name = _("TB_EDGE_CURB_NAME"),
        description = _("TB_EDGE_CURB_DESC"),
    },
    categoryList = { categories = { "alley" } },
    builderAudioRes = "::/gui/construction/sound/tool_edge_alley.builder_audio",
    repModel = "tram_boulevard::/infrastructure/edge_addons/tb_curb_1m.mdl",
    length = 1.0,
    snapMode = "Side",
    offset = -12.45,
    skipSameInParallelStrip = false,
    incompatibleTags = { "tunnel", "decorated", "bridge" },
    requiredTags = { "withSidewalk" },
    order = 900,
    menuCategory = { categories = { { category = "roads_tools", order = 900, }, } },
    modifiers = { noiseModifier = 0, pollutionModifier = 0, maxSpeedModifier = 0, },
    preventParcels = false,
}
end

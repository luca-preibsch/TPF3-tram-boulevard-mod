-- Luca's Tram Stops: all stop constructions (island stop, terminal loop, side stop) in one script,
-- so no cross-file require of mod files is needed.
--
-- Local frame of every stop: x = along the street (build direction of the edges), y = left of x, z = up.
-- Direction A travels +x, direction B travels -x. Right-hand traffic: each platform sits RIGHT of its
-- track in the direction of travel (A: platform at smaller y than its track, B: at larger y).
--
-- The street through a stop is made of real street edges, so the engine draws road, tracks, catenary,
-- markings and sidewalks. Terminals cannot use lanes of edges (wiki), so each served track gets a
-- stopping laneList lying exactly on the edge's tram path, joined to it at edge nodes.
-- Facts used here (see notes/findings.md): edge lists of different templates join at coincident nodes;
-- edges much shorter than the street is wide get dropped (stubs >= 20 m); platform person lanes need the
-- track on the LEFT of the lane direction; base-game files need "::/".
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

local TEMPLATE_DIR = "luca_tram_stops::/infrastructure/street/luca_tram_stops/"
local VANILLA_TRAM = {
	small = "::/infrastructure/street/town/town_new_small_tram_electrified.street_template",
	medium = "::/infrastructure/street/town/town_new_medium_tram_electrified.street_template",
	large = "::/infrastructure/street/town/town_new_large_tram_electrified.street_template",
	track = "::/infrastructure/street/tram/tram_new.street_template",
}

local LENGTHS = { 30, 45, 60, 75 }
local STUB = 20          -- stub length (m)
local CAP = 0.8          -- platform end cap length (m)
local GAP = 5            -- gap between two stops in a row (m)
local XLEN = 20          -- crossover length (m)
local XZONE = 24         -- street length added per crossover (m)

local Y_TRAM = 2.5       -- tram path from the centre of a two-track section (5 m between tracks)
local PLATFORM_W = 3.0   -- platform width (m)
local Z_PLATFORM = 0.3
local Z_SIDEWALK = 0.15
local SIDEWALK_PATH = 1.65 -- sidewalk path beyond the curb (3 m lane centre 1.5 + vanilla offset 0.15)

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
local MODES_TRAMBUS = { "BUS", "TRAM", "ELECTRIC_TRAM" }
local MODES_TRAM = { "TRAM", "ELECTRIC_TRAM" }

-- ---------------------------------------------------------------------------------------------------
-- helpers
local function p(x, y, z) return { x, y, z or 0 } end

local function line(xs, y, z)
	local segs = {}
	for i = 1, #xs - 1 do segs[#segs + 1] = { p(xs[i], y, z), p(xs[i + 1], y, z) } end
	return segs
end

local function path(points)
	local segs = {}
	for i = 1, #points - 1 do segs[#segs + 1] = { points[i], points[i + 1] } end
	return segs
end

-- sorted unique list (ascending, or descending if desc)
local function uniqueSorted(values, desc)
	table.sort(values, function(a, b) if desc then return a > b end return a < b end)
	local out = {}
	for _, v in ipairs(values) do
		if #out == 0 or math.abs(out[#out] - v) > 0.01 then out[#out + 1] = v end
	end
	return out
end

local function indexOf(list, value)
	for i, v in ipairs(list) do if math.abs(v - value) < 0.01 then return i - 1 end end -- 0-based
	error("[LucasTramStops] node not found: " .. tostring(value))
end

local function eraOf(year)
	year = year or 2000
	if year < 1950 then return "a" elseif year < 1990 then return "b" end
	return "c"
end

local function shelterOf(year)
	year = year or 2000
	if year < 1920 then return "::/stations/street/small_stops/small_old.mdl" end
	if year < 1980 then return "::/stations/street/small_stops/small_mid.mdl" end
	return "::/stations/street/small_stops/small_new.mdl"
end

-- Platform kit: surface, end caps, shelters, benches, optional fence.
-- dir "A": platform serves direction A, its outer (non-track) side is towards -y.
-- dir "B": outer side towards +y. xa/xb = platform ends (incl. caps), yc = platform centre line.
local function addPlatformKit(models, kit)
	local era = eraOf(kit.year)
	local dirModels = "::/stations/street/modular_street_station/models/era_" .. era .. "/"
	local outer = kit.dir == "A" and -1 or 1
	local rot = kit.dir == "A" and math.pi / 2 or -math.pi / 2 -- platform piece: model y along the street
	local face = kit.dir == "A" and math.pi or 0                 -- shelters/benches/fence
	local sx = PLATFORM_W / 10

	-- surface: 10 x 10 m piece squeezed to 3 m and stretched to fit; caps sit 5..5.8 m from their origin
	local inner = (kit.xb - kit.xa) - 2 * CAP
	local n = math.max(1, math.ceil(inner / 10))
	local tile = inner / n
	for i = 1, n do
		local cx = kit.xa + CAP + tile * (i - 0.5)
		models[#models + 1] = { id = dirModels .. "pltfrm_r_rep.mdl",
			transf = transf.scaleXYZRotZTransl(vec3.new(sx, tile / 10, 1), rot, vec3.new(cx, kit.yc, 0)) }
	end
	local capHigh = kit.dir == "A" and "pltfrm_r_btm.mdl" or "pltfrm_r_top.mdl" -- cap at the +x end
	local capLow = kit.dir == "A" and "pltfrm_r_top.mdl" or "pltfrm_r_btm.mdl"  -- cap at the -x end
	models[#models + 1] = { id = dirModels .. capHigh,
		transf = transf.scaleXYZRotZTransl(vec3.new(sx, 1, 1), rot, vec3.new(kit.xb - CAP - 5, kit.yc, 0)) }
	models[#models + 1] = { id = dirModels .. capLow,
		transf = transf.scaleXYZRotZTransl(vec3.new(sx, 1, 1), rot, vec3.new(kit.xa + CAP + 5, kit.yc, 0)) }

	-- shelter at each stop, two benches per stop near the outer edge
	for _, c in ipairs(kit.stops) do
		models[#models + 1] = { id = shelterOf(kit.year),
			transf = transf.mul(transf.transl(vec3.new(c, kit.yc, Z_PLATFORM)), transf.rotZ(face)) }
		for _, dx in ipairs({ -9, 7 }) do
			local bx = c + dx
			if bx > kit.xa + 2 and bx < kit.xb - 3 then
				models[#models + 1] = { id = "::/assets/stations/street/bench_era_" .. era .. "_rep_1.mdl",
					transf = transf.mul(transf.transl(vec3.new(bx, kit.yc + outer * 0.9, Z_PLATFORM)), transf.rotZ(face)) }
			end
		end
	end

	-- fence along the outer edge (vanilla harbour railing, 6.25 m pieces, depth squeezed)
	if kit.fence then
		local fa, fb = kit.xa + 1.0, kit.xb - 1.0
		local m = math.max(1, math.floor((fb - fa) / 6.25 + 0.5))
		local seg = (fb - fa) / m
		for i = 1, m do
			local cx = fa + seg * (i - 0.5)
			models[#models + 1] = { id = "::/stations/water/models/safeguard_metal.mdl",
				transf = transf.scaleXYZRotZTransl(vec3.new(seg / 6.25, 0.25, 0.8), face,
					vec3.new(cx, kit.yc + outer * (PLATFORM_W / 2 - 0.35), Z_PLATFORM)) }
		end
	end
end

-- Platform person lane along xs at line y; runs +x for direction A and -x for direction B, so the track
-- is on the lane's left. Returns lane and its node list in lane order.
local function platformLane(xs, y, dir)
	local list = uniqueSorted(xs, dir == "B")
	return laneutil.createLane(line(list, y, Z_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false), list
end

local function makeTerminal(platformIdx, platformNodes, stopX, tramIdx, tramNodes, modes, tag)
	local i = indexOf(platformNodes, stopX)
	return {
		tag = tag,
		personEdges = { { platformIdx, i - 1 }, { platformIdx, i } },
		personNodes = { { platformIdx, i } },
		vehicleNode = { tramIdx, indexOf(tramNodes, stopX) },
		transportModes = modes,
		passengers = true,
		cargo = false,
	}
end

local function finishStation(sub, terminals)
	sub.station = {
		tag = 1,
		terminals = terminals,
		pool = { edges = {}, capacity = 0 },
		catchmentAreas = { { position = { 0, 0, 0 }, radius = 200 } },
	}
	constructionutil.addStationCapacities(sub)
end

local function snapAt(x)
	return {
		transf = transf.transl(vec3.new(x, 0, 0)),
		snapToBaseEdgeTypes = { "STREET" },
		allowSnapToBaseEdgeEnds = true,
	}
end

-- stops along x: centres of `count` stops of length L, centred on x = 0 (or starting at `start`)
local function stopLayout(count, L, start)
	local total = count * L + (count - 1) * GAP
	local a = start or -total / 2
	local centres, gaps = {}, {}
	for k = 1, count do
		centres[k] = a + L / 2 + (k - 1) * (L + GAP)
		if k < count then gaps[#gaps + 1] = a + k * L + (k - 0.5) * GAP end
	end
	return a, a + total, centres, gaps
end

-- ---------------------------------------------------------------------------------------------------
-- Island stop
local ISLAND_SIZES = {
	{ stub = VANILLA_TRAM.small, base = 0 },  -- 2-lane street: 0 or 1 car lane per direction passes
	{ stub = VANILLA_TRAM.medium, base = 1 }, -- 4-lane street: 1 or 2
	{ stub = VANILLA_TRAM.large, base = 2 },  -- 6-lane street: 2 or 3
}

local function islandUpdate(params)
	local size = ISLAND_SIZES[params.lts_size or 2] or ISLAND_SIZES[2]
	local n = size.base + ((params.lts_pass or 1) - 1)          -- car lanes per direction passing
	local buses = (params.lts_bus or 1) == 1
	local stopsPerDir = params.lts_stops or 1
	local L = LENGTHS[params.lts_length or 2] or 45
	local rev = params.lts_reverse or 1                         -- 1 none, 2 start, 3 end, 4 both
	local revW, revE = (rev == 2 or rev == 4), (rev == 3 or rev == 4)
	local bothCrossings = (params.lts_crossing or 1) == 2
	local fence = (params.lts_fence or 1) == 1 and n >= 1

	local section = n == 0 and "island_c0" or ("island_c" .. n .. (buses and "_bus" or "_tram"))
	local modes = buses and MODES_TRAMBUS or MODES_TRAM
	local halfWidth = 3 + (n >= 1 and (5 + 4 * (n - 1)) or 0) + 7 -- sidewalk + car lanes + 7 m tram lane
	local yCurb = halfWidth - 3
	local ySidewalk = yCurb + SIDEWALK_PATH
	local yIn, yOut = Y_TRAM + 1.5, Y_TRAM + 1.5 + PLATFORM_W  -- platform 4..7 m from the centre
	local yP = (yIn + yOut) / 2

	print(string.format("[LucasTramStops] island: section=%s stops=%d length=%d reverse=%d year=%s",
		section, stopsPerDir, L, rev, tostring(params.year)))

	local pa, pb, centres, gaps = stopLayout(stopsPerDir, L)
	local W = pa - 6 - (revW and XZONE or 0)
	local E = pb + 6 + (revE and XZONE or 0)
	local xw, xe = pa - 3, pb + 3

	local result = { subconstructions = {} }

	-- street: vanilla stub | island section (split at crossings, so the engine may paint crosswalks) | stub
	constructionutil.addEdges({ { p(W - STUB, 0), p(W, 0) } }, result, "STREET",
		{ type = size.stub, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })
	local cuts = { W, xw }
	if bothCrossings then cuts[#cuts + 1] = xe end
	cuts[#cuts + 1] = E
	local segs = {}
	for i = 1, #cuts - 1 do segs[#segs + 1] = { p(cuts[i], 0), p(cuts[i + 1], 0) } end
	constructionutil.addEdges(segs, result, "STREET",
		{ type = TEMPLATE_DIR .. section .. ".street_template", tramTrackType = "NO" }, false, {}, {})
	constructionutil.addEdges({ { p(E, 0), p(E + STUB, 0) } }, result, "STREET",
		{ type = size.stub, tramTrackType = "ELECTRIC" }, false, { 1 }, { 1 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	-- stopping lanes (on top of the section's tram paths), nodes at section ends, stops and crossovers
	local xsA, xsB = { W, E }, { W, E }
	for _, c in ipairs(centres) do xsA[#xsA + 1] = c; xsB[#xsB + 1] = c end
	if revW then xsA[#xsA + 1] = W + 2 + XLEN; xsB[#xsB + 1] = W + 2 end
	if revE then xsA[#xsA + 1] = E - 2; xsB[#xsB + 1] = E - 2 - XLEN end
	local nodesA, nodesB = uniqueSorted(xsA, false), uniqueSorted(xsB, true)
	local tramA = add(laneutil.createLane(line(nodesA, -Y_TRAM), modes, VEHICLE_SPEED, 3, false))
	local tramB = add(laneutil.createLane(line(nodesB, Y_TRAM), modes, VEHICLE_SPEED, 3, false))
	-- with a crossover the stopping lanes must be usable backwards (the tram reverses at its platform)
	local reversing = revW or revE
	Ls[tramA + 1].forwardOnly = not reversing
	Ls[tramB + 1].forwardOnly = not reversing

	-- crossovers (bidirectional S-curves between the two stopping lanes)
	local function crossover(x0, x1, y0, y1)
		local d = (x1 - x0) / 3
		add(laneutil.createLane({ { p(x0, y0), p(x0 + d, y0), p(x1 - d, y1), p(x1, y1) } }, MODES_TRAM, 30, 3, false))
	end
	if revW then crossover(W + 2, W + 2 + XLEN, Y_TRAM, -Y_TRAM) end -- A -> B for trams arriving from the start
	if revE then crossover(E - 2 - XLEN, E - 2, Y_TRAM, -Y_TRAM) end -- B -> A for trams arriving from the end

	-- platforms
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local xsP = { px0, px1 }
	for _, c in ipairs(centres) do xsP[#xsP + 1] = c end
	for _, g in ipairs(gaps) do xsP[#xsP + 1] = g end
	local laneA, platNodesA = platformLane(xsP, -yP, "A")
	local laneB, platNodesB = platformLane(xsP, yP, "B")
	local platA, platB = add(laneA), add(laneB)

	-- crossings: sidewalk A -> road -> over the tracks -> road -> sidewalk B, with branches onto the platforms
	local function crossing(x, platX)
		add(laneutil.createLane(path({
			p(x, -ySidewalk, Z_SIDEWALK), p(x, -(yCurb - 0.1), 0), p(x, -yP, 0),
			p(x, yP, 0), p(x, yCurb - 0.1, 0), p(x, ySidewalk, Z_SIDEWALK),
		}), { "PERSON" }, PERSON_SPEED, 2, true))
		add(laneutil.createLane({ { p(x, -yP, 0), p(platX, -yP, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
		add(laneutil.createLane({ { p(x, yP, 0), p(platX, yP, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
	end
	crossing(xw, px0)
	if bothCrossings then crossing(xe, px1) end

	addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = -yP, stops = centres, year = params.year, fence = fence })
	addPlatformKit(sub.models, { dir = "B", xa = pa, xb = pb, yc = yP, stops = centres, year = params.year, fence = fence })

	local terminals = {}
	for k, c in ipairs(centres) do
		terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA, nodesA, modes, 2 * k - 1)
		terminals[#terminals + 1] = makeTerminal(platB, platNodesB, c, tramB, nodesB, modes, 2 * k)
	end
	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(W - STUB)
	result.cost = 40000 + 15000 * stopsPerDir * (size.base + 1) + (reversing and 20000 or 0)
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Terminal loop: 2-4 stops one after another (direction A), then a single-track balloon loop back.
local TERMINAL_CONN = {
	{ stub = VANILLA_TRAM.track, ySidewalk = -9 },     -- tram-only track (no sidewalk: walkway ends at -9 m)
	{ stub = VANILLA_TRAM.small, ySidewalk = -6.65 },  -- small tram street
	{ stub = VANILLA_TRAM.medium, ySidewalk = -10.65 }, -- medium tram street
}
local LOOP_R = 25 -- loop radius (m)

local function terminalUpdate(params)
	local conn = TERMINAL_CONN[params.lts_conn or 1] or TERMINAL_CONN[1]
	local stopCount = (params.lts_tstops or 1) + 1 -- 2..4
	local L = LENGTHS[params.lts_length or 1] or 30
	local yIn, yOut = Y_TRAM + 1.5, Y_TRAM + 1.5 + PLATFORM_W
	local yP = -(yIn + yOut) / 2 -- platform on the A side (y < 0)

	print(string.format("[LucasTramStops] terminal loop: stops=%d length=%d year=%s", stopCount, L, tostring(params.year)))

	local pa, pb, centres, gaps = stopLayout(stopCount, L, 8)
	local E1 = pb + 8
	local cx = E1 + LOOP_R
	local R, k = LOOP_R, 0.5523 * LOOP_R

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB, 0), p(0, 0) } }, result, "STREET",
		{ type = conn.stub, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })
	-- stem and loop: vanilla tram-only track (two tracks, so the loop works in either direction)
	constructionutil.addEdges({
		{ p(0, 0), p(E1, 0) },
		{ p(cx - R, 0), p(cx - R, k), p(cx - k, R), p(cx, R) },
		{ p(cx, R), p(cx + k, R), p(cx + R, k), p(cx + R, 0) },
		{ p(cx + R, 0), p(cx + R, -k), p(cx + k, -R), p(cx, -R) },
		{ p(cx, -R), p(cx - k, -R), p(cx - R, -k), p(cx - R, 0) },
	}, result, "STREET", { type = VANILLA_TRAM.track, tramTrackType = "ELECTRIC" }, false, {}, {})
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local xsA = { 0, E1 }
	for _, c in ipairs(centres) do xsA[#xsA + 1] = c end
	local nodesA = uniqueSorted(xsA, false)
	local tramA = add(laneutil.createLane(line(nodesA, -Y_TRAM), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
	Ls[tramA + 1].forwardOnly = true

	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local xsP = { px0, px1 }
	for _, c in ipairs(centres) do xsP[#xsP + 1] = c end
	for _, g in ipairs(gaps) do xsP[#xsP + 1] = g end
	local laneA, platNodesA = platformLane(xsP, yP, "A")
	local platA = add(laneA)

	-- walkways from both platform ends to the street side (linkable: they join nearby sidewalks)
	add(laneutil.createLane(path({ p(px0, yP, Z_PLATFORM), p(pa - 2, yP, 0), p(-2, conn.ySidewalk, 0) }), { "PERSON" }, PERSON_SPEED, 2, true))
	add(laneutil.createLane(path({ p(px1, yP, Z_PLATFORM), p(pb + 2, yP, 0), p(pb + 2, yP - 6, 0) }), { "PERSON" }, PERSON_SPEED, 2, true))

	addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yP, stops = centres, year = params.year,
		fence = (params.lts_fence or 2) == 1 })

	local terminals = {}
	for i, c in ipairs(centres) do
		terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA, nodesA, MODES_TRAMBUS, i)
	end
	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB)
	result.cost = 50000 + 15000 * stopCount
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Side stop (EXPERIMENTAL): street with both tram tracks on its right side (layout from tools/gen_streets.py
-- side_street): sidewalk 3 | car B | car A | tram B 7 | tram A 7 | sidewalk 3.
local SIDE_SIZES = {
	{ template = "side_small", nCar = 1 },
	{ template = "side_medium", nCar = 2 },
}

local function sideUpdate(params)
	local size = SIDE_SIZES[params.lts_side_size or 1] or SIDE_SIZES[1]
	local L = LENGTHS[params.lts_length or 2] or 45
	local bothCrossings = (params.lts_crossing or 1) == 2
	local fence = (params.lts_fence or 1) == 1
	local nCar = size.nCar
	local halfWidth = (3 + 5 + 4 * (nCar - 1) + 4 * nCar + 7 + 7 + 3) / 2
	local Le = halfWidth - 3 - 5 - 4 * (nCar - 1) - 4 * nCar -- y of the left edge of the tram B lane
	local pathB, pathA = Le - 4.5, Le - 9.5
	local yPB, yPA = Le - 1.5, Le - 12.5                  -- platform centres (B next to the cars, A next to the sidewalk)
	local yCurbL, ySwL = halfWidth - 3, halfWidth - 3 + SIDEWALK_PATH
	local ySwR = -(halfWidth - 3 + SIDEWALK_PATH)

	print(string.format("[LucasTramStops] side stop: %s length=%d year=%s", size.template, L, tostring(params.year)))

	local pa, pb, centres = stopLayout(1, L)
	local W, E = pa - 6, pb + 6
	local xw, xe = pa - 3, pb + 3

	local result = { subconstructions = {} }
	local cuts = { W - STUB, W, xw }
	if bothCrossings then cuts[#cuts + 1] = xe end
	cuts[#cuts + 1] = E
	cuts[#cuts + 1] = E + STUB
	local segs = {}
	for i = 1, #cuts - 1 do segs[#segs + 1] = { p(cuts[i], 0), p(cuts[i + 1], 0) } end
	constructionutil.addEdges(segs, result, "STREET",
		{ type = TEMPLATE_DIR .. size.template .. ".street_template", tramTrackType = "NO" },
		false, { 0, 2 * #segs - 1 }, { 0, 2 * #segs - 1 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local nodesA = uniqueSorted({ W, E, centres[1] }, false)
	local nodesB = uniqueSorted({ W, E, centres[1] }, true)
	local tramA = add(laneutil.createLane(line(nodesA, pathA), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
	local tramB = add(laneutil.createLane(line(nodesB, pathB), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
	Ls[tramA + 1].forwardOnly = true
	Ls[tramB + 1].forwardOnly = true

	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local laneA, platNodesA = platformLane({ px0, centres[1], px1 }, yPA, "A")
	local laneB, platNodesB = platformLane({ px0, centres[1], px1 }, yPB, "B")
	local platA, platB = add(laneA), add(laneB)

	local function crossing(x, platX)
		add(laneutil.createLane(path({
			p(x, ySwL, Z_SIDEWALK), p(x, yCurbL - 0.1, 0), p(x, yPB, 0), p(x, yPA, 0), p(x, ySwR, Z_SIDEWALK),
		}), { "PERSON" }, PERSON_SPEED, 2, true))
		add(laneutil.createLane({ { p(x, yPB, 0), p(platX, yPB, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
		add(laneutil.createLane({ { p(x, yPA, 0), p(platX, yPA, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
	end
	crossing(xw, px0)
	if bothCrossings then crossing(xe, px1) end

	-- platform A is next to the sidewalk (no fence); platform B faces the car lanes
	addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yPA, stops = centres, year = params.year, fence = false })
	addPlatformKit(sub.models, { dir = "B", xa = pa, xb = pb, yc = yPB, stops = centres, year = params.year, fence = fence })

	finishStation(sub, {
		makeTerminal(platA, platNodesA, centres[1], tramA, nodesA, MODES_TRAMBUS, 1),
		makeTerminal(platB, platNodesB, centres[1], tramB, nodesB, MODES_TRAMBUS, 2),
	})
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(W - STUB)
	result.cost = 60000
	result.maintenanceCost = 10000
	return result
end

-- ---------------------------------------------------------------------------------------------------
function data()
return {
	isAffectedByToolFn = function(captureParams, params, conConfigAdd, conConfigRemove)
		-- keep the tram-track / catenary tools away from the stops (removing tracks on a stop crashed the game)
		return false
	end,
	islandFn = function(captureParams, params) return islandUpdate(params) end,
	terminalFn = function(captureParams, params) return terminalUpdate(params) end,
	sideFn = function(captureParams, params) return sideUpdate(params) end,
}
end

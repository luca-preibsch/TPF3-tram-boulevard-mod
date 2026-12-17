-- Luca's Tram Stops: all stop constructions (island stop, terminal loop) in one script,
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
-- edges much shorter than the street is wide get dropped or refused (no edge here is shorter than 20 m);
-- platform person lanes need the track on the LEFT of the lane direction; base-game files need "::/".
-- Trams cannot reverse on street tram lanes, so line ends use the terminal loop.
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

local TEMPLATE_DIR = "luca_tram_stops::/infrastructure/street/luca_tram_stops/"
local VANILLA_TRAM_SMALL = "::/infrastructure/street/town/town_new_small_tram_electrified.street_template"
local VANILLA_TRAM_TRACK = "::/infrastructure/street/tram/tram_new.street_template"
local CROSSWALK = "luca_tram_stops::/models/luca_tram_stops/crosswalk.mdl" -- 3 m x 2.5 m painted piece

local LENGTHS = { 30, 45, 60, 75 }
local STUB = 20          -- stub length (m)
local MARGIN = 15        -- street length between platform end and the end of the stop section (m)
local CAP = 0.8          -- platform end cap length (m)
local PLATFORM_W = 3.0   -- platform width (m)
local Z_PLATFORM = 0.3
local Z_SIDEWALK = 0.15
local SIDEWALK_PATH = 1.65 -- sidewalk path beyond the curb (3 m lane centre 1.5 + vanilla offset 0.15)
local TRACK_PATHS = { 2.5, 8.5 }      -- tram paths from the centre, track 1 and 2 of each direction
local Y_TRAM_TRACK = 2.5              -- lane path from the centre line of a vanilla two-way tram track
local PLATFORM_CENTRES = { 5.5, 11.5 } -- platform 1 = 4..7 m, platform 2 = 10..13 m from the centre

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

-- cubic street edge from a to b, leaving a along unit dir da and arriving at b along unit dir db
local function cubic(a, b, da, db, f)
	local d = f or (math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / 3)
	return { a, p(a[1] + da[1] * d, a[2] + da[2] * d), p(b[1] - db[1] * d, b[2] - db[2] * d), b }
end
local EAST, WEST, NORTH = { 1, 0 }, { -1, 0 }, { 0, 1 }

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

-- Platform kit: surface, end caps, shelter, benches, optional fence along the outer edge.
-- dir "A": serves direction A, outer (non-track) side towards -y. dir "B": outer side towards +y.
local function addPlatformKit(models, kit)
	local era = eraOf(kit.year)
	local dirModels = "::/stations/street/modular_street_station/models/era_" .. era .. "/"
	local outer = kit.dir == "A" and -1 or 1
	local rot = kit.dir == "A" and math.pi / 2 or -math.pi / 2 -- platform piece: model y along the street
	local face = kit.dir == "A" and math.pi or 0                 -- shelters/benches/fence
	local sx = PLATFORM_W / 10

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

	local c = (kit.xa + kit.xb) / 2
	models[#models + 1] = { id = shelterOf(kit.year),
		transf = transf.mul(transf.transl(vec3.new(c, kit.yc, Z_PLATFORM)), transf.rotZ(face)) }
	for _, dx in ipairs({ -9, 7 }) do
		local bx = c + dx
		if bx > kit.xa + 2 and bx < kit.xb - 3 then
			models[#models + 1] = { id = "::/assets/stations/street/bench_era_" .. era .. "_rep_1.mdl",
				transf = transf.mul(transf.transl(vec3.new(bx, kit.yc + outer * 0.9, Z_PLATFORM)), transf.rotZ(face)) }
		end
	end

	if kit.fence then -- vanilla harbour railing, 6.25 m pieces, depth squeezed; crossings are beyond the ends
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

-- painted crossing at x from y0 to y1 (pieces of 2.5 m across)
local function addCrosswalkPaint(models, x, y0, y1)
	local n = math.max(1, math.floor((y1 - y0) / 2.5 + 0.5))
	local w = (y1 - y0) / n
	for i = 1, n do
		models[#models + 1] = { id = CROSSWALK,
			transf = transf.scaleXYZRotZTransl(vec3.new(1, w / 2.5, 1), 0, vec3.new(x, y0 + w * (i - 0.5), 0)) }
	end
end

-- Platform person lane: runs +x for direction A and -x for direction B (track on the lane's left)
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

-- ---------------------------------------------------------------------------------------------------
-- Island stop. Layouts: street size and car lanes per direction passing the stop.
local LAYOUTS = {
	{ stub = "track", n = 0 },  -- 2 lanes, tram only (no cars)
	{ stub = "small", n = 1 },  -- 2 lanes, 1 car lane passes (connects to the vanilla small tram street)
	{ stub = "centre_4", n = 1 }, -- 4 lanes, 1 passes
	{ stub = "centre_4", n = 2 }, -- 4 lanes, 2 pass
	{ stub = "centre_6", n = 2 }, -- 6 lanes, 2 pass
	{ stub = "centre_6", n = 3 }, -- 6 lanes, 3 pass
}

local function islandUpdate(params)
	local layout = LAYOUTS[params.lts_layout or 3] or LAYOUTS[3]
	local n = layout.n
	local buses = n >= 1 and (params.lts_bus or 1) == 1
	local tracks = params.lts_tracks or 1
	local L = LENGTHS[params.lts_length or 2] or 45

	local section = "island_c" .. n .. "_t" .. tracks .. (n == 0 and "" or (buses and "_bus" or "_tram"))
	local modes = buses and MODES_TRAMBUS or MODES_TRAM
	local yZone = tracks == 1 and 7 or 13                         -- tram lanes incl. platforms, per side
	local yCurb = yZone + (n >= 1 and (5 + 4 * (n - 1)) or 0)      -- inner edge of the sidewalk
	local ySidewalk = yCurb + SIDEWALK_PATH

	local stub, stubTrack
	if layout.stub == "track" then stub, stubTrack = VANILLA_TRAM_TRACK, "ELECTRIC"
	elseif layout.stub == "small" then stub, stubTrack = VANILLA_TRAM_SMALL, "ELECTRIC"
	else stub, stubTrack = TEMPLATE_DIR .. layout.stub .. (buses and "_bus" or "_tram") .. ".street_template", "NO" end

	print(string.format("[LucasTramStops] island: section=%s stub=%s length=%d year=%s",
		section, layout.stub, L, tostring(params.year)))

	local pa, pb, c = -L / 2, L / 2, 0
	local W, E = pa - MARGIN, pb + MARGIN
	local xw, xe = pa - 3, pb + 3

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(W - STUB, 0), p(W, 0) } }, result, "STREET",
		{ type = stub, tramTrackType = stubTrack }, false, { 0 }, { 0 })
	constructionutil.addEdges({ { p(W, 0), p(E, 0) } }, result, "STREET",
		{ type = TEMPLATE_DIR .. section .. ".street_template", tramTrackType = "NO" }, false, {}, {})
	constructionutil.addEdges({ { p(E, 0), p(E + STUB, 0) } }, result, "STREET",
		{ type = stub, tramTrackType = stubTrack }, false, { 1 }, { 1 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local terminals = {}
	for j = 1, tracks do
		local y, yc = TRACK_PATHS[j], PLATFORM_CENTRES[j]
		-- stopping lanes on the section's tram paths, joined at the section ends
		local nodesA, nodesB = uniqueSorted({ W, c, E }, false), uniqueSorted({ W, c, E }, true)
		local tramA = add(laneutil.createLane(line(nodesA, -y), modes, VEHICLE_SPEED, 3, false))
		local tramB = add(laneutil.createLane(line(nodesB, y), modes, VEHICLE_SPEED, 3, false))
		Ls[tramA + 1].forwardOnly = true
		Ls[tramB + 1].forwardOnly = true
		local laneA, platNodesA = platformLane({ px0, c, px1 }, -yc, "A")
		local laneB, platNodesB = platformLane({ px0, c, px1 }, yc, "B")
		local platA, platB = add(laneA), add(laneB)
		terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA, nodesA, modes, 2 * j - 1)
		terminals[#terminals + 1] = makeTerminal(platB, platNodesB, c, tramB, nodesB, modes, 2 * j)
		-- fence only on the outermost platform (it faces the car lanes or the outside)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = -yc, year = params.year, fence = j == tracks })
		addPlatformKit(sub.models, { dir = "B", xa = pa, xb = pb, yc = yc, year = params.year, fence = j == tracks })
	end

	-- crossings at both ends: sidewalk -> road -> platforms -> tracks -> platforms -> road -> sidewalk
	local function crossing(x, platX)
		local pts
		if n >= 1 then
			pts = { p(x, -ySidewalk, Z_SIDEWALK), p(x, -(yCurb - 0.1), 0) }
		else
			pts = { p(x, -(yZone + 2.5), 0) } -- tram-only: no sidewalk; linkable end joins nearby paths
		end
		for j = tracks, 1, -1 do pts[#pts + 1] = p(x, -PLATFORM_CENTRES[j], 0) end
		for j = 1, tracks do pts[#pts + 1] = p(x, PLATFORM_CENTRES[j], 0) end
		if n >= 1 then
			pts[#pts + 1] = p(x, yCurb - 0.1, 0); pts[#pts + 1] = p(x, ySidewalk, Z_SIDEWALK)
		else
			pts[#pts + 1] = p(x, yZone + 2.5, 0)
		end
		add(laneutil.createLane(path(pts), { "PERSON" }, PERSON_SPEED, 2, true))
		for j = 1, tracks do
			local yc = PLATFORM_CENTRES[j]
			add(laneutil.createLane({ { p(x, -yc, 0), p(platX, -yc, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
			add(laneutil.createLane({ { p(x, yc, 0), p(platX, yc, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
		end
		local edge = n >= 1 and yCurb or yZone
		addCrosswalkPaint(sub.models, x, -edge, edge)
	end
	crossing(xw, px0)
	crossing(xe, px1)

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(W - STUB)
	result.cost = 40000 + 20000 * tracks + 10000 * n
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Terminal loop: the entry track fans out into 2-4 parallel stop tracks (one direction, platform right
-- of each track), they merge again and a single track turns in a half circle and runs back to the entry.
--   stub (vanilla two-track tram track) -> N0 -> entry -> fan F -> stop tracks -> merge M -> half circle
--   -> return track -> R -> N0
local TRACK_1 = TEMPLATE_DIR .. "tram_track_1.street_template" -- one-way single track
local SPACING = 6   -- between parallel stop tracks: 1.5 + 3 m platform + 1.5
local LOOP_R = 15   -- half circle radius (m)

local function terminalUpdate(params)
	local count = (params.lts_tstops or 1) + 1 -- 2..4 stop tracks
	local L = LENGTHS[params.lts_length or 2] or 45
	print(string.format("[LucasTramStops] terminal loop: tracks=%d length=%d year=%s", count, L, tostring(params.year)))

	local xs = 50
	local pa = xs + 5
	local pb = pa + L
	local xe = pb + 5
	local ys = {}
	for k = 1, count do ys[k] = -3 - (k - 1) * SPACING end
	local yM = (ys[1] + ys[count]) / 2
	local cx, cy = xe + 30, yM + LOOP_R
	local k = 0.5523 * LOOP_R

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB, 0), p(0, 0) } }, result, "STREET",
		{ type = VANILLA_TRAM_TRACK, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })

	local segs = {}
	segs[#segs + 1] = cubic(p(0, 0), p(20, -3), EAST, EAST)                       -- entry
	for i = 1, count do
		segs[#segs + 1] = cubic(p(20, -3), p(xs, ys[i]), EAST, EAST)              -- fan
		segs[#segs + 1] = { p(xs, ys[i]), p(xe, ys[i]) }                          -- stop track
		segs[#segs + 1] = cubic(p(xe, ys[i]), p(cx, yM), EAST, EAST)              -- merge
	end
	segs[#segs + 1] = { p(cx, yM), p(cx + k, yM), p(cx + LOOP_R, cy - k), p(cx + LOOP_R, cy) }       -- half circle 1/2
	segs[#segs + 1] = { p(cx + LOOP_R, cy), p(cx + LOOP_R, cy + k), p(cx + k, cy + LOOP_R), p(cx, cy + LOOP_R) } -- 2/2
	segs[#segs + 1] = cubic(p(cx, cy + LOOP_R), p(20, 3), WEST, WEST)            -- return
	segs[#segs + 1] = cubic(p(20, 3), p(0, 0), WEST, WEST)                        -- back to the entry
	constructionutil.addEdges(segs, result, "STREET", { type = TRACK_1, tramTrackType = "NO" }, false, {}, {})
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local c = (pa + pb) / 2
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local xw = pa - 3
	local terminals = {}
	local walk = { p(xw, ys[1] + 4, 0) }
	for i = 1, count do
		local nodes = uniqueSorted({ xs, c, xe }, false)
		local tram = add(laneutil.createLane(line(nodes, ys[i]), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
		Ls[tram + 1].forwardOnly = true
		local yc = ys[i] - 3
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, tram, nodes, MODES_TRAMBUS, i)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year, fence = false })
		walk[#walk + 1] = p(xw, yc, 0)
		add(laneutil.createLane({ { p(xw, yc, 0), p(px0, yc, Z_PLATFORM) } }, { "PERSON" }, PERSON_SPEED, 2, false))
	end
	walk[#walk + 1] = p(xw, ys[count] - 3 - 6, 0)
	add(laneutil.createLane(path(walk), { "PERSON" }, PERSON_SPEED, 2, true)) -- linkable ends join nearby paths
	addCrosswalkPaint(sub.models, xw, ys[count] - 1.5, ys[1] + 2)

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB)
	result.cost = 50000 + 20000 * count
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Head-end terminal ("Kopfendstelle"): one entry track fans out into 1-4 stop tracks that end at a head
-- platform (curb), no car lanes. Trams turn back at the track ends.
--   type 1 "tram street": every stop track is a two-way vanilla tram track ending in a dead end; trams stop
--          on the arriving lane and turn at the dead end like vehicles at a street end (to be verified).
--   type 2 "rail": tram-only rail track (our tram_rail template); trams reverse at the stop like trains.
--          Terminals sit directly on the track (vanilla rail station way: vehicleNode = { -1, node index
--          counted over all edge lists }).
local TRAM_RAIL = TEMPLATE_DIR .. "tram_rail.street_template"
local RAIL_MODES = { "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }

local function addHeadPlatform(models, x, y0, y1, year)
	-- platform across the track ends (model y along world y), 3 m deep, as the "curb" of the terminal
	local dir = "::/stations/street/modular_street_station/models/era_" .. eraOf(year) .. "/"
	local len = y1 - y0
	local n = math.max(1, math.ceil(len / 10))
	local tile = len / n
	for i = 1, n do
		models[#models + 1] = { id = dir .. "pltfrm_r_rep.mdl",
			transf = transf.scaleXYZRotZTransl(vec3.new(PLATFORM_W / 10, tile / 10, 1), 0, vec3.new(x, y0 + tile * (i - 0.5), 0)) }
	end
end

local function headUpdate(params)
	local count = params.lts_htracks or 2
	local L = LENGTHS[params.lts_length or 2] or 45
	local rail = (params.lts_htype or 1) == 2
	print(string.format("[LucasTramStops] head terminal: tracks=%d length=%d rail=%s year=%s",
		count, L, tostring(rail), tostring(params.year)))

	local spacing = rail and 6 or 11            -- rail: 1.5 + 3 m platform + 1.5; street: 11 m wide tram track
	local platOff = rail and 3 or 5.5           -- platform centre below the track centre line
	local xs = 50                               -- end of the fan
	local pa = xs + 5
	local pb = pa + L
	local c = (pa + pb) / 2
	local xe = pb + 8                           -- track ends (dead ends)
	local xh = xe + 2.5                         -- head platform centre line
	local ys = {}
	for k = 1, count do ys[k] = -(k - 1) * spacing end

	local result = { subconstructions = {} }
	local edgeType = rail and "TRACK" or "STREET"
	local template = rail and TRAM_RAIL or VANILLA_TRAM_TRACK
	local trackType = rail and "NO" or "ELECTRIC"
	constructionutil.addEdges({ { p(-STUB, 0), p(0, 0) } }, result, edgeType,
		{ type = template, tramTrackType = trackType }, false, { 0 }, { 0 })

	local segs, stopEntry = {}, {}
	for k = 1, count do
		local chord = { xs, ys[k] }
		local len = math.sqrt(chord[1] ^ 2 + chord[2] ^ 2)
		segs[#segs + 1] = cubic(p(0, 0), p(xs, ys[k]), { chord[1] / len, chord[2] / len }, EAST) -- fan
		if rail then
			segs[#segs + 1] = { p(xs, ys[k]), p(c, ys[k]) }      -- to the stop position
			stopEntry[k] = 2 * #segs - 1                         -- 0-based entry index of the node at x = c
			segs[#segs + 1] = { p(c, ys[k]), p(xe, ys[k]) }      -- on to the dead end
		else
			segs[#segs + 1] = { p(xs, ys[k]), p(xe, ys[k]) }
		end
	end
	constructionutil.addEdges(segs, result, edgeType, { type = template, tramTrackType = trackType }, false, {}, {})
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end
	local entriesBefore = 2 -- the stub list has one edge = 2 entries

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local terminals = {}
	for k = 1, count do
		local yc = ys[k] - platOff
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		local i = indexOf(platNodes, c)
		if rail then
			terminals[#terminals + 1] = {
				tag = k,
				personEdges = { { plat, i - 1 }, { plat, i } },
				personNodes = { { plat, i } },
				vehicleNode = { -1, entriesBefore + stopEntry[k] },
				transportModes = RAIL_MODES,
				passengers = true,
				cargo = false,
			}
		else
			-- stopping lane on the arriving (right) lane of the two-way track, joined at the track's ends
			local nodes = uniqueSorted({ xs, c, xe }, false)
			local tram = add(laneutil.createLane(line(nodes, ys[k] - Y_TRAM_TRACK), MODES_TRAM, VEHICLE_SPEED, 3, false))
			Ls[tram + 1].forwardOnly = true
			terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, tram, nodes, MODES_TRAM, k)
		end
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year, fence = false })
		-- walkway from the platform end to the head platform
		add(laneutil.createLane(path({ p(px1, yc, Z_PLATFORM), p(xh, yc, Z_PLATFORM) }), { "PERSON" }, PERSON_SPEED, 2, false))
	end

	-- head platform across all track ends, with linkable walkways at both sides
	local yTop, yBottom = ys[1] + 4, ys[count] - platOff - 3
	addHeadPlatform(sub.models, xh, yBottom, yTop, params.year)
	local head = { p(xh, yTop + 4, 0), p(xh, yTop, Z_PLATFORM) }
	for k = 1, count do head[#head + 1] = p(xh, ys[k] - platOff, Z_PLATFORM) end
	head[#head + 1] = p(xh, yBottom, Z_PLATFORM)
	head[#head + 1] = p(xh, yBottom - 4, 0)
	add(laneutil.createLane(path(head), { "PERSON" }, PERSON_SPEED, 2, true))

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = {
		transf = transf.transl(vec3.new(-STUB, 0, 0)),
		snapToBaseEdgeTypes = rail and { "TRACK", "STREET" } or { "STREET" },
		allowSnapToBaseEdgeEnds = true,
	}
	result.cost = 40000 + 20000 * count
	result.maintenanceCost = math.floor(result.cost / 6)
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
	headFn = function(captureParams, params) return headUpdate(params) end,
}
end

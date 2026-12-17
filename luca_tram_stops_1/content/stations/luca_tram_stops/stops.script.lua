-- Luca's Tram Stops: all stop constructions (island stop, terminal loop, head terminal) in one script,
-- so no cross-file require of mod files is needed.
--
-- Local frame of every stop: x = along the street (build direction of the edges), y = left of x, z = up.
-- Direction A travels +x, direction B travels -x. Right-hand traffic: each platform sits RIGHT of its
-- track in the direction of travel (A: platform at smaller y than its track, B: at larger y).
--
-- Two building blocks:
-- * Street edges (island stop): the engine draws road, car lanes, sidewalks and tracks. Terminals cannot
--   use lanes of edges (wiki), so stopping lanes (laneLists) lie on the edge's tram paths.
-- * Tram lanes as laneLists with drawn rails (loop/head terminal, crossovers): we place the vanilla
--   rail piece and our own track-bed quad along the lanes. "Rail-like" lanes (tram + tram-track modes,
--   bidirectional, needsReservation) let trams reverse like trains; this is the technique the Ultimate
--   Light Rail mod uses (learned from it, own code).
-- Facts used here (notes/findings.md): edges >= 20 m; platform person lanes need the track on the LEFT of
-- the lane direction; base-game files need "::/"; meshes need uint32 indices.
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

local TEMPLATE_DIR = "luca_tram_stops::/infrastructure/street/luca_tram_stops/"
local VANILLA_TRAM_SMALL = "::/infrastructure/street/town/town_new_small_tram_electrified.street_template"
local VANILLA_TRAM_TRACK = "::/infrastructure/street/tram/tram_new.street_template"
local CROSSWALK = "luca_tram_stops::/models/luca_tram_stops/crosswalk.mdl"   -- 3 m x 2.5 m painted piece
local PAVING = "luca_tram_stops::/models/luca_tram_stops/trampaving.mdl"     -- 4 m x 4 m track bed piece
local RAIL = "::/infrastructure/track/shared/single_rail.mdl"                 -- vanilla 4 m rail, top at z 0.53

local LENGTHS = { 30, 45, 60, 75 }
local STUB = 40          -- street piece at each end (m); short pieces next to wide sections were refused
local MARGIN = 15        -- street between platform end and the end of the stop section (m)
local XOVER = 30         -- crossover length (m)
local CAP = 0.8          -- platform end cap length (m)
local PLATFORM_W = 3.0   -- platform width (m)
local Z_PLATFORM = 0.3
local Z_SIDEWALK = 0.15
local SIDEWALK_PATH = 1.65 -- sidewalk path beyond the curb (3 m lane centre 1.5 + vanilla offset 0.15)
local TRACK_PATHS = { 2.5, 8.5 }      -- island: tram paths from the centre, track 1 and 2 per direction
local PLATFORM_CENTRES = { 5.5, 11.5 } -- island: platform 1 = 4..7 m, platform 2 = 10..13 m from the centre
local HALF_GAUGE = 1.435 / 2
local BED_W = 3.2                      -- drawn track bed width (m)

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
local MODES_TRAMBUS = { "BUS", "TRAM", "ELECTRIC_TRAM" }
local MODES_TRAM = { "TRAM", "ELECTRIC_TRAM" }
local MODES_RAILTRAM = { "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }

-- ---------------------------------------------------------------------------------------------------
-- geometry helpers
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

-- cubic segment from a to b, leaving a along unit dir da and arriving at b along unit dir db
local function cubic(a, b, da, db)
	local d = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / 3
	return { a, p(a[1] + da[1] * d, a[2] + da[2] * d), p(b[1] - db[1] * d, b[2] - db[2] * d), b }
end
local EAST, WEST = { 1, 0 }, { -1, 0 }

-- points along a 2-point (straight) or 4-point (cubic) segment
local function sample(seg)
	if #seg == 2 then
		local a, b = seg[1], seg[2]
		local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		local n = math.max(1, math.ceil(len / 12)) -- straight: long pieces (a rail stretches without visible change)
		local pts = {}
		for i = 0, n do local t = i / n; pts[#pts + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end
		return pts
	end
	local P0, P1, P2, P3 = seg[1], seg[2], seg[3], seg[4]
	local approx = math.sqrt((P3[1] - P0[1]) ^ 2 + (P3[2] - P0[2]) ^ 2)
	local n = math.max(4, math.ceil(approx / 2.5))
	local pts = {}
	for i = 0, n do
		local t = i / n
		local u = 1 - t
		local a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
		pts[#pts + 1] = { a * P0[1] + b * P1[1] + c * P2[1] + d * P3[1], a * P0[2] + b * P1[2] + c * P2[2] + d * P3[2] }
	end
	return pts
end

-- Draw a tram track along segments: two vanilla rail pieces (flush with the ground) and, if bed, a
-- track-bed strip. The rail piece is 4 m long along x, so it is scaled to each step's length.
local function addTrackVisual(models, segs, bed)
	for _, seg in ipairs(segs) do
		local pts = sample(seg)
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(dx * dx + dy * dy)
			if len > 0.01 then
				local nx, ny = -dy / len, dx / len
				local mx, my = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
				for _, side in ipairs({ -1, 1 }) do
					models[#models + 1] = { id = RAIL, transf = { dx / 4, dy / 4, 0, 0, nx, ny, 0, 0, 0, 0, 1, 0,
						mx + side * HALF_GAUGE * nx, my + side * HALF_GAUGE * ny, -0.52, 1 } }
				end
				if bed then
					models[#models + 1] = { id = PAVING, transf = { dx / 4, dy / 4, 0, 0, nx * BED_W / 4, ny * BED_W / 4, 0, 0,
						0, 0, 1, 0, mx, my, 0, 1 } }
				end
			end
		end
	end
end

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

-- lanes
local function streetTramLane(segs, modes)
	local lane = laneutil.createLane(segs, modes or MODES_TRAM, VEHICLE_SPEED, 3, false)
	lane.forwardOnly = true
	return lane
end

-- rail-like lane: trams may reverse on it (bidirectional) and it is reserved like a rail track
local function railLane(segs, bidirectional)
	local lane = laneutil.createLane(segs, MODES_RAILTRAM, 40, 3, false)
	lane.forwardOnly = not bidirectional
	lane.needsReservation = true
	return lane
end

-- ---------------------------------------------------------------------------------------------------
-- platform kit: surface, end caps, shelter, benches, optional fence (with a gap at the crossing).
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

	local shelterX = kit.shelterX or (kit.xa + kit.xb) / 2
	models[#models + 1] = { id = shelterOf(kit.year),
		transf = transf.mul(transf.transl(vec3.new(shelterX, kit.yc, Z_PLATFORM)), transf.rotZ(face)) }
	for _, bx in ipairs({ shelterX - 7, shelterX + 6 }) do
		if bx > kit.xa + 2 and bx < kit.xb - 3 and (not kit.gapX or math.abs(bx - kit.gapX) > 3) then
			models[#models + 1] = { id = "::/assets/stations/street/bench_era_" .. era .. "_rep_1.mdl",
				transf = transf.mul(transf.transl(vec3.new(bx, kit.yc + outer * 0.9, Z_PLATFORM)), transf.rotZ(face)) }
		end
	end

	if kit.fence then -- vanilla harbour railing pieces (6.25 m), depth squeezed; no fence at the crossing
		local runs = { { kit.xa + 1.0, kit.xb - 1.0 } }
		if kit.gapX then runs = { { kit.xa + 1.0, kit.gapX - 2.0 }, { kit.gapX + 2.0, kit.xb - 1.0 } } end
		for _, r in ipairs(runs) do
			if r[2] - r[1] > 2 then
				local m = math.max(1, math.floor((r[2] - r[1]) / 6.25 + 0.5))
				local seg = (r[2] - r[1]) / m
				for i = 1, m do
					local cx = r[1] + seg * (i - 0.5)
					models[#models + 1] = { id = "::/stations/water/models/safeguard_metal.mdl",
						transf = transf.scaleXYZRotZTransl(vec3.new(seg / 6.25, 0.25, 0.8), face,
							vec3.new(cx, kit.yc + outer * (PLATFORM_W / 2 - 0.35), Z_PLATFORM)) }
				end
			end
		end
	end
end

-- painted crossing at x from y0 to y1 (pieces of about 2.5 m across)
local function addCrosswalkPaint(models, x, y0, y1)
	if y1 - y0 < 0.5 then return end
	local n = math.max(1, math.floor((y1 - y0) / 2.5 + 0.5))
	local w = (y1 - y0) / n
	for i = 1, n do
		models[#models + 1] = { id = CROSSWALK,
			transf = transf.scaleXYZRotZTransl(vec3.new(1, w / 2.5, 1), 0, vec3.new(x, y0 + w * (i - 0.5), 0)) }
	end
end

-- platform person lane: runs +x for direction A and -x for direction B (track on the lane's left)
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

-- walkway across a row of platforms at x: points from y0 down to y1 (y0 > y1), stepping onto every
-- platform (z 0.3) listed in plats = { {yCentre, halfWidth}, ... } (sorted from high y to low y)
local function crossingPoints(x, yStart, zStart, plats, yEnd, zEnd)
	local pts = { p(x, yStart, zStart) }
	for _, pl in ipairs(plats) do
		local top, bottom = pl[1] + pl[2], pl[1] - pl[2]
		pts[#pts + 1] = p(x, top + 0.1, 0); pts[#pts + 1] = p(x, top, Z_PLATFORM)
		pts[#pts + 1] = p(x, pl[1], Z_PLATFORM)
		pts[#pts + 1] = p(x, bottom, Z_PLATFORM); pts[#pts + 1] = p(x, bottom - 0.1, 0)
	end
	pts[#pts + 1] = p(x, yEnd, zEnd)
	return pts
end

-- ---------------------------------------------------------------------------------------------------
-- Island stop. Layouts: street size and car lanes per direction passing the stop.
local LAYOUTS = {
	{ stub = "track", n = 0 },    -- 2 lanes, tram only (no cars)
	{ stub = "small", n = 1 },    -- 2 lanes, 1 car lane passes (connects to the vanilla small tram street)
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
	local rev = params.lts_reverse or 1                         -- 1 none, 2 start, 3 end, 4 both
	local revW, revE = (rev == 2 or rev == 4), (rev == 3 or rev == 4)
	local reversing = revW or revE

	local section = "island_c" .. n .. "_t" .. tracks .. (n == 0 and "" or (buses and "_bus" or "_tram"))
	local yZone = tracks == 1 and 7 or 13                         -- tram lanes incl. platforms, per side
	local yCurb = yZone + (n >= 1 and (5 + 4 * (n - 1)) or 0)      -- inner edge of the sidewalk
	local ySidewalk = yCurb + SIDEWALK_PATH
	local tramLook = not buses                                     -- tram-only: draw the track bed

	local stub, stubTrack
	if layout.stub == "track" then stub, stubTrack = VANILLA_TRAM_TRACK, "ELECTRIC"
	elseif layout.stub == "small" then stub, stubTrack = VANILLA_TRAM_SMALL, "ELECTRIC"
	else stub, stubTrack = TEMPLATE_DIR .. layout.stub .. (buses and "_bus" or "_tram") .. ".street_template", "NO" end

	print(string.format("[LucasTramStops] island: section=%s stub=%s length=%d reverse=%d year=%s",
		section, layout.stub, L, rev, tostring(params.year)))

	local pa, pb, c = -L / 2, L / 2, 0
	local W = pa - MARGIN - (revW and (XOVER + 10) or 0)
	local E = pb + MARGIN + (revE and (XOVER + 10) or 0)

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
	local shelterX = c + math.min(10, L / 2 - 6)
	local terminals = {}
	for j = 1, tracks do
		local y, yc = TRACK_PATHS[j], PLATFORM_CENTRES[j]
		local xsA, xsB = { W, c, E }, { W, c, E }
		local withXover = reversing and j == 1
		if withXover and revW then
			for _, x in ipairs({ W + 5, W + 5 + XOVER }) do xsA[#xsA + 1] = x; xsB[#xsB + 1] = x end
		end
		if withXover and revE then
			for _, x in ipairs({ E - 5 - XOVER, E - 5 }) do xsA[#xsA + 1] = x; xsB[#xsB + 1] = x end
		end
		local nodesA, nodesB = uniqueSorted(xsA, false), uniqueSorted(xsB, true)
		local tramA, tramB
		if withXover then
			tramA = add(railLane(line(nodesA, -y), true))
			tramB = add(railLane(line(nodesB, y), true))
		else
			tramA = add(streetTramLane(line(nodesA, -y), buses and MODES_TRAMBUS or MODES_TRAM))
			tramB = add(streetTramLane(line(nodesB, y), buses and MODES_TRAMBUS or MODES_TRAM))
		end
		local laneA, platNodesA = platformLane({ px0, c, px1 }, -yc, "A")
		local laneB, platNodesB = platformLane({ px0, c, px1 }, yc, "B")
		local platA, platB = add(laneA), add(laneB)
		-- rail-like stops (with crossover) serve trams only; buses cannot reverse
		local modes = withXover and MODES_RAILTRAM or (buses and MODES_TRAMBUS or MODES_TRAM)
		terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA, nodesA, modes, 2 * j - 1)
		terminals[#terminals + 1] = makeTerminal(platB, platNodesB, c, tramB, nodesB, modes, 2 * j)
		-- fence only on the outermost platform; gap at the crossing in the middle
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = -yc, year = params.year,
			fence = j == tracks, gapX = c, shelterX = shelterX })
		addPlatformKit(sub.models, { dir = "B", xa = pa, xb = pb, yc = yc, year = params.year,
			fence = j == tracks, gapX = c, shelterX = shelterX })
		-- rails the engine does not draw: the whole tram-only section and every second track
		local drawRails = n == 0 or j == 2
		if drawRails or tramLook then
			addTrackVisual(sub.models, { { p(W, -y), p(E, -y) }, { p(W, y), p(E, y) } }, tramLook)
		end
	end

	-- crossovers (scissors) between the two inner tracks, drawn with rails
	local function crossover(x0)
		for _, s in ipairs({ -1, 1 }) do
			local seg = { cubic(p(x0, s * TRACK_PATHS[1]), p(x0 + XOVER, -s * TRACK_PATHS[1]), EAST, EAST) }
			add(railLane(seg, true))
			addTrackVisual(sub.models, seg, tramLook)
		end
	end
	if revW then crossover(W + 5) end
	if revE then crossover(E - 5 - XOVER) end

	-- one crossing in the middle: sidewalk -> platforms -> sidewalk, zebras only on the road and track parts
	local plats = {}
	for j = tracks, 1, -1 do plats[#plats + 1] = { PLATFORM_CENTRES[j], PLATFORM_W / 2 } end
	for j = 1, tracks do plats[#plats + 1] = { -PLATFORM_CENTRES[j], PLATFORM_W / 2 } end
	local yStart = n >= 1 and ySidewalk or (yZone + 2.5)
	local zEnd = n >= 1 and Z_SIDEWALK or 0
	local pts = crossingPoints(c, yStart, zEnd, plats, -yStart, zEnd)
	if n >= 1 then -- step down/up at the curbs
		table.insert(pts, 2, p(c, yCurb - 0.1, 0))
		table.insert(pts, #pts, p(c, -(yCurb - 0.1), 0))
	end
	add(laneutil.createLane(path(pts), { "PERSON" }, PERSON_SPEED, 2, true))
	local yOuter = PLATFORM_CENTRES[tracks] + PLATFORM_W / 2
	if n >= 1 then
		addCrosswalkPaint(sub.models, c, yOuter, yCurb)
		addCrosswalkPaint(sub.models, c, -yCurb, -yOuter)
	end
	addCrosswalkPaint(sub.models, c, -(PLATFORM_CENTRES[1] - PLATFORM_W / 2), PLATFORM_CENTRES[1] - PLATFORM_W / 2)
	if tracks == 2 then
		local a, b = PLATFORM_CENTRES[1] + PLATFORM_W / 2, PLATFORM_CENTRES[2] - PLATFORM_W / 2
		addCrosswalkPaint(sub.models, c, a, b)
		addCrosswalkPaint(sub.models, c, -b, -a)
	end

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(W - STUB)
	result.cost = 40000 + 20000 * tracks + 10000 * n + (reversing and 20000 or 0)
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Terminal loop: entry (vanilla tram-only street) -> the track fans out into 2-4 parallel stop tracks
-- (one direction, platform right of each), they merge and a single track turns in a half circle and runs
-- back to the entry. Everything inside is laneLists with drawn rails and track bed (no street junctions).
local SPACING = 6   -- between parallel stop tracks: 1.5 + 3 m platform + 1.5
local LOOP_R = 12   -- half circle radius (m)

local function terminalUpdate(params)
	local count = (params.lts_tstops or 1) + 1 -- 2..4 stop tracks
	local L = LENGTHS[params.lts_length or 2] or 45
	print(string.format("[LucasTramStops] terminal loop: tracks=%d length=%d year=%s", count, L, tostring(params.year)))

	local xs = 45
	local pa = xs + 3
	local pb = pa + L
	local c = (pa + pb) / 2
	local xe = pb + 3
	local ys = {}
	for k = 1, count do ys[k] = -2.5 - (k - 1) * SPACING end
	local yM = (ys[1] + ys[count]) / 2
	local xm = xe + 25
	local cy = yM + LOOP_R
	local kk = 0.5523 * LOOP_R

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB, 0), p(0, 0) } }, result, "STREET",
		{ type = VANILLA_TRAM_TRACK, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end
	local function track(segs)
		addTrackVisual(sub.models, segs, true)
		return add(streetTramLane(segs))
	end

	track({ { p(0, -2.5), p(10, -2.5) } })                                    -- entry
	local terminals = {}
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	for k = 1, count do
		track({ cubic(p(10, -2.5), p(xs, ys[k]), EAST, EAST) })                -- fan
		local nodes = { xs, c, xe }
		local stop = track(line(nodes, ys[k]))                                  -- stop track
		track({ cubic(p(xe, ys[k]), p(xm, yM), EAST, EAST) })                  -- merge
		local yc = ys[k] - 3
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, stop, nodes, MODES_TRAM, k)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year,
			fence = false, gapX = c, shelterX = c + math.min(10, L / 2 - 6) })
	end
	track({ { p(xm, yM), p(xm + kk, yM), p(xm + LOOP_R, cy - kk), p(xm + LOOP_R, cy) },              -- half circle
		{ p(xm + LOOP_R, cy), p(xm + LOOP_R, cy + kk), p(xm + kk, cy + LOOP_R), p(xm, cy + LOOP_R) } })
	track({ cubic(p(xm, cy + LOOP_R), p(10, 2.5), WEST, WEST) })              -- back to the entry
	track({ { p(10, 2.5), p(0, 2.5) } })                                      -- exit

	-- crossing in the middle over all stop tracks, onto every platform
	local plats = {}
	for k = 1, count do plats[#plats + 1] = { ys[k] - 3, PLATFORM_W / 2 } end
	add(laneutil.createLane(path(crossingPoints(c, ys[1] + 3, 0, plats, ys[count] - 3 - PLATFORM_W / 2 - 4, 0)),
		{ "PERSON" }, PERSON_SPEED, 2, true))
	addCrosswalkPaint(sub.models, c, ys[1] - 1.5, ys[1] + 3)
	for k = 2, count do addCrosswalkPaint(sub.models, c, ys[k] - 1.5, ys[k] + 1.5) end

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB)
	result.cost = 50000 + 20000 * count
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Head terminal ("Kopfendstelle"): entry (vanilla two-way tram-only street) -> 1-4 single stop tracks
-- side by side, each with its own platform, ending at a head platform. Trams arrive on a branch from the
-- incoming lane, stop, reverse (rail-like lanes) and leave on a branch into the outgoing lane.
-- With one stop track this is a single track used in both directions.
local function headUpdate(params)
	local count = params.lts_htracks or 2
	local L = LENGTHS[params.lts_length or 2] or 45
	print(string.format("[LucasTramStops] head terminal: tracks=%d length=%d year=%s", count, L, tostring(params.year)))

	local xs = 40
	local pa = xs + 3
	local pb = pa + L
	local c = (pa + pb) / 2
	local xt = pb + 2           -- track ends
	local xh = xt + 2           -- head platform centre line
	local ys = {}
	for k = 1, count do ys[k] = ((count + 1) / 2 - k) * SPACING end

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB, 0), p(0, 0) } }, result, "STREET",
		{ type = VANILLA_TRAM_TRACK, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local function drawn(segs, lane) addTrackVisual(sub.models, segs, true); return add(lane) end
	local inSeg, outSeg = { { p(0, -2.5), p(10, -2.5) } }, { { p(10, 2.5), p(0, 2.5) } }
	drawn(inSeg, streetTramLane(inSeg))
	drawn(outSeg, streetTramLane(outSeg))

	local terminals = {}
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	for k = 1, count do
		local fanIn = { cubic(p(10, -2.5), p(xs, ys[k]), EAST, EAST) }
		local fanOut = { cubic(p(xs, ys[k]), p(10, 2.5), WEST, WEST) }
		drawn(fanIn, railLane(fanIn, false))
		drawn(fanOut, railLane(fanOut, false))
		local nodes = { xs, c, xt }
		local stopSegs = line(nodes, ys[k])
		local stop = drawn(stopSegs, railLane(stopSegs, true))
		local yc = ys[k] - 3
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, stop, nodes, MODES_RAILTRAM, k)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year, fence = false })
		-- walkway from the platform end onto the head platform
		add(laneutil.createLane(path({ p(px1, yc, Z_PLATFORM), p(xh, yc, Z_PLATFORM) }), { "PERSON" }, PERSON_SPEED, 2, false))
	end

	-- head platform (the curb at the track ends), linkable at both sides
	local yTop, yBottom = ys[1] + 1.5, ys[count] - 3 - PLATFORM_W / 2
	local era = eraOf(params.year)
	local len = yTop - yBottom
	local m = math.max(1, math.ceil(len / 10))
	local tile = len / m
	for i = 1, m do
		sub.models[#sub.models + 1] = { id = "::/stations/street/modular_street_station/models/era_" .. era .. "/pltfrm_r_rep.mdl",
			transf = transf.scaleXYZRotZTransl(vec3.new(PLATFORM_W / 10, tile / 10, 1), 0, vec3.new(xh, yBottom + tile * (i - 0.5), 0)) }
	end
	local head = { p(xh, yTop + 4, 0), p(xh, yTop, Z_PLATFORM) }
	for k = 1, count do head[#head + 1] = p(xh, ys[k] - 3, Z_PLATFORM) end
	head[#head + 1] = p(xh, yBottom, Z_PLATFORM)
	head[#head + 1] = p(xh, yBottom - 4, 0)
	add(laneutil.createLane(path(head), { "PERSON" }, PERSON_SPEED, 2, true))

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB)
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

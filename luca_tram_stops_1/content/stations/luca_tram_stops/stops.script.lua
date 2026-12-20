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
local VANILLA_TRAM_TRACK = "::/infrastructure/street/tram/tram_new.street_template"
local CROSSWALK = "luca_tram_stops::/models/luca_tram_stops/crosswalk.mdl"   -- 3 m x 2.5 m painted piece
local TRACK = "luca_tram_stops::/models/luca_tram_stops/tramtrack.mdl"       -- 4 x 2 m vanilla tram track texture
local TRACK_1M = "luca_tram_stops::/models/luca_tram_stops/tramtrack_1m.mdl" -- 1 x 2 m piece for curves
local WIRE = "luca_tram_stops::/models/luca_tram_stops/tramwire.mdl"        -- 4 m overhead wire piece
local MAST = "::/assets/streets/tram_pole_crossbar.mdl" -- vanilla tram mast; arm along +y, ends 3.13 m out at z 5.2
local POLE = "::/assets/streets/tram_pole.mdl"          -- vanilla plain tram mast (cross-span ends)
local BUMPER = "::/infrastructure/track/standard/bumper_standard.mdl" -- vanilla buffer stop
local WIRE_Z = 4.6      -- contact wire height (vanilla wire measured ~0.6 m under the arm)
local ARM_Z = 5.2       -- end of the mast arm / height of cross-span wires
local MAST_REACH = 3.0  -- a mast this far beside a track holds the wire over it
local MAST_SPACING = 18 -- max distance between supports along a wire (m)
-- (Idea kept for later, user: "grass through tracks" = bare vanilla rails ::/infrastructure/track/shared/single_rail.mdl
--  without paving, as the round-4 terminals looked.)
local GRAVEL_GTEX = "::/infrastructure/street/shared/street_fill.gtex"        -- gravel, as under vanilla tram tracks
local WALK_GTEX = "::/infrastructure/street/shared/pedestrian_connection.gtex" -- paved walk

local LENGTHS = { 30, 45, 60, 75 }
local XOVER = 25         -- crossover length (m); 20 m looked harsh (radius ~20 m), 25 m ~ 31 m
local SW = 30            -- switch length of the second track (m); 18 m looked kinked
local STUB_TRAM = 20     -- end piece length for tram-only stops (narrow, no need for 40 m)
-- 2 tracks per direction: switched off for release (routing crash "AppendUntilEndOfStation" whenever a
-- vehicle routes through a 2-track stop, findings §34). The code stays; set to true to work on it again
-- (planned: rebuild the second track from rail-like lanes).
local TWO_TRACKS_ENABLED = false
local STOP_COST = 30000  -- per stop, as one side of the vanilla Two-Sided Road Stop (60000 / 10000 per year)
local CAP = 0.8          -- platform end cap length (m)
local PLATFORM_W = 3.0   -- platform width (m)
local Z_PLATFORM = 0.3
local Z_SIDEWALK = 0.15
local SIDEWALK_PATH = 1.65 -- sidewalk path beyond the curb (3 m lane centre 1.5 + vanilla offset 0.15)
local TRACK_PATHS = { 2.5, 8.5 }      -- island: tram paths from the centre, track 1 and 2 per direction
local PLATFORM_CENTRES = { 5.5, 11.5 } -- island: platform 1 = 4..7 m, platform 2 = 10..13 m from the centre

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
-- lane modes; elec = electrified (electric trams allowed)
local function streetModes(buses, elec)
	local m = buses and { "BUS", "TRAM" } or { "TRAM" }
	if elec then m[#m + 1] = "ELECTRIC_TRAM" end
	return m
end
local function railModes(elec)
	return elec and { "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" } or { "TRAM", "TRAM_TRACK" }
end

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
		local n = math.max(1, math.ceil(len / 4)) -- 4 m pieces (the mesh length)
		local pts = {}
		for i = 0, n do local t = i / n; pts[#pts + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end
		return pts
	end
	local P0, P1, P2, P3 = seg[1], seg[2], seg[3], seg[4]
	local approx = math.sqrt((P3[1] - P0[1]) ^ 2 + (P3[2] - P0[2]) ^ 2)
	local n = math.max(4, math.ceil(approx / 2.5)) -- curves: shorter pieces
	local pts = {}
	for i = 0, n do
		local t = i / n
		local u = 1 - t
		local a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
		pts[#pts + 1] = { a * P0[1] + b * P1[1] + c * P2[1] + d * P3[1], a * P0[2] + b * P1[2] + c * P2[2] + d * P3[2] }
	end
	return pts
end

-- ground strip polygons along segments (terrain texture, visible where no street lies)
local function addGroundStrip(sub, segs, width, gtex)
	sub.groundFaces = sub.groundFaces or {}
	local h = width / 2
	for _, seg in ipairs(segs) do
		local pts = sample(seg)
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(dx * dx + dy * dy)
			if len > 0.01 then
				-- extend each piece a little so neighbouring pieces overlap in curves
				local ex, ey = dx / len * 0.3, dy / len * 0.3
				local nx, ny = -dy / len * h, dx / len * h
				sub.groundFaces[#sub.groundFaces + 1] = {
					face = { { a[1] - ex + nx, a[2] - ey + ny, 0 }, { a[1] - ex - nx, a[2] - ey - ny, 0 },
						{ b[1] + ex - nx, b[2] + ey - ny, 0 }, { b[1] + ex + nx, b[2] + ey + ny, 0 } },
					modes = { { type = "FILL", key = gtex } },
				}
			end
		end
	end
end

-- Overhead line for drawn tracks (the engine wires only street edges). Wires are straight pieces
-- between supports (a real wire cannot bend in the air): one stretched 4 m wire model per span.
local function wireModel(sub, a, b, za, zb)
	local dx, dy, dz = b[1] - a[1], b[2] - a[2], (zb or za) - za
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len < 0.01 then return end
	local hl = math.sqrt(dx * dx + dy * dy)
	local nx, ny = hl > 0.01 and -dy / hl or 0, hl > 0.01 and dx / hl or 1
	if hl < 0.01 then nx, ny = 0, 1 end
	-- x axis along the wire (scaled), y axis horizontal across, z = x cross y (right-handed)
	local ux, uy, uz = dx / len, dy / len, dz / len
	local zx, zy, zz = uy * 0 - uz * ny, uz * nx - ux * 0, ux * ny - uy * nx
	sub.models[#sub.models + 1] = { id = WIRE, transf = { dx / 4, dy / 4, dz / 4, 0, nx, ny, 0, 0, zx, zy, zz, 0,
		(a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (za + (zb or za)) / 2, 1 } }
end

-- contact wire along a polyline of support points {x, y}
local function addWireLine(sub, pts)
	for i = 1, #pts - 1 do wireModel(sub, pts[i], pts[i + 1], WIRE_Z) end
end

-- short vertical dropper from the arm / cross-span down to the contact wire
local function addDropper(sub, x, y)
	sub.models[#sub.models + 1] = { id = WIRE,
		transf = { 0, 0, (ARM_Z - WIRE_Z) / 4, 0, 0, 1, 0, 0, -1, 0, 0, 0, x, y, (ARM_Z + WIRE_Z) / 2, 1 } }
end

-- Arm mast beside a track at (x, yTrack - armDir * MAST_REACH); its arm reaches over the track
local function addArmMast(sub, x, yTrack, armDir)
	sub.models[#sub.models + 1] = { id = MAST,
		transf = transf.mul(transf.transl(vec3.new(x, yTrack - armDir * MAST_REACH, 0)), transf.rotZ(armDir > 0 and 0 or math.pi)) }
	addDropper(sub, x, yTrack)
end

-- Cross-span at x between plain masts at y0 and y1, with a dropper over every wire point in ys
local function addCrossSpan(sub, x, y0, y1, ys)
	for _, y in ipairs({ y0, y1 }) do
		sub.models[#sub.models + 1] = { id = POLE, transf = transf.transl(vec3.new(x, y, 0)) }
	end
	wireModel(sub, { x, y0 }, { x, y1 }, ARM_Z)
	for _, y in ipairs(ys) do addDropper(sub, x, y) end
end

-- Support positions from x0 to x1, at most MAST_SPACING apart, kept 5 m clear of the shelter.
local function mastXs(x0, x1, shelterX)
	local n = math.max(1, math.ceil((x1 - x0) / MAST_SPACING))
	local xs = {}
	for i = 0, n do
		local x = x0 + (x1 - x0) * i / n
		if math.abs(x - shelterX) < 5 then
			x = (x < shelterX) and (shelterX - 5) or (shelterX + 5)
			if x < x0 or x > x1 then x = nil end
		end
		if x then xs[#xs + 1] = x end
	end
	return xs
end

-- point of a cubic segment at a given x (x rises monotonically along our switch curves)
local function cubicAtX(seg, x)
	local function at(t)
		local u = 1 - t
		local a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
		return { a * seg[1][1] + b * seg[2][1] + c * seg[3][1] + d * seg[4][1], a * seg[1][2] + b * seg[2][2] + c * seg[3][2] + d * seg[4][2] }
	end
	local lo, hi = 0, 1
	local rising = seg[4][1] > seg[1][1]
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if (at(mid)[1] < x) == rising then lo = mid else hi = mid end
	end
	return at((lo + hi) / 2)
end

-- Draw a tram track along segments with the vanilla tram track texture (4 m pieces). With ground, a gravel
-- strip is painted underneath, as vanilla tram-only tracks have (only visible where no street lies).
local function addTrackVisual(sub, segs, ground)
	for _, seg in ipairs(segs) do
		-- straights: 4 m pieces; curves: 1 m pieces (2.5 m pieces showed corners in switches and crossovers)
		local curve = #seg == 4
		local pts, id, unit = sample(seg), TRACK, 4
		if curve then
			local fine = {}
			local P0, P1, P2, P3 = seg[1], seg[2], seg[3], seg[4]
			local approx = 0
			for i = 1, #pts - 1 do approx = approx + math.sqrt((pts[i + 1][1] - pts[i][1]) ^ 2 + (pts[i + 1][2] - pts[i][2]) ^ 2) end
			local n = math.max(4, math.ceil(approx))
			for i = 0, n do
				local t = i / n
				local u = 1 - t
				local a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
				fine[#fine + 1] = { a * P0[1] + b * P1[1] + c * P2[1] + d * P3[1], a * P0[2] + b * P1[2] + c * P2[2] + d * P3[2] }
			end
			pts, id, unit = fine, TRACK_1M, 1
		end
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(dx * dx + dy * dy)
			if len > 0.01 then
				local nx, ny = -dy / len, dx / len
				local mx, my = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
				sub.models[#sub.models + 1] = { id = id, transf = { dx / unit, dy / unit, 0, 0, nx, ny, 0, 0, 0, 0, 1, 0, mx, my, 0, 1 } }
			end
		end
	end
	if ground then addGroundStrip(sub, segs, 4.5, GRAVEL_GTEX) end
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
	local lane = laneutil.createLane(segs, modes, VEHICLE_SPEED, 3, false)
	lane.forwardOnly = true
	return lane
end

-- rail-like lane: trams may reverse on it (bidirectional) and it is reserved like a rail track
local function railLane(segs, bidirectional, elec)
	local lane = laneutil.createLane(segs, railModes(elec), 40, 3, false)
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

	-- openHigh: no cap at the +x end, the platform runs on into a joining platform (terminus head)
	local inner = (kit.xb - kit.xa) - (kit.openHigh and CAP or 2 * CAP)
	local n = math.max(1, math.ceil(inner / 10))
	local tile = inner / n
	for i = 1, n do
		local cx = kit.xa + CAP + tile * (i - 0.5)
		models[#models + 1] = { id = dirModels .. "pltfrm_r_rep.mdl",
			transf = transf.scaleXYZRotZTransl(vec3.new(sx, tile / 10, 1), rot, vec3.new(cx, kit.yc, 0)) }
	end
	local capHigh = kit.dir == "A" and "pltfrm_r_btm.mdl" or "pltfrm_r_top.mdl" -- cap at the +x end
	local capLow = kit.dir == "A" and "pltfrm_r_top.mdl" or "pltfrm_r_btm.mdl"  -- cap at the -x end
	if not kit.openHigh then
		models[#models + 1] = { id = dirModels .. capHigh,
			transf = transf.scaleXYZRotZTransl(vec3.new(sx, 1, 1), rot, vec3.new(kit.xb - CAP - 5, kit.yc, 0)) }
	end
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

-- painted crossing at x from y0 to y1 (pieces of about 2.5 m across). avoid = list of track paths (y):
-- no paint within RAIL_CLEAR of a track centre, so the zebra never covers rails.
local RAIL_CLEAR = 1.2
local function addCrosswalkPaint(models, x, y0, y1, avoid)
	local parts = { { y0, y1 } }
	for _, t in ipairs(avoid or {}) do
		local next = {}
		for _, r in ipairs(parts) do
			local a, b = t - RAIL_CLEAR, t + RAIL_CLEAR
			if b <= r[1] or a >= r[2] then next[#next + 1] = r
			else
				if a > r[1] then next[#next + 1] = { r[1], a } end
				if b < r[2] then next[#next + 1] = { b, r[2] } end
			end
		end
		parts = next
	end
	for _, r in ipairs(parts) do
		local len = r[2] - r[1]
		if len >= 0.5 then
			local n = math.max(1, math.floor(len / 2.5 + 0.5))
			local w = len / n
			for i = 1, n do
				models[#models + 1] = { id = CROSSWALK,
					transf = transf.scaleXYZRotZTransl(vec3.new(1, w / 2.5, 1), 0, vec3.new(x, r[1] + w * (i - 0.5), 0)) }
			end
		end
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
-- Island stop (shared by "Tram Island Stop" = street with cars, and "Tram-only Island Stop").
-- cfg: n (car lanes per direction, 0 = tram only), tracks (1/2 per direction), buses, elec, L,
--      revW/revE (crossover for reversing, tram only), tramStop (Tram Track Island Stop),
--      section/sectionTrack, year
-- The stop has NO street pieces of its own beyond the section: the player's streets connect directly to
-- the section ends, so the vanilla tram track tool works lane by lane on them (construction edges are
-- rebuilt from the stop's params and cannot keep per-lane tool changes).
-- Track 1 of each direction runs on the section's tram lane (one wide lane per direction). Track 2 is
-- our own lane with an 18 m switch at each end, straight along the platform, drawn by us.
local function buildIsland(cfg)
	local n, tracks, L = cfg.n, cfg.tracks, cfg.L
	local reversing = cfg.revW or cfg.revE
	local yZone = tracks == 1 and 7 or 13
	local yCurb = yZone + (n >= 1 and (5 + 4 * (n - 1)) or 0)
	local ySidewalk = yCurb + SIDEWALK_PATH
	-- bus-only mode (Bus/Tram stop with "Vehicles: Buses only"): stop lanes and terminals for buses only
	local modes = cfg.busOnly and { "BUS" } or streetModes(cfg.buses, cfg.elec)

	local pa, pb, c = -L / 2, L / 2, 0
	-- switch-free 2 tracks (cfg.straight2, D31, user-tested 2026-12-20): both tracks are lanes of the section template,
	-- straight through the whole stop; no switches inside the stop (the old ones crashed the routing, D29)
	local switches = tracks == 2 and not cfg.straight2
	local zoneW = switches and (pa - 2 - SW) or (pa - 1)   -- where the station tracks start/end
	local zoneE = switches and (pb + 2 + SW) or (pb + 1)
	-- lane joints W/E: 3 m beyond the station zone (crossovers included); the 20 m outer pieces beyond
	-- them hold the lane shift towards the player's street, so no extra margin is needed (the old 15 m
	-- margin plus end pieces made the Bus/Tram stop far longer than its platforms)
	-- 2 tracks: zoneW is where the second-track switch starts; a 1 m lane piece between the joint and the
	-- switch crashed the game's routing ("AppendUntilEndOfStation", user test 2026-12-18): 6 m as before
	local gap = cfg.tramStop and 3 or (switches and 6 or 1)
	local W = zoneW - gap - (cfg.revW and XOVER or 0)
	local E = zoneE + gap + (cfg.revE and XOVER or 0)

	local result = { subconstructions = {} }
	-- tram-only: the engine draws the main tracks of the section itself (tramTrackType like the stub), so
	-- they connect to the outgoing track; street sections: "NO" (their tram lanes draw rails anyway and
	-- "ELECTRIC" would add tracks on the outer car lanes)
	-- Three edges of the section template, all nodes fixed (owned by the construction, bulldozed with it):
	-- outer piece | stop | outer piece. The player's streets snap to the outer ends Wo/Eo (the tram tool
	-- works lane by lane on them). The stop's lanes join at the INNER nodes W/E, between two pieces of the
	-- same template, as with the old end pieces: lanes starting right at the junction with the player's
	-- street (where the engine builds its own transition lanes) were not routable ("no route" for lines).
	-- Outer pieces 20 m: edges shorter than ~20 m made stops unbuildable.
	-- End pieces (one per side, section template). Needed: the stop's lanes only join the network at a node
	-- between two construction edges. They belong to the stop, so the tram tool cannot change their lanes;
	-- the player's street (tool works lane by lane) starts at their outer end. The engine's width-change bend
	-- there gets longer with the piece length (40 m smooth, 20 m harsh). User choice 2026-12-18: street stops
	-- 13 m (about a third of 40 m; 10 m pieces proved buildable), tram-only stops 20 m.
	-- The widest stops (3 car lanes passing) are far wider than any vanilla street: 13 m was too short to
	-- connect a street (user test 2026-12-18); they get 30 m (40 m with 2 tracks), like the old end pieces.
	-- Street stops: the end piece is a NORMAL street (our centre-tram street or a vanilla street with tracks
	-- on the outer lanes), so the whole width change and all tram connections happen in ONE crossing at the
	-- inner joint right after the platforms, and the player's street continues it without a second joint.
	-- The crossing grows with the length of the pieces next to it (40 m = big, 13-20 m = cramped): 30 m.
	-- The station runs on in its own width beyond the platforms (same template, looks like the station):
	-- the stop's lanes must join at a node between two of its own pieces (joined at the node shared with
	-- the player's street, lines found no route). 10 m is the shortest piece proven buildable. 3 car lanes
	-- passing (46-58 m wide) could not be connected with 10 m or 13 m but works with 20 m (user tests
	-- 2026-12-18). User choice: 15 m for all other variants, 20 m for 3 car lanes passing.
	-- 2 tracks per direction (26-58 m wide): 15 m ends only connected at an angle, never straight (user
	-- test 2026-12-18; the angled joint is also a suspect for the routing crash). Widths that worked:
	-- 30 m / 15 m, 38 m / 15 m, 46 m / 20 m; 46 m / 13 m failed. So 2-track ends: 45 % of the width.
	local halfWidth = n >= 1 and (yCurb + 3) or yZone
	local endLen = cfg.tramStop and 20 or (n >= 3 and 20 or 15)
	if tracks == 2 and not cfg.tramStop then endLen = math.max(15, math.ceil(0.45 * 2 * halfWidth)) end
	local ends = { { cfg.section, endLen } }
	local function endPieces(x0, dir)
		local x = x0
		for k, piece in ipairs(ends) do
			local nx = x + dir * piece[2]
			constructionutil.addEdges({ { p(math.min(x, nx), 0), p(math.max(x, nx), 0) } }, result, "STREET",
				{ type = piece[1], tramTrackType = cfg.sectionTrack }, false,
				(k == #ends) and { dir < 0 and 0 or 1 } or {}, {})
			x = nx
		end
		return x
	end
	-- All nodes fixed: the stop and its street are one construction (bulldozed together, lines find it).
	-- The vanilla tram tool cannot change single lanes of construction edges, and tracks on the stop's own
	-- outer lanes make the engine lay every tram connection at the inner joint (track tangle), so the tool
	-- on the stop only switches the overhead wire; the player's street takes the tool on every lane.
	constructionutil.addEdges({ { p(W, 0), p(E, 0) } }, result, "STREET",
		{ type = cfg.section, tramTrackType = cfg.sectionTrack }, false, {}, {})
	local Wo = endPieces(W, -1)
	local Eo = endPieces(E, 1)
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end

	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	local shelterX = c + math.min(10, L / 2 - 6)
	local terminals = {}
	local y1, y2 = TRACK_PATHS[1], TRACK_PATHS[2]

	-- track 1 (stopping lanes on the section's tram paths)
	local xs1 = { W, c, E }
	if switches then xs1[#xs1 + 1] = pa - 2 - SW; xs1[#xs1 + 1] = pb + 2 + SW end
	if cfg.revW then xs1[#xs1 + 1] = zoneW - XOVER; xs1[#xs1 + 1] = zoneW end
	if cfg.revE then xs1[#xs1 + 1] = zoneE; xs1[#xs1 + 1] = zoneE + XOVER end
	local function copy(t) local r = {}; for i, v in ipairs(t) do r[i] = v end; return r end
	local nodesA, nodesB = uniqueSorted(copy(xs1), false), uniqueSorted(copy(xs1), true)
	local segA, segB = line(nodesA, -y1), line(nodesB, y1)
	local tramA, tramB, modes1
	if reversing then
		tramA, tramB, modes1 = add(railLane(segA, true, cfg.elec)), add(railLane(segB, true, cfg.elec)), railModes(cfg.elec)
	else
		tramA, tramB, modes1 = add(streetTramLane(segA, modes)), add(streetTramLane(segB, modes)), modes
	end

	-- track 2: switch out of track 1, straight along platform 2, switch back in
	local tramA2, tramB2, nodesA2, nodesB2
	if tracks == 2 and cfg.straight2 then
		-- switch-free: track 2 stop lanes run straight on the section's second tram lane (path y2) and join
		-- it at the same inner nodes W/E as track 1; the engine joins that lane to the player's street
		nodesA2, nodesB2 = nodesA, nodesB
		tramA2, tramB2 = add(streetTramLane(line(nodesA, -y2), modes)), add(streetTramLane(line(nodesB, y2), modes))
	elseif tracks == 2 then
		local a0, a1, b1, b0 = pa - 2 - SW, pa - 2, pb + 2, pb + 2 + SW
		local segA2 = { cubic(p(a0, -y1), p(a1, -y2), EAST, EAST), { p(a1, -y2), p(c, -y2) }, { p(c, -y2), p(b1, -y2) },
			cubic(p(b1, -y2), p(b0, -y1), EAST, EAST) }
		local segB2 = { cubic(p(b0, y1), p(b1, y2), WEST, WEST), { p(b1, y2), p(c, y2) }, { p(c, y2), p(a1, y2) },
			cubic(p(a1, y2), p(a0, y1), WEST, WEST) }
		nodesA2, nodesB2 = { a0, a1, c, b1, b0 }, { b0, b1, c, a1, a0 }
		tramA2, tramB2 = add(streetTramLane(segA2, modes)), add(streetTramLane(segB2, modes))
		addTrackVisual(sub, segA2, false)
		addTrackVisual(sub, segB2, false)
	end

	-- crossovers (scissors) right after the station zone, for reversing
	local function crossover(x0)
		for _, s in ipairs({ -1, 1 }) do
			local seg = { cubic(p(x0, s * y1), p(x0 + XOVER, -s * y1), EAST, EAST) }
			add(railLane(seg, true, cfg.elec))
			addTrackVisual(sub, seg, false)
		end
	end
	if cfg.revW then crossover(zoneW - XOVER) end
	if cfg.revE then crossover(zoneE) end

	-- platforms and terminals
	for j = 1, tracks do
		local yc = PLATFORM_CENTRES[j]
		local laneA, platNodesA = platformLane({ px0, c, px1 }, -yc, "A")
		local laneB, platNodesB = platformLane({ px0, c, px1 }, yc, "B")
		local platA, platB = add(laneA), add(laneB)
		if j == 1 then
			terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA, nodesA, modes1, 1)
			terminals[#terminals + 1] = makeTerminal(platB, platNodesB, c, tramB, nodesB, modes1, 2)
		else
			terminals[#terminals + 1] = makeTerminal(platA, platNodesA, c, tramA2, nodesA2, modes, 3)
			terminals[#terminals + 1] = makeTerminal(platB, platNodesB, c, tramB2, nodesB2, modes, 4)
		end
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = -yc, year = cfg.year,
			fence = j == tracks, gapX = c, shelterX = shelterX })
		addPlatformKit(sub.models, { dir = "B", xa = pa, xb = pb, yc = yc, year = cfg.year,
			fence = j == tracks, gapX = c, shelterX = shelterX })
	end

	-- one crossing in the middle: sidewalk -> platforms -> sidewalk, zebras only on road and track parts
	local plats = {}
	for j = tracks, 1, -1 do plats[#plats + 1] = { PLATFORM_CENTRES[j], PLATFORM_W / 2 } end
	for j = 1, tracks do plats[#plats + 1] = { -PLATFORM_CENTRES[j], PLATFORM_W / 2 } end
	local yStart = n >= 1 and ySidewalk or (yZone + 2.5)
	local zEnd = n >= 1 and Z_SIDEWALK or 0
	local pts = crossingPoints(c, yStart, zEnd, plats, -yStart, zEnd)
	if n >= 1 then
		table.insert(pts, 2, p(c, yCurb - 0.1, 0))
		table.insert(pts, #pts, p(c, -(yCurb - 0.1), 0))
	end
	add(laneutil.createLane(path(pts), { "PERSON" }, PERSON_SPEED, 2, true))
	-- Pedestrian connection, copied from the Tram Boulevard station (where people verifiably waited and
	-- boarded): a LINKABLE walkway end 2.5 m from a joint between street pieces. The linkable crosswalk in
	-- the middle of the stop (~25 m from any joint) and walkways ending exactly ON the joint (the engine
	-- builds junction geometry there) both left the platforms unconnected: nobody waited, alighting
	-- passengers vanished (user tests 2026-12-18). So walkways run from the crosswalk along both sides to
	-- 2.5 m before the joints: on the sidewalk (z 0.15) to the inner joints W/E when the stop has
	-- sidewalks, otherwise (no car lanes, tram-only) at ground level to the outer joints where the
	-- player's street with its sidewalks connects.
	-- Update (user test 2026-12-18): ends near the joints of the stop's OWN pieces were not linked either.
	-- Vanilla linkable lanes (underground stop entrance) link to a DIFFERENT street next to them, so the
	-- walkways now run to 1 m before the outer joints, where the player's street with its sidewalks starts.
	for _, s in ipairs({ 1, -1 }) do
		local y, z = s * yStart, zEnd
		local x0, x1 = Wo + 1, Eo - 1
		add(laneutil.createLane(path({ p(x0, y, z), p(c, y, z) }), { "PERSON" }, PERSON_SPEED, 2, true))
		add(laneutil.createLane(path({ p(c, y, z), p(x1, y, z) }), { "PERSON" }, PERSON_SPEED, 2, true))
	end
	local yOuter = PLATFORM_CENTRES[tracks] + PLATFORM_W / 2
	if n >= 1 then
		addCrosswalkPaint(sub.models, c, yOuter, yCurb)
		addCrosswalkPaint(sub.models, c, -yCurb, -yOuter)
	end
	local rails = cfg.busOnly and {} or { -y1, y1, -y2, y2 } -- crosswalk gaps only where rails are
	addCrosswalkPaint(sub.models, c, -(PLATFORM_CENTRES[1] - PLATFORM_W / 2), PLATFORM_CENTRES[1] - PLATFORM_W / 2, rails)
	if tracks == 2 then
		local a, b = PLATFORM_CENTRES[1] + PLATFORM_W / 2, PLATFORM_CENTRES[2] - PLATFORM_W / 2
		addCrosswalkPaint(sub.models, c, a, b, rails)
		addCrosswalkPaint(sub.models, c, -b, -a, rails)
	end

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	-- Left-hand traffic: the engine draws no rails or overhead wire on the stop's tram lanes there (findings
	-- §35); forTraffic() calls this before mirroring, so the stop draws them itself along its whole length.
	result._lhtVisuals = function()
		local hw = n >= 1 and (yCurb + 2.5) or (yZone - 0.5) -- cross-span poles: outer sidewalk / road edge
		for _, s in ipairs({ -1, 1 }) do
			addTrackVisual(sub, { { p(Wo, s * y1), p(Eo, s * y1) } }, false)
			if cfg.elec then addWireLine(sub, { { Wo, s * y1 }, { Eo, s * y1 } }) end
		end
		if cfg.elec then
			for _, mx in ipairs(mastXs(px0 + 1, px1 - 1, shelterX)) do
				addArmMast(sub, mx, -y1, 1) -- on platform A (y -5.5), arm over the track at -2.5
				addArmMast(sub, mx, y1, -1)
			end
			local xs = { Wo + 2, Eo - 2 }
			if pa - (Wo + 2) > 20 then xs[#xs + 1] = (pa + Wo) / 2; xs[#xs + 1] = (pb + Eo) / 2 end
			for _, x in ipairs(xs) do addCrossSpan(sub, x, -hw, hw, { -y1, y1 }) end
		end
	end
	result.snapPoint = snapAt(Wo)
	-- vanilla pricing: like the Two-Sided Road Stop, 30000 per stop (terminal) and maintenance = cost / 6;
	-- a crossover costs as much as one stop
	local crossovers = (cfg.revW and 1 or 0) + (cfg.revE and 1 or 0)
	result.cost = STOP_COST * (2 * tracks + crossovers)
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- "Tram & Bus Island Stop": car lanes passing per direction 0-3 (lts_cars, 1-based). The connecting
-- streets are the player's own; tracks on them are set with the vanilla tram track tool.
local function islandStreetUpdate(params)
	local n = math.max(0, math.min(3, (params.lts_cars or 2) - 1))
	-- "Vehicles" (key lts_bus, kept from the old Buses Yes/No option): 1 buses and trams, 2 trams only,
	-- 3 buses only
	local vehicles = params.lts_bus or 1
	local trams = vehicles ~= 3
	local buses = vehicles ~= 2
	local elec = (params.lts_elec or 1) == 1
	local tracks = TWO_TRACKS_ENABLED and (params.lts_tracks or 1) or 1
	-- "Tracks per direction" (new key lts_ntracks, D31, revision 5): 2 = switch-free second track (templates
	-- island_c*_t2s*). The old key lts_tracks (revisions 1-2) stays ignored, so placed stops keep 1 track.
	local straight2 = trams and (params.lts_ntracks or 1) == 2
	if straight2 then tracks = 2 end
	local tk = straight2 and "2s" or tostring(tracks)
	local ne = elec and "" or "_ne"
	local section, sectionTrack
	if not trams then
		-- bus-only section: middle lanes BUS only, no rails and no overhead wire, still a bus lane
		tracks = 1
		section, sectionTrack = TEMPLATE_DIR .. "island_c" .. n .. "_t1_busonly.street_template", "NO"
	elseif n == 0 and not buses then
		-- tram look (gravel, as the Tram Only stop); the engine draws the tracks via tramTrackType
		section, sectionTrack = TEMPLATE_DIR .. "island_c0_t" .. tk .. ne .. ".street_template", elec and "ELECTRIC" or "YES"
	else
		local base = TEMPLATE_DIR .. "island_c" .. n .. "_t" .. tk .. (buses and "_bus" or "_tram") .. ne
		-- 0 car lanes: the bus/tram lanes are the outermost lanes and the engine draws their rails only via
		-- tramTrackType (as on the tram-only stop); no other lanes, so no extra tracks. With car lanes "NO":
		-- tracks on the stop's own outer (car) lanes cause the tangle at the inner joint.
		section, sectionTrack = base .. ".street_template", n == 0 and (elec and "ELECTRIC" or "YES") or "NO"
	end
	print(string.format("[LucasTramStops] island (street): %s tracks=%d elec=%s trams=%s year=%s", section, tracks, tostring(elec), tostring(trams), tostring(params.year)))
	return buildIsland({ n = n, tracks = tracks, straight2 = straight2, buses = buses, elec = elec, busOnly = not trams, L = LENGTHS[params.lts_length or 2] or 45,
		section = section, sectionTrack = sectionTrack, year = params.year })
end

-- "Tram-only Island Stop": no cars, vanilla tram track look, optional crossover for reversing.
local function islandTramUpdate(params)
	local elec = (params.lts_elec or 1) == 1
	local tracks = TWO_TRACKS_ENABLED and (params.lts_tracks or 1) or 1
	local rev = params.lts_reverse or 1 -- 1 none, 2 start, 3 end, 4 both
	local section = TEMPLATE_DIR .. "island_c0_t" .. tracks .. (elec and "" or "_ne") .. ".street_template"
	print(string.format("[LucasTramStops] island (tram only): tracks=%d reverse=%d elec=%s year=%s", tracks, rev, tostring(elec), tostring(params.year)))
	return buildIsland({ n = 0, tracks = tracks, buses = false, elec = elec, L = LENGTHS[params.lts_length or 2] or 45,
		revW = rev == 2 or rev == 4, revE = rev == 3 or rev == 4,
		tramStop = true, section = section, sectionTrack = elec and "ELECTRIC" or "YES", year = params.year })
end

-- ---------------------------------------------------------------------------------------------------
-- Terminal loop: entry (vanilla tram-only track) -> fan into 2-4 parallel stop tracks (platform right of
-- each) -> merge -> half circle -> straight return track along the far side -> back to the entry.
-- Between the stop tracks and the return track lies a paved forecourt; the crossing in the middle runs
-- from the far side over the return track and all stop tracks. Inside everything is lanes + drawn track.
local SPACING = 6   -- between parallel stop tracks: 1.5 + 3 m platform + 1.5
local LOOP_R = 12   -- half circle radius (m)

local function terminalUpdate(params)
	local count = (params.lts_tstops or 1) + 1 -- 2..4 stop tracks
	local L = LENGTHS[params.lts_length or 2] or 45
	local elec = (params.lts_elec or 1) == 1
	local modes = streetModes(false, elec)
	print(string.format("[LucasTramStops] terminal loop: tracks=%d length=%d elec=%s year=%s", count, L, tostring(elec), tostring(params.year)))

	local xs = 35
	local pa = xs + 3
	local pb = pa + L
	local c = (pa + pb) / 2
	local xe = pb + 3
	local ys = {}
	for k = 1, count do ys[k] = -2.5 - (k - 1) * SPACING end
	local xm = xe + 18
	local yR = ys[1] + 2 * LOOP_R            -- return track
	local cy = ys[1] + LOOP_R
	local kk = 0.5523 * LOOP_R

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB_TRAM, 0), p(0, 0) } }, result, "STREET",
		{ type = VANILLA_TRAM_TRACK, tramTrackType = elec and "ELECTRIC" or "YES" }, false, { 0 }, { 0 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end
	local function track(segs)
		addTrackVisual(sub, segs, true)
		return add(streetTramLane(segs, modes))
	end

	track({ { p(0, -2.5), p(8, -2.5) } })                                     -- entry
	local terminals = {}
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	for k = 1, count do
		track({ cubic(p(8, -2.5), p(xs, ys[k]), EAST, EAST) })                 -- fan
		local nodes = { xs, c, xe }
		local stop = track(line(nodes, ys[k]))                                  -- stop track
		track({ cubic(p(xe, ys[k]), p(xm, ys[1]), EAST, EAST) })               -- merge
		local yc = ys[k] - 3
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, stop, nodes, modes, k)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year,
			fence = false, gapX = c, shelterX = c + math.min(10, L / 2 - 6) })
	end
	track({ { p(xm, ys[1]), p(xm + kk, ys[1]), p(xm + LOOP_R, cy - kk), p(xm + LOOP_R, cy) },        -- half circle
		{ p(xm + LOOP_R, cy), p(xm + LOOP_R, cy + kk), p(xm + kk, yR), p(xm, yR) } })
	track({ { p(xm, yR), p(40, yR) } })                                       -- straight return
	track({ cubic(p(40, yR), p(8, 2.5), WEST, WEST) })                        -- down to the entry
	track({ { p(8, 2.5), p(0, 2.5) } })                                       -- exit

	-- crossing in the middle: far side -> return track -> forecourt -> stop tracks and platforms
	local plats = {}
	for k = 1, count do plats[#plats + 1] = { ys[k] - 3, PLATFORM_W / 2 } end
	local pts = { p(c, yR + 5, 0), p(c, yR + 1.6, 0), p(c, yR - 1.6, 0) }
	for _, q in ipairs(crossingPoints(c, ys[1] + 1.6, 0, plats, ys[count] - 3 - PLATFORM_W / 2 - 4, 0)) do pts[#pts + 1] = q end
	add(laneutil.createLane(path(pts), { "PERSON" }, PERSON_SPEED, 2, true))
	local rails = { yR }
	for k = 1, count do rails[#rails + 1] = ys[k] end
	addCrosswalkPaint(sub.models, c, yR - 1.6, yR + 1.6, rails)
	addCrosswalkPaint(sub.models, c, ys[1] - 1.5, ys[1] + 1.6, rails)
	for k = 2, count do addCrosswalkPaint(sub.models, c, ys[k] - 1.5, ys[k] + 1.5, rails) end

	-- one paved walk along the crossing, from the far side to the last platform
	addGroundStrip(sub, { { p(c, yR + 5), p(c, ys[count] - 3 - PLATFORM_W / 2 - 4) } }, 3, WALK_GTEX)
	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB_TRAM)
	result.cost = STOP_COST * (count + 1) -- stops + loop track
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- Head terminal ("Kopfendstelle"): entry (vanilla two-way tram-only track) -> 1-4 single stop tracks side by
-- side, each with its own platform, ending at a head platform that joins all platforms. Trams arrive on a
-- branch from the incoming lane, stop, reverse (rail-like lanes) and leave on a branch into the outgoing
-- lane. With one stop track this is a single track used in both directions.
local function headUpdate(params)
	local count = params.lts_htracks or 2
	local L = LENGTHS[params.lts_length or 2] or 45
	local elec = (params.lts_elec or 1) == 1
	print(string.format("[LucasTramStops] head terminal: tracks=%d length=%d elec=%s year=%s", count, L, tostring(elec), tostring(params.year)))

	local xs = 35
	local pa = xs + 3
	local pb = pa + L
	local c = (pa + pb) / 2
	local xh = pb + PLATFORM_W / 2   -- head platform centre line, joins the platform ends at x = pb
	local ys = {}
	for k = 1, count do ys[k] = ((count + 1) / 2 - k) * SPACING end

	local result = { subconstructions = {} }
	constructionutil.addEdges({ { p(-STUB_TRAM, 0), p(0, 0) } }, result, "STREET",
		{ type = VANILLA_TRAM_TRACK, tramTrackType = elec and "ELECTRIC" or "YES" }, false, { 0 }, { 0 })
	for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

	local sub = { laneLists = {}, models = {} }
	local Ls = sub.laneLists
	local function add(lane) Ls[#Ls + 1] = lane; return #Ls - 1 end
	local function drawn(segs, lane) addTrackVisual(sub, segs, true); return add(lane) end

	local modes = streetModes(false, elec)
	local inSeg, outSeg = { { p(0, -2.5), p(8, -2.5) } }, { { p(8, 2.5), p(0, 2.5) } }
	drawn(inSeg, streetTramLane(inSeg, modes))
	drawn(outSeg, streetTramLane(outSeg, modes))
	-- overhead line (electrified only), see the block after the stop tracks
	local fans = {}

	local terminals = {}
	local px0, px1 = pa + CAP + 0.5, pb - CAP - 0.5
	for k = 1, count do
		local fanIn = { cubic(p(8, -2.5), p(xs, ys[k]), EAST, EAST) }
		local fanOut = { cubic(p(xs, ys[k]), p(8, 2.5), WEST, WEST) }
		drawn(fanIn, railLane(fanIn, false, elec))
		drawn(fanOut, railLane(fanOut, false, elec))
		local nodes = { xs, c, pb }
		local stopSegs = line(nodes, ys[k])
		local stop = drawn(stopSegs, railLane(stopSegs, true, elec))
		local yc = ys[k] - 3
		fans[#fans + 1] = fanIn[1]; fans[#fans + 1] = fanOut[1]
		if elec then -- straight wire along the stop track; arm masts on the platform centre line, arm over the track
			-- the wire ends at a mast on the head platform, in line with the track
			addWireLine(sub, { { xs, ys[k] }, { xh, ys[k] } })
			sub.models[#sub.models + 1] = { id = POLE, transf = transf.transl(vec3.new(xh, ys[k], 0)) }
			for _, mx in ipairs(mastXs(pa + CAP + 1.5, pb - CAP - 1.5, c)) do addArmMast(sub, mx, ys[k], 1) end
		end
		local lane, platNodes = platformLane({ px0, c, px1 }, yc, "A")
		local plat = add(lane)
		terminals[#terminals + 1] = makeTerminal(plat, platNodes, c, stop, nodes, railModes(elec), k)
		addPlatformKit(sub.models, { dir = "A", xa = pa, xb = pb, yc = yc, year = params.year, fence = false, openHigh = true })
		-- buffer stop at the track end (vanilla rail bumper: origin at the end, body along +x, built for rail
		-- height 0.4 m), turned to face the incoming tram and lowered onto the tram track
		sub.models[#sub.models + 1] = { id = BUMPER,
			transf = transf.mul(transf.transl(vec3.new(pb, ys[k], -0.4)), transf.rotZ(math.pi)) }
		add(laneutil.createLane(path({ p(px1, yc, Z_PLATFORM), p(xh, yc, Z_PLATFORM) }), { "PERSON" }, PERSON_SPEED, 2, false))
	end

	if elec then
		-- entry: straight wires, arm masts outside both tracks (as on vanilla tram tracks)
		addWireLine(sub, { { 0, -2.5 }, { 8, -2.5 } }); addWireLine(sub, { { 0, 2.5 }, { 8, 2.5 } })
		addArmMast(sub, 6, -2.5, 1); addArmMast(sub, 6, 2.5, -1)
		-- switch area: two cross-spans; every switch wire runs straight from support to support
		local sxs = { 8 + (xs - 8) / 3, 8 + 2 * (xs - 8) / 3 }
		local pts = {}
		for f, seg in ipairs(fans) do
			pts[f] = { cubicAtX(seg, sxs[1]), cubicAtX(seg, sxs[2]) }
			local first, last = seg[1], seg[4]
			if seg[1][1] > seg[4][1] then first, last = seg[4], seg[1] end -- outgoing fans run backwards
			addWireLine(sub, { { first[1], first[2] }, pts[f][1], pts[f][2], { last[1], last[2] } })
		end
		for i, sx in ipairs(sxs) do
			local yMin, yMax, ysAt = math.huge, -math.huge, {}
			for f = 1, #fans do
				local y = pts[f][i][2]
				ysAt[#ysAt + 1] = y
				yMin, yMax = math.min(yMin, y), math.max(yMax, y)
			end
			addCrossSpan(sub, sx, yMin - 3, yMax + 3, ysAt)
		end
	end

	-- head platform across all track ends (the curb), joined to the side platforms, linkable at both sides
	local yTop, yBottom = ys[1] + 1.5, ys[count] - 3 - PLATFORM_W / 2
	-- platform pieces turned by 180 deg (model +x = platform edge -> towards the tracks, model +y -> -y),
	-- with end caps at both ends (model +y end = "top" at yBottom, model -y end = "btm" at yTop)
	local era = eraOf(params.year)
	local dirModels = "::/stations/street/modular_street_station/models/era_" .. era .. "/"
	local len = yTop - yBottom - 2 * CAP
	local m = math.max(1, math.ceil(len / 10))
	local tile = len / m
	for i = 1, m do
		sub.models[#sub.models + 1] = { id = dirModels .. "pltfrm_r_rep.mdl",
			transf = transf.scaleXYZRotZTransl(vec3.new(PLATFORM_W / 10, tile / 10, 1), math.pi, vec3.new(xh, yBottom + CAP + tile * (i - 0.5), 0)) }
	end
	sub.models[#sub.models + 1] = { id = dirModels .. "pltfrm_r_top.mdl",
		transf = transf.scaleXYZRotZTransl(vec3.new(PLATFORM_W / 10, 1, 1), math.pi, vec3.new(xh, yBottom + CAP + 5, 0)) }
	sub.models[#sub.models + 1] = { id = dirModels .. "pltfrm_r_btm.mdl",
		transf = transf.scaleXYZRotZTransl(vec3.new(PLATFORM_W / 10, 1, 1), math.pi, vec3.new(xh, yTop - CAP - 5, 0)) }
	local head = { p(xh, yTop + 4, 0), p(xh, yTop, Z_PLATFORM) }
	for k = 1, count do head[#head + 1] = p(xh, ys[k] - 3, Z_PLATFORM) end
	head[#head + 1] = p(xh, yBottom, Z_PLATFORM)
	head[#head + 1] = p(xh, yBottom - 4, 0)
	add(laneutil.createLane(path(head), { "PERSON" }, PERSON_SPEED, 2, true))
	-- walkways from both ends of the head platform along the outer sides to 1 m before the joint with the
	-- player's track (linkable ends next to a DIFFERENT street: the pattern that connected the island stops;
	-- ends near the stop's own joints were never linked, see buildIsland)
	for _, y in ipairs({ yTop + 4, yBottom - 4 }) do
		add(laneutil.createLane(path({ p(xh, y, 0), p(-STUB_TRAM + 1, y, 0) }), { "PERSON" }, PERSON_SPEED, 2, true))
	end

	-- whole footprint: levelled like the vanilla tram depot (EQUAL terrain alignment, so the ground does not
	-- poke through tracks and platforms on slopes) and covered with gravel, which grows no grass (the
	-- natural terrain's grass clipped through the platforms and between the tracks)
	local fx0, fx1 = 0, xh + PLATFORM_W / 2 + 1
	local fy0, fy1 = math.min(yBottom, -2.5) - 2.5, math.max(yTop, 2.5) + 2.5
	local foot = { { fx0, fy0, 0 }, { fx1, fy0, 0 }, { fx1, fy1, 0 }, { fx0, fy1, 0 } }
	sub.terrainAlignmentLists = { { type = "EQUAL", faces = { foot }, optional = false, slopeLow = 0.75, slopeHigh = 2.5 } }
	sub.groundFaces = sub.groundFaces or {}
	table.insert(sub.groundFaces, 1, { face = foot, modes = { { type = "FILL", key = GRAVEL_GTEX } } })

	finishStation(sub, terminals)
	result.subconstructions[1] = sub
	result.snapPoint = snapAt(-STUB_TRAM)
	result.cost = STOP_COST * count
	result.maintenanceCost = math.floor(result.cost / 6)
	return result
end

-- ---------------------------------------------------------------------------------------------------
-- ---------------------------------------------------------------------------------------------------
-- Left-hand traffic (the "Left Hand Traffic" mod, mod.io 6418096, modId left_hand_traffic_1). That mod flips
-- the lane directions of all street templates when they load and converts station constructions by
-- reversing their road lanes AND their street edges; on our Bus/Tram stop that left no rails and no
-- overhead wire (user test 2026-12-18). It refuses (keeps unchanged) any construction with a lane that
-- mixes road and rail modes. So in left-hand traffic we mirror every stop ourselves (y -> -y) and make
-- sure it carries a rail-like lane (a short unconnected marker lane if it has none), so that mod skips it.
-- Detection: the game API is not available in updateFn (api.res nil), but the LHT mod's own config file
-- can be loaded when (and only when) that mod is active.
local lhtCache = nil
-- PARKED (2026-12-18) after six in-game attempts (findings §35): last state = pre-converted _lht templates +
-- mirrored stop + own rails/wire; rails visible but lines report "tram track missing" at the joint with
-- the player's street. Switched off; code kept for a later attempt (with the LHT mod's verbose diagnostics).
local LHT_SUPPORT_ENABLED = false

local function leftHandTraffic()
	if LTS_FORCE_LHT ~= nil then return LTS_FORCE_LHT end -- offline test hook
	if not LHT_SUPPORT_ENABLED then return false end
	if lhtCache ~= nil then return lhtCache end
	local ok, cfg = pcall(require, "left_hand_traffic_1::/lht/config.lua")
	lhtCache = ok and type(cfg) == "table" and cfg.modId == "left_hand_traffic_1" or false
	print("[LucasTramStops] left-hand traffic: " .. tostring(lhtCache))
	return lhtCache
end

-- deep copy without shared sub-tables (lane points are shared between segments; mirror each only once)
local function copyTree(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = copyTree(v) end
	return out
end

local function hasRailLane(result)
	for _, sub in ipairs(result.subconstructions or {}) do
		for _, lane in ipairs(sub.laneLists or {}) do
			for _, m in ipairs(lane.transportModes or {}) do
				if m == "TRAM_TRACK" or m == "ELECTRIC_TRAM_TRACK" then return true end
			end
		end
	end
	return false
end

-- 4x4 column-major transform T -> Ry * T * Ry (Ry = mirror in y): a proper rigid transform again
-- (no mirrored model, so no inverted faces), placed and turned like the mirror image
-- frontAlongY: models whose front points along their own y axis (mast arm, shelter front, bench seat):
-- T -> Ry * T * Rx instead, which keeps that front pointing at the mirrored track (the Ry*T*Ry variant
-- turned masts and shelters away from the track, user test 2026-12-18; platform edges and fences, whose
-- asymmetry runs along their x axis, need Ry*T*Ry).
local function mirrorTransf(t, frontAlongY)
	if type(t) ~= "table" or #t ~= 16 then return end
	local rowS = { 1, -1, 1, 1 }
	local colS = frontAlongY and { -1, 1, 1, 1 } or { 1, -1, 1, 1 }
	for col = 0, 3 do for row = 0, 3 do
		local k = col * 4 + row + 1
		t[k] = t[k] * rowS[row + 1] * colS[col + 1]
	end end
end

local function frontAlongY(id)
	id = tostring(id)
	return id:find("tram_pole_crossbar", 1, true) ~= nil or id:find("/small_stops/", 1, true) ~= nil
		or id:find("bench_era", 1, true) ~= nil
end

local function mirrorY(v) if type(v) == "table" and type(v[2]) == "number" then v[2] = -v[2] end end

local function reverseNodePairs(nodes)
	local out = {}
	for i = #nodes - 1, 1, -2 do
		local a, b = nodes[i], nodes[i + 1]
		local function flip(n) local c = copyTree(n); if type(c[2]) == "table" then for ax = 1, 3 do c[2][ax] = -c[2][ax] end end; return c end
		out[#out + 1] = flip(b); out[#out + 1] = flip(a)
	end
	return out
end

local function mirrorResult(result)
	result = copyTree(result)
	for _, list in ipairs(result.edgeLists or {}) do
		for _, e in ipairs(list.edges or {}) do mirrorY(e[1]); mirrorY(e[2]) end
	end
	if result.snapPoint then mirrorTransf(result.snapPoint.transf) end
	for _, sub in ipairs(result.subconstructions or {}) do
		for _, m in ipairs(sub.models or {}) do mirrorTransf(m.transf, frontAlongY(m.id)) end
		for _, lane in ipairs(sub.laneLists or {}) do
			for _, n in ipairs(lane.nodes or {}) do mirrorY(n[1]); mirrorY(n[2]) end
			for _, seg in ipairs(lane.segs or {}) do for _, pt in ipairs(seg) do mirrorY(pt) end end -- offline test lanes
			-- walkways: reverse, so platform lanes keep the track on their left (people face the track);
			-- platform lanes are symmetric (px0, c, px1), terminal node/edge indices stay valid
			if (lane.transportModes or {})[1] == "PERSON" then
				if lane.nodes then lane.nodes = reverseNodePairs(lane.nodes) end
				if lane.segs then
					local r = {}
					for i = #lane.segs, 1, -1 do
						local seg, rs = lane.segs[i], {}
						for j = #seg, 1, -1 do rs[#rs + 1] = seg[j] end
						r[#r + 1] = rs
					end
					lane.segs = r
				end
			end
		end
		for _, gf in ipairs(sub.groundFaces or {}) do
			local f = gf.face or {}
			for _, pt in ipairs(f) do mirrorY(pt) end
			local r = {}; for i = #f, 1, -1 do r[#r + 1] = f[i] end; gf.face = r
		end
		for _, ta in ipairs(sub.terrainAlignmentLists or {}) do
			for fi, f in ipairs(ta.faces or {}) do
				for _, pt in ipairs(f) do mirrorY(pt) end
				local r = {}; for i = #f, 1, -1 do r[#r + 1] = f[i] end; ta.faces[fi] = r
			end
		end
	end
	return result
end

local function forTraffic(result)
	local visuals = result._lhtVisuals
	result._lhtVisuals = nil
	if not leftHandTraffic() then return result end
	if visuals then visuals() end -- own rails and overhead wire (drawn in RHT coordinates, mirrored below)
	-- our island templates: use the _lht variants (road-lane offsets pre-negated for the LHT mod's flip)
	for _, list in ipairs(result.edgeLists or {}) do
		local t = list.params and list.params.type
		if type(t) == "string" and t:find("/luca_tram_stops/island_", 1, true) then
			list.params.type = t:gsub("%.street_template$", "_lht.street_template")
		end
	end
	local had = hasRailLane(result)
	result = mirrorResult(result)
	if not had then
		-- unconnected 3 m rail-like marker lane under the middle of the stop: the LHT mod then keeps the
		-- construction as it is (its preflight refuses mixed road/rail lanes) instead of converting it twice
		local sub = result.subconstructions[1]
		local marker = laneutil.createLane({ { p(-1.5, 0, -1), p(1.5, 0, -1) } }, railModes(false), 10, 1, false)
		marker.forwardOnly = false
		marker.needsReservation = true
		sub.laneLists[#sub.laneLists + 1] = marker
	end
	print("[LucasTramStops] left-hand traffic: stop mirrored" .. (had and "" or " (+ marker lane)"))
	return result
end

function data()
return {
	-- Tram track / catenary tool (like the vanilla tram depot): the stop reacts to the tool and rebuilds
	-- itself via upgradeFn. Its tracks are always kept (removal is ignored); only the catenary choice is
	-- taken over as "Electrified". Without this the tool stripped tracks that could not be added back.
	isAffectedByToolFn = function(captureParams, params, conConfigAdd, conConfigRemove)
		-- NOTE: never return false for a stop the tram tool hovers (also not for bus-only stops): the
		-- track tool then edits the construction's own street edges itself and the game crashes
		-- ("AreAllNodesEmpty", action-trackmodifier; findings §37). Bus-only stops are handled in upgradeFn.
		if conConfigAdd and (conConfigAdd.tramTrack or conConfigAdd.tramCatenary) then return true end
		if conConfigRemove and (conConfigRemove.tramTrack or conConfigRemove.tramCatenary) then return true end
		return false
	end,
	upgradeFn = function(captureParams, params, slotId, constructionConfig)
		local cfg = constructionConfig or {}
		print(string.format("[LucasTramStops] tool upgrade: tramTrack=%s tramCatenary=%s", tostring(cfg.tramTrack), tostring(cfg.tramCatenary)))
		-- bus-only Bus/Tram stop ("Vehicles: Buses only" = lts_bus 3): no tracks, the tram tool changes nothing
		if params.lts_bus == 3 then return params end
		-- tool values (gui construction_react_util): tramTrack 1 = none, 2 = no catenary, 3 = electric;
		-- tramCatenary (tram-only roads) 1 = no catenary, 2 = electric. lts_elec: 1 = yes, 2 = no.
		if cfg.tramCatenary == 2 or cfg.tramTrack == 3 then params.lts_elec = 1
		elseif cfg.tramCatenary == 1 or cfg.tramTrack == 2 then params.lts_elec = 2 end
		return params
	end,
	islandFn = function(captureParams, params) return forTraffic(islandStreetUpdate(params)) end,
	islandTramFn = function(captureParams, params) return forTraffic(islandTramUpdate(params)) end,
	terminalFn = function(captureParams, params) return forTraffic(terminalUpdate(params)) end,
	headFn = function(captureParams, params) return forTraffic(headUpdate(params)) end,
}
end

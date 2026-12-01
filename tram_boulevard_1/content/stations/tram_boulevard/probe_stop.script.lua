-- Probe island stop (probe 2): updateFn
-- Local frame: x = along the road (build direction of the edges), y = left of x, z = up.
-- Direction A travels +x on the right half (y < 0), direction B travels -x on the left half (y > 0).
-- Each platform sits right of its tram lane in the direction of travel (outside the tram lanes).
--
-- Approach: the boulevard runs through the stop as 3 real street edges (stub | body | stub), so the
-- engine draws road, tracks, catenary, markings and sidewalks. Terminals cannot use lanes of edges
-- (wiki), so each direction gets an extra stopping lane (laneList) lying exactly on top of the edge's
-- tram lane and joined to it at the body's end nodes (x = -h and x = +h).
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

local STREET = "tram_boulevard::/infrastructure/street/tram_boulevard/probe_b.street_template"
local PLATFORM_MODEL = "::/stations/street/modular_street_station/models/era_c/pltfrm_r_rep.mdl" -- 10 x 10 x 0.3 m
local SHELTER_MODEL = "::/stations/street/small_stops/small_new.mdl"
local LENGTHS = { 30, 45, 60, 75 }
local STUB = 20           -- length of each boulevard stub (m); 10 m was silently dropped for a 35 m street

-- Lane path positions across the road (must match the street template)
local Y_TRAM = 1.75       -- tram/bus path (6.5 m lane centred at 3.25, offset 1.5 inwards)
local Y_PLATFORM = 5.0    -- platform centre (outer 3 m of the 6.5 m lane)
local W_PLATFORM = 3.0
local Y_SIDEWALK = 15.65  -- sidewalk path (lane centre 15.5, vanilla offset 0.15 outwards)

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
local MODES_TRAMBUS = { "BUS", "TRAM", "ELECTRIC_TRAM" }

local function p(x, y) return { x, y, 0 } end

local function line(xs, y)
	local segs = {}
	for i = 1, #xs - 1 do
		segs[#segs + 1] = { p(xs[i], y), p(xs[i + 1], y) }
	end
	return segs
end

function data()
return {
	updateFn = function(captureParams, params)
		local length = LENGTHS[params.tb_length or 2] or 45
		local h = length / 2
		local x0 = -h + 2.5 -- crosswalk position (start end)

		print(string.format("[TramBoulevard] probe stop update: length=%d", length))

		local result = {}
		result.subconstructions = {}

		-- Boulevard through the stop. Entry indices (= node indices):
		-- 0 west outer, 1/2 west body end, 3/4 east body end, 5 east outer
		constructionutil.addEdges(
			{ { p(-h - STUB, 0), p(-h, 0) }, { p(-h, 0), p(h, 0) }, { p(h, 0), p(h + STUB, 0) } },
			result, "STREET",
			{ type = STREET, tramTrackType = "ELECTRIC" },
			false, { 0, 5 }, { 0, 5 })
		for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

		local sub = { laneLists = {}, models = {} }
		local L = sub.laneLists
		local function add(lane) L[#L + 1] = lane; return #L - 1 end -- 0-based index

		-- Stopping lanes on top of the edge tram lanes (nodes 0..2 = entry, middle, exit)
		local tramA = add(laneutil.createLane(line({ -h, 0, h }, -Y_TRAM), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
		local tramB = add(laneutil.createLane(line({ h, 0, -h }, Y_TRAM), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
		L[tramA + 1].forwardOnly = true
		L[tramB + 1].forwardOnly = true

		-- Platforms: nodes 0..3 = start, crosswalk, middle, end
		local platformA = add(laneutil.createLane(line({ -h + 1, x0, 0, h - 1 }, -Y_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))
		local platformB = add(laneutil.createLane(line({ -h + 1, x0, 0, h - 1 }, Y_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))

		-- Crosswalk: sidewalk A -> platform A -> platform B -> sidewalk B (outer ends link to the sidewalks)
		add(laneutil.createLane({
			{ p(x0, -Y_SIDEWALK), p(x0, -Y_PLATFORM) },
			{ p(x0, -Y_PLATFORM), p(x0, Y_PLATFORM) },
			{ p(x0, Y_PLATFORM), p(x0, Y_SIDEWALK) },
		}, { "PERSON" }, PERSON_SPEED, 2, true))

		-- Platform surface: vanilla 10 x 10 m platform piece, rotated so its y axis runs along the road,
		-- squeezed to 3 m wide and stretched to tile the platform length exactly.
		local n = math.ceil(length / 10)
		local tile = length / n
		for side = -1, 1, 2 do
			local rot = side < 0 and math.pi / 2 or -math.pi / 2
			for i = 1, n do
				local cx = -h + tile * (i - 0.5)
				sub.models[#sub.models + 1] = {
					id = PLATFORM_MODEL,
					transf = transf.scaleXYZRotZTransl(vec3.new(W_PLATFORM / 10, tile / 10, 1), rot, vec3.new(cx, side * Y_PLATFORM, 0)),
				}
			end
		end

		-- Shelters (turned 180 deg compared to probe 1)
		sub.models[#sub.models + 1] = { id = SHELTER_MODEL, transf = transf.mul(transf.transl(vec3.new(0, -Y_PLATFORM, 0.3)), transf.rotZ(math.pi)) }
		sub.models[#sub.models + 1] = { id = SHELTER_MODEL, transf = transf.transl(vec3.new(0, Y_PLATFORM, 0.3)) }

		local function terminal(platform, tram, tag)
			return {
				tag = tag,
				personEdges = { { platform, 0 }, { platform, 1 }, { platform, 2 } },
				personNodes = { { platform, 0 }, { platform, 1 }, { platform, 2 } },
				vehicleNode = { tram, 1 }, -- middle of the platform
				transportModes = MODES_TRAMBUS,
				passengers = true,
				cargo = false,
			}
		end

		sub.station = {
			tag = 1,
			terminals = { terminal(platformA, tramA, 1), terminal(platformB, tramB, 2) },
			pool = { edges = {}, capacity = 0 },
			catchmentAreas = { { position = { 0, 0, 0 }, radius = 200 } },
		}
		constructionutil.addStationCapacities(sub)

		result.subconstructions[1] = sub

		result.snapPoint = {
			transf = transf.transl(vec3.new(-h - STUB, 0, 0)),
			snapToBaseEdgeTypes = { "STREET" },
			allowSnapToBaseEdgeEnds = true,
		}

		result.cost = 60000
		result.maintenanceCost = 10000
		return result
	end
}
end

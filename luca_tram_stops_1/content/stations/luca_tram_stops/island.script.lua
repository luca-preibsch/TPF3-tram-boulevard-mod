-- Luca's Tram Stops: centre-island stop for vanilla tram streets (updateFn shared by all sizes)
-- Local frame: x = along the road (build direction of the edges), y = left of x, z = up.
-- Direction A travels +x on the right half (y < 0), direction B travels -x on the left half (y > 0).
-- Each platform sits right of its tram lane in the direction of travel, between track and car lanes.
--
-- Road through the stop = 3 street edge lists, joined at coincident nodes (as vanilla interchanges do):
--   west stub (vanilla tram street) | stop section (our island template) | east stub (vanilla tram street)
-- The engine draws the transition where the tracks move from the vanilla outer lanes to the centre.
-- Terminals cannot use lanes of edges (wiki), so each direction gets a stopping laneList lying exactly on
-- the section's tram path and joined to it at the section's end nodes (x = -h and x = +h).
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

-- Per street size. Cross-sections must match tools/gen_streets.py:
--   large  (6-lane): sidewalk 3 | car 5 | car 4 | bus/tram 7 = 19 m per side
--   medium (4-lane): sidewalk 3 | car 5         | bus/tram 7 = 15 m per side
local VARIANTS = {
	large = {
		section = "luca_tram_stops::/infrastructure/street/luca_tram_stops/island_large.street_template",
		stub = "::/infrastructure/street/town/town_new_large_tram_electrified.street_template",
		yCurb = 16.0,
	},
	medium = {
		section = "luca_tram_stops::/infrastructure/street/luca_tram_stops/island_medium.street_template",
		stub = "::/infrastructure/street/town/town_new_medium_tram_electrified.street_template",
		yCurb = 12.0,
	},
}

local MODEL_DIR = "::/stations/street/modular_street_station/models/era_c/"
local PLATFORM_REP = MODEL_DIR .. "pltfrm_r_rep.mdl" -- 10 x 10 x 0.3 m, open ends
local PLATFORM_CAP_A = MODEL_DIR .. "pltfrm_r_btm.mdl" -- 0.8 m end cap at model y = -5..-5.8
local PLATFORM_CAP_B = MODEL_DIR .. "pltfrm_r_top.mdl" -- 0.8 m end cap at model y = 5..5.8
-- Vanilla shelters by era (same years as the vanilla small stops)
local SHELTER_OLD = "::/stations/street/small_stops/small_mid.mdl" -- 1920-1980
local SHELTER_NEW = "::/stations/street/small_stops/small_new.mdl" -- from 1980
local LENGTHS = { 30, 45, 60, 75 }
local STUB = 20           -- stub length (m); 10 m stubs were silently dropped for wide streets
local CAP = 0.8           -- platform end cap length (m)

local Y_TRAM = 2.5        -- tram/bus path (5 m between the tracks)
local Y_PLATFORM_IN = 4.0 -- platform edge on the tram side
local Y_PLATFORM_OUT = 7.0
local Y_PLATFORM = (Y_PLATFORM_IN + Y_PLATFORM_OUT) / 2
local SIDEWALK_PATH = 1.65 -- sidewalk path beyond the curb (3 m lane centre 1.5 + vanilla offset 0.15)
local Z_PLATFORM = 0.3
local Z_SIDEWALK = 0.15

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
local MODES_TRAMBUS = { "BUS", "TRAM", "ELECTRIC_TRAM" }

local function p(x, y, z) return { x, y, z or 0 } end

local function line(xs, y, z)
	local segs = {}
	for i = 1, #xs - 1 do
		segs[#segs + 1] = { p(xs[i], y, z), p(xs[i + 1], y, z) }
	end
	return segs
end

-- polyline through a list of points
local function path(points)
	local segs = {}
	for i = 1, #points - 1 do segs[#segs + 1] = { points[i], points[i + 1] } end
	return segs
end

function data()
return {
	isAffectedByToolFn = function(captureParams, params, conConfigAdd, conConfigRemove)
		-- keep the tram-track / catenary tools away from the stop (removing tracks on a stop crashed the game)
		return false
	end,

	updateFn = function(captureParams, params)
		local v = VARIANTS[captureParams.size] or VARIANTS.large
		local length = LENGTHS[params.lts_length or 2] or 45
		local h = length / 2
		local x0 = -h + 2.5 -- crosswalk position (start end)
		local yCurb = v.yCurb
		local ySidewalk = yCurb + SIDEWALK_PATH

		local shelter = (params.year or 2000) >= 1980 and SHELTER_NEW or SHELTER_OLD
		print(string.format("[LucasTramStops] island update: size=%s length=%d year=%s",
			tostring(captureParams.size), length, tostring(params.year)))

		local result = {}
		result.subconstructions = {}

		-- Street through the stop. Separate edge lists (different templates) join at coincident nodes.
		-- Vanilla tram templates already contain their tracks, like Street Lab's stubs; "ELECTRIC" is what
		-- the vanilla underground station passes for electrified tram edges.
		constructionutil.addEdges({ { p(-h - STUB, 0), p(-h, 0) } }, result, "STREET",
			{ type = v.stub, tramTrackType = "ELECTRIC" }, false, { 0 }, { 0 })
		constructionutil.addEdges({ { p(-h, 0), p(h, 0) } }, result, "STREET",
			{ type = v.section, tramTrackType = "NO" }, false, {}, {})
		constructionutil.addEdges({ { p(h, 0), p(h + STUB, 0) } }, result, "STREET",
			{ type = v.stub, tramTrackType = "ELECTRIC" }, false, { 1 }, { 1 })
		for _, list in ipairs(result.edgeLists) do list.alignTerrain = true end

		local sub = { laneLists = {}, models = {} }
		local L = sub.laneLists
		local function add(lane) L[#L + 1] = lane; return #L - 1 end -- 0-based index

		-- Stopping lanes on top of the section's tram paths (nodes 0..2 = entry, middle, exit)
		local tramA = add(laneutil.createLane(line({ -h, 0, h }, -Y_TRAM), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
		local tramB = add(laneutil.createLane(line({ h, 0, -h }, Y_TRAM), MODES_TRAMBUS, VEHICLE_SPEED, 3, false))
		L[tramA + 1].forwardOnly = true
		L[tramB + 1].forwardOnly = true

		-- Platform lanes at platform height. The track must be on the LEFT of the lane direction
		-- (vanilla underground station convention), so waiting people face the track.
		local px0, px1 = -h + CAP + 0.5, h - CAP - 0.5
		local platformA = add(laneutil.createLane(line({ px0, x0, 0, px1 }, -Y_PLATFORM, Z_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))
		local platformB = add(laneutil.createLane(line({ px1, 0, x0, px0 }, Y_PLATFORM, Z_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))

		-- Crosswalk: sidewalk A -> platform A -> platform B -> sidewalk B, stepping down/up at the curbs.
		-- Outer ends are linkable so they join the edges' sidewalks.
		local function half(s) -- s = -1 for side A, +1 for side B; points from sidewalk to platform
			return {
				p(x0, s * ySidewalk, Z_SIDEWALK), p(x0, s * (yCurb - 0.1), 0),
				p(x0, s * (Y_PLATFORM_OUT + 0.1), 0), p(x0, s * Y_PLATFORM_OUT, Z_PLATFORM),
				p(x0, s * Y_PLATFORM, Z_PLATFORM),
			}
		end
		local pts = half(-1)
		for _, q in ipairs({
			p(x0, -Y_PLATFORM_IN, Z_PLATFORM), p(x0, -(Y_PLATFORM_IN - 0.1), 0),
			p(x0, Y_PLATFORM_IN - 0.1, 0), p(x0, Y_PLATFORM_IN, Z_PLATFORM),
		}) do pts[#pts + 1] = q end
		local b = half(1)
		for i = #b, 1, -1 do pts[#pts + 1] = b[i] end
		add(laneutil.createLane(path(pts), { "PERSON" }, PERSON_SPEED, 2, true))

		-- Platform surface: vanilla 10 x 10 m platform piece, rotated so its y axis runs along the road,
		-- squeezed to 3 m wide and stretched to tile the platform length; 0.8 m end caps at both ends.
		local inner = length - 2 * CAP
		local n = math.ceil(inner / 10)
		local tile = inner / n
		local sx = (Y_PLATFORM_OUT - Y_PLATFORM_IN) / 10
		for side = -1, 1, 2 do
			-- side A (y < 0): model y -> world -x; side B: model y -> world +x
			local rot = side < 0 and math.pi / 2 or -math.pi / 2
			local y = side * Y_PLATFORM
			for i = 1, n do
				local cx = -h + CAP + tile * (i - 0.5)
				sub.models[#sub.models + 1] = {
					id = PLATFORM_REP,
					transf = transf.scaleXYZRotZTransl(vec3.new(sx, tile / 10, 1), rot, vec3.new(cx, y, 0)),
				}
			end
			-- caps: their 0.8 m piece sits 5..5.8 m from the model origin, so place the origin 5 m inside the end
			local capEast = side < 0 and PLATFORM_CAP_A or PLATFORM_CAP_B
			local capWest = side < 0 and PLATFORM_CAP_B or PLATFORM_CAP_A
			sub.models[#sub.models + 1] = { id = capEast, transf = transf.scaleXYZRotZTransl(vec3.new(sx, 1, 1), rot, vec3.new(h - CAP - 5, y, 0)) }
			sub.models[#sub.models + 1] = { id = capWest, transf = transf.scaleXYZRotZTransl(vec3.new(sx, 1, 1), rot, vec3.new(-h + CAP + 5, y, 0)) }
		end

		-- Shelters on the platforms
		sub.models[#sub.models + 1] = { id = shelter, transf = transf.mul(transf.transl(vec3.new(0, -Y_PLATFORM, Z_PLATFORM)), transf.rotZ(math.pi)) }
		sub.models[#sub.models + 1] = { id = shelter, transf = transf.transl(vec3.new(0, Y_PLATFORM, Z_PLATFORM)) }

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

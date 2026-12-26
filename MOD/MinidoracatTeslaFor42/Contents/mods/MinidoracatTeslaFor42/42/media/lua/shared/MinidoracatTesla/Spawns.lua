-- World spawns, written at file top level: VehicleSpawnControl snapshots VehicleZoneDistribution on
-- OnInitGlobalModData and later replaces the live table (MVSC_Server.lua:99-109,322-327), so late edits are lost.
-- Format and weights next to the vanilla ModernCar (VehicleZoneDefinition.lua:43,103). Weights follow the designs
-- (plan-1023): both cars park in parking stalls at 3; only the Model Y also shows up in the upscale "good" zone at 4.
-- The Cybertruck (plan-cybertruck-1030) shows up only in the "good" zone, at 2; so does the Model X (plan-sx-1031).
-- The Model S Plaid (plan-sx-1031) likewise: a US$100k flagship, the "good" zone only, at 2.
-- The Model Y L (plan-yl-1111) like the Model Y, parking stalls at 3 and "good" at 4: its China price sits between the
-- Model Y Long Range and the Performance, the same class (user 2026-11-11).
-- The Roadster 2.5 Sport (plan-next-1114): a rare sports car, the "good" zone only, at 2 like the Model S, X and Cybertruck.
-- The Cybercab (plan-next8-1114): a fleet car Tesla does not sell to people, so parking stalls only (a robotaxi waiting
-- in a lot), at 1, never the "good" zone.
-- The Roadster Rocket (plan-roadster2-1124): the new Roadster's top version, rarer than the 2.5 Sport: the "good" zone
-- only, at 1, the lowest weight here.
-- The Semi and its trailers are not in these tables: the server puts them down itself (server SemiSpawn.lua).
-- The five rare cars (Model S, Model X, Cybertruck, Roadster 2.5 Sport, Roadster Rocket) also get a tiny parking-stall
-- weight (user 2026-12-09: "not doubled, a small chance in the normal zones"): about 20,600 stalls on the vanilla map
-- park ~3,350 cars, so 0.02 is ~0.6 of each car per map and lifts a whole-map find from 30% to 62%; the Rocket gets
-- half (0.01: 16% to 38%) so it stays the rarest. The engine reads spawnChance as a float (VehicleType.java:69).
local Z = VehicleZoneDistribution
if Z and Z.parkingstall and Z.parkingstall.vehicles then
    Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelY"] = { index = -1, spawnChance = 3 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_Model3"] = { index = -1, spawnChance = 3 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelYL"] = { index = -1, spawnChance = 3 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_Cybercab"] = { index = -1, spawnChance = 1 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelS"] = { index = -1, spawnChance = 0.02 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelX"] = { index = -1, spawnChance = 0.02 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_Cybertruck"] = { index = -1, spawnChance = 0.02 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_Roadster"] = { index = -1, spawnChance = 0.02 }
    Z.parkingstall.vehicles["Base.MinidoracatTesla_Roadster2"] = { index = -1, spawnChance = 0.01 }
end
if Z and Z.good and Z.good.vehicles then
    Z.good.vehicles["Base.MinidoracatTesla_ModelY"] = { index = -1, spawnChance = 4 }
    Z.good.vehicles["Base.MinidoracatTesla_Cybertruck"] = { index = -1, spawnChance = 2 }
    Z.good.vehicles["Base.MinidoracatTesla_ModelS"] = { index = -1, spawnChance = 2 }
    Z.good.vehicles["Base.MinidoracatTesla_ModelX"] = { index = -1, spawnChance = 2 }
    Z.good.vehicles["Base.MinidoracatTesla_Roadster"] = { index = -1, spawnChance = 2 }
    Z.good.vehicles["Base.MinidoracatTesla_ModelYL"] = { index = -1, spawnChance = 4 }
    Z.good.vehicles["Base.MinidoracatTesla_Roadster2"] = { index = -1, spawnChance = 1 }
end

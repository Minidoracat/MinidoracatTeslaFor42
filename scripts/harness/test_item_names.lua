-- 物品腳本的 DisplayName（scripts/items/MinidoracatTesla_items.txt 檔頭）：EN ItemName.json 有名字的物品都要寫，
-- 而且和 EN 同字。專用伺服器在載入 MOD 前就載入翻譯，沒寫的物品在伺服器上名稱是完整類型、重量算 0
-- （InventoryItem.java:2755-2757），做出的高電壓電池與超充不會落地（E2E tesla-bc2-mp-b）。
local check = H.check
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/"
H.section("item names: a DisplayName on every item the player can hold")

local f = assert(io.open(MEDIA .. "lua/shared/Translate/EN/ItemName.json", "r"))
local en = {}
for full, name in f:read("*a"):gmatch('"Base%.(MinidoracatTesla_[%w_]+)"%s*:%s*"([^"]*)"') do en[full] = name end
f:close()

local items = {}
for _, file in ipairs({ "MinidoracatTesla_items.txt", "MinidoracatTesla_cable.txt" }) do
    local fi = assert(io.open(MEDIA .. "scripts/items/" .. file, "r"))
    for short, body in fi:read("*a"):gsub("/%*.-%*/", ""):gmatch("item%s+(MinidoracatTesla_[%w_]+)%s*(%b{})") do
        items[short] = body:match("\n%s*DisplayName%s*=%s*([^,\n]+)")
    end
    fi:close()
end

local ok, n = true, 0
for short, name in pairs(en) do
    if items[short] ~= nil or not short:find("^MinidoracatTesla_Cable") then -- the cable pieces are world models only
        n = n + 1
        if items[short] ~= name then
            ok = false
            io.write("    ", short, ": DisplayName ", tostring(items[short]), ", EN ", name, "\n")
        end
    end
end
check(ok and n >= 20, "every item with an EN name has the same DisplayName in its script (" .. n .. " items)")

--------------------------------------------------------------------------------
-- OpenSF 1v1: Valve Full-Hero-Takeover Entrypoint for Shadow Fiend
-- Drop the `sf_1v1_bot/bots/` folder into `game/dota/scripts/vscripts/bots/`
-- and run a 1v1 Solo Mid lobby with "Local Dev Script"!
--------------------------------------------------------------------------------

local Brain = require(GetScriptDirectory() .. "/sf1v1/brain")

function Think()
    local bot = GetBot()
    if bot == nil then return end
    local ok, err = pcall(Brain.Think, bot)
    if not ok then
        print("[OpenSF 1v1] Think error: " .. tostring(err))
    end
end

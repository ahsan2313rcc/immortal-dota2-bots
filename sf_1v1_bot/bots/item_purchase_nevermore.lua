--------------------------------------------------------------------------------
-- OpenSF 1v1: Valve Item Purchase Entrypoint for Shadow Fiend
--------------------------------------------------------------------------------

local EC = require(GetScriptDirectory() .. "/sf1v1/economy")

function ItemPurchaseThink()
    local bot = GetBot()
    if bot == nil then return end
    pcall(EC.PurchaseThink, bot)
end

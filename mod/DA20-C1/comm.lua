-- Radio menu of the DA20-C1: ATC, ground crew and the mission's own ("Other") items, from DCS's standard menu parts.
-- (A two-seat trainer has no wingmen, tanker or AWACS calls.)
data.rootItem = {
    name = _('Main'),
    getSubmenu = function(self)
        local menu = { name = _('Main'), items = {} }
        if data.pUnit == nil or data.pUnit:isExist() == false then return menu end
        if self.builders ~= nil then
            for _, builder in pairs(self.builders) do builder(self, menu) end
        end
        if #data.menuOther.submenu.items > 0 then
            menu.items[10] = { name = data.menuOther.name, submenu = data.menuOther.submenu }
        end
        return menu
    end,
    builders = {},
}

local function part(file, ...)
    utils.verifyChunk(utils.loadfileIn('Scripts/UI/RadioCommandDialogPanel/Config/Common/' .. file, getfenv()))(...)
end
part('ATC.lua', 5, { [Airbase.Category.AIRDROME] = true })
part('Ground Crew.lua', 8)

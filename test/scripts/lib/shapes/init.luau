local names = require("@self/names")

return {
    sides = function(name: string): number
        return names[name]
    end,
}

local loads = 0
loads += 1

return {
    loads = loads,
    double = function(x: number): number
        return x * 2
    end,
}

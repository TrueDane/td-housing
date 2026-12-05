TDHousingFurnitureCatalog.Register("system", {
    prerequisites = {
        [1] = {
            object = "v_res_tre_storagebox",
            label = "Storage Unit",
            price = 0,
            type = "storage",
            max = 2,
        },
        [2] = {
            object = "v_res_tre_wardrobe",
            label = "Wardrobe",
            price = 0,
            type = "clothing",
            max = 2,
        },
    },
    storage = {
        [21] = {
            object = "v_res_tre_wardrobe",
            label = "Wardrobe Unit",
            price = 2500,
        },
    },
})

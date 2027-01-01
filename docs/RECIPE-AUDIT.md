# Recipe audit: warzone

Made by `tools/audit_pack.py` from the answers of CSN's own planner. Do not edit by hand.

The question asked for every item and fluid in the pack: *with one of every machine CSN knows, and every other item in stock, would it start making this?* **This is a check of recipes and planning, not a test on the server.**

| | |
|---|---|
| Recipes in the pack | 5108 |
| Things they make | 3425 |
| CSN can make | **2916** |
| CSN cannot make | 509 |

| Why not | Things |
|---|---|
| Only on a stonecutter | 174 |
| Machines CSN does not work | 136 |
| Crafting that copies data | 46 |
| Needs one of itself | 37 |
| Results that carry data | 36 |
| Cutting board | 36 |
| Explosive Arsenal vats | 33 |
| Ingredients with data | 7 |
| Only by chance | 4 |

Recipes that are not in the pack at all, and why, are listed in `packs/warzone/removed.txt`.

## Most needed by other recipes
Keep these in stock by hand; CSN reports them as missing otherwise.

- `minecraft:honeycomb`: 29 recipes
- `minecraft:netherite_upgrade_smithing_template`: 23 recipes
- `farm_and_charm:yeast`: 18 recipes
- `minecraft:brown_mushroom`: 17 recipes
- `farmersdelight:raw_pasta`: 16 recipes
- `minecraft:porkchop`: 14 recipes
- `farmersdelight:pumpkin_slice`: 14 recipes
- `farm_and_charm:butter`: 13 recipes
- `computercraft:turtle_advanced`: 12 recipes
- `computercraft:turtle_normal`: 12 recipes
- `~create:potion`: 9 recipes
- `minecraft:red_mushroom`: 9 recipes
- `minecraft:bamboo`: 7 recipes
- `createaddition:iron_rod`: 6 recipes
- `minecraft:bone`: 6 recipes
- `minecraft:melon_slice`: 6 recipes
- `minecraft:end_stone`: 6 recipes
- `brewery:dried_oat`: 5 recipes
- `brewery:dried_wheat`: 5 recipes
- `farm_and_charm:dough`: 5 recipes
- `~explosivearsenal:chlorine`: 5 recipes
- `brewery:dried_barley`: 4 recipes
- `create:framed_glass`: 4 recipes
- `create_contraband:opium_paste`: 4 recipes
- `~createbigcannons:molten_steel`: 4 recipes

## Only on a stonecutter
A stonecutter is not an inventory: no computer and no hopper can use it. Cut these by hand. Nearly all are building blocks.

`copycat_aeronautics_sails:copycat_sail`, `copycat_aeronautics_sails:copycat_symmetrical_sail`, `copycats:copycat_byte`, `copycats:copycat_byte_panel`, `copycats:copycat_corner_slice`, `copycats:copycat_ghost_block`, `copycats:copycat_half_panel`, `copycats:copycat_ladder`, `copycats:copycat_shaft`, `copycats:copycat_slope_layer`, `create:andesite_bars`, `create:andesite_ladder`, `create:andesite_scaffolding`, `create:brass_bars`, `create:brass_ladder`, `create:brass_scaffolding`, `create:copper_bars`, `create:copper_ladder`, `create:copper_scaffolding`, `create:rose_quartz_block`, `create_things_and_misc:brass_tiles`, `create_things_and_misc:redsing`, `create_things_and_misc:redsing_1`, `create_things_and_misc:redsing_2`, `create_things_and_misc:speed_100`, `create_things_and_misc:speed_25`, `create_things_and_misc:speed_50`, `create_things_and_misc:speed_75`, `create_things_and_misc:sturdy_sheet_block`, `railways:conductor_vent`, `rha:hardsteel_4bo`, `rha:hardsteelalgae`, `rha:hardsteelardenne`, `rha:hardsteelazure`, `rha:hardsteelblush`, `rha:hardsteelcactus`, `rha:hardsteelcamel`, `rha:hardsteelcharcoal`, `rha:hardsteelcherenkov`, `rha:hardsteelcoral`, `rha:hardsteeldesert`, `rha:hardsteeldust`, `rha:hardsteelgarupan`, `rha:hardsteelgelb`, `rha:hardsteelgink`, `rha:hardsteelgorge`, `rha:hardsteelgravel`, `rha:hardsteelgrizzly`, `rha:hardsteelhide`, `rha:hardsteelhorizon`, `rha:hardsteeljet`, `rha:hardsteelkampfgrau`, `rha:hardsteelkat`, `rha:hardsteelley`, `rha:hardsteelolive`, `rha:hardsteelpanzergrau`, `rha:hardsteelparade`, `rha:hardsteelpatton`, `rha:hardsteelpine`, `rha:hardsteelrota`, `rha:hardsteelscale`, `rha:hardsteelsensha`, `rha:hardsteelslate`, `rha:hardsteelsnow`, `rha:hardsteeltype`, `rha:layeredsteel_4bo`, `rha:layeredsteelalgae`, `rha:layeredsteelardenne`, `rha:layeredsteelazure`, `rha:layeredsteelblush`, `rha:layeredsteelcactus`, `rha:layeredsteelcamel`, `rha:layeredsteelcharcoal`, `rha:layeredsteelcherenkov`, `rha:layeredsteelcoral`, `rha:layeredsteeldesert`, `rha:layeredsteeldust`, `rha:layeredsteelgarupan`, `rha:layeredsteelgelb`, `rha:layeredsteelgink`, `rha:layeredsteelgorge`, `rha:layeredsteelgravel`, `rha:layeredsteelgrizzly`, `rha:layeredsteelhide`, `rha:layeredsteelhorizon`, `rha:layeredsteeljet`, `rha:layeredsteelkampfgrau`, `rha:layeredsteelkat`, `rha:layeredsteelley`, `rha:layeredsteelolive`, `rha:layeredsteelpanzergrau`, `rha:layeredsteelparade`, `rha:layeredsteelpatton`, `rha:layeredsteelpine`, `rha:layeredsteelrota`, `rha:layeredsteelscale`, `rha:layeredsteelsensha`, `rha:layeredsteelslate`, `rha:layeredsteelsnow`, `rha:layeredsteeltype`, `rha:rivetedsteel_4bo`, `rha:rivetedsteelalgae`, `rha:rivetedsteelardenne`, `rha:rivetedsteelazure`, `rha:rivetedsteelblush`, `rha:rivetedsteelcactus`, `rha:rivetedsteelcamel`, `rha:rivetedsteelcharcoal`, `rha:rivetedsteelcherenkov`, `rha:rivetedsteelcoral`, `rha:rivetedsteeldesert`, `rha:rivetedsteeldust`, `rha:rivetedsteelgarupan`, `rha:rivetedsteelgelb`, `rha:rivetedsteelgink`, `rha:rivetedsteelgorge`, `rha:rivetedsteelgravel`, `rha:rivetedsteelgrizzly`, `rha:rivetedsteelhide`, `rha:rivetedsteelhorizon`, `rha:rivetedsteeljet`, `rha:rivetedsteelkampfgrau`, `rha:rivetedsteelkat`, `rha:rivetedsteelley`, `rha:rivetedsteelolive`, `rha:rivetedsteelpanzergrau`, `rha:rivetedsteelparade`, `rha:rivetedsteelpatton`, `rha:rivetedsteelpine`, `rha:rivetedsteelrota`, `rha:rivetedsteelscale`, `rha:rivetedsteelsensha`, `rha:rivetedsteelslate`, `rha:rivetedsteelsnow`, `rha:rivetedsteeltype`, `rha:sandbaggreen`, `rha:sandbagtan`, `rha:slashedsteel_4bo`, `rha:slashedsteelalgae`, `rha:slashedsteelardenne`, `rha:slashedsteelazure`, `rha:slashedsteelblush`, `rha:slashedsteelcactus`, `rha:slashedsteelcamel`, `rha:slashedsteelcharcoal`, `rha:slashedsteelcherenkov`, `rha:slashedsteelcoral`, `rha:slashedsteeldesert`, `rha:slashedsteeldust`, `rha:slashedsteelgarupan`, `rha:slashedsteelgelb`, `rha:slashedsteelgink`, `rha:slashedsteelgold`, `rha:slashedsteelgorge`, `rha:slashedsteelgravel`, `rha:slashedsteelgrizzly`, `rha:slashedsteelhide`, `rha:slashedsteelhorizon`, `rha:slashedsteeljet`, `rha:slashedsteelkampfgrau`, `rha:slashedsteelkat`, `rha:slashedsteelley`, `rha:slashedsteelnotex`, `rha:slashedsteelolive`, `rha:slashedsteelpanzergrau`, `rha:slashedsteelparade`, `rha:slashedsteelpatton`, `rha:slashedsteelpine`, `rha:slashedsteelrota`, `rha:slashedsteelscale`, `rha:slashedsteelsensha`, `rha:slashedsteelslate`, `rha:slashedsteelsnow`, `rha:slashedsteeltype`

## Crafting that copies data
The server decides the result from the data of what is put in (backpack upgrades, dyed or filled items). The export cannot say what comes out, so CSN does not start it. Make them by hand.

`advancedperipherals:nightvision_module`, `advancedperipherals:weak_automata_core`, `aeroworks:copper_button_keypad_module`, `aeroworks:copper_button_module`, `aeroworks:copper_button_panel_module`, `aeroworks:copper_joystick_module`, `aeroworks:copper_lever_module`, `aeroworks:copper_pedal_module`, `aeroworks:copper_throttle_quadrant_module`, `aeroworks:copper_wheel_module`, `aeroworks:copper_yoke_module`, `aeroworks:white_wheel_module`, `ccrj45:portable_drive`, `computercraft:printed_book`, `computercraft:printed_pages`, `computercraft:turtle_advanced`, `computercraft:turtle_normal`, `sophisticatedbackpacks:advanced_alchemy_upgrade`, `sophisticatedbackpacks:advanced_compacting_upgrade`, `sophisticatedbackpacks:advanced_deposit_upgrade`, `sophisticatedbackpacks:advanced_feeding_upgrade`, `sophisticatedbackpacks:advanced_filter_upgrade`, `sophisticatedbackpacks:advanced_jukebox_upgrade`, `sophisticatedbackpacks:advanced_magnet_upgrade`, `sophisticatedbackpacks:advanced_mob_catcher_upgrade`, `sophisticatedbackpacks:advanced_pickup_upgrade`, `sophisticatedbackpacks:advanced_pump_upgrade`, `sophisticatedbackpacks:advanced_refill_upgrade`, `sophisticatedbackpacks:advanced_restock_upgrade`, `sophisticatedbackpacks:advanced_tool_swapper_upgrade`, `sophisticatedbackpacks:advanced_void_upgrade`, `sophisticatedbackpacks:auto_smelting_upgrade`, `sophisticatedbackpacks:backpack`, `sophisticatedbackpacks:battery_upgrade`, `sophisticatedbackpacks:copper_backpack`, `sophisticatedbackpacks:diamond_backpack`, `sophisticatedbackpacks:gold_backpack`, `sophisticatedbackpacks:iron_backpack`, `sophisticatedbackpacks:magnet_upgrade`, `sophisticatedbackpacks:pump_upgrade`, `sophisticatedbackpacks:sleeping_upgrade`, `sophisticatedbackpacks:tank_upgrade`, `storagedrawers:keyring`, `storagedrawers:remote_group_upgrade_bound`, `tacz:ammo_storage_diamond`, `tacz:ammo_storage_gold`

## Results that carry data
The same item exists in many kinds that differ only in data. CSN orders by item name and cannot check that the right kind came out.

`cbc_at:ap_rocket_item`, `cbc_at:cluster`, `cbc_at:flak_rocket_item`, `cbc_at:he_rocket_item`, `cbc_at:hei_rocket_item`, `cbc_at:medium_ap_rocket_item`, `cbc_at:medium_he_rocket_item`, `cbc_at:medium_heat_rocket_item`, `cbc_at:medium_hef_rocket_item`, `cbcatfix:big_ap_rocket`, `cbcatfix:big_he_rocket`, `cbcatfix:big_heat_rocket`, `cbcmodernwarfare:ap_mediumcannon_cartridge`, `cbcmodernwarfare:apds_mediumcannon_cartridge`, `cbcmodernwarfare:he_mediumcannon_cartridge`, `cbcmodernwarfare:heap_mediumcannon_cartridge`, `cbcmodernwarfare:hef_mediumcannon_cartridge`, `cbcmodernwarfare:smoke_mediumcannon_cartridge`, `computercraft:disk`, `create_contraband:coca_paste`, `create_contraband:crystal_slurry`, `create_contraband:dried_cannabis_buds`, `create_contraband:dried_tobacco_leaves`, `create_contraband:medicinal_alkaloid_base`, `create_contraband:opium`, `create_contraband:opium_paste`, `create_contraband:purified_crystals`, `create_contraband:wet_cocaine`, `create_contraband:wet_heroin`, `create_contraband:wet_synthetic_crystals`, `create_submarine:floater`, `createbigcannons:big_cartridge`, `cuffed:baked_key_mold`, `minecraft:player_head`, `tacz:ammo_box`, `~create:potion`

## Ingredients with data
One ingredient must carry particular data, for example a certain potion.

`create_contraband:assault_compound`, `create_contraband:endurance_compound`, `create_contraband:focus_compound`, `create_contraband:painkiller_compound`, `petrochem:tin_nugget`, `~create_contraband:extraction_fluid`, `~createpropulsion:coral`

## Explosive Arsenal vats
**The server does not send the amounts of fluid.** All 32 vat recipes match exactly one JEI record, and each of those shows 1000 mB. The same number every time may only be how JEI draws it, so CSN does not act on it. One vat measured on the server would settle it ([checklist](TEST-CHECKLIST.md#questions-only-the-server-can-answer)). CSN also has no vat among its machines yet.

`explosivearsenal:aluminium_hydroxide`, `explosivearsenal:aluminium_powder`, `explosivearsenal:beryllium_chloride`, `explosivearsenal:beryllium_hydroxide`, `explosivearsenal:beryllium_powder`, `explosivearsenal:calcium`, `explosivearsenal:calcium_chloride`, `explosivearsenal:depleted_uranium_tetrafluoride`, `explosivearsenal:enriched_uranium_tetrafluoride`, `explosivearsenal:lithium_chloride`, `explosivearsenal:lithium_powder`, `explosivearsenal:nitrate_mix`, `explosivearsenal:sodium`, `explosivearsenal:thorium_oxide`, `explosivearsenal:titanium_sponge`, `explosivearsenal:tungstic_acid`, `explosivearsenal:yellowcake`, `~explosivearsenal:aluminium_electrolyte`, `~explosivearsenal:brine`, `~explosivearsenal:chlorine`, `~explosivearsenal:hydrochloric_acid`, `~explosivearsenal:hydrofluoric_acid`, `~explosivearsenal:hydrogen`, `~explosivearsenal:hydrogen_cyanide`, `~explosivearsenal:mustard_gas`, `~explosivearsenal:nerve_agent`, `~explosivearsenal:phosgene`, `~explosivearsenal:sodium_hydroxide_solution`, `~explosivearsenal:sodium_tungstate_solution`, `~explosivearsenal:sulfur_dioxide`, `~explosivearsenal:sulfuric_acid`, `~explosivearsenal:titanium_tetrachloride`, `~explosivearsenal:uranium_hexafluoride`

## Cutting board
Farmer's Delight cutting with a knife, axe or shears. CSN does not work a cutting board.

`farmersdelight:apple_pie_slice`, `farmersdelight:bacon`, `farmersdelight:cake_slice`, `farmersdelight:chicken_cuts`, `farmersdelight:chocolate_pie_slice`, `farmersdelight:cod_slice`, `farmersdelight:kelp_roll_slice`, `farmersdelight:minced_beef`, `farmersdelight:mutton_chops`, `farmersdelight:pumpkin_pie_slice`, `farmersdelight:pumpkin_slice`, `farmersdelight:raw_pasta`, `farmersdelight:salmon_slice`, `farmersdelight:sweet_berry_cheesecake_slice`, `farmersdelight:tree_bark`, `minecraft:bamboo`, `minecraft:bone`, `minecraft:brown_mushroom`, `minecraft:cobbled_deepslate`, `minecraft:melon_slice`, `minecraft:porkchop`, `minecraft:red_mushroom`, `rusticdelight:bell_pepper_slice_black`, `rusticdelight:bell_pepper_slice_blue`, `rusticdelight:bell_pepper_slice_green`, `rusticdelight:bell_pepper_slice_orange`, `rusticdelight:bell_pepper_slice_pink`, `rusticdelight:bell_pepper_slice_purple`, `rusticdelight:bell_pepper_slice_red`, `rusticdelight:bell_pepper_slice_white`, `rusticdelight:bell_pepper_slice_yellow`, `rusticdelight:calamari_slice`, `rusticdelight:cherry_blossom_cheesecake_slice`, `rusticdelight:coffee_cheesecake_slice`, `rusticdelight:potato_slices`, `rusticdelight:syrup_cheesecake_slice`

## Needs one of itself
Copying or growing, such as smithing templates: the first one has to be found.

`aeronautics:end_stone_powder`, `create:asurine`, `create:crimsite`, `create:framed_glass`, `create:horizontal_framed_glass`, `create:limestone`, `create:ochrum`, `create:scorchia`, `create:tiled_glass`, `create:veridium`, `create:vertical_framed_glass`, `create_dragons_plus:blaze_upgrade_smithing_template`, `farm_and_charm:scarecrow`, `minecraft:bolt_armor_trim_smithing_template`, `minecraft:calcite`, `minecraft:coast_armor_trim_smithing_template`, `minecraft:dune_armor_trim_smithing_template`, `minecraft:end_stone`, `minecraft:eye_armor_trim_smithing_template`, `minecraft:flow_armor_trim_smithing_template`, `minecraft:host_armor_trim_smithing_template`, `minecraft:netherite_upgrade_smithing_template`, `minecraft:raiser_armor_trim_smithing_template`, `minecraft:rib_armor_trim_smithing_template`, `minecraft:sentry_armor_trim_smithing_template`, `minecraft:shaper_armor_trim_smithing_template`, `minecraft:silence_armor_trim_smithing_template`, `minecraft:snout_armor_trim_smithing_template`, `minecraft:spire_armor_trim_smithing_template`, `minecraft:tide_armor_trim_smithing_template`, `minecraft:tuff`, `minecraft:vex_armor_trim_smithing_template`, `minecraft:ward_armor_trim_smithing_template`, `minecraft:wayfinder_armor_trim_smithing_template`, `minecraft:wild_armor_trim_smithing_template`, `powergrid:circuit_schematic`, `vinery:vinery_standard`

## Only by chance
Never the main product of anything. CSN counts them when they turn up.

`create_contraband:poppy_seeds`, `createrailgun:filtered_magma_slag`, `minecraft:dead_bush`, `minecraft:prismarine_crystals`

## Machines CSN does not work
These blocks have not been checked against the mod files, or are worked by hand.

- **vinery:wine fermentation** (26): `vinery:aegis_wine`, `vinery:apple_cider`, `vinery:apple_wine`, `vinery:bolvar_wine`, `vinery:bottle_mojang_noir`, `vinery:chenet_wine`, `vinery:cherry_wine`, `vinery:chorus_wine`, `vinery:clark_wine`, `vinery:creepers_crush`, `vinery:cristel_wine`, `vinery:eiswein`, `vinery:glowing_wine`, `vinery:jellie_wine`, `vinery:jo_special_mixture`, `vinery:kelp_cider`, `vinery:lilitu_wine`, `vinery:magnetic_wine`, `vinery:mead`, `vinery:mellohi_wine`, `vinery:noir_wine`, `vinery:red_wine`, `vinery:solaris_wine`, `vinery:stal_wine`, `vinery:strad_wine`, `vinery:villagers_fright`
- **smithing** (20): `advancedperipherals:smart_glasses_netherite`, `brewery:netherite_brewingstation`, `create:netherite_backtank`, `create:netherite_diving_boots`, `create:netherite_diving_helmet`, `create_enchantment_industry:blaze_enchanter`, `create_enchantment_industry:blaze_forger`, `create_things_and_misc:netherite_portable_whistle`, `cuffed:netherite_handcuffs`, `farmersdelight:netherite_knife`, `minecraft:netherite_axe`, `minecraft:netherite_boots`, `minecraft:netherite_chestplate`, `minecraft:netherite_helmet`, `minecraft:netherite_hoe`, `minecraft:netherite_leggings`, `minecraft:netherite_pickaxe`, `minecraft:netherite_shovel`, `minecraft:netherite_sword`, `sophisticatedbackpacks:netherite_backpack`
- **brewery:brewing** (16): `brewery:beer_barley`, `brewery:beer_haley`, `brewery:beer_hops`, `brewery:beer_nettle`, `brewery:beer_oat`, `brewery:beer_wheat`, `brewery:dark_brew`, `brewery:whiskey_ak`, `brewery:whiskey_carrasconlabel`, `brewery:whiskey_cristelwalker`, `brewery:whiskey_highland_hearth`, `brewery:whiskey_jamesons_malt`, `brewery:whiskey_jojannik`, `brewery:whiskey_lilitusinglemalt`, `brewery:whiskey_maggoallan`, `brewery:whiskey_smokey_reverie`
- **farm and charm:pot cooking** (12): `brewery:dumplings`, `brewery:sausage`, `farm_and_charm:barley_soup`, `farm_and_charm:corn_grits`, `farm_and_charm:goulash`, `farm_and_charm:nettle_tea`, `farm_and_charm:onion_soup`, `farm_and_charm:potato_soup`, `farm_and_charm:ribwort_tea`, `farm_and_charm:simple_tomato_soup`, `farm_and_charm:strawberry_tea`, `farm_and_charm:yeast`
- **farm and charm:stove** (12): `brewery:gingerbread`, `brewery:pork_knuckle`, `brewery:pretzel`, `farm_and_charm:baked_lamb_ham`, `farm_and_charm:farmers_bread`, `farm_and_charm:grandmothers_strawberry_cake`, `farm_and_charm:pasta_with_onion_sauce`, `farm_and_charm:potato_with_roast_meat`, `farm_and_charm:roasted_chicken`, `farm_and_charm:roasted_corn`, `farm_and_charm:stuffed_chicken`, `farm_and_charm:stuffed_rabbit`
- **farm and charm:roaster** (10): `brewery:fried_chicken`, `farm_and_charm:bacon_with_eggs`, `farm_and_charm:barley_patties_with_potatoes`, `farm_and_charm:beef_patty_with_vegetables`, `farm_and_charm:chicken_wrapped_in_bacon`, `farm_and_charm:cooked_cod`, `farm_and_charm:cooked_salmon`, `farm_and_charm:lamb_with_corn`, `farm_and_charm:oat_pancake`, `farm_and_charm:sausage_with_oat_patty`
- **farm and charm:mincer** (8): `brewery:half_chicken`, `brewery:mashed_potatoes`, `farm_and_charm:bacon`, `farm_and_charm:chicken_parts`, `farm_and_charm:lamb_ham`, `farm_and_charm:minced_beef`, `farm_and_charm:raw_pasta`, `minecraft:pointed_dripstone`
- **createaddition:rolling** (8): `createaddition:brass_rod`, `createaddition:copper_rod`, `createaddition:copper_wire`, `createaddition:gold_rod`, `createaddition:gold_wire`, `createaddition:iron_rod`, `createaddition:iron_wire`, `createaddition:straw`
- **farm and charm:drying** (5): `brewery:dried_barley`, `brewery:dried_corn`, `brewery:dried_oat`, `brewery:dried_wheat`, `farm_and_charm:fertilizer`
- **farm and charm:crafting bowl** (5): `brewery:potato_salad`, `farm_and_charm:butter`, `farm_and_charm:dough`, `farm_and_charm:farmer_salad`, `farm_and_charm:oatmeal_with_strawberries`
- **heated createbigcannons:melting** (4): `~createbigcannons:molten_bronze`, `~createbigcannons:molten_cast_iron`, `~createbigcannons:molten_nethersteel`, `~createbigcannons:molten_steel`
- **createaddition:charging** (3): `createaddition:electrum_rod`, `createaddition:electrum_wire`, `minecraft:enchanted_book`
- **create dragons plus:ending** (2): `minecraft:chorus_fruit`, `minecraft:phantom_membrane`
- **vinery:apple mashing** (2): `minecraft:honeycomb`, `vinery:apple_mash`
- **create dragons plus:freezing** (1): `minecraft:breeze_rod`
- **powergrid:magnetization** (1): `powergrid:magnet`
- **vinery:apple fermenting** (1): `vinery:apple_juice`

# Furniture 2.0 · Phase 1 catalog review

The catalog from `shared/config.lua` at `9f9fa88` had **886 entries** for
**879 unique models**. The reorganized catalog has the same 886 entries and
879 models. The regression test compares all 16 legacy groups and their
rows, including order, labels, model spelling, prices, types and limits.
The catalog has no image fields. Housing still previews the same model
names through the existing modeler, and the resource assets are unchanged.

## Proposed categories

The category ID is independent of the legacy shop label. A model has one
proposed category, including when it has multiple legacy entries. The
`future_item` column is a mapping for review.

| Category ID | Future item | Entries | Unique models |
| --- | --- | ---: | ---: |
| `sofa` | `furniture_sofa` | 50 | 50 |
| `armchair` | `furniture_armchair` | 23 | 23 |
| `chair` | `furniture_chair` | 61 | 61 |
| `table` | `furniture_table` | 55 | 54 |
| `bed` | `furniture_bed` | 18 | 18 |
| `cabinet` | `furniture_cabinet` | 43 | 41 |
| `shelf` | `furniture_shelf` | 11 | 11 |
| `dresser` | `furniture_dresser` | 5 | 5 |
| `lighting` | `furniture_lighting` | 63 | 63 |
| `electronics` | `furniture_electronics` | 52 | 49 |
| `appliance` | `furniture_appliance` | 28 | 28 |
| `kitchen` | `furniture_kitchen` | 96 | 96 |
| `bathroom` | `furniture_bathroom` | 32 | 32 |
| `plant` | `furniture_plant` | 46 | 46 |
| `wall_decor` | `furniture_wall_decor` | 26 | 26 |
| `decoration` | `furniture_decoration` | 101 | 101 |
| `outdoor` | `furniture_outdoor` | 7 | 7 |
| `misc` | `furniture_misc` | 124 | 124 |
| `door` | Reserved | 32 | 32 |
| `wall` | Reserved | 10 | 10 |
| `system` | Reserved | 3 | 2 |
| **Total** | | **886** | **879** |

The 30 existing typed door entries keep `type = "door"`. The two additional
models classified as doors keep their original untyped behavior. The nine
streamed `ps_wall_*` pieces and the padded wall are reserved. The functional
storage box and wardrobe retain their `storage` and `clothing` types, zero
prices and limits of two. Both rows for the wardrobe model are reserved for
future item mapping.

## Duplicate model names

| Model | Legacy positions | Finding |
| --- | --- | --- |
| `v_res_tre_wardrobe` | Prerequisites 2, Storage 21 | A functional wardrobe at $0 and an untyped Wardrobe Unit at $2,500. Both behaviors are retained. |
| `apa_mp_h_str_avunits_04` | Electronics 32 and 40 | Different labels for the same $5,500 model. |
| `v_club_vu_deckcase` | Electronics 34, Misc 210 | Identical DJ set rows. |
| `v_corp_servercln` | Electronics 35, Misc 211 | Identical server rack rows. |
| `v_res_pcspeaker` | Electronics 45 and 49 | Identical PC speaker rows. |
| `apa_mp_h_tab_sidelrg_01` | Tables 44 and 49 | Identical glass side table rows. |
| `prop_cs_kitchen_cab_r` | Kitchen 32 and 33 | Identical cupboard rows. |

All seven pairs stay in their original positions. A model-name comparison
ignoring case and a JOAAT hash comparison found no additional collisions.
Different models with reused labels remain independent entries.

## Misplaced models and decisions to review

The new category files show every reassignment. These are examples of
clear mismatches from the legacy headings.

| Legacy heading | Examples and proposed categories |
| --- | --- |
| Couches | The FIB bench `prop_fib_3b_bench` goes to `chair` and `v_res_d_armchair` goes to `armchair`. |
| Storage | `v_res_son_desk` and the bedside tables go to `table`. Bookshelves and parts racks go to `shelf`. Chests of drawers go to `dresser`. |
| Electronics and Kitchen | The old fridge, mixer, fans, washers and cookers go to `appliance`. Plain kitchen cupboards go to `cabinet`. |
| Tables and Detailing | `v_res_m_stool` goes to `chair`. Sideboards `v_res_tre_sideboard` and `v_med_p_sideboard` go to `cabinet`. The teapot goes to `kitchen`. |
| Misc | The padded wall goes to `wall`. The dresser, chairs, fridge, cash register and radio go to their specific categories. |

Review these assignments in FiveM before phase 2.

| Proposed assignment | Review point |
| --- | --- |
| `system` for both `v_res_tre_wardrobe` entries | Verify whether the ordinary storefront variant should eventually have a cabinet item. Keeping the model reserved avoids conflating the functional wardrobe and the ordinary prop. |
| `door` for `v_ilev_frnkwarddr1`, `v_ilev_ra_doorsafe` and `prop_cs_fridge_door` | Inspect the wardrobe door, safe panel and fridge door as props. Review eligibility for a future item. The first two stay untyped. The fridge door retains its existing door type. |
| `sofa` for `imp_prop_impexp_sofabed_01a` and `prop_t_sofa_02` | Confirm the intended category for convertible seating. |
| `chair` for `prop_ld_farm_chair01`, `v_res_mp_stripchair` and `v_res_fh_singleseat`; `armchair` for `apa_mp_h_stn_sofa_daybed_01` and `apa_mp_h_stn_sofa_daybed_02` | Inspect upholstery and default use to settle the chair, armchair and sofa boundaries. Pouffes, stools and ottomans are provisionally treated as seats. |
| `outdoor` for `prop_yacht_lounger`, the three `prop_yacht_seat_*` models and the three `prop_yacht_table_*` models | Confirm that the deck set should take precedence over its seating and table categories. Yacht interior furniture keeps its furniture category. |
| `cabinet` for `apa_mp_h_str_avunit*` and `table` for `v_res_j_tvstand`, `v_res_tre_tvstand` and `v_res_tre_tvstand_tall` | Review whether the AV models are empty cabinets or have built-in electronics. Confirm the TV stand and cabinet boundary. |
| `shelf` for `apa_mp_h_str_shelffloorm_02`, `apa_mp_h_str_shelffreel_01` and `v_corp_offshelf` | Their legacy labels refer to cupboards or cabinets. Check whether shelves are the primary model feature. |
| `dresser` for `v_res_d_dressingtable`; `table` for `p_new_j_counter_02`, `prop_pooltable_02` and `gr_prop_gr_bench_04b` | Confirm the primary use of the vanity, counter, pool table and workbench. |
| `decoration` for `v_res_mvasechinese`, `v_res_m_urn` and `ex_office_swag_paintings03` | Check the vase for integrated foliage, and the paintings for floor-supported display. |
| `wall_decor` for `prop_coathook_01` and `v_ind_cs_toolboard`; `bathroom` for `prop_bar_sink_01` | Confirm the boundary between wall-mounted utility and decoration, and between bathroom and bar fixtures. |
| `lighting` for `V_44_D_emis`, `prop_dummy_light` and `v_res_mplanttongue`; `decoration` for candle props | Inspect whether each candidate is a visible lamp and whether any candles should be sold as lighting. |
| `kitchen` for static food, drink props, the bar pumps and `prop_juice_dispenser` | Review the boundary between kitchen display objects and appliances. A catalog mapping does not grant any gameplay function. |
| `misc` for crates, bags, tools, sports props and other utility objects | Review which of these should eventually be available as furniture items. Models such as `prop_devin_box_closed` have legacy labels that do not describe the object name. |

## Model validity

All 886 rows pass structural checks. Of the 879 unique names, 855 appear in
the pinned [GTA V object dump](https://github.com/DurtyFree/gta-v-data-dumps/blob/b65684e00f689fdec405c5f1055322c802d3c895/ObjectList.ini)
and nine are streamed by this repository. Fifteen names were absent from
both sources. These may depend on the deployed build, an external stream
or a legacy spelling. Check them with `IsModelInCdimage(joaat(model))` on
NexGenRP and inspect their preview. Every entry remains available to the
existing catalog.

| Legacy entries | Names to verify |
| --- | --- |
| Storage 38 | `ba_wardrobe` |
| Lighthing 26, 29–33 and 41–43 | `ba_prop_battle_lights_ceiling_l_a`, `ba_prop_battle_lights_ceiling_l_b`, `ba_prop_battle_lights_ceiling_l_c`, `ba_prop_battle_lights_ceiling_l_d`, `ba_prop_battle_lights_ceiling_l_e`, `ba_prop_battle_lights_ceiling_l_f`, `ba_prop_battle_lights_wall_l_a`, `ba_prop_battle_lights_wall_l_b`, `ba_prop_battle_lights_wall_l_c`. The dump contains corresponding `h4_prop_battle_lights_*` names. |
| Wall Decorations 3 and 11 | `apa_mp_stilts_bed_art`, `apa_mp_stilts_a_study_pics` |
| Plants 6 | `v_res_m_palmplant1` |
| Detailing 34 | `v_20_ornaeagle` |
| Misc 80 | `prop_tumbler_01`. The dump includes similarly named tumbler variants. |

## Maintaining the catalog

Load the definitions under `config/furniture/categories/` after the legacy
shared configuration. `catalog.lua` validates registration, and
`publish.lua` reconstructs `Config.Furnitures`. The numeric key in each
category file is the row's position in the named legacy group. Preserve that
position when changing only a future category. Look up a model's proposed
category with `Config.FurnitureCategoryByModel[model:lower()]` and its planned
item with `Config.FurnitureCategories[categoryId].future_item`.

Run `lua5.4 tests/furniture_catalog.lua` from the resource root. The test
covers manifest order, registration independent of glob order, the original
catalog fingerprint and invalid registrations. Phase 1 relies on the
existing Housing resource setup. Existing deployments with custom catalog
rows should carry those rows and their legacy positions into the new files.

Approve the proposed categories and model checks before merging phase 1
or beginning phase 2.

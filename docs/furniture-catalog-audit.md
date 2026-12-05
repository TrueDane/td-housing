# Furniture 2.0 · Phase 1 catalog review

The catalog from `shared/config.lua` at `9f9fa88` had **886 entries** for
**879 unique models**. The reorganized catalog has the same 886 entries and
879 models. The regression test compares all 16 legacy groups and their
rows, including order, labels, model spelling, prices, types and limits.
The catalog has no image fields. Housing still previews the same model
names through the existing modeler, and the resource assets are unchanged.

## Approved catalog rules and item mappings

The category ID is independent of the legacy shop label. Each model
has a single phase 1 category, including when it has multiple legacy
entries. The 18 future item names are catalog metadata.

- Sofa beds use `sofa`. Pouffes, stools and beanbag chairs use `chair`.
- Outdoor chairs and tables use `outdoor`.
- Candles use `decoration`. Static food and drink props use `kitchen`.
- Doors, walls and functional system furniture use their reserved groups.
- Models awaiting visual confirmation use `pending_review` and have no
  future item assigned. Their shop entries remain in place.

| Category ID | Future item | Entries | Unique models |
| --- | --- | ---: | ---: |
| `sofa` | `furniture_sofa` | 50 | 50 |
| `armchair` | `furniture_armchair` | 22 | 22 |
| `chair` | `furniture_chair` | 58 | 58 |
| `table` | `furniture_table` | 50 | 49 |
| `bed` | `furniture_bed` | 18 | 18 |
| `cabinet` | `furniture_cabinet` | 35 | 34 |
| `shelf` | `furniture_shelf` | 8 | 8 |
| `dresser` | `furniture_dresser` | 4 | 4 |
| `lighting` | `furniture_lighting` | 51 | 51 |
| `electronics` | `furniture_electronics` | 52 | 49 |
| `appliance` | `furniture_appliance` | 28 | 28 |
| `kitchen` | `furniture_kitchen` | 95 | 95 |
| `bathroom` | `furniture_bathroom` | 31 | 31 |
| `plant` | `furniture_plant` | 45 | 45 |
| `wall_decor` | `furniture_wall_decor` | 23 | 23 |
| `decoration` | `furniture_decoration` | 97 | 97 |
| `outdoor` | `furniture_outdoor` | 7 | 7 |
| `misc` | `furniture_misc` | 124 | 124 |
| `door` | Reserved | 30 | 30 |
| `wall` | Reserved | 10 | 10 |
| `system` | Reserved | 3 | 2 |
| `pending_review` | Visual review pending | 45 | 44 |
| **Total** | | **886** | **879** |

All 30 typed doors keep `type = "door"`. The nine streamed `ps_wall_*`
pieces and the padded wall are reserved. The functional storage box and
wardrobe retain their `storage` and `clothing` types, zero prices and
limits of two.

### Phase 2 requirement for the wardrobe variants

The two `v_res_tre_wardrobe` entries share a model. Phase 2 must distinguish
them using the model and legacy function type. The ordinary, untyped
Wardrobe Unit at $2,500 must be eligible for `furniture_cabinet`. The
functional `clothing` wardrobe at $0 must stay on the existing system path
with its limit of two. Both rows are reserved in phase 1 to prevent applying
a future item to both variants through a model-only lookup.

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

The seven yacht models in `outdoor` were checked against reference images.
The set contains a deck lounger, three deck seats and three deck tables.
The same image set shows that `prop_ld_farm_chair01` has upholstered arms and
that `prop_devin_box_closed` is a crate despite its legacy “Bean Bag 1”
label. The original storefront labels are retained.
[Model reference images](https://github.com/PN-ProjectNexus/fivem-props-image/tree/b8ef450286720af6c82307b59a0e8de63b59d425/images)

### Visual decisions still open

The following 29 models are held in `pending_review`. Check their appearance
or primary purpose before assigning a future item. The 15 additional model
names listed under Model validity are also held in this group.

| Models | What to verify |
| --- | --- |
| `v_res_mp_stripchair`, `v_res_fh_singleseat`, `apa_mp_h_stn_sofa_daybed_01`, `apa_mp_h_stn_sofa_daybed_02` | Verify whether the models are upright chairs, upholstered armchairs or elongated seating. The two entries explicitly labeled Sofa bed are already in `sofa`. |
| `v_ilev_frnkwarddr1`, `v_ilev_ra_doorsafe` | Verify how the wardrobe and safe panels are attached and whether they should be reserved with doors. Both legacy rows are untyped. |
| `apa_mp_h_str_avunits_04`, `apa_mp_h_str_avunits_01`, `apa_mp_h_str_avunitl_01_b`, `apa_mp_h_str_avunitl_04`, `apa_mp_h_str_avunitm_01`, `apa_mp_h_str_avunitm_03` | Inspect each AV unit for built-in electronics or empty cabinetry. The first model has two legacy catalog entries. |
| `v_res_j_tvstand`, `v_res_tre_tvstand`, `v_res_tre_tvstand_tall` | Check whether the stands are open tables or storage units. |
| `apa_mp_h_str_shelffloorm_02`, `apa_mp_h_str_shelffreel_01`, `v_corp_offshelf` | Check whether open shelves or closed cupboards dominate each model. |
| `v_res_d_dressingtable`, `p_new_j_counter_02`, `gr_prop_gr_bench_04b` | Inspect the vanity, combined counter and workbench to settle the boundary between tables, drawers and cabinets. |
| `v_res_mvasechinese`, `v_res_m_urn`, `ex_office_swag_paintings03` | Check the vase and urn for foliage and the paintings for floor or wall placement. |
| `v_ind_cs_toolboard`, `prop_bar_sink_01` | Decide whether the toolboard is an accessory or utility furniture, and whether the bar sink belongs with kitchen or bathroom fixtures. |
| `V_44_D_emis`, `prop_dummy_light`, `v_res_mplanttongue` | Verify that these render as visible lamps or identify their actual model type. The dummy light reference image shows only a small component. |

## Model validity

All 886 rows pass structural checks. Of the 879 unique names, 855 appear in
the pinned [GTA V object dump](https://github.com/DurtyFree/gta-v-data-dumps/blob/b65684e00f689fdec405c5f1055322c802d3c895/ObjectList.ini)
and nine are streamed by this repository. Fifteen names were absent from
both sources. These may depend on the deployed build, an external stream
or a legacy spelling. Check them with `IsModelInCdimage(joaat(model))` on
NexGenRP and inspect their preview. All 15 names retain their legacy catalog
entries and stay in `pending_review` until the runtime checks are complete.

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

Leave unconfirmed entries in `pending_review` until the visual decisions
are recorded. Report the revised phase 1 catalog and its checks before merge.
Phase 2 requires separate approval.

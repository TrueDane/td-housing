TD.Locale.Register("da", {
	rental_fixture_menu = "Lejemålets møbelfunktioner",
	rental_fixture_storage = "Lager",
	rental_fixture_wardrobe = "Garderobe",
	rental_fixture_remove = "Fjern tilknytning",
	rental_fixture_saved = "Møbelfunktionen er gemt.",
	rental_fixture_denied = "Møbelfunktionen er utilgængelig. Kontrollér lejemålet, og gå hen til møblet.",
	rental_fixture_empty = "Placér et egnet møbel i boligen.",
})

TD.Locale.Register("en", {
	rental_fixture_menu = "Rental furniture functions",
	rental_fixture_storage = "Storage",
	rental_fixture_wardrobe = "Wardrobe",
	rental_fixture_remove = "Remove assignment",
	rental_fixture_saved = "Furniture assignment saved.",
	rental_fixture_denied = "Furniture function unavailable. Check your tenancy and move closer to the furniture.",
	rental_fixture_empty = "Place eligible furniture in the apartment.",
})

TD.Locale.Set(Config.Locale or "da", "en")

# Fun of War

Voxelowa gra 3D w klimacie II wojny światowej (Godot 4.7, GDScript) na PC i Androida. Gracz wciela się
w **jednego żołnierza**: buduje zaplecze i umocnienia, zbiera surowce, produkuje broń, amunicję, działa i pojazdy,
walczy i patrzy, jak inni walczą. Inspiracje: Men of War, Foxhole, Running with Rifles, obrona punktów z Company of Heroes.

**Projekt gry: `docs/GDD.md`. Plan: `docs/ROADMAP.md`** (stan etapów; gra pokazuje go w „Plan prac”).

## Ustalone z autorem

- Jeden żołnierz, a nie czysta strategia. Walka to tylko część gry: równie ważne są logistyka, produkcja i budowanie umocnień.
- **Immersja przede wszystkim:** żołnierze widocznie kopią okopy, noszą skrzynie, ładują działa, a po strzale wylatuje łuska.
- Obrona punktów i mostów: budujesz umocnienia i patrzysz, jak dają radę.
- Gracz dorabia się coraz większej liczby pomocników: do logistyki, produkcji i walki u jego boku.
- Szturm zaczyna się, gdy gracz kliknie, że jest gotowy: czas nie goni (odliczanie najwyżej jako opcja trudności).
- Voxele (budynki 10 cm, teren ok. 20–25 cm), niszczenie budynków, leje po wybuchach. Budynki da się zniszczyć, ale nie za łatwo.
- Ludzie, broń i pojazdy są **low poly**, nie z voxeli.
- Trzy widoki do przełączania: z góry (główny), zza pleców i z oczu.
- Lekki humor, **bez krwi**.
- Wygodna na PC i na telefonie. Gdyby telefon był problemem, wersja na telefon może służyć tylko do testów.
- Od początku: menu główne i aktualizacja gry z menu, jak w Your Kingdom.

## Współpraca

- Rozmawiaj z autorem **po polsku, na luzie, po koleżeńsku i z humorem**. Możesz żartować, byle żart nie zasłaniał treści.
- Autor jest początkujący: pisz prosto, bez żargonu, najpierw o tym, co z tego wynika dla gry.
- **Pytania i wybory zadawaj w ankietach** (opcje do kliknięcia, krótki opis każdej, rekomendacja na pierwszym miejscu).
- Bądź partnerem w tworzeniu gry: proponuj pomysły, ale wyraźnie oddzielaj je od ustaleń i nie dodawaj funkcji bez zgody.
- Bądź szczery: jeśli pomysł (także autora) jest ryzykowny albo zbyt pracochłonny, powiedz to i zaproponuj lepszą opcję.
- **Wydania bez pytania (decyzja autora):** gotowe i przetestowane zmiany widoczne w grze wypychaj sam na `main`
  i napisz autorowi, co się zmieniło.
- Autor chętnie robi referencje w Gemini: przed nowymi modelami daj mu gotowe prompty po angielsku.
- Nową decyzję autora zapisz od razu w dokumentach, w tym samym commicie co zmiana.

## Konwencje

- Kod, nazwy plików i commity po angielsku, dokumenty po polsku.
- Repozytorium jest publiczne: bez danych prywatnych, kluczy i materiałów z cudzych gier.
- Statyczne typowanie wszędzie, wcięcia tabami, pliki `*.uid` i `*.import` commitujemy, `.godot/` i `build/` nie.
- Teksty dla gracza tylko przez klucze w `translations/strings.csv` (kolumny `pl` i `en`).
- Zmiana widoczna dla gracza: wpis w `docs/CHANGELOG.md` (gra pokazuje go w „Co nowego”).

## Polecenia (Godot 4.7.2)

```bash
tests/run_tests.sh                        # testy, przed każdym commitem (Windows: tests/run_tests.ps1)
tools/screenshot.sh [folder] [pl|en]      # zrzuty menu bez monitora -> build/screenshots; obejrzyj je po zmianie wyglądu
tools/build.sh                            # APK, Windows, Linux i paczki aktualizacji -> build/
```

## Interfejs

Styl wybrany przez autora: **malowane blaszki z nitami** (`docs/references/ui_*.jpg`). Ma pomieścić więcej oddziałów niż dwa.
`scripts/ui/ui_kit.gd` (blaszki, ikony, napisy), `plate_style.gd` (blaszki w `ui/theme.tres`), `battle_hud.gd` (oddziały, karta, stosy,
stan bitwy, panel „Buduj”), `scripts/game/battle_controls.gd` (okrągłe przyciski i wszystkie palce).
Obrazki w `assets/ui/` robi `tools/ui/make_ui.py` (wycina ikony z referencji), portrety i budynki `tools/ui/shoot_models.gd`.
Zdjęcia: `tools/ui_shot.gd`.

## Modele

Modele powstają z kodu w Blenderze: `tools/blender/build.sh` zapisuje je w `assets/models/` (nie edytuj ich ręcznie).
Budynki z voxeli: `tools/buildings/*.py` -> `assets/buildings/` (niszczenie: `scripts/world/voxel_building.gd`).
Referencje od autora: `docs/references/`. Ruchy żołnierza liczy `scripts/art/soldier_rig.gd`.
Poligon (`scenes/training_range.tscn`, kod w `scripts/game/`) nie używa silnika fizyki: chodzenie i strzały pytają wprost voxele.
Zaplecze: `yard.gd` (surowce, plany, wszystkie prace), `planner.gd` (rysowanie umocnień palcem), `helper.gd` (głowa pomocnika; brygadzista ma swój oddział), `path_map.gd` (szukanie drogi),
`building_site.gd` (rosnący budynek), `lorry.gd` (ciężarówka z nowymi).
Mapa mostu: `bridge_map.gd` (kształt, drogi, miejsca, budynki; po zmianie uruchom `tools/bake_map.gd`), `bridge_scenery.gd` (co na niej stoi i rośnie),
`scripts/world/`: `woods.gd` (drzewa, płoty i skały jako jedna całość), `meadow.gd` (trawa i zboże), `horizon.gd` (wzgórza w oddali). Niebo: `tools/sky/make_sky.py`.
Obrona plaży: `beach_battle.gd` (odmiana obrony mostu: ciągły szturm, zegar), `beach_map.gd` i `beach_scenery.gd` (klify, morze: `assets/shaders/sea.gdshader`),
`landing_craft.gd` (barki). Bunkry: `Yard.SLITS`, `tools/buildings/beach.py`. Próbne bitwy: `tools/beach_sim.gd`, zdjęcia: `tools/beach_shot.gd`.
Paliwo: `fuel_depot.gd` (skład i pompa), bak i beczki na pace w `machine.gd`, kurs po paliwo w `scrapyard.gd`. Deski w okopach: `scripts/world/trench_lining.gd`. Budynki wioski: `tools/buildings/village.py`.
Maszyny do złomu: `scrapyard.gd` (wielkie złomowisko i praca maszyn), `machine.gd` (jazda), `crane.gd` (szczypce), `scripts/art/machine_rig.gd` (montaż z części).
Mapa i minimapa: `lookout.gd` (znaczki, zauważeni wrogowie, chorągiewka), `scripts/ui/map_view.gd` (rysowanie). Papier w `assets/maps/*_paper.jpg`
robi `tools/maps/make_maps.sh`: uruchom po każdej zmianie okolicy. Zdjęcia: `tools/staff_map_shot.gd`.
Wspólne dla poligonu i bitwy (gracz, kamera, zaplecze, pauza): `play_screen.gd`. Obrona mostu: `bridge_battle.gd` (mapa, fale, sztab, lazaret),
`trooper.gd` (głowa żołnierza obu stron), `field_gun.gd` (działo z obsługą). Po zmianie siły broni lub fal rozegraj bitwy: `tools/bridge_sim.gd`.
Okopy na sprzęt: `scripts/world/dugout.gd` (kształty, kopanie, deski, co do nich pasuje), moździerz: `mortar.gd` (odmiana działa, pociski łukiem: `Battlefield.lob`).
Broń: `armoury.gd` (zamówienia, stojak, skrzynie na linii), `gun_nest.gd` (cekaem, odmiana działa), `PlayerSoldier.GUNS` (siła broni).
Fabryka: `factory.gd` (kolejka, montaż w hali, wyjazd bramą), `armour.gd` (nasze czołgi: kierowcy, miejsca, celowanie), `heavy_gun.gd` (ciężkie działo, odmiana działa),
paliwo i naprawy czołgu w `tank.gd`. Nową rzecz z fabryki dopisz w `Yard.PLANS`, `Factory.MAKES`, `BattleHud.TABS` i `tools/ui/shoot_models.gd`.
Miejsc, w których ludzie się klinują, szuka `tools/stuck_check.gd`; uruchom po zmianie budynków, chodzenia lub szukania drogi.
Dziury w modelach (ściany widoczne od środka) szuka `tools/holes_check.gd`; uruchom po zmianie modeli.
Zdjęcia: `tools/dugouts_shot.gd`, `tools/factory_shot.gd`, `tools/trench_shot.gd`, `tools/fuel_shot.gd`, `tools/armoury_shot.gd`, `tools/range_shot.gd`, `tools/yard_shot.gd`, `tools/bridge_shot.gd`, `tools/base_shot.gd`, `tools/machines_shot.gd`, `tools/map_shot.gd` (cała okolica). Test wielkich bitew: `scripts/game/battle_test.gd`
(raport od autora czytaj według wiersza `columns`), zdjęcia: `tools/battle_shot.gd`. Zdjęcie całego arsenału: `tools/models_shot.gd` (polecenie na początku pliku).

## Aktualizacje gry

`scripts/core/updater.gd` (przeniesiony z `slota145/voxel-rpg`): po wypchnięciu na `main` CI publikuje wydanie `nightly`,
a gra pobiera z niego samą paczkę `.pck`. Przy zmianie `project.godot`, `export_presets.cfg`, samego updatera albo wersji
Godota **podbij `BASE_LEVEL`** w tym pliku (gra poprosi o pełne pobranie; CI pilnuje, żeby o tym nie zapomnieć).
Wersję zmieniaj razem w `project.godot`, w presecie Androida (`version/name`, `version/code`) i w `docs/CHANGELOG.md`.

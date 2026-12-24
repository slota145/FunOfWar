# Fun of War

Voxelowa gra 3D w klimacie II wojny światowej (Godot 4.7, GDScript) na PC i Androida. Gracz wciela się
w **jednego żołnierza**: buduje zaplecze i umocnienia, zbiera surowce, produkuje broń, amunicję, działa i pojazdy,
walczy i patrzy, jak inni walczą. Inspiracje: Men of War, Foxhole, Running with Rifles, obrona punktów z Company of Heroes.

Stan: start projektu, zbieramy decyzje autora. Kodu gry jeszcze nie ma.

## Ustalone z autorem

- Jeden żołnierz, a nie czysta strategia. Walka to tylko część gry: równie ważne są logistyka, produkcja i budowanie umocnień.
- **Immersja przede wszystkim:** żołnierze widocznie kopią okopy, noszą skrzynie, ładują działa, a po strzale wylatuje łuska.
- Obrona punktów i mostów: budujesz umocnienia i patrzysz, jak dają radę.
- Gracz dorabia się coraz większej liczby pomocników: do logistyki, produkcji i walki u jego boku.
- Voxele (wyjściowo 10 cm), niszczenie budynków, leje po wybuchach. Budynki da się zniszczyć, ale nie za łatwo.
- Trzy widoki do przełączania: z oczu, zza pleców i z góry.
- Lekki humor, **bez krwi**.
- Wygodna na PC i na telefonie. Gdyby telefon był problemem, wersja na telefon może służyć tylko do testów.
- Od początku: menu główne i aktualizacja gry z menu, jak w Your Kingdom.

## Współpraca

- Rozmawiaj z autorem **po polsku, na luzie, po koleżeńsku i z humorem**. Możesz żartować, byle żart nie zasłaniał treści.
- Autor jest początkujący: pisz prosto, bez żargonu, najpierw o tym, co z tego wynika dla gry.
- **Pytania i wybory zadawaj w ankietach** (opcje do kliknięcia, krótki opis każdej, rekomendacja na pierwszym miejscu).
- Bądź partnerem w tworzeniu gry: proponuj pomysły, ale wyraźnie oddzielaj je od ustaleń i nie dodawaj funkcji bez zgody.
- Bądź szczery: jeśli pomysł (także autora) jest ryzykowny albo zbyt pracochłonny, powiedz to i zaproponuj lepszą opcję.
- Nową decyzję autora zapisz od razu w dokumentach, w tym samym commicie co zmiana.

## Konwencje

- Kod, nazwy plików i commity po angielsku, dokumenty po polsku.
- Repozytorium jest publiczne: bez danych prywatnych, kluczy i materiałów z cudzych gier.
- Wzór do przeniesienia: `slota145/voxel-rpg` ma działającą aktualizację na PC i Androida (`scripts/core/updater.gd`,
  `.github/workflows/ci.yml`), a `slota145/Your-Kingdom` okno „Co nowego” (`src/ui/panels/changelog_window.gd`).

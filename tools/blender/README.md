# Jak powstają modele (instrukcja dla modelujących)

Każdy skrypt `*.py` w tym folderze buduje kilka modeli i zapisuje je jako `assets/models/<nazwa>.glb`.
Klocki do budowania są w `shapes.py`, wzór stylu to `soldier.py` i `weapons.py`, a wygląd wyznaczają plansze z `docs/references/`.

## Zasady

- Osie gry: x w prawo, y w górę, **przód w stronę -z**, metry. Przedmioty stojące mają środek na ziemi (y = 0).
  Broń ręczna: lufa w stronę -z, początek układu przy chwycie, jak w `weapons.py`.
- Skala: żołnierz ma ok. 1,75 m w hełmie, a proporcje są lekko pękate. Pojazdy są ciut mniejsze niż w rzeczywistości, ale żołnierz
  musi wyglądać przy nich wiarygodnie.
- Low poly: płaskie ścianki, jednolite kolory wierzchołków (`rgb`, `shade`), bez tekstur. Kolory bierz z `soldier.py` i `weapons.py`,
  żeby wszystko pasowało do siebie. Cienie w zakamarkach dopieka `low_poly_faces`.
- Limit trójkątów: żołnierz do 5500, czołg i ciężkie działo do 6000, ciężarówka do 5000, broń ręczna 200–700,
  drobiazgi 50–1200. Detale, których nie widać z góry, upraszczaj; sylwetka jest najważniejsza.
- Ruchome części jako kości: `Model({"hull": (None, (0, 0, 0)), "turret": ("hull", (x, y, z)), ...})` i `write_glb(..., bones)`.
  Osie kości są takie same jak osie modelu, a model to jedno wywołanie rysowania.
- Żadnych znaków, liter, krzyży ani orzełków. Kraje są zmyślone. Sanitariusz ma na opasce serce.
- Plik skryptu kończy się `if __name__ == "__main__": main()`, więc da się z niego importować.

## Sprawdzanie

```bash
tools/blender/build.sh tanks                 # tylko tools/blender/tanks.py; bez nazwy wszystkie
godot --headless --path . --import           # po każdej przebudowie
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 \
    -s res://tools/preview.gd -- <plik.png> views <model>            # przód, bok, tył, góra
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 \
    -s res://tools/preview.gd -- <plik.png> row <model> <model> ...  # obok siebie, z rogu
```

Obejrzyj każdy render obok referencji i poprawiaj, aż będzie podobny. Na koniec `tests/run_tests.sh`.

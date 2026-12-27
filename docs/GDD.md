# Fun of War – projekt gry

Ustalenia z ankiet z autorem (2026-12-24). Punkty oznaczone [PROPOZYCJA] czekają na decyzję.

## W jednym zdaniu

Jesteś jednym żołnierzem w wielkim zamieszaniu: budujesz zaplecze i umocnienia, dbasz o wyposażenie, a potem walczysz
i patrzysz, jak Twoja obrona daje radę.

## Przebieg bitwy

1. **Cisza.** Surowce, produkcja, okopy, umocnienia, rozstawianie dział i ludzi.
2. **Meldunek zwiadu.** Wiadomo, skąd i czym jedzie wróg.
3. **„Jesteśmy gotowi”.** Szturm zaczyna się dopiero wtedy, gdy gracz to kliknie. **Czas nie goni.**
   W ustawieniach trudności można włączyć odliczanie.
4. **Szturm.** Strzelasz, donosisz amunicję, naprawiasz albo tylko patrzysz.
5. **Po bitwie.** Naprawy, złom z wraków, awanse, nowi pomocnicy.

Najpierw robimy obronę punktu lub mostu, potem kontrataki i ruchomy front.

## Świat i strony

Zmyślone nazwy i flagi, ale z mrugnięciem okiem: po hełmach i czołgach wiadomo, kto jest kim. Bez krwi i bez symboli
prawdziwych reżimów. Humor lekki, sytuacyjny.

Autor przewiduje **wybór strony** przez gracza: każda ma własny sprzęt tej samej klasy (ciężarówka, czołg średni i ciężki,
ciężkie działo stacjonarne). Nasi: oliwkowi, obłe kształty w stylu alianckim. Druga strona: szaroniebiescy,
kanciaste kształty w stylu niemieckim.
Ciężkie działa wyglądają jak przeciwlotnicze, ale strzelają do celów naziemnych. Strzelanie do samolotów dostaną
dopiero wtedy, gdy autor zdecyduje się na lotnictwo.
Każda strona ma też żołnierzy w tych samych rolach (na froncie cekaemista, saper, sanitariusz, oficer; na zapleczu mechanik,
kucharz, czołgista, magazynier) i własną broń. Odznaki z referencji pomijamy, bo kraje są zmyślone.

## Gracz

- Jeden żołnierz. Trafiony na dobre robi „puf”, zostaje hełm, a on budzi się w **lazarecie** na zapleczu z plastrem
  na nosie. Traci czas i to, co niósł.
- Kamera główna: **z góry**. Do tego zza pleców i z oczu.
- **Celowanie z góry (pomysł autora):** prawy palec tylko celuje, a strzelają dwa przyciski, po prawej i po lewej. Prosta
  linia pokazuje, gdzie trafi kula, a kamera trochę wychyla się w stronę celu. Na próbę: celownik zostaje jeszcze
  2 sekundy po zdjęciu palca, żeby ten sam kciuk zdążył strzelić.
- **Rysowanie umocnień (pomysł autora):** gracz przeciąga palcem od początku do końca odcinka. Zostaje „duch”, którego można
  przesunąć, odwrócić albo cofnąć, a w życie wchodzi dopiero po zatwierdzeniu. Okop pokazuje przód i tył. Nowe odcinki
  doklejają się do istniejących i zaplanowanych.
- Budowanie: gracz zatwierdza plan w terenie, pomocnicy przynoszą materiały i budują, a gracz może im pomóc.

## Interfejs

Wybór autora: **malowane blaszki z nitami** (referencje `ui_*.jpg` w `docs/references/`), ikony zamiast słów, każda grupa
przycisków ma swój kolor. Środek ekranu zostaje pusty.

- **Po lewej oddziały** (życzenie autora: miejsce na więcej niż dwa): portret brygadzisty, kolor, liczba ludzi, rozkaz.
  Mieści się sześć, przy większej liczbie pasek ma strony. Dotknięcie otwiera kartę: rozkazy, ludzie i to, co robią,
  przenoszenie wybranego do innego oddziału. „Wszyscy” to jeden rozkaz dla całej ekipy.
- **U góry stan bitwy:** numer fali, sztab, zdrowie, liczba wrogów i komunikaty. Ma być mały, żeby nie zasłaniał pola (uwaga autora).
- **Gwizdek „Gotowi!”** (start fali): w prawym górnym rogu pod kamerą, z dala od środka i kciuków, żeby nie kliknąć go przypadkiem (uwaga autora).
- **Po prawej stosy:** złom i paliwo. Pełny stos świeci na złoto.
- **„Buduj”:** panel z zakładkami (umocnienia, budynki, pojazdy) i kartami z obrazkiem oraz kosztem. Czerwony koszt nie
  blokuje planowania, bo materiał można donieść. Szara karta mówi, czego brakuje.
- Portrety i obrazki budynków powstają z modeli z gry, ikony pochodzą z arkusza autora.
- **Przełącznik deweloperski w pauzie** (życzenie autora, na razie jeden): „Budowanie od ręki”, za darmo. Bitwa z nim nie liczy się do rekordu.
- Kolejni brygadziści przychodzą z kanciap (wybór autora): każda daje jednego, razem najwyżej sześć oddziałów.

## Pomocnicy

Coraz więcej ludzi do logistyki, produkcji i walki u boku gracza. Mają imiona, ksywki, cechy i awanse
(„Zenek: silny, boi się gęsi”). Kuchnia polowa podnosi morale.

## Skala i wygląd

- **Bitwy na razie do 100 żołnierzy** (decyzja autora po teście). Mocny telefon autora: 100 żołnierzy to 80 klatek
  na sekundę, 200 to 90, 300 to 47. Rysowanie nie jest problemem, najwięcej kosztuje ruszanie wojskiem i strzały.
- Budynki z voxeli 10 cm, teren z voxeli ok. 20–25 cm.
- Ludzie, broń, działa i pojazdy: **low poly** (decyzja autora po porównaniu z voxelami). Referencje: `docs/references/`.
  Gotowe modele: żołnierz, karabin, pistolet maszynowy, karabin maszynowy, łopata, działo, pocisk, łuska, skrzynia.

## Poligon

Miejsce do sprawdzania gry bez wroga i bez przegranej (przycisk „Poligon” w menu).

**Ustalone z autorem:** gracz może **wsiąść do czołgu i sam nim jeździć**. Menu z dokładnymi modelami i sypiącym się
domem działa na telefonie autora płynnie, więc dalsze budynki mogą mieć tę samą dokładność.

**Przyjęte na próbę, do oceny przez autora:**

- jeden gracz sam prowadzi czołg, celuje i strzela, a żołnierz stoi w tym czasie we włazie;
- czołg powoli przebija się przez ściany, przewraca drzewa i wgniata drut kolczasty;
  zatrzymują go worki z piaskiem, jeże przeciwczołgowe i inne pojazdy;
- tarcze same wstają po chwili;
- karabin przeładowuje się po każdym strzale, amunicja na poligonie się nie kończy.

## Zaplecze

**Ustalone z autorem:** po poligonie przyszło zaplecze i pierwszy pomocnik. Wszystko widać: materiał nosi się w rękach,
a umocnienia rosną kawałek po kawałku. **Złom zastąpił drewno** i pochodzi z nieskończonego złomowiska;
drzewa zostają jako osłona. Zenek ma kolegę do pomocy, żeby robota szła szybciej.

**Przyjęte na próbę, do oceny przez autora:**

- dwa surowce: złom (5 szarpnięć za kawałek, złomowisko się nie kończy) i paliwo (opis niżej);
- każde ok. 2 m muru z worków to 2 kawałki złomu, każde ok. 2 m zasieków to 2 kawałki złomu, okop to sama praca;
- **okopy są szerokie i mają podest strzelecki** (pomysł autora) od strony wroga, tak żeby strzelec wystawał ponad nasyp. Na próbę: rów
  szeroki na ok. 1,7 m, dno 1 m pod ziemią, podest 0,5 m, nasyp 0,25 m z przodu i z tyłu; oparci o nasyp strzelają o 30% celniej;
- **okopy mają deski** (ustalone z autorem): na próbę bez kosztu, trzy uderzenia młotka na odcinek po wykopaniu. Deski są ozdobą
  i niczego nie zasłaniają. Wybuch je wyrywa, a naprawia je kanciapa po fali;
- kolega ma na imię Mietek, robotą dzielą się sami, a rozkazy każdy dostaje osobno (wygląd Mietka zostaje, decyzja autora);
- pomocnicy dostają rozkazy „buduj”, „zbieraj” i „za mną”; gdy brakuje materiału, sami po niego idą;
- jedna osoba niesie jedną rzecz i idzie wtedy wolniej, a strzelać nie może.

### Paliwo

**Ustalone z autorem:** paliwo zastąpiło worki z piaskiem jako surowiec, a umocnienia z worków kosztują złom.

- Gdy paliwa brakuje, **maszyny zwalniają**: ledwo się toczą, ale baza nigdy nie staje.
- Paliwo pochodzi ze **składu paliw na mapie**, stałego miejsca jak złomowisko. Pomocnicy pompują je do beczek i toczą do bazy,
  później ma je wozić ciężarówka.

**Na próbę (do oceny w grze):**

- 5 ruchów dźwigni to jedna beczka, a beczka to 75% baku. Pełny bak wystarcza na niecałe 5 minut pracy.
- Poniżej 30% ktoś z oddziału „buduj” albo „zbieraj” sam toczy beczkę do maszyny. Gracz też może zatankować.
- Bez paliwa maszyna jedzie i pracuje mniej więcej trzy razy wolniej. Zbieracze trzymają zapas zależny od liczby maszyn, resztę czasu zbierają złom.
- **Ciężarówka wozi też paliwo** (ustalone z autorem). Szczegóły na próbę: gdy w stosie brakuje więcej niż trzech beczek do zapasu,
  kierowca zawraca przy złomowisku, staje przy składzie, pompuje do sześciu beczek i zawozi je do bazy. Złom i beczki nigdy
  nie jadą razem. Dopóki kierowca pracuje, inni toczą beczki tylko wtedy, gdy w stosie są mniej niż dwie.

## Obrona mostu

Ustalone z autorem:

- Przegrywamy, gdy wróg zniszczy **sztab za mostem**. Most to tylko droga, więc linii obrony może być kilka.
- Broni **mała drużyna**: gracz, Zenek, Mietek i sześciu strzelców, którzy sami zajmują okopy i miejsca za workami,
  oraz działo z obsługą.
- **Mapa około 4 razy większa** (160 × 160 m, wybór autora), ładna i zbliżona do referencji `map_*.jpg`: kręta rzeka, wioska
  z kościołem, strumień, pola, sady, lasy, gospodarstwo i wzgórza w oddali. Wróg nadciąga przez wioskę.
- „Graj” to **nieskończona obrona**: fale bez końca z przerwami na budowanie (trzy pierwsze to dawna krótka bitwa).
- Osobna mapa pod „Graj”; poligon zostaje i ma własny przycisk.
- **Mapa sztabowa i minimapa** (wybory autora): mała minimapa w prawym górnym rogu pod stosami, a po dotknięciu duża papierowa mapa.
  Wrogów widać tylko wtedy, gdy ktoś z naszych ich widzi. Dotknięcie dużej mapy wbija chorągiewkę, do której prowadzi strzałka.
  Na próbę: nasi widzą na 45 m, a kropka gaśnie po 4 s; gra się nie zatrzymuje, gdy mapa jest otwarta. Rozkazy z mapy: ewentualnie
  razem z kontratakiem.

- Gracz może **sam stanąć przy dziale** i **przestawić je**: ustawia ducha, a obsługa pcha działo na miejsce.
- Worki nie mogą zasłaniać działu lufy.
- **Celowanie ruchem telefonu** działa wszędzie poza widokiem z góry i da się je wyłączyć.

Na próbę (do oceny w grze):

- Przy dziale gracz obraca lufę szybciej i strzela częściej niż obsługa; sam, bez ładowniczego, ładuje dwa razy wolniej.
- Fale: 8, 13 i 18 piechurów, potem po 4 więcej; od trzeciej jeden czołg, co dwie fale kolejny. Naraz na polu jest
  najwyżej 50 wrogów, reszta czeka za wzgórzem. Po fali sztab odzyskuje 25%, a z wraku zostaje 5 złomu. Kolejna fala też czeka na „Jesteśmy gotowi”.
- Gracz trafia mocniej i leczy się sam po 5 sekundach spokoju. Po trafieniu budzi się w lazarecie po 6 sekundach.
- Strzelcy wracają do zdrowia między falami, Zenek i Mietek po kilkunastu sekundach.
- Mostu nie da się zburzyć, a drut i worki wróg rozbiera, gdy nie ma innej drogi.
- Trudność: gdy gracz stoi bezczynnie, rozsądne umocnienia powinny zwykle wystarczyć na trzy fale,
  a z dwoma barakami i naprawami na mniej więcej pięć. Bez umocnień bywa różnie.
  Sprawdza to `tools/bridge_sim.gd`, które rozgrywa całe bitwy bez obrazu.

## Obrona plaży

**Życzenie autora:** dodatkowy tryb obok obrony mostu. Szykujemy obronę plaży przed gigantyczną inwazją, a gra liczy,
jak długo wytrzymamy.

**Ustalone z autorem:**

- Po kliknięciu „gotowi” trwa **jeden ciągły szturm**: barki płyną bez przerwy i coraz gęściej. Przygotowania są bez limitu czasu.
- Przegrywamy, gdy padnie **sztab** za wydmami, i wtedy zatrzymuje się zegar.
- Zaczynamy **od zera**, jak przy moście.
- **Barki z piechotą i z czołgami.** Działa i czołgi mogą zatopić barkę, zanim dopłynie.
- **Betonowe bunkry**, które można stawiać i na klifach, i na płaskim terenie.
- Ostrzału z okrętów w pierwszej wersji nie ma (autor go nie wybrał).

Wygląd według referencji autora: `beach_overview.jpg`, `beach_view.jpg`, `landing_craft.jpg`, `bunkers.jpg`.

**Rozwiązania na próbę (do zmiany po testach):**

- Mapa: dwa klify z przesmykiem pośrodku, za nimi baza. Na klify prowadzą drogi i schody, a z plaży dwa piaszczyste zbocza.
  Większość wrogów idzie przesmykiem, część obchodzi klify bokiem.
- Barka co 21 s na początku, co 4,5 s na końcu; przerwa skraca się o połowę co 3,5 minuty. W barce jest 6 do 8 ludzi.
  Naraz walczy najwyżej 60 wrogów. Pierwszy czołg płynie po 3 minutach i 20 sekundach.
- Barkę zatapiają dwa trafienia z działa, barkę z czołgiem trzy. Załoga odpływa cała i obrażona, a morze wyrzuca na brzeg trochę złomu.
- Bunkier (12 złomu, najwyżej 6): trzech strzelców za szczeliną. Bunkier na działo (20 złomu, najwyżej 4): działo wskakuje
  do środka jak do okopu, obok dwóch strzelców. Wybuchy na zewnątrz prawie nie szkodzą ludziom w środku. Działają też przy moście.
- **Cekaem w bunkrze** (życzenie autora): stanowisko cekaemu postawione na małym bunkrze wskakuje do szczeliny. Dwie osoby
  obsługi i dwóch strzelców. Ginie dopiero razem z bunkrem. Cekaemów najwyżej 6 (tyle co małych bunkrów). Działa też przy moście.
- **Ciężkie czołgi wroga** (życzenie autora): pierwszy po 7 minutach, potem co trzecia barka z czołgiem, z czasem ponad połowa,
  naraz najwyżej 3. Wytrzymują 8 pocisków z działa polowego (średni 3). Na razie tylko na plaży.
- Bunkier rysuje się w stronę ostrzału (czerwone pole), wejście ma z tyłu (zielona strzałka). Rozbiórka zwraca złom za to,
  co jeszcze stoi. Odblokowanie ludzi: samo po kilku nieudanych próbach dojścia, ręcznie z menu pauzy (życzenie autora).
- Czołg zaklinowany na zaporach miażdży je po dwóch sekundach i jedzie dalej.
- Szturm się nie kończy, więc wszystko dzieje się w jego trakcie: zbieracze dalej zbierają (chyba że wróg jest o krok),
  strzelcy wracają z lazaretu, a gdy stoi kanciapa, brygadziści co 40 sekund łatają umocnienia.
- Trudność, gdy gracz stoi bezczynnie (`tools/beach_sim.gd`): goła plaża wytrzymuje około 3 minut, okopy i dwa baraki około 5,
  a pełna baza z bunkrami, bronią i czołgiem 8 do 10.

## Rozbudowa zaplecza

**Ustalone z autorem:** na początku skupiamy się na **nieskończonej obronie i budowaniu bazy**, a kontratak przyjdzie później.
Referencje: `base_buildings.jpg`, `scrapyard.jpg` i `work_vehicles.jpg` w `docs/references/`.

Pomysły autora, ustalona kolejność:

1. **Oddziały i budynki** (zrobione): Zenek i Mietek są brygadzistami, a budynki za złom dają im kolejnych ludzi.
2. **Maszyny** (zrobione): pojazdy do wydobycia i do przewozu złomu, dźwig ze szczypcami na złomowisku do ładowania ciężarówek
   i kontenerów.

**Ustalone z autorem o oddziałach:**

- Barak daje czterech ludzi, którzy **przyjeżdżają ciężarówką**.
- Nowi dzielą się **po równo** między oddziały, a gracz może ich przenosić.
- Od razu wszystkie cztery budynki: barak, magazyn, warsztat i kanciapa brygadzisty.

**Na próbę (do oceny w grze):**

- Koszt w złomie: barak 12, magazyn 8, warsztat 14, kanciapa 10. Najwyżej 6 baraków (24 pomocników, życzenie autora), 3 magazyny, 4 kanciapy i 1 warsztat.
- Stos mieści 20 sztuk, każdy magazyn dodaje 20. Warsztat przyspiesza pracę o 35%.
- Kanciapa: przyjeżdża nowy brygadzista z własnym oddziałem (na początku pustym), a po odpartej fali brygadziści sami planują odbudowę zniszczonych worków i zasieków.
- Budynku nie wolno postawić na drodze, tuż przed sztabem ani przy lazarecie. Ziemia pod nim się wyrównuje.

### Maszyny

**Ustalone z autorem:**

- Maszyny **składa się w warsztacie**: najpierw warsztat, potem zamówienie za złom, a pomocnicy skręcają je przy nim.
- Prowadzi **pomocnik, ale gracz może go wygonić** i pojechać sam.
- **Wszystko naraz:** ciężarówka, spychacz, dźwig ze szczypcami i kontener.
- Spychacz zgarnia złom na kupkę, dźwig chwyta go szczypcami i ładuje, a ciężarówka wozi do bazy cały stos naraz.

**Na próbę (do oceny w grze):**

- Wielkie złomowisko na wschodzie mapy mostu i droga dla ciężarówki na południu; tam nie wolno nic budować. Na poligonie maszyn nie ma.
- Koszt w złomie: ciężarówka 12, spychacz 16, dźwig 20 (dopiero gdy jest ciężarówka). Po jednej sztuce.
- Ciężarówka mieści 16, spychacz 8, kupka i kontener po 24. Szczypce biorą 4 ze złomowiska, 5 z kupki, 8 z kontenera.
- Kierowcami są tylko nowi z baraków, nie brygadziści. Rozkaz „chodź za mną” ściąga ich z maszyn. W czasie fali jeżdżą dalej.
- Za kierownicą nikt nie obrywa, a maszyn nie da się na razie zniszczyć.
- Bez dźwigu kierowca ładuje ręcznie, a bez kupki dłużej grzebie w złomie. Każda maszyna przydaje się więc też osobno.
- Rekord fal zapisuje się po każdej odpartej fali i widać go w menu.

## Zbrojownia

Decyzje autora: osobny budynek, broń wybierana na karcie oddziału, bez amunicji jest słabiej, ale nikt nie przestaje strzelać.

- **Budynek** (16 sztuk złomu, jeden na bazę): dwa stoły przed wejściem, stojak na broń i stos skrzyń po bokach. Wygląd według referencji autora (`armoury.jpg`).
- **Zamówienia** z panelu „Buduj”, najwyżej osiem naraz, na każdym stole jedno. Złom noszą i składają pomocnicy z rozkazem „buduj” albo gracz.

| Co | Złom | Do czego |
|---|---|---|
| Amunicja (2 skrzynie) | 2 | ładownice ludzi, działo i cekaemy |
| Pistolet maszynowy | 4 | szybki ogień z bliska |
| Granaty (3 sztuki) | 2 | grupki wrogów, zostają leje |
| Rakietnica | 6 | czołgi: trzy celne rakiety |
| Cekaem | 8 | stanowisko z worków, zatrzymuje piechotę |

- **Rozdawanie:** na karcie oddziału gracz wybiera człowieka i broń. Człowiek idzie po nią do stojaka, a po ponownym kliknięciu ją odnosi.
  Gracz bierze swoją sam. Rakietnicę pomocnik wyciąga tylko na czołg.
- **Stanowisko cekaemu** (najwyżej trzy): gracz planuje je jak worki, cekaem zamawia się sam. W czasie szturmu obsadza je dwóch ludzi,
  może też stanąć gracz. Gdy worki się rozlecą, przepada.
- **Amunicja:** wszyscy zaczynają z pełnymi ładownicami. Pomocnicy z rozkazem „buduj” albo „zbieraj” zanoszą skrzynie tam, gdzie ich brakuje,
  a kto stoi blisko, uzupełnia zapas. Kto ma pusto, strzela ok. 2,6 raza wolniej. Wróg amunicji nie liczy.
- **Siła** (rozegrane bitwy bez gracza, dwa baraki i umocnienia): bez zbrojowni sztab pada około 6. fali, z pełnym stojakiem co najmniej 12 fal odpartych.

## Okopy na sprzęt i moździerz

**Ustalone z autorem:** oprócz okopów dla piechoty można kopać okopy innych kształtów: na działa, moździerze, cekaemy i czołgi.

**Przyjęte na próbę, do oceny przez autora:**

- Okop nic nie kosztuje, tylko pracę: na cekaem około pół minuty dla dwóch ludzi, na czołg niecałe dwie.
- Na cekaem i działo ma pół metra głębokości, na moździerz i czołg metr. Z tyłu jest podjazd, ściany mają deski.
- Okop na działo mieści też ciężkie działo. Sprzęt ustawiany bliżej niż 2,4 m wskakuje do okopu.
- Czołg z kierowcą sam zajmuje wolny okop w promieniu 45 m od mostu, chyba że gracz zaparkował go gdzie indziej.
- **Moździerz:** 8 złomu w zbrojowni, najwyżej trzy. Rzuca na 12–60 m, nie musi widzieć celu i nie strzela, gdy nasi stoją
  bliżej niż 5 m od niego.

## Fabryka

**Ustalone z autorem:**

- Działa i czołgi powstają w **osobnym, dużym budynku z bramą**, z której wyjeżdża gotowy sprzęt. Fabryka kosztuje dużo złomu.
- Cztery rzeczy: działo polowe, ciężkie działo (potężny strzał na dużą odległość, wolne ładowanie, raz postawione zostaje),
  czołg średni i czołg ciężki.
- Obecny wygląd hali na razie zostaje.
- Czołg prowadzi **pomocnik**, sam wsiada i broni mostu, ale gracz może przejąć go w każdej chwili.
- **Paliwo i naprawy:** bez paliwa czołg ledwo pełznie, po fali ludzie naprawiają go za złom, a wrak to już tylko złom.

**Przyjęte na próbę, do oceny przez autora:**

- Fabryka: 24 sztuki złomu, najwyżej jedna. Przed bramą musi być wolna droga; drzewa stamtąd znikają same.
- Na podłodze powstaje jedna rzecz naraz, do czterech zamówień w kolejce.

| Rzecz | Złom | Najwyżej | Siła |
| --- | --- | --- | --- |
| Działo polowe | 12 | 3 (i to przy moście) | jak pierwsze działo |
| Ciężkie działo | 20 | 2 | sięga 78 m zamiast 46, większy wybuch, ładowanie dwa razy dłuższe |
| Czołg średni | 20 | 3 | wytrzymuje 5 pocisków czołgu |
| Czołg ciężki | 36 | 2 | wytrzymuje 11 pocisków, mocniejsza lufa, wolniejszy |

- Obsługa dział: najpierw strzelcy z drużyny, ale czterech zawsze zostaje z karabinami; potem w bitwie pomocnicy.
- Kierowcą jest pomocnik z baraku (nie brygadzista). Siada na gwizdek, a między falami pracuje jak inni.
- Bak starcza na niecałe 4 minuty jazdy, beczka daje połowę. Jedna sztuka złomu naprawia ćwierć czołgu, tylko między falami.
- Z rozbitego czołgu załoga zawsze wyskakuje cała. Wrogie czołgi celują najpierw w nasze.
- Z tym sprzętem obrona w pojedynczych próbach komputerowych trzyma się o wiele dłużej (fala 21 bez strat w sztabie, a bez niego przegrana
  w osiemnastej), więc późne fale trzeba będzie wzmocnić.

## Test wielkich bitew

**Pomysł autora:** test w menu pokazuje coraz większe bitwy, wszystko mierzy i daje wyniki do skopiowania.

- Bitwy od 10 do 300 żołnierzy, do 8 czołgów, z wybuchami; kończą się wcześniej, gdy sprzęt spada poniżej 15 klatek.
- Potem największa bitwa jeszcze raz, za każdym razem z jedną zmianą (cienie, mniej pikseli, żołnierze jak posągi,
  żołnierze ukryci, bez strzałów, kamera z gry), żeby było wiadomo, co najwięcej kosztuje. Na koniec sypie się dom.
- Raport nie zawiera danych gracza, tylko opis sprzętu i liczby. Nic nie wysyła się samo.
- Żołnierze w teście nie myślą jeszcze jak prawdziwe wojsko, więc prawdziwa bitwa będzie trochę cięższa.

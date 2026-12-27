# Samouczek: stwórz czarno-białego policyjnego Cybertrucka

[English](TUTORIAL.md)

Ten poradnik prowadzi od pustego szablonu do auta w grze. Pełne zasady dla każdego pola znajdziesz w [przewodniku autora](README.md); tutaj tylko raz przejdziemy całą ścieżkę.

![Efekt: czarno-biały policyjny Cybertruck w grze obok fabrycznego Cybertrucka](tutorial/result.jpg)

Malowanie można zrobić na dwa sposoby:

- **Tylko nowy kolor**: wybierz kolor, nazwij malowanie i pobierz. Bez edytora grafiki i bez szablonów. Różowy Cybertruck tuż poniżej zajmie minutę.
- **Z grafiką**: maluj na szablonach auta w edytorze grafiki i wrzuć obrazy do narzędzia. Tak powstaje radiowóz w krokach 1–6.

Akcesoria (belka sygnalizacyjna, zderzak taranowy, kogut taxi) też nie wymagają edytora grafiki: możesz je dodać do jednolitego koloru.

## Czego potrzebujesz

- Project Zomboid Build 42 z zasubskrybowanym [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) (`42.22.2-0.16.0` lub nowszym).
- Tylko do grafiki: edytora grafiki obsługującego warstwy i zapis do przezroczystego PNG (Krita, GIMP, Photopea, Photoshop sprawdzą się równie dobrze).
- Aby przetestować grafikę bez rysowania, pobierz pięć przykładowych rzutów
  ([lewy bok](tutorial/sample/left.png), [prawy bok](tutorial/sample/right.png), [góra](tutorial/sample/top.png), [przód](tutorial/sample/front.png), [tył](tutorial/sample/rear.png)) i przejdź od razu do kroku 3.

## Szybki start: różowy Cybertruck bez rysowania

Otwórz narzędzie: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Działa lokalnie w przeglądarce i niczego nie wysyła. Język, jasny / ciemny motyw i ten samouczek znajdziesz w prawym górnym rogu (na wąskim ekranie w menu).

![Różowy Cybertruck o nazwie Pink, gotowy do pobrania](tutorial/pl/solid.png)

1. W sekcji **Pojazd i lakier**, **Model**: wybierz `Tesla Cybertruck (Cyberbeast)`.
2. Kliknij kolor **Własny** i wpisz `#EE91AF`. Podgląd zmieni się na różowy. Zostaw **Wykończenie lakieru**, z którym startuje auto.
3. **Grafiki i akcesoria (opcjonalnie)** pokazuje „Jednolity lakier · bez obrazów”: zostaw tę sekcję zamkniętą.
4. W sekcji **Nazwa i pobieranie**, **Nazwa w grze**: wpisz `Pink`.
5. Narzędzie samo wypełni ID: Mod ID w rodzaju `Paint_7K3M9Q` (`Paint_` i sześć losowych liter lub cyfr) oraz sufiks ID malowania `L01`. ID pojazdu pod podglądem wygląda np. tak: `Base.Paint_7K3M9Q_Cybertruck_L01`. Możesz je zmienić w **Dostosuj ID i nazwę moda**, zanim dodasz malowanie do listy lub je pobierzesz (jak, pokazuje krok 4).
6. Kliknij **Pobierz pakiet moda (.zip)**, potem zainstaluj i przywołaj auto jak w krokach 5 i 6.

## Krok 1: wybierz auto i lakier, potem pobierz szablony

![Krok 1 na ekranie](tutorial/pl/step1.png)

1. **Model**: wybierz `Tesla Cybertruck (Cyberbeast)`.
2. **Kolor bazowy (niepomalowane obszary)**: kliknij `Czerń Stealth`. Wszystko, czego nie zamalujesz, przyjmie ten kolor, więc przy czarno-białym radiowozie wystarczy namalować same białe elementy. Każdy kolor pokazuje nazwę i kod szesnastkowy; możesz je też wybierać klawiaturą.
3. **Wykończenie lakieru**: wybierz `Połysk` (Cybertruck domyślnie ma `Stal nierdzewna`).
4. W sekcji **Grafiki i akcesoria (opcjonalnie)** otwórz **Dodaj grafiki · szablony i PNG**.
5. Kliknij **Pobierz 5 szablonów siatki (.zip)** i rozpakuj archiwum. Otrzymasz `cybertruck_template_left.png` oraz szablony dla prawego boku, góry, przodu i tyłu. Ten zip służy tylko do rysowania: to nie jest mod i nie da się go zainstalować.

## Krok 2: maluj na szablonach

Szablon wygląda tak. Karoseria (jasna część) przyjmuje lakier; szyby, światła, koła i ciemnoszare wykończenia pozostają fabryczne bez względu na to, co na nich namalujesz.

![Szablon lewego rzutu](tutorial/template-left.png)

Otwórz szablon w edytorze, **dodaj nową warstwę** i maluj na niej:

![Warstwa nad szablonem: biały panel drzwi, POLICE, odznaka, LOUISVILLE](tutorial/paint-layers.png)

Gdy skończysz, **ukryj warstwę szablonu** i zapisz jako PNG. Zapisany plik zawiera tylko to, co namalowałeś; reszta jest przezroczysta (szara szachownica poniżej oznacza przezroczystość):

![Wyeksportowany obraz: tylko pomalowane elementy, reszta przezroczysta](tutorial/paint-export.png)

Zrób to samo dla wszystkich pięciu rzutów. Pamiętaj:

- Zachowaj dokładny rozmiar szablonu dla każdego obrazu. Nie przycinaj ani nie skaluj.
- Prawy rzut to auto widziane z prawej strony: pisz tekst normalnie, bez lustrzanego odbicia.
- Możesz pominąć wybrany rzut; ta strona zachowa kolor bazowy.
- Tekst powinien być duży: co najmniej 64 px wysokości na szablonie, inaczej rozmyje się w grze.
- Zostaw `left`, `right`, `top`, `front` lub `rear` w nazwie każdego pliku: narzędzie rozpoznaje po nich właściwe pole.
- Więcej wskazówek w przewodniku autora, „[Drawing tips](README.md#drawing-tips)”.

## Krok 3: wrzuć obrazy, dodaj akcesoria i sprawdź podgląd

![Krok 3 na ekranie](tutorial/pl/step3.png)

1. W **Dodaj grafiki · szablony i PNG** przeciągnij wszystkie pięć plików PNG naraz na pole **Upuść tutaj do 5 plików PNG naraz** (lub kliknij **Wybierz pliki** i je wskaż).
2. Każdy obraz trafi na swoje miejsce po nazwie pliku. Pojedyncze pole przyjmuje też jeden plik: przeciągnij go tam lub kliknij **Przeglądaj**. Jeśli obraz ma inny rozmiar niż szablon, jego pole to zgłosi, a ta strona zachowa kolor bazowy, dopóki go nie podmienisz.
3. Otwórz **Dodaj akcesoria** i wybierz **Dodaj belkę sygnalizacyjną**, aby dodać belkę z syreną na dach; menu **Kolor kloszy** zostawia **Czerwony / niebieski (policja)** albo zmienia na **Czerwony / czerwony (straż pożarna)** lub **Niebieski / niebieski (karetka)**. Belka i kogut taxi dzielą dach, więc wybierasz jedno z nich albo **Bez akcesorium na dachu** (Model 3 ma dodatkowo opcję **Dodaj koguta taxi na dach**). **Dodaj policyjny zderzak taranowy** dodaje zderzak z przodu (Cybertruck, Model 3, Model Y, Model X); w tym przykładzie zostawiamy go odznaczonego.
4. Podgląd po prawej odświeża się automatycznie. **Podgląd 3D** pokazuje auto: przeciągnij, aby obrócić, użyj kółka myszy do przybliżenia albo przycisków w **Obrót i powiększenie**. Połysk i mat są jedynie przybliżeniem wyglądu w grze.
5. **Płaska tekstura** pokazuje całą skórkę rozłożoną na płasko, tak jak używa jej gra. Jeśli coś siedzi w złym miejscu, popraw to w edytorze i upuść plik ponownie.

Zmiana auta czyści obrazy (każde auto ma własne szablony); narzędzie najpierw pyta.

## Krok 4: nazwij i pobierz

![Krok 4 na ekranie](tutorial/pl/step4.png)

1. **Nazwa w grze**: `Louisville Police` (widoczna w aplikacji w telefonie i na zegarach).
2. Otwórz **Dostosuj ID i nazwę moda**. Narzędzie wpisało już Mod ID i sufiks; ten przykład je zastępuje:
   - **Sufiks ID malowania**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Tylko litery ASCII, cyfry i podkreślenia.
   - **Nazwa moda (opcjonalna)**: `My Police Tesla`. Gracze widzą ją na liście modów w grze; puste pole użyje Mod ID.
3. ID pojazdu pod podglądem to ID tego auta w grze: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Kliknij **Pobierz pakiet moda (.zip)**. Wiersz pod przyciskiem przypomina, że auto nie pojawi się w świecie samo: przywołujesz je po instalacji.

Mod ID i ID pojazdów nie mogą się zmienić po publikacji: ich zmiana zamieni auta w zapisach graczy w inne losowe pojazdy. Zmień je, zanim po raz pierwszy dodasz malowanie do listy lub je pobierzesz; potem pakiet je zachowuje.

Po pobraniu okno podpowie, co dalej:

![Okno po pobraniu: rozpakuj, włącz oba mody, przywołaj auto](tutorial/pl/done.png)

- Gdzie rozpakować i który plik sprawdzić (krok 5) oraz które dwa mody włączyć.
- **Przywołaj pojazd**: jak go przywołać (krok 6), z ID pojazdu i przyciskiem **Kopiuj**.
- Zachowaj zip: będzie potrzebny, by później dodać do tego pakietu kolejne malowania.
- **Popraw to malowanie i pobierz ponownie**: zmień coś i pobierz jeszcze raz. Zip nadal zawiera jedno malowanie.
- **Dodaj do listy i zrób kolejne**: patrz następna sekcja.

### Więcej malowań w jednym pakiecie

Pobrany plik zawsze zawiera malowanie z ekranu, ale na listę pakietu trafia ono dopiero po kliknięciu **Dodaj do listy i zrób kolejne**. Aby po radiowozie dodać taksówkę:

1. Kliknij **Dodaj do listy i zrób kolejne**. Radiowóz trafia na listę, a nazwy się czyszczą; obrazy i akcesoria zostają („Używane są poprzednie grafiki i akcesoria.”). **Wyczyść grafiki i akcesoria** je usuwa.
2. **Model**: wybierz `Tesla Model 3 Performance` i potwierdź wyczyszczenie obrazów. Wybierz kolor.
3. **Dodaj akcesoria**: wybierz **Dodaj koguta taxi na dach**.
4. **Nazwa w grze**: `City Taxi`. W **Dostosuj ID i nazwę moda**, **Sufiks ID malowania**: `Taxi`. Mod ID pozostaje `MyPoliceTesla`, więc ID pojazdu to `Base.MyPoliceTesla_Model3_Taxi`.
5. Kliknij **Pobierz malowania: 2 (.zip)**: jeden zip zawiera oba auta.

Nowe malowanie bez nazwy nie zostanie pobrane: jeśli zmieniłeś kolor, obrazy lub akcesoria, ale ich nie nazwałeś, narzędzie zapyta, czy wybierasz **Wróć do nazywania**, czy **Pobierz tylko listę**. Gdy narzędzie samo dobiera sufiks (`L01`, `L02` itd.), pomija każde ID pojazdu, które już jest na liście, bez względu na wielkość liter.

## Krok 5: zainstaluj

Rozpakuj zip do `%USERPROFILE%\Zomboid\mods\`. Struktura powinna wyglądać tak:

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Uruchom grę i włącz na liście modów jednocześnie **Tesla Collection** oraz swój **My Police Tesla**.

## Krok 6: zobacz auto w grze

Pakiet malowań sam nie umieszcza swoich aut w świecie. Najpierw przywołaj jedno z ID pojazdu `Base.MyPoliceTesla_Cybertruck_Patrol`:

- Gra jednoosobowa: uruchom grę w trybie debug i użyj narzędzia do przywoływania pojazdów.
- Gra wieloosobowa: poproś admina, by włączył oba mody na serwerze i przywołał auto z tym ID.

![Efekt z czterech stron](tutorial/result.jpg)

Pod każdym względem to Cybertruck: bateria, ładowanie, zegary, aplikacja w telefonie i ulepszenia działają tak jak w wersji fabrycznej, zmienia się tylko wygląd. Naciśnij V, aby otworzyć menu kołowe i włączyć belkę sygnalizacyjną oraz syrenę.

## Później: dodaj malowania do tego samego pakietu

Zachowaj plik zip. Narzędzie nie przechowuje Twoich starych malowań; aby innego dnia dopisać do pakietu kolejne auta, potrzebujesz tego zipa:

![Dodawanie do wcześniej utworzonego pakietu](tutorial/pl/step7.png)

1. Otwórz narzędzie. Pokaże nazwę ostatnio pobranego zipa; to tylko przypomnienie. Kliknij **Otwórz istniejący .zip** i wybierz oryginalny zip albo upuść go na **Upuść tutaj oryginalny plik .zip, aby dodać kolejne malowania.** Jeśli masz już szkic lub listę, narzędzie poprosi, by najpierw je pobrać albo odrzucić.
2. Mod ID zostaje zablokowany na ID tego pakietu, aby auta istniejące już w zapisach graczy zachowały swoje ID. Aby użyć innego ID, kliknij **Zacznij nowy pakiet**.
3. Stare malowania trafiają na początek listy z oznaczeniem „Wczytano z” i nazwą pliku zip, a ich ID są tylko do odczytu. Nie można ich zmieniać ani usuwać pojedynczo: ich auta w zapisach zamieniłyby się w inne pojazdy.
4. Przygotuj nowe malowanie (kroki od 1 do 4) i kliknij **Pobierz malowania: 2 (.zip)** (liczba obejmuje stare i nowe malowania). Zrób kopię zapasową starego folderu, a następnie rozpakuj zip do tego folderu w `Zomboid\mods\`. Jeśli ręcznie edytowałeś `mod.info` lub `README.txt`, narzędzie zachowa Twoją wersję i wypisze linie, które chciałoby dopisać; inne dodane przez Ciebie pliki wrócą bez zmian.

Nie zaczynaj zamiast tego nowego pakietu z tym samym Mod ID: zip bez starych malowań zastąpiłby stary folder, a te auta zniknęłyby z zapisów.

## Malowanie naczepy

Te same kroki działają dla naczep Semi: jako **Model** wybierz `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` albo `Tesla Semi 40ft Container Trailer`. Czym naczepa różni się od auta:

- Naczepa 28 ft i kontener 40 ft wymagają Tesla Collection `42.23.0-0.28.0` lub nowszego. Starsze wersje nie mają tych dwóch nadwozi, więc ich malowania tam nie działają: napisz o tym tam, gdzie publikujesz pakiet.
- Naczepa ma tylko jedno wykończenie, **Lakier naczepy**, i nie przyjmuje akcesoriów.
- **Naczepa 28 ft**: malować można duże gładkie panele boków, przodu, dachu i tylnych drzwi. Metalowe krawędzie, listwy i wszystko poniżej podłogi zostaje fabryczne, tak jak w naczepie 53 ft.
- **Kontener 40 ft**: malować można cały kontener, razem z czterema słupkami narożnymi; fabryczne zostaje tylko podwozie pod nim. Gęste pionowe linie na szablonach boku i przodu to fale ścian: maluj po prostu po nich.
- Aby naczepa sama pojawiała się w świecie, dodaj ją do jej własnej tabeli: przewodnik autora, „[Semi and trailer](README.md#semi-and-trailer)”.

## Dalej

- Spraw, aby auto samo pojawiało się w świecie (np. na parkingu komisariatu): przewodnik autora, „[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)”.
- Przeczytaj przed publikacją w Warsztacie: „[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)” oraz „[6. Licence](README.md#6-licence)”.
- Malowanie się nie wyświetla albo auto nie zachowuje się jak Tesla: poszukaj `livery <id> refused` w `console.txt`; powody opisano w sekcji 2 przewodnika autora.

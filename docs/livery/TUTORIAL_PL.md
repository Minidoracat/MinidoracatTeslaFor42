# Samouczek: stwórz czarno-białego policyjnego Cybertrucka

[English](TUTORIAL.md)

Ten poradnik prowadzi od pustego szablonu do auta w grze. Pełne zasady dla każdego pola znajdziesz w [przewodniku autora](README.md); tutaj tylko raz przejdziemy całą ścieżkę.

![Efekt: czarno-biały policyjny Cybertruck w grze obok fabrycznego Cybertrucka](tutorial/result.jpg)

## Czego potrzebujesz

- Project Zomboid Build 42 z zasubskrybowanym [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) (`42.22.2-0.16.0` lub nowszym).
- Edytora grafiki obsługującego warstwy i zapis do przezroczystego PNG (Krita, GIMP, Photopea, Photoshop sprawdzą się równie dobrze).
- Aby przetestować narzędzie bez rysowania, pobierz pięć przykładowych rzutów
  ([lewy bok](tutorial/sample/left.png), [prawy bok](tutorial/sample/right.png), [góra](tutorial/sample/top.png), [przód](tutorial/sample/front.png), [tył](tutorial/sample/rear.png)) i przejdź od razu do kroku 3.

## Krok 1: wybierz auto i pobierz szablony

Otwórz narzędzie: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Działa lokalnie w przeglądarce i niczego nie wysyła. Język oraz jasny / ciemny motyw znajdziesz w prawym górnym rogu.

![Krok 1 na ekranie](tutorial/pl/step1.png)

1. **Model**: wybierz `Tesla Cybertruck (Cyberbeast)`.
2. **Kolor bazowy (niepomalowane obszary)**: wybierz `Czerń Stealth`. Wszystko, czego nie zamalujesz, przyjmie ten kolor, więc przy czarno-białym radiowozie wystarczy namalować same białe elementy.
3. **Wykończenie lakieru**: wybierz `Połysk` (Cybertruck domyślnie ma `Stal nierdzewna`).
4. Kliknij **Pobierz 5 szablonów siatki (.zip)** i rozpakuj archiwum. Otrzymasz `cybertruck_template_left.png` oraz szablony dla prawego boku, góry, przodu i tyłu.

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

## Krok 3: wrzuć obrazy i sprawdź podgląd

![Krok 3 na ekranie](tutorial/pl/step3.png)

1. Przeciągnij wszystkie pięć plików PNG naraz na pole **Upuść tutaj do 5 plików PNG naraz** (lub kliknij **Wybierz pliki** i je wskaż).
2. Każdy obraz trafi na swoje miejsce po nazwie pliku. Pojedyncze pole przyjmuje też jeden plik: przeciągnij go tam lub kliknij **Przeglądaj**.
3. Zaznacz **Dodaj belkę sygnalizacyjną**, aby dodać belkę z syreną na dach; menu **Kolor kloszy** pod spodem zostawia **Czerwony / niebieski (policja)** albo zmienia na **Czerwony / czerwony (straż pożarna)** lub **Niebieski / niebieski (karetka)**. Kolejny wiersz, **Dodaj policyjny zderzak taranowy**, dodaje zderzak z przodu (Cybertruck, Model 3, Model Y, Model X); w tym przykładzie zostawiamy go odznaczonego. Model 3 ma dodatkowo opcję **Dodaj koguta taxi na dach**.
4. Podgląd po prawej odświeża się automatycznie. **Podgląd 3D** pokazuje auto: przeciągnij, aby obrócić, użyj kółka myszy do przybliżenia. Połysk i mat są jedynie przybliżeniem wyglądu w grze.
5. **Płaska tekstura** pokazuje całą skórkę rozłożoną na płasko, tak jak używa jej gra. Jeśli coś siedzi w złym miejscu, popraw to w edytorze i upuść plik ponownie.

## Krok 4: nazwij i pobierz

![Krok 4 na ekranie](tutorial/pl/step4.png)

1. **Nazwa w grze**: na przykład `Louisville Police` (widoczna w aplikacji w telefonie i na zegarach).
2. **Sufiks ID malowania**: na przykład `Patrol`.
3. **Mod ID**: na przykład `MyPoliceTesla`. Tylko litery ASCII, cyfry i podkreślenia.
4. **Nazwa moda (opcjonalna)**: na przykład `My Police Tesla`. Gracze widzą ją na liście modów w grze; puste pole użyje Mod ID.
5. Pole poniżej pokazuje ID tego auta w grze: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Kliknij **Pobierz pakiet moda (.zip)**.
7. Zielone okno wskaże, gdzie rozpakować plik, i powtórzy ID pojazdu do przywołania.
8. Aby dodać kolejne malowania do tego samego pakietu (dla tego samego lub innego auta), kliknij **+ Dodaj kolejne malowanie do pakietu** przed pobraniem: obecne malowanie trafi na listę, oba pola nazw się wyczyszczą, a następne przygotujesz od kroku 1. Następnie **Pobierz pakiet moda (.zip)** spakuje listę i bieżące malowanie z ekranu do jednego pliku zip.

Mod ID i ID pojazdów nie mogą się zmienić po publikacji: ich zmiana zamieni auta w zapisach graczy w inne losowe pojazdy. Wybierz je przed wpisaniem.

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

Pakiet malowań sam nie umieszcza swoich aut w świecie. Najpierw przywołaj jedno w trybie debug lub przez narzędzie spawnowania admina; ID pojazdu to `Base.MyPoliceTesla_Cybertruck_Patrol`.

![Efekt z czterech stron](tutorial/result.jpg)

Pod każdym względem to Cybertruck: bateria, ładowanie, zegary, aplikacja w telefonie i ulepszenia działają tak jak w wersji fabrycznej, zmienia się tylko wygląd. Naciśnij V, aby otworzyć menu kołowe i włączyć belkę sygnalizacyjną oraz syrenę.

## Później: dodaj malowania do tego samego pakietu

Zachowaj plik zip. Aby innego dnia dopisać do niego kolejne auta:

![Dodawanie do wcześniej utworzonego pakietu](tutorial/pl/step7.png)

1. Otwórz narzędzie i zanim cokolwiek dodasz, upuść stary zip na **Masz już pakiet malowań? Upuść jego plik .zip tutaj, aby dodać kolejne** (lub kliknij **Wybierz .zip**).
2. Mod ID zostaje zablokowany na ID tego pakietu, aby auta istniejące już w zapisach graczy zachowały swoje ID. **Wyczyść pakiet** zdejmuje blokadę.
3. Stare malowania trafiają na początek listy z oznaczeniem „Wczytano z” i nazwą pliku zip. Nie można ich usuwać pojedynczo: ich auta w zapisach zamieniłyby się w inne pojazdy.
4. Przygotuj nowe malowanie (kroki od 1 do 4) i kliknij **Pobierz pakiet moda (.zip)**. Rozpakuj je na stary folder w `Zomboid\mods\`. Jeśli ręcznie edytowałeś `mod.info` lub `README.txt`, narzędzie zachowa Twoją wersję i wypisze linie, które chciałoby dopisać; inne dodane przez Ciebie pliki wrócą bez zmian.

## Dalej

- Spraw, aby auto samo pojawiało się w świecie (np. na parkingu komisariatu): przewodnik autora, „[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)”.
- Przeczytaj przed publikacją w Warsztacie: „[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)” oraz „[6. Licence](README.md#6-licence)”.
- Malowanie się nie wyświetla albo auto nie zachowuje się jak Tesla: poszukaj `livery <id> refused` w `console.txt`; powody opisano w sekcji 2 przewodnika autora.

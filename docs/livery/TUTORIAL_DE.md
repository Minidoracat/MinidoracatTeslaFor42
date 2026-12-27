# Anleitung: einen schwarz-weißen Polizei-Cybertruck erstellen

[English](TUTORIAL.md)

Diese Anleitung führt dich von einer leeren Vorlage bis zum Fahrzeug im Spiel. Die vollständigen Regeln für jedes Feld stehen im [Autorenhandbuch](README.md); hier gehen wir den Ablauf einmal komplett durch.

![Das Ergebnis: ein schwarz-weißer Polizei-Cybertruck im Spiel neben einem serienmäßigen Cybertruck](tutorial/result.jpg)

Es gibt zwei Wege zu einer Lackierung:

- **Nur eine neue Farbe**: Farbe wählen, Lackierung benennen, herunterladen. Kein Bildprogramm, keine Vorlagen. Der rosa Cybertruck gleich unten dauert eine Minute.
- **Mit Grafiken**: in einem Bildprogramm auf die Vorlagen des Autos malen und die Bilder ins Tool ziehen. Die Schritte 1 bis 6 bauen so das Polizeiauto.

Zubehör (Lichtleiste, Rammbügel, Taxi-Dachschild) braucht ebenfalls kein Bildprogramm: du kannst es auch zu einer reinen Farbe hinzufügen.

## Was du brauchst

- Project Zomboid Build 42 mit abonniertem [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) (`42.22.2-0.16.0` oder neuer).
- Nur für Grafiken: ein Bildbearbeitungsprogramm mit Ebenen, das transparente PNGs speichert (Krita, GIMP, Photopea, Photoshop funktionieren alle).
- Um Grafiken ohne Zeichnen auszuprobieren, lade die fünf Beispielansichten herunter
  ([Links](tutorial/sample/left.png), [Rechts](tutorial/sample/right.png), [Oben](tutorial/sample/top.png), [Vorne](tutorial/sample/front.png), [Hinten](tutorial/sample/rear.png)) und springe direkt zu Schritt 3.

## Schnellstart: ein rosa Cybertruck, ohne Zeichnen

Öffne das Tool: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Es läuft komplett in deinem Browser und lädt nichts hoch. Sprache, helles / dunkles Design und diese Anleitung findest du oben rechts (auf schmalen Bildschirmen im **Menü**).

![Ein rosa Cybertruck namens Pink, bereit zum Herunterladen](tutorial/de/solid.png)

1. Unter **Fahrzeug & Lack**, **Modell**: Wähle `Tesla Cybertruck (Cyberbeast)`.
2. Klicke auf die Farbe **Eigene** und gib `#EE91AF` ein. Die Vorschau wird rosa. Die **Lackart** bleibt, wie das Auto startet.
3. **Grafiken & Zubehör (optional)** zeigt „Einfarbiger Lack · keine Bilder nötig“: lass den Bereich zu.
4. Unter **Benennen & Herunterladen**, **Anzeigename im Spiel**: gib `Pink` ein.
5. Die IDs füllt das Tool selbst aus: eine Mod ID wie `Paint_7K3M9Q` (`Paint_` und sechs zufällige Buchstaben oder Ziffern) und das Lackierungs-ID-Suffix `L01`. Die Fahrzeug-ID unter der Vorschau lautet etwa `Base.Paint_7K3M9Q_Cybertruck_L01`. Unter **IDs & Mod-Namen anpassen** kannst du sie ändern, bevor du die Lackierung zur Liste hinzufügst oder herunterlädst (wie, zeigt Schritt 4).
6. Klicke auf **Modpaket herunterladen (.zip)**, dann installiere und spawne das Auto wie in den Schritten 5 und 6.

## Schritt 1: Fahrzeug und Lack wählen, dann die Vorlagen herunterladen

![Schritt 1 auf dem Bildschirm](tutorial/de/step1.png)

1. **Modell**: Wähle `Tesla Cybertruck (Cyberbeast)`.
2. **Grundfarbe (unbemalte Bereiche)**: Klicke auf `Stealth-Schwarz`. Alles, was du nicht bemalst, bekommt diese Farbe – für ein schwarz-weißes Polizeifahrzeug musst du also nur die weißen Bereiche malen. Jede Farbe zeigt ihren Namen und Hex-Code; du kannst sie auch mit der Tastatur wählen.
3. **Lackart**: Wähle `Glanz` (der Cybertruck startet mit `Edelstahl`).
4. Öffne in **Grafiken & Zubehör (optional)** den Punkt **Grafiken hinzufügen · Vorlagen & PNG**.
5. Klicke auf **Alle 5 Linienvorlagen herunterladen (.zip)** und entpacke das Archiv. Du erhältst `cybertruck_template_left.png` sowie die Vorlagen für Rechts, Oben, Vorne und Hinten. Dieses Zip ist nur zum Malen da: Es ist keine Mod und lässt sich nicht installieren.

## Schritt 2: auf den Vorlagen malen

So sieht eine Vorlage aus. Auf die Karosserie (heller Bereich) kommt der Lack; Scheiben, Lichter, Räder und die dunkelgrauen Verkleidungen bleiben serienmäßig, egal was du darübermalst.

![Die Vorlage der linken Ansicht](tutorial/template-left.png)

Öffne die Vorlage in deinem Programm, **erstelle eine neue Ebene** und male auf dieser Ebene:

![Eine Ebene über der Vorlage: weiße Türfläche, POLICE, Abzeichen, LOUISVILLE](tutorial/paint-layers.png)

Wenn du fertig bist, **blende die Vorlagenebene aus** und speichere als PNG. Das gespeicherte Bild enthält nur das, was du gemalt hast; der Rest ist transparent (das graue Schachbrettmuster unten steht für Transparenz):

![Das exportierte Bild: nur die bemalten Teile, der Rest transparent](tutorial/paint-export.png)

Wiederhole das für alle fünf Ansichten. Beachte dabei:

- Belasse jedes Bild genau in der Größe der Vorlage. Nicht zuschneiden oder skalieren.
- Die rechte Ansicht zeigt das Fahrzeug von seiner rechten Seite: schreibe Text normal herum, nicht gespiegelt.
- Du kannst eine Ansicht weglassen; diese Seite bleibt dann in der Grundfarbe.
- Mach Texte groß: mindestens 64 px hoch auf der Vorlage, sonst verschwimmen sie im Spiel.
- Behalte `left`, `right`, `top`, `front` oder `rear` in jedem Dateinamen: daran erkennt das Tool das passende Feld.
- Mehr dazu im Autorenhandbuch unter „[Drawing tips](README.md#drawing-tips)“.

## Schritt 3: Bilder hineinziehen, Zubehör wählen und Vorschau prüfen

![Schritt 3 auf dem Bildschirm](tutorial/de/step3.png)

1. Ziehe unter **Grafiken hinzufügen · Vorlagen & PNG** alle fünf PNGs zusammen auf **Bis zu 5 PNGs zusammen hier ablegen** (oder klicke auf **Dateien wählen** und markiere sie).
2. Jedes Bild landet anhand seines Dateinamens im richtigen Feld. Ein einzelnes Feld nimmt ebenfalls ein Bild auf: dorthin ziehen oder auf **Durchsuchen** klicken. Hat ein Bild nicht die Größe der Vorlage, meldet das sein Feld, und die Seite bleibt in der Grundfarbe, bis du es ersetzt.
3. Öffne **Zubehör hinzufügen** und wähle **Polizei-Lichtleiste einbauen**, um den Lichtbalken samt Sirene auf das Dach zu setzen; im Menü **Lichtfarben** bleibt es bei **Rot / Blau (Polizei)** oder du wählst **Rot / Rot (Feuerwehr)** bzw. **Blau / Blau (Rettungsdienst)**. Lichtleiste und Taxi-Dachschild teilen sich das Dach: Du wählst eins davon oder **Kein Dachzubehör** (beim Model 3 gibt es zusätzlich **Taxi-Dachschild einbauen**). **Polizei-Rammbügel einbauen** ergänzt einen Rammbügel an der vorderen Stoßstange (Cybertruck, Model 3, Model Y, Model X); in diesem Beispiel bleibt er deaktiviert.
4. Die Vorschau rechts aktualisiert sich von selbst. **3D-Fahrzeugvorschau** zeigt das Auto: ziehen zum Drehen, Mausrad zum Zoomen, oder die Tasten unter **Drehen & Zoomen**. Glanz und Matt sind nur Annäherungen an die Spielgrafik.
5. **Flache Textur** zeigt die gesamte Textur flach ausgebreitet, genau wie das Spiel sie verwendet. Sitzt etwas falsch, korrigiere es in deinem Programm und ziehe das Bild erneut hinein.

Ein Fahrzeugwechsel leert die Bilder (jedes Auto hat eigene Vorlagen); das Tool fragt vorher nach.

## Schritt 4: benennen und herunterladen

![Schritt 4 auf dem Bildschirm](tutorial/de/step4.png)

1. **Anzeigename im Spiel**: `Louisville Police` (erscheint in der Handy-App und im Tacho).
2. Öffne **IDs & Mod-Namen anpassen**. Das Tool hat eine Mod ID und ein Suffix eingetragen; dieses Beispiel ersetzt sie:
   - **Lackierungs-ID-Suffix**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Nur ASCII-Buchstaben, Ziffern und Unterstriche.
   - **Mod-Name (optional)**: `My Police Tesla`. Spieler sehen ihn in der Mod-Liste; bleibt das Feld leer, wird die Mod ID verwendet.
3. Die Fahrzeug-ID unter der Vorschau ist die ID dieses Autos im Spiel: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Klicke auf **Modpaket herunterladen (.zip)**. Die Zeile unter der Taste erinnert dich daran, dass das Auto nicht von selbst in der Welt erscheint: Du spawnst es nach der Installation.

Mod ID und Fahrzeug-IDs dürfen nach der Veröffentlichung nicht mehr geändert werden: Änderungen verwandeln die Fahrzeuge in bestehenden Spielständen in andere Autos. Ändere sie, bevor du die Lackierung zum ersten Mal zur Liste hinzufügst oder herunterlädst; danach behält das Paket sie.

Nach dem Download sagt dir ein Kasten, wie es weitergeht:

![Der Kasten nach dem Download: entpacken, beide Mods aktivieren, Auto spawnen](tutorial/de/done.png)

- Wohin entpackt wird und welche Datei du prüfst (Schritt 5) sowie die beiden Mods, die du aktivierst.
- **Fahrzeug spawnen**: wie du es spawnst (Schritt 6), mit der Fahrzeug-ID und der Taste **Kopieren**.
- Bewahre das Zip auf: Du brauchst es, um später weitere Lackierungen zu diesem Paket hinzuzufügen.
- **Diese Lackierung anpassen und erneut herunterladen**: etwas ändern und noch einmal herunterladen. Das Zip enthält weiterhin eine Lackierung.
- **Zur Liste hinzufügen & nächste erstellen**: siehe nächster Abschnitt.

### Weitere Lackierungen im selben Paket

Der Download enthält immer die Lackierung auf dem Bildschirm, in die Liste des Pakets kommt sie aber erst mit **Zur Liste hinzufügen & nächste erstellen**. So kommt nach dem Polizeiauto ein Taxi dazu:

1. Klicke auf **Zur Liste hinzufügen & nächste erstellen**. Das Polizeiauto wandert in die Liste und die Namen leeren sich; Bilder und Zubehör bleiben („Vorherige Grafiken und Zubehör werden übernommen.“). **Grafiken & Zubehör entfernen** leert sie.
2. **Modell**: Wähle `Tesla Model 3 Performance` und bestätige, dass die Bilder geleert werden. Wähle eine Farbe.
3. **Zubehör hinzufügen**: Wähle **Taxi-Dachschild einbauen**.
4. **Anzeigename im Spiel**: `City Taxi`. Unter **IDs & Mod-Namen anpassen**, **Lackierungs-ID-Suffix**: `Taxi`. Die Mod ID bleibt `MyPoliceTesla`, die Fahrzeug-ID lautet also `Base.MyPoliceTesla_Model3_Taxi`.
5. Klicke auf **2 Lackierungen herunterladen (.zip)**: Ein Zip enthält beide Autos.

Eine neue Lackierung ohne Namen wird nicht heruntergeladen: Hast du Farbe, Bilder oder Zubehör geändert, ohne sie zu benennen, fragt das Tool, ob du **Weiter benennen** oder **Nur Liste herunterladen** willst. Wählt das Tool das Suffix selbst (`L01`, `L02` usw.), überspringt es jede Fahrzeug-ID, die schon in der Liste steht, unabhängig von Groß- und Kleinschreibung.

## Schritt 5: installieren

Entpacke das Zip nach `%USERPROFILE%\Zomboid\mods\`. Die Struktur sollte so aussehen:

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Starte das Spiel und aktiviere in der Mod-Liste sowohl **Tesla Collection** als auch deine **My Police Tesla**.

## Schritt 6: Fahrzeug im Spiel ansehen

Ein Lackierungspaket lässt seine Autos nicht von selbst in der Welt spawnen. Erzeuge zuerst eines mit der Fahrzeug-ID `Base.MyPoliceTesla_Cybertruck_Patrol`:

- Einzelspieler: starte das Spiel im Debug-Modus und nutze den Fahrzeug-Spawner.
- Mehrspieler: bitte einen Admin, beide Mods auf dem Server zu aktivieren und das Auto mit dieser ID zu spawnen.

![Das Ergebnis aus vier Richtungen](tutorial/result.jpg)

Es ist in jeder Hinsicht ein Cybertruck: Batterie, Laden, Tacho, Handy-App und Upgrades funktionieren wie beim Serienfahrzeug, nur die Optik ändert sich. Drücke V für das Radialmenü, um Lichtleiste und Sirene zu schalten.

## Später: weitere Lackierungen zum selben Paket hinzufügen

Bewahre das Zip auf. Das Tool speichert deine alten Lackierungen nicht; um an einem anderen Tag weitere Autos hinzuzufügen, brauchst du dieses Zip:

![Zu einem früher erstellten Paket hinzufügen](tutorial/de/step7.png)

1. Öffne das Tool. Es zeigt den Namen des zuletzt heruntergeladenen Zips; das ist nur eine Erinnerung. Klicke auf **Vorhandene .zip öffnen** und wähle dein ursprüngliches Zip, oder ziehe es auf **Lege deine ursprüngliche .zip hier ab, um weitere Lackierungen hinzuzufügen.** Hast du schon einen Entwurf oder eine Liste, bittet dich das Tool, sie erst herunterzuladen oder zu verwerfen.
2. Die Mod ID wird auf die des Pakets gesperrt, damit Fahrzeuge in bestehenden Spielständen ihre IDs behalten. Für eine andere ID klicke auf **Neues Paket starten**.
3. Die alten Lackierungen stehen zuerst in der Liste, markiert mit „Aus“ und dem Zip-Namen, ihre IDs schreibgeschützt. Du kannst sie nicht einzeln umbenennen oder entfernen: ihre Autos in Spielständen würden zu anderen Fahrzeugen werden.
4. Erstelle die neue Lackierung (Schritte 1 bis 4) und klicke auf **2 Lackierungen herunterladen (.zip)** (die Zahl zählt alte und neue Lackierungen). Sichere zuerst den alten Ordner und entpacke das Zip dann darüber in `Zomboid\mods\`. Wenn du `mod.info` oder `README.txt` von Hand bearbeitet hast, behält das Tool deine Version und listet die Zeilen auf, die es hinzugefügt hätte; andere von dir ins Paket gelegte Dateien bleiben unverändert erhalten.

Beginne stattdessen kein neues Paket mit derselben Mod ID: Ein Zip ohne die alten Lackierungen würde den alten Ordner ersetzen, und diese Autos verschwänden aus den Spielständen.

## Einen Auflieger gestalten

Mit denselben Schritten machst du eine Lackierung für die Auflieger des Semi: Wähle als **Modell** `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` oder `Tesla Semi 40ft Container Trailer`. Das ist anders als bei einem Auto:

- Der 28-Fuß-Auflieger und der 40-Fuß-Container brauchen Tesla Collection `42.23.0-0.28.0` oder neuer. Ältere Versionen haben diese beiden Karosserien nicht, dort funktionieren ihre Lackierungen nicht: Schreib das dazu, wenn du das Paket veröffentlichst.
- Auflieger haben nur eine Oberfläche, **Anhängerlack**, und kein Zubehör.
- **28-Fuß-Auflieger**: Farbe nehmen die großen glatten Flächen an, also Seiten, Front, Dach und Hecktüren. Metallkanten, Rahmenleisten und alles unterhalb des Bodens bleiben im Werkszustand, wie beim 53-Fuß-Auflieger.
- **40-Fuß-Container**: Der ganze Container nimmt Farbe an, auch die vier Eckpfosten; nur das Fahrgestell darunter bleibt im Werkszustand. Die vielen senkrechten Linien auf den Vorlagen für Seite und Front sind die Wellen der Wände: Male einfach darüber hinweg.
- Damit dein Auflieger von selbst in der Welt erscheint, trage ihn in seine eigene Tabelle ein: Autorenhandbuch, „[Semi and trailer](README.md#semi-and-trailer)“.

## Wie geht es weiter?

- Das Fahrzeug von selbst in der Welt erscheinen lassen (zum Beispiel auf einem Polizeiparkplatz): Autorenhandbuch, „[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)“.
- Vor der Veröffentlichung im Workshop lesen: „[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)“ und „[6. Licence](README.md#6-licence)“.
- Die Lackierung erscheint nicht oder das Auto verhält sich nicht wie ein Tesla: suche in `console.txt` nach `livery <id> refused`; die Gründe stehen in Abschnitt 2 des Autorenhandbuchs.

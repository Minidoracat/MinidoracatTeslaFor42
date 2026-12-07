# Anleitung: einen schwarz-weißen Polizei-Cybertruck erstellen

[English](TUTORIAL.md)

Diese Anleitung führt dich von einer leeren Vorlage bis zum Fahrzeug im Spiel. Die vollständigen Regeln für jedes Feld stehen im [Autorenhandbuch](README.md); hier gehen wir den Ablauf einmal komplett durch.

![Das Ergebnis: ein schwarz-weißer Polizei-Cybertruck im Spiel neben einem serienmäßigen Cybertruck](tutorial/result.jpg)

## Was du brauchst

- Project Zomboid Build 42 mit abonniertem [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) (`42.22.2-0.16.0` oder neuer).
- Ein Bildbearbeitungsprogramm mit Ebenen, das transparente PNGs speichert (Krita, GIMP, Photopea, Photoshop funktionieren alle).
- Um das Tool ohne Zeichnen auszuprobieren, lade die fünf Beispielansichten herunter
  ([Links](tutorial/sample/left.png), [Rechts](tutorial/sample/right.png), [Oben](tutorial/sample/top.png), [Vorne](tutorial/sample/front.png), [Hinten](tutorial/sample/rear.png)) und springe direkt zu Schritt 3.

## Schritt 1: Fahrzeug wählen und Vorlagen herunterladen

Öffne das Tool: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Es läuft komplett in deinem Browser und lädt nichts hoch. Sprache sowie helles / dunkles Design findest du oben rechts.

![Schritt 1 auf dem Bildschirm](tutorial/de/step1.png)

1. **Modell**: Wähle `Tesla Cybertruck (Cyberbeast)`.
2. **Grundfarbe (unbemalte Bereiche)**: Wähle `Stealth-Schwarz`. Alles, was du nicht bemalst, bekommt diese Farbe – für ein schwarz-weißes Polizeifahrzeug musst du also nur die weißen Bereiche malen.
3. **Lackart**: Wähle `Glanz` (der Cybertruck startet mit `Edelstahl`).
4. Klicke auf **Alle 5 Linienvorlagen herunterladen (.zip)** und entpacke das Archiv. Du erhältst `cybertruck_template_left.png` sowie die Vorlagen für Rechts, Oben, Vorne und Hinten.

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

## Schritt 3: Bilder hineinziehen und Vorschau prüfen

![Schritt 3 auf dem Bildschirm](tutorial/de/step3.png)

1. Ziehe alle fünf PNGs zusammen auf **Bis zu 5 PNGs zusammen hier ablegen** (oder klicke auf **Dateien wählen** und markiere sie).
2. Jedes Bild landet anhand seines Dateinamens im richtigen Feld. Ein einzelnes Feld nimmt ebenfalls ein Bild auf: dorthin ziehen oder auf **Durchsuchen** klicken.
3. Setze den Haken bei **Polizei-Lichtleiste einbauen**, um den Lichtbalken samt Sirene auf das Dach zu setzen; im Menü **Lichtfarben** darunter bleibt es bei **Rot / Blau (Polizei)** oder du wählst **Rot / Rot (Feuerwehr)** bzw. **Blau / Blau (Rettungsdienst)**. Die Zeile danach, **Polizei-Rammbügel einbauen**, ergänzt einen Rammbügel an der vorderen Stoßstange (Cybertruck, Model 3, Model Y, Model X); in diesem Beispiel bleibt sie deaktiviert. Beim Model 3 gibt es zusätzlich **Taxi-Dachschild einbauen**.
4. Die Vorschau rechts aktualisiert sich von selbst. **3D-Fahrzeugvorschau** zeigt das Auto: ziehen zum Drehen, Mausrad zum Zoomen. Glanz und Matt sind nur Annäherungen an die Spielgrafik.
5. **Flache Textur** zeigt die gesamte Textur flach ausgebreitet, genau wie das Spiel sie verwendet. Sitzt etwas falsch, korrigiere es in deinem Programm und ziehe das Bild erneut hinein.

## Schritt 4: benennen und herunterladen

![Schritt 4 auf dem Bildschirm](tutorial/de/step4.png)

1. **Anzeigename im Spiel**: zum Beispiel `Louisville Police` (erscheint in der Handy-App und im Tacho).
2. **Lackierungs-ID-Suffix**: zum Beispiel `Patrol`.
3. **Mod ID**: zum Beispiel `MyPoliceTesla`. Nur ASCII-Buchstaben, Ziffern und Unterstriche.
4. **Mod-Name (optional)**: zum Beispiel `My Police Tesla`. Spieler sehen ihn in der Mod-Liste; bleibt das Feld leer, wird die Mod ID verwendet.
5. Das Feld darunter zeigt die ID dieses Autos im Spiel: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Klicke auf **Modpaket herunterladen (.zip)**.
7. Ein grüner Hinweis zeigt, wohin entpackt wird, und wiederholt die Fahrzeug-ID zum Spawnen.
8. Für weitere Lackierungen im selben Paket (gleiches oder anderes Fahrzeug) klicke vor dem Download auf **+ Weitere Lackierung hinzufügen**: diese Lackierung wandert in die Liste, die beiden Namen leeren sich und du baust die nächste ab Schritt 1. **Modpaket herunterladen (.zip)** packt dann die Liste und die aktuelle Lackierung gemeinsam in ein Zip.

Mod ID und Fahrzeug-IDs dürfen nach der Veröffentlichung nicht mehr geändert werden: Änderungen verwandeln die Fahrzeuge in bestehenden Spielständen in andere Autos. Überlege sie dir vor dem Eintragen genau.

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

Ein Lackierungspaket lässt seine Autos nicht von selbst in der Welt spawnen. Erzeuge zuerst eines über den Debug- oder Admin-Fahrzeug-Spawner; die Fahrzeug-ID lautet `Base.MyPoliceTesla_Cybertruck_Patrol`.

![Das Ergebnis aus vier Richtungen](tutorial/result.jpg)

Es ist in jeder Hinsicht ein Cybertruck: Batterie, Laden, Tacho, Handy-App und Upgrades funktionieren wie beim Serienfahrzeug, nur die Optik ändert sich. Drücke V für das Radialmenü, um Lichtleiste und Sirene zu schalten.

## Später: weitere Lackierungen zum selben Paket hinzufügen

Bewahre das Zip auf. Um an einem anderen Tag weitere Autos hinzuzufügen:

![Zu einem früher erstellten Paket hinzufügen](tutorial/de/step7.png)

1. Öffne das Tool und ziehe – bevor du etwas anderes hinzufügst – das alte Zip auf **Schon ein Lackierungspaket vorhanden? .zip hier ablegen, um weitere hinzuzufügen** (oder klicke auf **.zip wählen**).
2. Die Mod ID wird auf die des Pakets gesperrt, damit Fahrzeuge in bestehenden Spielständen ihre IDs behalten. **Paket leeren** hebt die Sperre auf.
3. Die alten Lackierungen stehen zuerst in der Liste, markiert mit „Aus“ und dem Zip-Namen. Sie lassen sich nicht einzeln entfernen: ihre Autos in Spielständen würden zu anderen Fahrzeugen werden.
4. Erstelle die neue Lackierung (Schritte 1 bis 4) und klicke auf **Modpaket herunterladen (.zip)**. Entpacke es über den alten Ordner in `Zomboid\mods\`. Wenn du `mod.info` oder `README.txt` von Hand bearbeitet hast, behält das Tool deine Version und listet die Zeilen auf, die es hinzugefügt hätte; andere von dir ins Paket gelegte Dateien bleiben unverändert erhalten.

## Wie geht es weiter?

- Das Fahrzeug von selbst in der Welt erscheinen lassen (zum Beispiel auf einem Polizeiparkplatz): Autorenhandbuch, „[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)“.
- Vor der Veröffentlichung im Workshop lesen: „[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)“ und „[6. Licence](README.md#6-licence)“.
- Die Lackierung erscheint nicht oder das Auto verhält sich nicht wie ein Tesla: suche in `console.txt` nach `livery <id> refused`; die Gründe stehen in Abschnitt 2 des Autorenhandbuchs.

# X-Text2Voice v1.0 (Offline Piper TTS)

![X-Text2Voice Banner](images/text-to-voice-banner.jpg)

Eine schlanke, lokale Linux-Desktop-Oberfläche für **Piper TTS**. Text einfügen, anhören und direkt als **WAV** oder **MP3** speichern – 100 % offline, ohne Cloud-Abo und ohne Terminal-Bedienung im Alltag.

## Für wen ist X-Text2Voice geeignet?

* **Kinder & Lernende mit Leseschwäche (LRS):** Texte aus der Schule oder Aufgabenblätter einfach in die App kopieren, in der individuell passenden Geschwindigkeit vorlesen lassen und jederzeit per **Leertaste** pausieren, um in Ruhe mitzulesen.
* **Langes Lesen ohne Bildschirm-Müdigkeit:** Artikel, Anleitungen oder 10+ A4-Seiten lange Dokumente entspannt am Stück vorlesen lassen oder als MP3 für unterwegs exportieren.
* **Korrekturlesen eigener Texte:** Eigene Briefe, Aufsätze oder Konzepte laut vorlesen lassen – Tippfehler und holprige Formulierungen fallen beim Hören sofort auf.
* **Sprachen lernen:** Über 50 Sprachen und verschiedene Stimmen direkt per Klick nachladen und die Aussprache im gewünschten Tempo trainieren.
* **Video-, Podcast- & Präsentationsprojekte:** Saubere Offline-Sprachaufnahmen als WAV oder MP3 erzeugen – ohne Wasserzeichen, ohne Cloud-Zwang und ohne laufende Kosten.

## Screenshots

| Hauptfenster | Stimmen-Manager (Add / Del) |
| :---: | :---: |
| ![X-Text2Voice Hauptfenster](images/screenshot-main.png) | ![X-Text2Voice Stimmen-Manager](images/screenshot-voices.png) |

## Funktionen

* **Kassettendeck-Steuerung:** Weltweit verständliche Symbole **`▶`** (Start / Fortsetzen), **`⏸`** (echte Pause) und **`⏹`** (Stopp).
* **Schneller Start durch RAM-Caching:** Hält die aktuell aktive Stimme im Arbeitsspeicher (~150–250 MB) für direkte Reaktionen; beim Stimmenwechsel wird die vorherige Stimme automatisch wieder freigegeben.
* **Langtext-fähig:** Verarbeitet auch lange Texte (10+ A4-Seiten) am Stück ohne Aufteilen der Dateien.
* **WAV- & MP3-Export mit Timestamp:** Öffnet automatisch den `Downloads`-Ordner und schlägt direkt einen sortierbaren Dateinamen vor (z. B. `text2voice-2026-12-08-1344.mp3`).
* **Geschwindigkeitssteuerung:** Schieberegler und Zahlenfeld (`1` bis `99`, Standard `50` = normale Geschwindigkeit) – gilt für Vorschau und Export.
* **Dynamischer Stimmen-Manager (Add / Del):** Neue Stimmen aus dem offiziellen Piper-Katalog nach Sprache filtern, per Klick nachladen und nicht mehr benötigte Modelle sauber von der Festplatte löschen.
* **Multi-Speaker-Unterstützung:** Erkennt Modelle mit mehreren Sprechern oder Emotionen (z. B. `de_DE-thorsten_emotional-medium`) automatisch und blendet das passende Auswahlfeld ein.
* **Desktop-Integration:** Legt automatisch einen Startmenü-Eintrag (*Piper TTS (Text zu Sprache)*) mit Suchbegriffen wie *Audio, Stimme, Vorlesen, Text zu MP3* an.

## Kurzes How-to: Tastatur-Shortcuts

| Taste | Funktion |
| :--- | :--- |
| **`Leertaste (Space)`** | **Play / Pause** umschalten – funktioniert sofort nach dem Klick auf `▶` oder sobald der Cursor nicht im Textfeld steht. (Im Textfeld schreibt die Leertaste weiterhin normale Leerzeichen.) |
| **`Ctrl + Leertaste`** | **Play / Pause immer aktiv** – funktioniert auch dann, wenn der Cursor gerade mitten im Text steht. |
| **`Esc`** | Verlässt das Textfeld, sodass danach direkt die **`Leertaste`** für Play / Pause genutzt werden kann. |

## Voraussetzungen

* Linux (getestet unter Zorin OS / Ubuntu / Debian-basierten Systemen)
* Internetverbindung nur einmalig für Installation und Stimmen-Download (danach komplett offline nutzbar)

## One-Click Installation

Terminal öffnen und folgenden Befehl ausführen (fragt einmalig nach dem `sudo`-Passwort für `python3-venv`, `python3-tk` und `ffmpeg`):

```bash
curl -fsSL [https://raw.githubusercontent.com/albertuszerk/text2voice/main/install-piper-tts.sh](https://raw.githubusercontent.com/albertuszerk/text2voice/main/install-piper-tts.sh) | bash
```

---

## ACHTUNG: DEINSTALLATION

Der folgende Befehl entfernt die App, die isolierte Python-Umgebung, alle heruntergeladenen Stimmen sowie den Startmenü-Eintrag vollständig vom System:

```bash
rm -rf ~/piper-tts ~/.local/share/applications/piper-gui.desktop && update-desktop-database ~/.local/share/applications/ 2>/dev/null || true
```

## Technologie & Lizenz

Basiert auf [Piper TTS](https://github.com/OHF-Voice/piper1-gpl), Python (`tkinter`) und `ffmpeg`.

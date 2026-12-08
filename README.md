# X-Text2Voice v1.0 (Offline Piper TTS)

![X-Text2Voice Banner](images/text-to-voice-banner.jpg)

Eine schlanke, lokale Linux-Desktop-Oberfläche für **Piper TTS**. Text einfügen, anhören und direkt als **WAV** oder **MP3** speichern – 100 % offline, ohne Cloud-Abo und ohne Terminal-Bedienung im Alltag.

## Funktionen

* **Direkte Sprachausgabe:** Text einfügen, anhören und jederzeit stoppen.
* **WAV- & MP3-Export:** Speichert Audiodateien direkt im `Downloads`-Ordner.
* **Geschwindigkeitssteuerung:** Schieberegler und Zahlenfeld (`1` bis `99`, Standard `50` = normale Geschwindigkeit) – gilt für Vorschau und Export.
* **Dynamischer Stimmen-Manager (Add / Del):** Neue Stimmen aus dem offiziellen Piper-Katalog per Klick nachladen (gefiltert nach Sprache) und nicht mehr benötigte Stimmen sauber von der Festplatte entfernen.
* **Multi-Speaker-Unterstützung:** Erkennt automatisch Modelle mit mehreren Sprechern oder Emotionen (z. B. `de_DE-thorsten_emotional-medium`) und blendet ein passendes Auswahlfeld ein.
* **Desktop-Integration:** Legt automatisch einen Startmenü-Eintrag (*Piper TTS (Text zu Sprache)*) mit Suchbegriffen wie *Audio, Stimme, Vorlesen, Text zu MP3* an.

## Voraussetzungen

* Linux (getestet unter Zorin OS / Ubuntu / Debian-basierten Systemen)
* Internetverbindung nur einmalig für Installation und Stimmen-Download (danach komplett offline nutzbar)

## One-Click Installation

Terminal öffnen und folgenden Befehl ausführen (fragt einmalig nach dem `sudo`-Passwort für `python3-venv`, `python3-tk` und `ffmpeg`):

```bash
curl -fsSL [https://raw.githubusercontent.com/albertuszerk/text2voice/main/install-piper-tts.sh](https://raw.githubusercontent.com/albertuszerk/text2voice/main/install-piper-tts.sh) | bash

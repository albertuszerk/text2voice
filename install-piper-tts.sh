cat << 'INSTALL_EOF' > ~/piper-tts/install-piper-tts.sh
#!/usr/bin/env bash
set -e

BASE_DIR="$HOME/piper-tts"

echo "=== 1/5 Systempakete installieren (Passwort erforderlich) ==="
sudo apt update
sudo apt install -y python3-venv python3-tk ffmpeg

echo "=== 2/5 Python-Umgebung & Piper TTS einrichten ==="
mkdir -p "$BASE_DIR"
cd "$BASE_DIR"
python3 -m venv .venv
"$BASE_DIR/.venv/bin/pip" install --upgrade pip
"$BASE_DIR/.venv/bin/pip" install piper-tts

echo "=== 3/5 Deutsche Standardstimme (de_DE-thorsten-high) laden ==="
if [ ! -f "$BASE_DIR/de_DE-thorsten-high.onnx" ]; then
    "$BASE_DIR/.venv/bin/python3" -m piper.download_voices de_DE-thorsten-high
fi

echo "=== 4/5 Grafische Oberfläche (piper-gui.py v1.0) schreiben ==="
cat << 'PY_EOF' > "$BASE_DIR/piper-gui.py"
import os, io, re, glob, json, wave, signal, shutil, subprocess, tempfile, threading, urllib.request
from datetime import datetime
import tkinter as tk
from tkinter import ttk, filedialog, messagebox, scrolledtext

try:
    from piper import PiperVoice, SynthesisConfig
except ImportError:
    from piper.voice import PiperVoice
    SynthesisConfig = None

BASE_DIR = os.path.expanduser("~/piper-tts")
PYTHON_BIN = os.path.join(BASE_DIR, ".venv", "bin", "python3")
VOICES_JSON_URL = "https://huggingface.co/rhasspy/piper-voices/raw/main/voices.json"
TMP_PREVIEW = os.path.join(tempfile.gettempdir(), "piper_preview.wav")
TMP_EXPORT = os.path.join(tempfile.gettempdir(), "piper_export.wav")

current_proc = None
is_paused = False
is_busy = False
speaker_map = {}
catalog_cache = None
cached_voice_name = None
cached_voice_obj = None

def get_download_dir():
    for name in ("Downloads", "Download"):
        d = os.path.join(os.path.expanduser("~"), name)
        if os.path.isdir(d):
            return d
    return os.path.expanduser("~")

def default_filename(ext):
    ts = datetime.now().strftime("%Y-%m-%d-%H%M")
    return f"text2voice-{ts}.{ext}"

def get_voices():
    files = sorted(glob.glob(os.path.join(BASE_DIR, "*.onnx")))
    return [os.path.basename(f) for f in files]

def get_speed():
    try:
        val = int(speed_var.get())
    except (ValueError, tk.TclError):
        val = 50
    return max(1, min(99, val))

def speed_to_length_scale(speed):
    if speed <= 50:
        return round(2.0 - ((speed - 1) / 49.0) * 1.0, 3)
    return round(1.0 - ((speed - 50) / 49.0) * 0.5, 3)

def set_status(msg):
    root.after(0, lambda: status_var.set(msg))

def set_progress(value):
    root.after(0, lambda: progress_var.set(value))

def set_busy_state(busy):
    global is_busy
    is_busy = busy
    state = tk.DISABLED if busy else tk.NORMAL
    def apply():
        play_btn.config(state=state)
        wav_btn.config(state=state)
        mp3_btn.config(state=state)
    root.after(0, apply)

def split_text_chunks(text, max_len=350):
    chunks = []
    for para in text.splitlines():
        para = para.strip()
        if not para:
            continue
        if len(para) <= max_len:
            chunks.append(para)
        else:
            sentences = re.split(r"(?<=[.!?])\s+", para)
            buf = ""
            for s in sentences:
                if len(buf) + len(s) + 1 <= max_len:
                    buf = (buf + " " + s).strip()
                else:
                    if buf:
                        chunks.append(buf)
                    buf = s
            if buf:
                chunks.append(buf)
    return chunks or [text]

def get_loaded_voice(model_name):
    global cached_voice_name, cached_voice_obj
    if cached_voice_name != model_name or cached_voice_obj is None:
        cached_voice_obj = None
        cached_voice_name = None
        set_status(f"Lade Stimme '{model_name[:-5]}' in den RAM...")
        model_path = os.path.join(BASE_DIR, model_name)
        cached_voice_obj = PiperVoice.load(model_path)
        cached_voice_name = model_name
    return cached_voice_obj

def stop_audio():
    global current_proc, is_paused
    root.focus_set()
    if current_proc and current_proc.poll() is None:
        if is_paused:
            try:
                current_proc.send_signal(signal.SIGCONT)
            except Exception:
                pass
        current_proc.terminate()
        is_paused = False
        set_status("Wiedergabe gestoppt.")

def toggle_pause():
    global current_proc, is_paused
    root.focus_set()
    if not current_proc or current_proc.poll() is not None:
        return
    if not is_paused:
        current_proc.send_signal(signal.SIGSTOP)
        is_paused = True
        set_status("Pausiert (Leertaste, ▶ oder ⏸ zum Fortsetzen).")
    else:
        current_proc.send_signal(signal.SIGCONT)
        is_paused = False
        set_status("Wiedergabe läuft...")

def play_or_resume():
    global current_proc, is_paused
    root.focus_set()
    if current_proc and current_proc.poll() is None and is_paused:
        toggle_pause()
        return
    run_action("play")

def play_or_pause_toggle():
    global current_proc
    if is_busy:
        return
    if current_proc and current_proc.poll() is None:
        toggle_pause()
    else:
        run_action("play")

def on_space_key(event):
    focused = root.focus_get()
    if focused in (text_box, speed_spin):
        return None
    play_or_pause_toggle()
    return "break"

def on_ctrl_space_key(event):
    play_or_pause_toggle()
    return "break"

def cleanup_temp_files():
    for path in (TMP_PREVIEW, TMP_EXPORT):
        try:
            if os.path.exists(path):
                os.remove(path)
        except Exception:
            pass

def on_close():
    stop_audio()
    cleanup_temp_files()
    root.destroy()

def update_speaker_ui(*_):
    global speaker_map
    speaker_map = {}
    model = voice_var.get()
    if not model:
        speaker_frame.pack_forget()
        return

    json_path = os.path.join(BASE_DIR, model + ".json")
    num_speakers = 1
    raw_map = {}
    if os.path.exists(json_path):
        try:
            with open(json_path, "r", encoding="utf-8") as f:
                cfg = json.load(f)
            num_speakers = cfg.get("num_speakers", 1)
            raw_map = cfg.get("speaker_id_map", {}) or {}
        except Exception:
            pass

    if num_speakers > 1:
        if raw_map:
            items = sorted(raw_map.items(), key=lambda x: x[1])
            labels = [f"{name} (ID {sid})" for name, sid in items]
            speaker_map = {f"{name} (ID {sid})": sid for name, sid in items}
        else:
            labels = [f"Sprecher {i}" for i in range(num_speakers)]
            speaker_map = {f"Sprecher {i}": i for i in range(num_speakers)}

        speaker_combo["values"] = labels
        speaker_var.set(labels[0])
        if not speaker_frame.winfo_ismapped():
            speaker_frame.pack(side=tk.TOP, fill=tk.X, after=top)
    else:
        speaker_var.set("")
        speaker_frame.pack_forget()

def refresh_voices(select_name=None):
    voices = get_voices()
    voice_combo["values"] = voices
    if select_name and select_name in voices:
        voice_var.set(select_name)
    elif voice_var.get() not in voices:
        voice_var.set(voices[0] if voices else "")
    update_speaker_ui()

def synthesize(text, model_name, out_wav, length_scale, speaker_id, speed):
    voice = get_loaded_voice(model_name)
    chunks = split_text_chunks(text)
    total = len(chunks)
    set_progress(0)

    params_set = False
    with wave.open(out_wav, "wb") as out_f:
        for idx, chunk in enumerate(chunks, 1):
            pct = int((idx - 1) * 100 / total)
            set_status(f"Rendere Sprache (Speed {speed})... {pct}% ({idx}/{total})")
            buf = io.BytesIO()
            with wave.open(buf, "wb") as tmp_w:
                if hasattr(voice, "synthesize_wav") and SynthesisConfig is not None:
                    syn_cfg = SynthesisConfig(length_scale=length_scale, speaker_id=speaker_id)
                    voice.synthesize_wav(chunk, tmp_w, syn_config=syn_cfg)
                else:
                    voice.synthesize(chunk, tmp_w, length_scale=length_scale, speaker_id=speaker_id)
            buf.seek(0)
            with wave.open(buf, "rb") as tmp_r:
                if not params_set:
                    out_f.setparams(tmp_r.getparams())
                    params_set = True
                out_f.writeframes(tmp_r.readframes(tmp_r.getnframes()))
            set_progress((idx * 100.0) / total)

def run_action(mode):
    if is_busy:
        return
    text = text_box.get("1.0", tk.END).strip()
    model = voice_var.get()
    if not text:
        messagebox.showwarning("Hinweis", "Bitte zuerst einen Text einfügen.")
        return
    if not model:
        messagebox.showerror("Fehler", "Keine Stimme installiert. Bitte über 'Stimmen verwalten' laden.")
        return

    speed = get_speed()
    speed_var.set(speed)
    length_scale = speed_to_length_scale(speed)
    speaker_id = speaker_map.get(speaker_var.get()) if speaker_map else None

    out_path = None
    if mode == "wav":
        out_path = filedialog.asksaveasfilename(
            initialdir=get_download_dir(),
            initialfile=default_filename("wav"),
            defaultextension=".wav",
            filetypes=[("WAV Audio", "*.wav")]
        )
        if not out_path: return
    elif mode == "mp3":
        out_path = filedialog.asksaveasfilename(
            initialdir=get_download_dir(),
            initialfile=default_filename("mp3"),
            defaultextension=".mp3",
            filetypes=[("MP3 Audio", "*.mp3")]
        )
        if not out_path: return

    def worker():
        global current_proc, is_paused
        set_busy_state(True)
        stop_audio()
        set_progress(0)
        try:
            if mode == "play":
                synthesize(text, model, TMP_PREVIEW, length_scale, speaker_id, speed)
                set_busy_state(False)
                set_status(f"Spiele ab (Speed {speed})... [Leertaste = Pause]")
                player = ["paplay", "--volume=65536", TMP_PREVIEW] if shutil.which("paplay") else ["aplay", "-q", TMP_PREVIEW]
                is_paused = False
                current_proc = subprocess.Popen(player)
                current_proc.wait()
                is_paused = False
                set_progress(0)
                set_status("Bereit.")
            elif mode == "wav":
                synthesize(text, model, out_path, length_scale, speaker_id, speed)
                set_status(f"Gespeichert (Speed {speed}): {os.path.basename(out_path)}")
            elif mode == "mp3":
                synthesize(text, model, TMP_EXPORT, length_scale, speaker_id, speed)
                set_status("Konvertiere zu MP3...")
                subprocess.run(
                    ["ffmpeg", "-y", "-i", TMP_EXPORT, "-codec:a", "libmp3lame", "-qscale:a", "2", out_path],
                    check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
                )
                set_status(f"Gespeichert (Speed {speed}): {os.path.basename(out_path)}")
        except Exception as e:
            set_progress(0)
            set_status("Fehler aufgetreten.")
            err_msg = str(e)
            root.after(0, lambda: messagebox.showerror("Fehler", err_msg))
        finally:
            set_busy_state(False)

    threading.Thread(target=worker, daemon=True).start()

def open_voice_manager():
    win = tk.Toplevel(root)
    win.title("Stimmen verwalten (Add / Del)")
    win.geometry("760x480")
    win.minsize(640, 380)
    win.transient(root)

    mgr_status = tk.StringVar(value="Bereit.")
    ttk.Label(win, textvariable=mgr_status, relief=tk.SUNKEN, anchor=tk.W, padding=4).pack(side=tk.BOTTOM, fill=tk.X)

    panes = ttk.Frame(win, padding=10)
    panes.pack(fill=tk.BOTH, expand=True)
    panes.columnconfigure(0, weight=1)
    panes.columnconfigure(1, weight=1)
    panes.rowconfigure(1, weight=1)

    ttk.Label(panes, text="Lokal installiert (~/piper-tts):", font=("Sans", 10, "bold")).grid(row=0, column=0, sticky="w", pady=(0, 6))
    left_frame = ttk.Frame(panes)
    left_frame.grid(row=1, column=0, sticky="nsew", padx=(0, 8))
    local_list = tk.Listbox(left_frame, exportselection=False)
    local_scroll = ttk.Scrollbar(left_frame, orient=tk.VERTICAL, command=local_list.yview)
    local_list.config(yscrollcommand=local_scroll.set)
    local_list.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
    local_scroll.pack(side=tk.RIGHT, fill=tk.Y)

    local_entries = []

    def populate_local():
        local_list.delete(0, tk.END)
        local_entries.clear()
        for fname in get_voices():
            fpath = os.path.join(BASE_DIR, fname)
            mb = os.path.getsize(fpath) / (1024 * 1024)
            local_entries.append(fname)
            local_list.insert(tk.END, f"{fname[:-5]}  ({mb:.1f} MB)")

    def delete_selected():
        global cached_voice_name, cached_voice_obj
        sel = local_list.curselection()
        if not sel:
            return
        fname = local_entries[sel[0]]
        if not messagebox.askyesno("Stimme entfernen", f"Stimme '{fname[:-5]}' wirklich von der Festplatte löschen?", parent=win):
            return
        if cached_voice_name == fname:
            cached_voice_name = None
            cached_voice_obj = None
        for ext in ("", ".json"):
            p = os.path.join(BASE_DIR, fname + ext)
            if os.path.exists(p):
                os.remove(p)
        populate_local()
        refresh_voices()
        mgr_status.set(f"Entfernt: {fname[:-5]}")

    ttk.Button(panes, text="Ausgewählte Stimme entfernen", command=delete_selected).grid(row=2, column=0, sticky="ew", padx=(0, 8), pady=(8, 0))

    right_top = ttk.Frame(panes)
    right_top.grid(row=0, column=1, sticky="ew", pady=(0, 6))
    ttk.Label(right_top, text="Verfügbar (Online):", font=("Sans", 10, "bold")).pack(side=tk.LEFT)
    lang_var = tk.StringVar(value="de_DE")
    lang_combo = ttk.Combobox(right_top, textvariable=lang_var, state="readonly", width=12)
    lang_combo.pack(side=tk.RIGHT)
    ttk.Label(right_top, text="Sprache:").pack(side=tk.RIGHT, padx=(0, 4))

    right_frame = ttk.Frame(panes)
    right_frame.grid(row=1, column=1, sticky="nsew", padx=(8, 0))
    online_list = tk.Listbox(right_frame, exportselection=False)
    online_scroll = ttk.Scrollbar(right_frame, orient=tk.VERTICAL, command=online_list.yview)
    online_list.config(yscrollcommand=online_scroll.set)
    online_list.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
    online_scroll.pack(side=tk.RIGHT, fill=tk.Y)

    online_keys = []

    def populate_online(*_):
        online_list.delete(0, tk.END)
        online_keys.clear()
        if not catalog_cache:
            return
        filt = lang_var.get()
        installed = {v[:-5] for v in get_voices()}
        for key in sorted(catalog_cache.keys()):
            info = catalog_cache[key]
            code = info.get("language", {}).get("code", "")
            if filt != "Alle" and code != filt:
                continue
            num_spk = info.get("num_speakers", 1)
            spk_tag = f" [{num_spk} Sprecher]" if num_spk > 1 else ""
            mark = " (installiert)" if key in installed else ""
            online_keys.append(key)
            online_list.insert(tk.END, f"{key}{spk_tag}{mark}")

    lang_combo.bind("<<ComboboxSelected>>", populate_online)

    def load_catalog():
        global catalog_cache
        mgr_status.set("Lade offiziellen Piper-Stimmenkatalog...")
        def worker():
            global catalog_cache
            try:
                if catalog_cache is None:
                    with urllib.request.urlopen(VOICES_JSON_URL, timeout=15) as resp:
                        catalog_cache = json.loads(resp.read().decode("utf-8"))
                langs = sorted({v.get("language", {}).get("code", "") for v in catalog_cache.values() if v.get("language", {}).get("code")})
                def finish():
                    lang_combo["values"] = ["de_DE", "Alle"] + [l for l in langs if l != "de_DE"]
                    populate_online()
                    mgr_status.set(f"Katalog geladen ({len(catalog_cache)} Stimmen verfügbar).")
                win.after(0, finish)
            except Exception as e:
                err_msg = str(e)
                win.after(0, lambda: mgr_status.set(f"Katalog-Fehler: {err_msg}"))
        threading.Thread(target=worker, daemon=True).start()

    dl_btn = ttk.Button(panes, text="Ausgewählte Stimme herunterladen")
    dl_btn.grid(row=2, column=1, sticky="ew", padx=(8, 0), pady=(8, 0))

    def download_selected():
        sel = online_list.curselection()
        if not sel:
            return
        key = online_keys[sel[0]]
        dl_btn.config(state=tk.DISABLED)
        mgr_status.set(f"Lade '{key}' herunter (bitte warten)...")

        def worker():
            try:
                proc = subprocess.run(
                    [PYTHON_BIN, "-m", "piper.download_voices", key],
                    cwd=BASE_DIR, stdout=subprocess.PIPE, stderr=subprocess.PIPE
                )
                if proc.returncode != 0:
                    raise RuntimeError(proc.stderr.decode("utf-8", errors="ignore"))
                def done():
                    populate_local()
                    populate_online()
                    refresh_voices(select_name=key + ".onnx")
                    mgr_status.set(f"Erfolgreich installiert: {key}")
                    dl_btn.config(state=tk.NORMAL)
                win.after(0, done)
            except Exception as e:
                err_msg = str(e)
                def fail():
                    mgr_status.set("Download fehlgeschlagen.")
                    dl_btn.config(state=tk.NORMAL)
                    messagebox.showerror("Download-Fehler", err_msg, parent=win)
                win.after(0, fail)

        threading.Thread(target=worker, daemon=True).start()

    dl_btn.config(command=download_selected)
    populate_local()
    load_catalog()

root = tk.Tk()
root.title("X-Text2Voice v1.0 (Piper TTS)")
root.geometry("780x540")
root.minsize(640, 380)
root.protocol("WM_DELETE_WINDOW", on_close)

top = ttk.Frame(root, padding=(10, 10, 10, 4))
top.pack(side=tk.TOP, fill=tk.X)

ttk.Label(top, text="Stimme:").pack(side=tk.LEFT)
voice_var = tk.StringVar()
voice_combo = ttk.Combobox(top, textvariable=voice_var, state="readonly", width=26)
voice_combo.pack(side=tk.LEFT, padx=(6, 6))
voice_combo.bind("<<ComboboxSelected>>", update_speaker_ui)

ttk.Button(top, text="Stimmen verwalten", command=open_voice_manager).pack(side=tk.LEFT, padx=(0, 14))

ttk.Label(top, text="Speed [1..99]:").pack(side=tk.LEFT)
speed_var = tk.IntVar(value=50)
updating = False

def on_slider(val):
    global updating
    if updating: return
    updating = True
    speed_var.set(int(round(float(val))))
    updating = False

def on_spin(*_):
    global updating
    if updating: return
    try:
        v = max(1, min(99, int(speed_var.get())))
        updating = True
        speed_scale.set(v)
        updating = False
    except (ValueError, tk.TclError):
        pass

speed_scale = ttk.Scale(top, from_=1, to=99, orient=tk.HORIZONTAL, length=110, command=on_slider)
speed_scale.set(50)
speed_scale.pack(side=tk.LEFT, padx=6)

speed_spin = ttk.Spinbox(top, from_=1, to=99, textvariable=speed_var, width=4)
speed_spin.pack(side=tk.LEFT)
speed_var.trace_add("write", on_spin)

speaker_frame = ttk.Frame(root, padding=(10, 2, 10, 4))
ttk.Label(speaker_frame, text="Sprecher / Emotion:").pack(side=tk.LEFT)
speaker_var = tk.StringVar()
speaker_combo = ttk.Combobox(speaker_frame, textvariable=speaker_var, state="readonly", width=30)
speaker_combo.pack(side=tk.LEFT, padx=6)

status_var = tk.StringVar(value="Bereit.")
ttk.Label(root, textvariable=status_var, relief=tk.SUNKEN, anchor=tk.W, padding=4).pack(side=tk.BOTTOM, fill=tk.X)

progress_var = tk.DoubleVar(value=0.0)
progress_bar = ttk.Progressbar(root, variable=progress_var, maximum=100.0, mode="determinate")
progress_bar.pack(side=tk.BOTTOM, fill=tk.X, padx=10, pady=(0, 4))

btns = ttk.Frame(root, padding=(10, 6, 10, 6))
btns.pack(side=tk.BOTTOM, fill=tk.X)
play_btn = ttk.Button(btns, text="▶", width=4, command=play_or_resume)
play_btn.pack(side=tk.LEFT, padx=3)
ttk.Button(btns, text="⏸", width=4, command=toggle_pause).pack(side=tk.LEFT, padx=3)
ttk.Button(btns, text="⏹", width=4, command=stop_audio).pack(side=tk.LEFT, padx=3)
wav_btn = ttk.Button(btns, text="Als WAV speichern", command=lambda: run_action("wav"))
wav_btn.pack(side=tk.RIGHT, padx=4)
mp3_btn = ttk.Button(btns, text="Als MP3 speichern", command=lambda: run_action("mp3"))
mp3_btn.pack(side=tk.RIGHT, padx=4)

text_box = scrolledtext.ScrolledText(root, wrap=tk.WORD, font=("Sans", 11), height=10)
text_box.pack(side=tk.TOP, fill=tk.BOTH, expand=True, padx=10, pady=5)
text_box.bind("<Escape>", lambda e: root.focus_set())

root.bind("<space>", on_space_key)
root.bind("<Control-space>", on_ctrl_space_key)

refresh_voices()
root.mainloop()
PY_EOF

echo "=== 5/5 Zorin-Menü-Starter anlegen ==="
mkdir -p "$HOME/.local/share/applications"
cat << DESKTOP_EOF > "$HOME/.local/share/applications/piper-gui.desktop"
[Desktop Entry]
Name=Piper TTS (Text zu Sprache)
GenericName=Text zu Sprache / MP3
Comment=Text vorlesen lassen und als WAV oder MP3 speichern
Keywords=Audio;Ton;Stimme;Vorlesen;Sprache;Sprechen;Text to Speech;Text to MP3;Text zu MP3;WAV;MP3;TTS;Piper;
Exec=$HOME/piper-tts/.venv/bin/python3 $HOME/piper-tts/piper-gui.py
Icon=audio-x-generic
Terminal=false
Type=Application
Categories=AudioVideo;Audio;
DESKTOP_EOF

update-desktop-database "$HOME/.local/share/applications/" 2>/dev/null || true
echo "=== Fertig! 'Piper TTS (Text zu Sprache)' ist jetzt im Startmenü verfügbar. ==="
INSTALL_EOF
chmod +x ~/piper-tts/install-piper-tts.sh && ~/piper-tts/install-piper-tts.sh

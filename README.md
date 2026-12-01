# touch-dev

App nativa macOS (Swift/AppKit) per la Touch Bar, sempre visibile:

- **Consumi Claude**: sessione 5h e settimana, con barra di livello colorata e tempo al reset (via [CodexBar](https://github.com/steipete/CodexBar) CLI: `brew install --cask codexbar`).
- **CPU, RAM usata/totale e libera, batteria** (aggiornati ogni 2 s).
- **Controlli run/debug stile VS Code** (VS Code, VSCodium, IDE JetBrains) che cambiano con lo stato:
  - fermo: ▶ Run, 🐞 Debug
  - in debug: ⏸/▶ Pausa-Continua, Step Over/Into/Out (attivi solo in pausa), ↻ Restart, ■ Stop
  - in esecuzione senza debug: ▶ attivo, ↻ Restart, ■ Stop
- **Cestino**: si attiva quando in Finder/Desktop è selezionato un file e lo sposta nel Cestino con un tap.
- **Control strip**: luminosità, volume, muto, play/pausa.
- **Scrittura testo**: quando il focus è su un campo di testo (fuori dagli IDE) la barra viene restituita a macOS, quindi tornano suggerimenti QuickType ed emoji.

## Logo e impostazioni

L'icona (app e barra dei menu, in versione template) è generata da codice: `swift scripts/make-icon.swift .` rigenera `Resources/`.
Dall'icona nella barra dei menu → **Impostazioni…** (⌘,): avvio al login, visibilità della barra, rilascio a macOS mentre scrivi, intervalli di aggiornamento, stato permessi e **layout Touch Bar** (ordine con trascinamento, widget on/off, spazio flessibile). Le impostazioni sono salvate in `UserDefaults`.

## Installazione

```bash
./scripts/build-app.sh
./scripts/install-vscode-extension.sh   # stato run/debug preciso in VS Code, poi Reload Window
open ~/Applications/TouchDev.app
```

Permessi richiesti (Impostazioni di Sistema → Privacy e sicurezza): **Accessibilità** (rilevare i campi di testo, inviare scorciatoie) e **Automazione → Finder** (cestino). Per l'avvio al login: Impostazioni → Generali → Elementi login.

## Come funziona

- **VS Code**: l'estensione in `vscode-extension/` pubblica lo stato (running/debugging/paused) in `~/.touchdev/vscode-state.json` ed esegue solo comandi in whitelist da `vscode-command.json` (cartella 0700, nessuna porta di rete). Senza estensione si usano le scorciatoie predefinite con stato stimato.
- **IntelliJ**: lo stato è dedotto dai processi figli dell'IDE avviati dalle run configuration (`idea_rt.jar`, `jdwp`); i comandi sono scorciatoie keymap macOS (Run ⌃R, Debug ⌃D, Stop ⌘F2, Step F8/F7/⇧F8). Alcune run config (es. Gradle daemon) possono non essere rilevate.
- Se lo spazio non basta, i widget meno importanti (volume, 7d, luminosità) vengono nascosti.

## Note

- Usa l'API privata `presentSystemModalTouchBar` (DFRFoundation); può rompersi con aggiornamenti macOS.
- Non usare insieme ad altre app Touch Bar globali (MTMR, Agent Touch Bar).
- Uscita dal menu `⌨︎ TouchDev` nella barra dei menu.
# touch-dev

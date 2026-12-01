# TouchDev

TouchDev porta controlli di sviluppo, risorse del Mac e consumi Claude sulla Touch Bar. È un'app nativa macOS nella barra dei menu: puoi adattare i widget al tuo lavoro e usare Run e Debug senza lasciare l'IDE.

## Schermate

Le immagini delle impostazioni mostrano le viste SwiftUI originali, eseguite in un processo isolato con configurazione predefinita.

Le immagini della Touch Bar sono catture delle viste AppKit originali costruite dal controller in un harness isolato, non fotografie della Touch Bar fisica. Gli stati dell'IDE, i consumi, le statistiche e il livello del volume sono fittizi; il bridge e i monitor non vengono avviati. Il layout usa le impostazioni predefinite e lo sfondo nero della barra.

**Barra generale**

![Touch Bar generale con widget e controlli](Resources/screenshots/touch-bar-general.png)

**IDE inattivo**

![Touch Bar con controlli Run e Debug](Resources/screenshots/touch-bar-ide.png)

**Esecuzione**

![Touch Bar durante l'esecuzione](Resources/screenshots/touch-bar-running.png)

**Debug attivo**

![Touch Bar durante il debug](Resources/screenshots/touch-bar-debug-active.png)

**Debug in pausa**

![Touch Bar durante una pausa del debug](Resources/screenshots/touch-bar-debug-paused.png)

**Volume**

![Touch Bar con slider del volume aperto](Resources/screenshots/touch-bar-volume.png)

**Generali**: comportamento e aspetto dei pulsanti.

![Impostazioni generali di TouchDev](Resources/screenshots/settings-general.png)

**Touch Bar**: ordine e visibilità dei widget.

![Impostazioni del layout della Touch Bar](Resources/screenshots/settings-touch-bar.png)

L'harness non avvia il controller né legge CodexBar, statistiche, livelli di sistema o stato dell'IDE. Le catture non verificano la presentazione tramite le API private di macOS o l'interazione sulla Touch Bar fisica.

## Cosa puoi fare

- **Controllare Claude**: visualizza le percentuali di utilizzo della sessione di 5 ore e della settimana, con il tempo rimanente al reset quando disponibile. Richiede [CodexBar](https://github.com/steipete/CodexBar) e una configurazione Claude funzionante.
- **Tenere d'occhio il Mac**: visualizza CPU, RAM usata, totale e libera, e stato della batteria o dell'alimentatore.
- **Gestire Run e Debug**: in VS Code, VSCodium e IDE JetBrains compatibili, i pulsanti cambiano in base allo stato rilevato. In pausa, i controlli di debug includono Step Over, Step Into e Step Out.
- **Spostare elementi nel Cestino**: quando Finder è in primo piano e ha una selezione, il pulsante sposta gli elementi selezionati nel Cestino.
- **Regolare il Mac**: usa gli slider per luminosità dello schermo, volume e luminosità della tastiera, oltre a muto e play/pausa.
- **Lasciare spazio a macOS**: se l'opzione è attiva, TouchDev restituisce la Touch Bar a macOS durante la scrittura e nei contesti video rilevati. È disponibile anche un'opzione per i prompt negli IDE.

## Requisiti

- macOS 13 o successivo e un Mac con Touch Bar.
- Swift 5.9 o successivo e strumenti di sviluppo Apple per compilare il progetto.
- Accesso al repository privato per ottenere i sorgenti.
- Facoltativo: CodexBar per i consumi Claude; VS Code o VS Code Insiders per l'estensione inclusa.

## Installazione da sorgente

Da una copia locale del repository:

```bash
(
set -e
swift build -c release
bin_dir=$(swift build -c release --show-bin-path)
app="$HOME/Applications/TouchDev.app"
mkdir -p "${app%/*}"
tmp=$(mktemp -d "${app%/*}/.touchdev.XXXXXX")
reserved=
trap 'rm -rf "$tmp"; if [ -n "$reserved" ]; then rmdir "$app" 2>/dev/null || true; fi' EXIT
bundle="$tmp/TouchDev.app"

mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$bin_dir/TouchDev" "$bundle/Contents/MacOS/TouchDev"
cp Resources/AppIcon.icns Resources/MenuBarIcon.png Resources/MenuBarIcon@2x.png "$bundle/Contents/Resources/"
plist="$bundle/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Clear dict' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleIdentifier string dev.touchdev.app' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleName string TouchDev' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleExecutable string TouchDev' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundlePackageType string APPL' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleVersion string 2' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleShortVersionString string 0.2' "$plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleIconFile string AppIcon' "$plist"
/usr/libexec/PlistBuddy -c 'Add :LSUIElement bool true' "$plist"
/usr/libexec/PlistBuddy -c 'Add :NSAppleEventsUsageDescription string TouchDev usa Finder per rilevare e spostare nel Cestino i file selezionati.' "$plist"
codesign --force --sign - "$bundle"
mkdir "$app"
reserved=1
mv "$bundle/Contents" "$app/Contents"
)
```

La procedura si interrompe al primo errore e crea `~/Applications/TouchDev.app` senza sovrascrivere una destinazione esistente; modifica `app` per usare un percorso diverso. Avvia l'app con `open ~/Applications/TouchDev.app`. La firma è ad hoc e l'app non è notarizzata: le verifiche di macOS possono richiedere ulteriori passaggi per l'apertura. Per mantenere i permessi di Accessibilità e Automazione tra le ricompilazioni, puoi sostituire `-` con un'identità Apple Development disponibile.

### CodexBar per Claude

Installa e configura [CodexBar](https://github.com/steipete/CodexBar) per accedere ai consumi Claude:

```bash
brew install --cask codexbar
```

TouchDev cerca il comando in `/opt/homebrew/bin/codexbar` e `/usr/local/bin/codexbar`. Prima della prima lettura valida, i widget mostrano `—`; se una lettura successiva fallisce, conservano gli ultimi dati validi.

### Estensione VS Code

Per rilevare stato di esecuzione, debug e pausa e inviare i comandi all'IDE, installa il bridge incluso:

```bash
mkdir -p "$HOME/.vscode/extensions"
ln -s "$PWD/vscode-extension" "$HOME/.vscode/extensions/touchdev.touchdev-0.1.0"
```

Esegui **Developer: Reload Window** nell'editor dopo l'installazione. Per VS Code Insiders usa `~/.vscode-insiders/extensions` al posto di `~/.vscode/extensions`. Il collegamento dipende dalla posizione della copia locale del repository e non sovrascrive un'estensione già presente.

Senza bridge attivo, TouchDev usa le scorciatoie predefinite di VS Code e stima lo stato in base alle azioni avviate dalla barra; questo stato può non corrispondere alla sessione reale.

## Permessi

In **Impostazioni di Sistema → Privacy e sicurezza**:

- **Accessibilità**: consente il rilevamento dei campi di testo e l'invio delle scorciatoie agli IDE.
- **Automazione → Finder**: consente di rilevare la selezione e spostarla nel Cestino. macOS può richiedere l'autorizzazione al primo utilizzo.

La scheda **Generali** mostra lo stato di Accessibilità e i collegamenti alle impostazioni di sistema. L'avvio al login si può attivare dalle impostazioni di TouchDev e gestire anche in **Generali → Elementi login** di macOS.

## Personalizzazione

Apri **Impostazioni…** dall'icona TouchDev nella barra dei menu:

- **Generali**: avvio al login, visibilità della barra, comportamento durante la scrittura, controlli IDE, dimensione e forma dei pulsanti, intervallo delle statistiche da 1 a 10 secondi.
- **Touch Bar**: trascina i widget per riordinarli, attivali o disattivali e usa lo spazio flessibile per separare i gruppi. Puoi ripristinare il layout predefinito.
- **Claude**: verifica se CodexBar è disponibile e scegli un intervallo di aggiornamento da 1 a 30 minuti.
- **Info**: informazioni sull'app.

Gli intervalli predefiniti sono 2 secondi per le statistiche e 2 minuti per Claude. Le preferenze sono memorizzate localmente in `UserDefaults`. Quando lo spazio non basta, TouchDev nasconde nell'ordine muto, consumo settimanale, luminosità della tastiera e luminosità dello schermo, fino a far rientrare il layout.

## Integrazioni e limiti

**VS Code e VSCodium.** TouchDev riconosce entrambi; le istruzioni per il bridge incluso riguardano VS Code e VS Code Insiders. L'estensione pubblica lo stato della finestra attiva in `~/.touchdev/vscode-state.json` e legge i comandi da `~/.touchdev/vscode-command.json`. La comunicazione usa file locali, senza porte di rete, e l'estensione accetta solo un insieme predefinito di comandi.

**IDE JetBrains.** TouchDev stima esecuzione e debug dai processi figli dell'IDE e invia le scorciatoie della keymap macOS. Alcune configurazioni, come quelle basate su Gradle daemon, possono non essere rilevate. La pausa non è implementata per JetBrains e il rilevamento non identifica lo stato di pausa: i pulsanti di step potrebbero non essere disponibili.

**Compatibilità macOS.** Per mostrare la barra a livello di sistema, TouchDev usa API private di DFRFoundation, che possono cambiare o smettere di funzionare dopo un aggiornamento di macOS. Evita l'uso contemporaneo con altre app che gestiscono globalmente la Touch Bar.

## Risoluzione dei problemi

- **La barra non compare**: controlla che sia attiva dal menu TouchDev e che non sia temporaneamente restituita a macOS durante la scrittura o un video. Verifica anche eventuali app Touch Bar concorrenti.
- **I consumi Claude non compaiono**: verifica CodexBar, la sua configurazione Claude e il percorso del comando nella scheda **Claude**.
- **I controlli IDE non rispondono**: verifica il permesso di Accessibilità, le scorciatoie dell'IDE e, per VS Code, che l'estensione sia attiva dopo il reload.
- **Il Cestino è disattivato**: porta Finder in primo piano, seleziona uno o più elementi e verifica il permesso di Automazione.

Per chiudere l'app, scegli **Esci da TouchDev** dal menu nella barra dei menu.

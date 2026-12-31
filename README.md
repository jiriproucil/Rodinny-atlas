# Family Atlas / Rodinný atlas

**[English](#guide-en) · [Česky](#guide-cs)** &nbsp; | &nbsp; [Download / Stáhnout](https://github.com/jiriproucil/Rodinny-atlas/releases/latest) · [JPml.blog](https://jpml.blog/rodinny-atlas/)

<a name="guide-en"></a>

## English

**Family Atlas** is a genealogy app for **Windows, macOS and Android**. Build a tree, trace a family line and open the register entry behind a date on a person’s profile. The tree, sources, research log and attachments stay together in a local project. You can work offline in English or Czech.

<!-- jpml-release-en -->
### What's new in 2.0.0

- The new fan chart shows up to ten generations of ancestors, with paternal and maternal line filters available in both views.
- You can set a portrait for each person and crop the same family photo differently for each relative.
- You can open relatives directly from a profile and add siblings even when their parents are unknown.
- Life events appear in chronological order with separate lists of citations and related files.
- The optional assistant now supports OpenAI, Anthropic Claude and compatible custom servers alongside Google Gemini.
- AI can extract people, events and relationships from images and PDF documents for you to review before saving.
<!-- /jpml-release-en -->

[Family tree](#tree-en) · [Person profiles](#profile-en) · [Sources](#sources-en) · [AI](#ai-en) · [Backups](#data-en) · [Help](#help-en) · [Technical notes](#tech-en) · [Downloads](#get-en)

<a name="tree-en"></a>

### 01 · Family tree

Switch between **Tree** and **Fan** on the toolbar. On an Android phone, open **Tree options** using the sliders icon after adding your first person.

![Whole tree with portraits, initials, life dates and family connections](assets/en/tree.png)

| What you want to see | How to get there |
| --- | --- |
| The whole family | **Whole tree** includes partners, siblings, descendants and people you haven’t connected yet. **Dim deceased** makes it easier to spot living relatives. |
| Up to ten generations of ancestors | Choose **Fan**. The first ring shows parents, the second shows grandparents. Choose **Ancestor generations** to show 1–10 rings. Select a segment to move that ancestor to the center. |
| A direct line in either view | **Paternal line** follows the father, his father and so on. **Maternal line** follows the mother, her mother and so on. Select the active filter again to turn it off. |
| One person’s branch | Select a name in the tree or choose **Person branch** to see close family, ancestors and descendants. You can also expand a partner’s branch. |
| A surname across families | Choose **By surname**, select one or more spellings and choose **Show**. Atlas checks surnames and birth surnames. |
| How two people are related | On the first profile, choose **Relationship path** and select the other person. Atlas finds the shortest path through the recorded family links. |

[Compare the tree and fan](https://jpml.blog/rodinny-atlas/#obrazovky) · [Switch between paternal and maternal lines](https://jpml.blog/rodinny-atlas/#vejir) (interactive examples in Czech)

<details>
<summary><strong>Start a tree, explore a branch and print the whole family</strong></summary>

1. In **Projects**, select **+** beside **Local projects**, name the project and save it. If you already have a tree, you can [import it](#data-en).
2. In **Family tree**, choose **Add person**. A given name or surname is enough. If only the year of birth is known, enter just the year.
3. Open the profile in **People** and add relatives under **Family**. Return to the tree and select a name to focus on that person’s branch.

![A single branch with the selected person’s parents, partners and descendants](assets/en/branch.png)

Use the small overview to jump to a distant branch. **Back** restores the previous view and zoom. **Find person** changes the starting person. In the fan or a direct line, the phone menu shows **Starting person** in place of **Person branch**.

If you haven’t selected anyone, the fan starts with the person who has the most known generations of ancestors. The default limit is five generations on a computer and two on an Android phone. A **+** next to the count means earlier generations are available. An ancestor who appears in several branches counts only once.

Both direct line filters use the recorded sex of each parent and include adoptive parents. Clear the filter in the fan to see parents whose sex is unknown.

**Save whole tree as PDF** puts everyone on one page, even with a filter active. The PDF uses initials above each name, including for people with portraits. Check the full page before sharing it.

</details>

<a name="profile-en"></a>

### 02 · Person profiles

Select **i** on a tree card or the person at the center of the fan. A profile brings together **Family**, **Life events**, **Note or memory** and **Photos and documents**. Open a relative’s profile by selecting their name. **Back** retraces your steps. **Close** returns directly to your place in the chart or list.

<p align="center">
  <img src="assets/en/profile.png" alt="Compact profile with family links and the start of the life events timeline" width="34%">
  <img src="assets/en/photo.png" alt="Family illustration open in the attachment viewer with zoom controls" width="34%">
</p>

**One group photo, several portraits.** Select the camera on the initials, choose a photo, then drag and zoom to frame a face. Save a separate crop for each relative. The portrait appears on the profile and in the tree. The original image stays intact.

<details>
<summary><strong>Connect relatives, record events and reuse a photograph</strong></summary>

- Under **Family**, hover over an icon or long press it to see its name. The six actions are **Link a family**, **Relationship path**, **Add parent**, **Add partner**, **Add sibling** and **Add child**.
- Select an existing person or choose **Create a person**. A parent–child link can be biological, adoptive, foster or other. You can link siblings before you know their parents. Choose **Use siblings’ parents** only when the shared parentage is documented.
- If the family already has profiles, use **Link a family** to connect several children at once. Check **Relationship details and editing** before changing a link. If only one parent is known, you can record that relationship separately.
- Select **+** by **Life events** to record a birth, residence, occupation or another event. Dated events appear in chronological order. An undated birth comes first, and other undated life events precede death and burial. Use **Edit → Note or memory** for a family story.
- Under **Photos and documents**, use **Upload file** once, then **Choose from Sources** on the other profiles. On a phone you can also **Take a photo**. On a wide profile the files appear below the shorter column.
- Portraits support JPG, PNG, GIF, WebP and BMP. Zoom up to 5× and use **Reset crop** to start over. Select a saved portrait to **Adjust crop** or **Show initials** without removing the photo.

</details>

<a name="sources-en"></a>

### 03 · Sources and research log

A parish register is a **source**. A reference to “image 42, entry 7” is a **citation**. Link that citation to a birth or marriage and you can return to the exact entry from the event.

1. Choose **Sources → Catalogue → Add source**. Record the title, archive and reference code.
2. Select **Add citation**. Record the page or image number, the transcription and a link. Put your own interpretation in the note.
3. On the profile, choose **Link citation** next to the event. The book shows the citation count and the paperclip shows the file count. Expand either list or both together.

**Research log** keeps track of open questions and unsuccessful searches. Record which years and pages you checked and where to look next. Mark an entry **To verify**, **Verified** or **No match**. You can reopen a closed enquiry when you find a new lead.

<details>
<summary><strong>Find an attachment or check why it appears on an event</strong></summary>

The paperclip lists files attached to the event’s citations or their sources. **Source file** means the file belongs to the whole source. A file linked only to the person stays under **Photos and documents**. Select a filename to open it and use the arrows to browse the event’s files.

**All files** searches both source files and research log attachments. Combine words from different fields, such as a surname and a place, in any order. In **Sources → Files**, the **Unassigned files** filter finds items that still need identifying.

</details>

<a name="ai-en"></a>

### 04 · Optional AI assistance

Open **Sources → Catalogue → Read a document with AI** to work from a photograph of a register entry or a PDF. The model can identify people, events and relationships. Atlas compares the names, dates and places **on your device** and shows possible matches and conflicts. You decide which profiles to update, which people to add and which relationships to keep.

> **What leaves the device?** When you choose **Send document**, Atlas sends the entire selected file to the configured provider, including every page and the file’s metadata. Prepare just the pages you need. Atlas keeps the family tree on your device during matching. The project changes only after you choose **Save changes**.

<details>
<summary><strong>Set up a provider and review a document</strong></summary>

1. In **Settings → Optional assistant → AI provider**, choose Google Gemini, OpenAI (ChatGPT), Anthropic Claude or a custom server compatible with OpenAI Chat Completions. Cloud providers require internet access and an API key. API charges may apply.
2. Use **Choose model** and **Set or replace API key**, then **Test connection**. The test checks access without sending a document. Atlas stores keys separately for each provider or custom server address in the device’s secure storage. **Remove key** deletes the selected key.
3. For a custom server, enter a trusted HTTPS base URL including the API path. Omit credentials, query parameters and fragments. HTTP is allowed only on the same device via a loopback address. The server must list the selected model. A key is optional if the server allows it.
4. Choose a JPEG, PNG, WebP or PDF up to **14 MiB** from your device or **Sources**. On a phone you can also take a photo. Atlas limits images sent to Claude to **7.5 MB**. Check that the selected model and server support the file type. Use **View document** before sending.
5. In **Review document**, check the source and compare each person with up to four suggested profiles. Other options are **Find person**, **New person** and **Skip**. Select at least one person and use each existing profile only once.
6. Use **View original** to check dates, transcriptions and events, including any preselected ones. Edit mistakes with the pencil. Confirm each family relationship after choosing both people. If you change a selection, confirm its links again.
7. In **Preview changes**, check for possible duplicates, conflicts and skipped entries. Atlas can refine a birth or death year with an exact date in the same year. Saving links the document to the source and selected profiles and adds citations to accepted events. If the project has changed in the meantime, reopen the document against the current tree.

</details>

<details>
<summary><strong>Translate a transcription or review a JSON proposal</strong></summary>

With a project open, use **Settings → Optional assistant → Translate selected record** to send a transcription. Compare the translation with the original, edit it and choose **Save for review** to keep both versions in the research log.

On a profile, **Copy for AI** puts the profile and instructions on the clipboard. Review the text before sharing it with another service. It can include relatives, notes, sources and filenames. Return to the same profile, select **Paste proposed changes** and check the JSON proposal against the original before choosing **Save change**.

</details>

<a name="data-en"></a>

### 05 · Transfer and backups

Use **Projects → Back up current project** to keep a complete copy. Save each project separately, outside the device. **Restore from backup** creates an independent project. Changes do not sync automatically between copies.

| Format | Best for | What travels with it |
| --- | --- | --- |
| `.atlas` | Backup or transfer between devices | The tree, sources, citations, research log, portraits, crops and all attachments. The uncompressed database can be up to 10 GiB. |
| GEDCOM 7 or 5.5.1 (`.ged`) | Exchange with other genealogy apps | Genealogy records and links to external files. Other apps may ignore the custom extensions for portraits and crops. |
| GEDZIP 7 | Exchange with media | GEDCOM and files from Sources, up to 1 GiB uncompressed. Only `.atlas` carries the research log and its attachments. |
| PDF | Print or share a chart | The whole family tree on one page, even if a filter is active. |

<details>
<summary><strong>Import another tree and check the transfer</strong></summary>

- In **Projects → Import GEDCOM or GEDZIP**, choose a `.ged`, `.gdz`, `.gedzip` or `.gdz.zip` file. Atlas reads GEDCOM 5.5.1 and 7.x in UTF-8. For external photo references, use **Select matching files** or **Continue without attachments**.
- **Native Strom project** accepts Strom JSON v11 or a Strom Showcase file with an embedded GEDCOM tree.
- Check **Transfer preview** for record counts, missing attachments and unsupported data. **Create new project** keeps the import separate. If a family link is marked as disproven, Atlas omits that link and records it in **Research log → Disproven family link**.
- For export, choose **Projects → Export family tree**. Pick the GEDCOM version the other app supports, or choose **GEDZIP 7 with attachments**. Keep enough free space for temporary files when creating a backup.

</details>

<a name="help-en"></a>

### 06 · In-app help

**Settings → About → Feature guide** opens 74 topics in eight chapters, even offline with no project open. Press **Ctrl+F** on Windows or **Cmd+F** on macOS and enter words in any order. Search ignores accents. The same shortcut finds a person in the tree or an attachment in **All files**. Switch from Czech to English under **Nastavení → Jazyk → English**.

<a name="tech-en"></a>

### Technical notes

The app uses **Flutter and Dart**. Each project has its own SQLite database (`.atlasdb`). Before saving, Atlas checks the project revision to detect edits made since you loaded it.

| Component | Implementation |
| --- | --- |
| [Project storage](lib/store.dart) | The `project` table holds the JSON document and revision. The `media` table stores attachment bytes by SHA-256 hash. A transaction writes both and rejects stale revisions. |
| [Backup and restore](lib/backup.dart) | An `.atlas` backup is a ZIP archive containing `project.sqlite` and `manifest.json`. Restore verifies the snapshot’s SHA-256 checksum before accepting it. |
| [Tree layout](lib/tree_layout.dart) and [fan chart](lib/tree_fan.dart) | The two views use different layouts over the same [family data](lib/model.dart). [Ancestry traversal](lib/tree_ancestry.dart) supplies the direct lines. |
| [Document matching](lib/record_matching.dart) and [import](lib/record_import.dart) | Atlas ranks possible matches locally and builds the preview on a copy of the project. The confirmed draft and its attachments are saved together. |

<details>
<summary><strong>Windows command line and JSON interface</strong></summary>

Open PowerShell in `agent\bin` inside the extracted Windows package. These commands show the available operations and list local projects without changing them.

```powershell
.\atlas.exe --help
.\atlas.exe describe
.\atlas.exe projects
```

This example searches for the year 1877, lists up to four generations of ancestors and reads a profile. Replace `PROJECT_ID` and `PERSON_ID` with IDs returned by the preceding queries. If you have several data folders, put `--root DIRECTORY` before the command.

```powershell
.\atlas.exe search PROJECT_ID "1877"
.\atlas.exe ancestors PROJECT_ID PERSON_ID --depth 4
.\atlas.exe person PROJECT_ID PERSON_ID
```

The [CLI](bin/atlas.dart) accepts a UTF-8 JSON request on standard input via `query -`. The `person` response includes a proposal template. Use `preview proposal.json` to validate one change or a batch of up to 25 changes without writing. Only `apply proposal.json` saves the batch, in a single transaction, if every change is valid and the revision still matches. See the [command definitions](lib/agent_commands.dart).

</details>

<details>
<summary><strong>Build from source and run the tests</strong></summary>

Extract **Code → Download ZIP** or clone the repository. Open a terminal in the folder containing [pubspec.yaml](pubspec.yaml). The project specifies Dart `^3.13.0`. The [macOS workflow](.github/workflows/macos.yml) uses Flutter 3.47.9. The first dependency download needs an internet connection.

```sh
flutter doctor
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

| Target | Tools | Run |
| --- | --- | --- |
| Windows | Visual Studio with Desktop development with C++ | `flutter run -d windows` |
| macOS | A Mac with Xcode and its command line tools | `flutter run -d macos` |
| Android | Android SDK, JDK 17 and an emulator or device with USB debugging enabled | `flutter devices`, then `flutter run -d ID` |

On Windows, if the build path or plugin symlinks cause problems, run [Stage-WindowsBuild.ps1](tool/Stage-WindowsBuild.ps1) from PowerShell with a separate, empty ASCII-only destination outside the repository. Use its `-Destination` option to specify the folder, then run Flutter in that copy. If you already use Atlas on your phone, try your first Android build in an emulator. The Windows CLI integration tests expect the extracted release under `release/2.0.0/Windows/` and skip when `agent/bin/atlas.exe` is missing.

</details>

<a name="get-en"></a>

### Download and run

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Extract the entire ZIP and run `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Extract the ZIP and move **Family Atlas.app** to Applications. This build is signed ad hoc and has not been notarized by Apple.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Download the APK to your device and open it to install the app.

> **Before updating**, back up each project. If you plan to open a project in 1.15.4 or earlier, keep a full `.atlas` backup made in 2.0.0. Saving in an older version clears portrait selections and crops. The original photos remain attached.

You may download, install and use the released program free of charge for personal and professional purposes, including commercial work. This permission excludes modification and redistribution. All other rights are reserved. Third-party components retain their own licenses.

[Third-party notices](NOTICE) · [↑ English](#guide-en) · [Česky ↓](#guide-cs)

---

<a name="guide-cs"></a>

## Česky

**Rodinný atlas** je genealogický program pro **Windows, macOS a Android**. Sestavte rodokmen, sledujte vybranou rodovou linii a z karty osoby se vraťte až k zápisu v matrice, který dokládá datum narození. Rodokmen, prameny, badatelský deník i přílohy máte v jednom projektu na svém zařízení. Aplikace funguje offline v češtině i angličtině.

<!-- jpml-release-cs -->
### Co je nového ve verzi 2.0.0

- Nový vějíř zobrazuje až deset generací předků a v obou zobrazeních můžete sledovat otcovskou nebo mateřskou linii.
- Každé osobě můžete nastavit portrét a ze společné rodinné fotografie vybrat pro každou z nich jiný výřez.
- Z karty osoby můžete přejít přímo na karty příbuzných a přidat sourozence i bez znalosti rodičů.
- Životní události se zobrazují chronologicky a u každé můžete samostatně rozbalit citace a související přílohy.
- Volitelná asistence nově podporuje vedle Google Gemini také OpenAI, Anthropic Claude a kompatibilní vlastní servery.
- AI dokáže z obrázků a dokumentů PDF vyčíst osoby, události a rodinné vazby, které před uložením sami zkontrolujete.
<!-- /jpml-release-cs -->

[Rodokmen](#tree-cs) · [Karta osoby](#profile-cs) · [Prameny](#sources-cs) · [AI](#ai-cs) · [Zálohy](#data-cs) · [Nápověda](#help-cs) · [Technické informace](#tech-cs) · [Stažení](#get-cs)

<a name="tree-cs"></a>

### 01 · Rodokmen

Na liště nad rodokmenem přepínáte mezi zobrazeními **Strom** a **Vějíř**. Na telefonu s Androidem najdete obě volby po přidání první osoby pod ikonou posuvníků v nabídce **Možnosti rodokmenu**.

![Celý strom s portréty, iniciálami, roky života a rodinnými vazbami](assets/cs/tree.png)

| Co chcete zobrazit | Jak na to |
| --- | --- |
| Celou rodinu | **Celý strom** zahrnuje partnery, sourozence, potomky i dosud nepropojené osoby. S volbou **Ztlumit zemřelé** snáz najdete žijící příbuzné. |
| Až deset generací předků | Zvolte **Vějíř**. První prstenec patří rodičům, druhý prarodičům. Přes **Generace předků** nastavíte jeden až deset prstenců. Klepnutím na výseč přesunete předka do středu. |
| Přímou linii ve stromu i ve vějíři | **Otcovská linie** vede od otce k jeho otci a dál. **Mateřská linie** vede od matky k její matce a dál. Dalším klepnutím na aktivní tlačítko filtr vypnete. |
| Rodinu jednoho člověka | Klepněte na jméno ve stromu nebo zvolte **Větev osoby**. Uvidíte nejbližší rodinu, předky a potomky. Rozbalit můžete i další větev, například předky partnera. |
| Příjmení napříč rodinami | Zvolte **Podle příjmení**, vyberte jednu nebo více podob příjmení a klepněte na **Zobrazit**. Atlas porovnává i rodná příjmení. |
| Příbuznost dvou lidí | Na kartě první osoby zvolte **Příbuzenská cesta** a vyberte druhou osobu. Atlas najde nejkratší cestu po zaznamenaných rodinných vazbách. |

[Porovnat strom a vějíř](https://jpml.blog/rodinny-atlas/#obrazovky) · [Vyzkoušet přepínání otcovské a mateřské linie](https://jpml.blog/rodinny-atlas/#vejir)

<details>
<summary><strong>Jak založit rodokmen, rozbalit větev a vytisknout celý strom</strong></summary>

1. V části **Projekty** klepněte na **+** u nadpisu **Místní projekty**, zadejte název a uložte ho. Hotový rodokmen můžete také [importovat](#data-cs).
2. V části **Rodokmen** zvolte **Přidat osobu**. Stačí zadat jméno nebo příjmení. Pokud z data narození znáte jen rok, zapište rok.
3. V části **Osoby** otevřete kartu uložené osoby a přidejte příbuzné v oddílu **Rodina**. Vraťte se do stromu a klepnutím na jméno zobrazte větev vybrané osoby.

![Větev vybrané osoby s rodiči, partnery a potomky](assets/cs/branch.png)

V malém přehledu stromu přeskočíte na vzdálenou větev. Šipka **Zpět** obnoví předchozí pohled i přiblížení. Volbou **Najít osobu** změníte výchozího člověka. Ve vějíři a při sledování přímé linie se v nabídce telefonu místo **Větev osoby** zobrazí **Výchozí osoba**.

Pokud jste nikoho nevybrali, Atlas otevře vějíř u člověka s největším počtem známých generací předků. Na počítači zpočátku zobrazí nejvýše pět generací, na telefonu s Androidem dvě. Znaménko **+** u počtu generací upozorňuje na další známé předky. Společný předek se může objevit v několika větvích, ale do počtu osob se započítá jen jednou.

U obou přímých linií Atlas vychází ze zapsaného pohlaví rodičů a zahrnuje i osvojení. Rodiče s neuvedeným pohlavím uvidíte ve vějíři po vypnutí filtru.

Volba **Uložit celý rodokmen jako PDF** umístí všechny osoby na jedinou stránku i při zapnutém filtru. Nad jmény budou v PDF vždy iniciály, i když mají lidé na kartách portréty. Před sdílením si prohlédněte celou stránku.

</details>

<a name="profile-cs"></a>

### 02 · Karta osoby

Klepněte na **i** na kartičce ve stromu nebo na člověka uprostřed vějíře. Na kartě najdete části **Rodina**, **Životní události**, **Poznámka nebo vzpomínka** a **Fotografie a dokumenty**. Klepnutím na jméno příbuzného otevřete jeho kartu. Šipkou **Zpět** se vracíte po jednotlivých kartách, křížkem rovnou na původní místo v rodokmenu nebo seznamu.

<p align="center">
  <img src="assets/cs/profile.png" alt="Karta osoby s rodinnými vazbami a začátkem časové osy v úzkém zobrazení" width="34%">
  <img src="assets/cs/photo.png" alt="Rodinná ilustrace v prohlížeči příloh s ovládáním přiblížení" width="34%">
</p>

**Jedna rodinná fotografie, několik portrétů.** Klepněte na iniciály s fotoaparátem, vyberte snímek a přibližte ho. Přetažením umístěte obličej doprostřed kruhu. Každému příbuznému můžete uložit jiný výřez. Portrét se zobrazí na kartě i nad jménem ve stromu. Původní fotografie zůstane celá.

<details>
<summary><strong>Jak propojit příbuzné, zapsat událost a použít snímek na více kartách</strong></summary>

- V části **Rodina** najdete zleva doprava šest ikon pro volby **Propojit rodinu**, **Příbuzenská cesta**, **Přidat rodiče**, **Přidat partnera**, **Přidat sourozence** a **Přidat dítě**. Název zobrazíte najetím myší nebo podržením na telefonu.
- Vyberte osobu z rodokmenu nebo zvolte **Založit novou osobu**. Mezi rodičem a dítětem můžete zaznamenat biologický vztah, osvojení, pěstounství či jiný vztah. Sourozence lze propojit i bez známých rodičů. Volbu **Převzít rodiče sourozenců** použijte jen tehdy, když máte společné rodiče doložené.
- Pokud už mají členové rodiny vlastní karty, volbou **Propojit rodinu** přiřadíte rodičům více dětí najednou. Stávající vztahy zkontrolujete v části **Podrobnosti a úpravy vazeb**. Znáte-li jen jednoho rodiče, můžete zapsat samostatnou rodičovskou vazbu.
- Přes **+** u nadpisu **Životní události** přidejte narození, bydliště, povolání nebo jinou událost. Atlas řadí události podle známých dat. Narození bez data je na začátku, další nedatované události najdete před úmrtím a pohřbem. Rodinné vyprávění uložte přes **Upravit → Poznámka nebo vzpomínka**.
- V části **Fotografie a dokumenty** zvolte **Nahrát soubor** a na dalších kartách **Vybrat z Pramenů**. Telefon nabízí také volbu **Vyfotit**. Na široké kartě se soubory zobrazí pod kratším ze dvou sloupců.
- Pro portrét můžete použít JPG, PNG, GIF, WebP nebo BMP. Posuvníkem přiblížíte fotografii až pětkrát. Volbou **Obnovit výřez** začnete znovu. Po klepnutí na uložený portrét můžete zvolit **Upravit výřez** nebo **Zobrazit iniciály**. Snímek zůstane v přílohách.

</details>

<a name="sources-cs"></a>

### 03 · Prameny a badatelský deník

Matrika je **pramen**. Odkaz na „snímek 42, zápis 7“ je **citace**. Když citaci připojíte k narození nebo sňatku, můžete se z události kdykoli vrátit ke konkrétnímu zápisu.

1. V části **Prameny → Katalog → Přidat pramen** uveďte název matriky, archiv a signaturu.
2. Zvolte **Přidat citaci**. Zapište stránku nebo číslo snímku, přepis a odkaz. Vlastní výklad uložte do poznámky.
3. Na kartě osoby zvolte u události **Připojit citaci**. Knížka ukazuje počet citací a sponka počet souborů. Oba seznamy můžete rozbalit samostatně i současně.

V **Badatelském deníku** evidujte i neúspěšná pátrání. Poznamenejte si, které roky a stránky jste prošli a kde chcete hledat příště. Zápis můžete označit jako **K ověření**, **Ověřeno** nebo **Bez nálezu**. Když najdete novou stopu, uzavřené pátrání znovu otevřete.

<details>
<summary><strong>Jak dohledat přílohu a zjistit, proč se zobrazuje u události</strong></summary>

Pod sponkou najdete soubory z citací události a jejich pramenů. Označení **Soubor celého pramene** znamená, že doklad patří například k celé matrice. Soubor přiřazený pouze osobě zůstane v části **Fotografie a dokumenty**. Klepnutím na název soubor otevřete, šipkami můžete procházet další přílohy události.

Část **Všechny soubory** prohledává soubory z Pramenů i přílohy deníku. Zadat můžete několik slov v libovolném pořadí, třeba příjmení a obec. V části **Prameny → Soubory** najdete přes filtr **Nepřiřazené** i snímky, u kterých zatím nevíte, kam patří.

</details>

<a name="ai-cs"></a>

### 04 · Volitelná asistence AI

V části **Prameny → Katalog → Přečíst doklad pomocí AI** vyberte fotografii matričního zápisu nebo PDF. Model může rozpoznat osoby, události a rodinné vazby. Atlas porovná jména, data a místa s rodokmenem **přímo ve vašem zařízení** a ukáže možné shody i rozpory. Vy rozhodnete, které karty doplníte, koho založíte jako novou osobu a které vztahy potvrdíte.

> **Co se odesílá?** Volbou **Odeslat doklad** předáte vybranému poskytovateli celý soubor včetně všech stran a metadat. Z vícestránkové matriky si proto připravte jen potřebné strany. Rodokmen při porovnávání zůstává v zařízení. Do projektu se změny zapíšou až po volbě **Uložit změny**.

<details>
<summary><strong>Jak nastavit poskytovatele a zkontrolovat přečtený doklad</strong></summary>

1. V části **Nastavení → Volitelná asistence → Poskytovatel AI** vyberte Google Gemini, OpenAI (ChatGPT), Anthropic Claude nebo vlastní server kompatibilní s OpenAI Chat Completions. Cloudové služby vyžadují internet a vlastní API klíč. Použití API může být zpoplatněné.
2. Zvolte **Vybrat model**, potom **Vložit nebo změnit API klíč** a **Otestovat připojení**. Test ověří přístup k modelu bez odeslání dokladu. Klíče pro jednotlivé poskytovatele a adresy vlastních serverů ukládá Atlas odděleně v chráněném úložišti zařízení. Aktuální klíč smažete volbou **Odebrat klíč**.
3. U vlastního serveru zadejte důvěryhodnou základní adresu HTTPS včetně cesty API. Vynechte přihlašovací údaje, parametry dotazu i fragment za znakem `#`. HTTP lze použít jen pro místní adresu na stejném zařízení, například `localhost`. Server musí nabízet zvolený model. Pokud klíč nevyžaduje, můžete ho vynechat.
4. Ze zařízení nebo z Pramenů vyberte JPEG, PNG, WebP nebo PDF do **14 MiB**. Na telefonu můžete doklad i vyfotit. U obrázků odesílaných službě Claude uplatňuje Atlas limit **7,5 MB**. Ověřte podporu formátu u modelu i serveru a před odesláním zvolte **Zobrazit doklad**.
5. V okně **Kontrola dokladu** zkontrolujte pramen. U každé osoby porovnejte až čtyři navržené shody. Můžete také zvolit **Najít osobu**, **Nová osoba** nebo **Vynechat**. Vyberte alespoň jednu osobu a každou stávající kartu použijte jen jednou.
6. Přes **Zobrazit originál** ověřte data, přepisy i předem zaškrtnuté události. Chyby opravte tužkou. Vazbu potvrďte až po výběru obou lidí. Když výběr osoby změníte, potvrďte její vazby znovu.
7. Přes **Náhled změn** prověřte případné duplicity, rozpory a vynechané záznamy. Atlas může upřesnit rok narození či úmrtí úplným datem ze stejného roku. Při uložení připojí doklad k prameni a vybraným kartám a doplní citace k přijatým událostem. Pokud se projekt během kontroly změnil, otevřete doklad znovu nad aktuálním rodokmenem.

</details>

<details>
<summary><strong>Jak přeložit zápis nebo zkontrolovat návrh ve formátu JSON</strong></summary>

V otevřeném projektu zvolte **Nastavení → Volitelná asistence → Přeložit vybraný zápis**. Vložte přepis a po kontrole ho odešlete. Překlad porovnejte s originálem, opravte případné chyby a přes **Uložit k ověření** uložte obě znění do badatelského deníku.

Volbou **Kopírovat pro AI** zkopírujete do schránky údaje z karty osoby i zadání. Před sdílením s jinou službou text zkontrolujte. Může obsahovat údaje o příbuzných, poznámky, prameny a názvy příloh. Na stejné kartě pak zvolte **Vložit návrh změn**, porovnejte návrh ve formátu JSON s dokladem a až poté zvolte **Uložit změnu**.

</details>

<a name="data-cs"></a>

### 05 · Přenos a zálohy

Úplnou kopii vytvoříte přes **Projekty → Zálohovat aktuální projekt**. Každý projekt zálohujte zvlášť a kopii uložte mimo zařízení. Volba **Obnovit ze zálohy** vytvoří samostatný projekt. Změny mezi kopiemi se automaticky nesynchronizují.

| Formát | Kdy ho použít | Co přenese |
| --- | --- | --- |
| `.atlas` | Záloha nebo přechod na jiné zařízení | Rodokmen, prameny, citace, badatelský deník, portréty, výřezy i všechny přílohy. Rozbalená databáze může mít až 10 GiB. |
| GEDCOM 7 nebo 5.5.1 (`.ged`) | Výměna dat s jiným genealogickým programem | Genealogické záznamy a odkazy na externí soubory. Vlastní rozšíření Atlasu pro portréty a výřezy nemusí jiné programy přečíst. |
| GEDZIP 7 | Výměna dat včetně souborů | GEDCOM a soubory z Pramenů, nejvýše 1 GiB po rozbalení. Badatelský deník a jeho přílohy přenese pouze `.atlas`. |
| PDF | Tisk nebo sdílení přehledu | Celý rodokmen na jediné stránce i při zapnutém filtru. |

<details>
<summary><strong>Jak importovat rodokmen a ověřit výsledek přenosu</strong></summary>

- V části **Projekty → Importovat GEDCOM nebo GEDZIP** vyberte soubor `.ged`, `.gdz`, `.gedzip` nebo `.gdz.zip`. Atlas čte GEDCOM 5.5.1 a 7.x v kódování UTF-8. U odkazů na externí fotografie zvolte **Vybrat odpovídající soubory** nebo **Pokračovat bez příloh**.
- Volba **Nativní projekt Strom** přijímá soubory ve formátu Strom JSON v11 nebo Strom Showcase s vloženým rodokmenem GEDCOM.
- V okně **Náhled přenosu** zkontrolujte počty záznamů, chybějící přílohy a nepřevedené údaje. Volbou **Vytvořit nový projekt** otevřete rodokmen samostatně. Pokud je vazba dítěte na rodinu označena jako vyvrácená, Atlas ji vynechá a v badatelském deníku o ní založí zápis **Vyvrácená vazba na rodinu**.
- Pro výstup zvolte **Projekty → Exportovat rodokmen**. Vyberte verzi GEDCOM podle cílové aplikace nebo **GEDZIP 7 s přílohami**. Při zálohování počítejte také s místem na dočasné soubory.

</details>

<a name="help-cs"></a>

### 06 · Nápověda v aplikaci

V části **Nastavení → O aplikaci → Popis funkcí** najdete 74 témat v osmi kapitolách. Nápověda funguje i bez internetu a bez otevřeného projektu. Stiskněte **Ctrl+F** ve Windows nebo **Cmd+F** na Macu. Zadat můžete více slov v libovolném pořadí a bez diakritiky, například „zaloha“ nebo „prijmeni“. Stejnou zkratkou vyhledáte v rodokmenu osobu a ve **Všech souborech** přílohu. Jazyk přepnete v části **Nastavení → Jazyk**.

<a name="tech-cs"></a>

### Technické informace

Aplikace využívá **Flutter a Dart**. Každý projekt má vlastní databázi SQLite (`.atlasdb`). Číslo revize umožňuje při ukládání ověřit, že se projekt od načtení nezměnil.

| Součást | Jak funguje |
| --- | --- |
| [Úložiště projektu](lib/store.dart) | Tabulka `project` obsahuje data ve formátu JSON a číslo revize. Tabulka `media` ukládá obsah příloh podle otisku SHA-256. Atlas zapisuje změny do obou tabulek v jedné transakci. Při neshodě revizí zápis odmítne. |
| [Záloha a obnova](lib/backup.dart) | Soubor `.atlas` je archiv ZIP s databází `project.sqlite` a souborem `manifest.json`. Při obnově Atlas ověří kontrolní součet SHA-256 uložené databáze. |
| [Rozložení stromu](lib/tree_layout.dart) a [vějíř](lib/tree_fan.dart) | Oba pohledy pracují se stejnými [rodinnými údaji](lib/model.dart). Pro přímé linie využívají [procházení vazeb mezi rodiči a dětmi](lib/tree_ancestry.dart). |
| [Porovnání osob](lib/record_matching.dart) a [import dokladu](lib/record_import.dart) | Atlas seřadí možné shody přímo v zařízení a náhled změn připraví na kopii projektu. Potvrzené údaje a přílohy uloží společně. |

<details>
<summary><strong>Příkazový řádek pro Windows a rozhraní JSON</strong></summary>

V rozbaleném balíčku pro Windows otevřete PowerShell ve složce `agent\bin`. Následující příkazy zobrazí nápovědu, popis rozhraní a seznam místních projektů. Data se přitom nemění.

```powershell
.\atlas.exe --help
.\atlas.exe describe
.\atlas.exe projects
```

Ukázka vyhledá rok 1877, vypíše až čtyři generace předků a načte kartu osoby. Místo `PROJECT_ID` a `PERSON_ID` dosaďte identifikátory z předchozích výsledků. Máte-li více složek s projekty, zadejte před příkaz volbu `--root ADRESÁŘ`.

```powershell
.\atlas.exe search PROJECT_ID "1877"
.\atlas.exe ancestors PROJECT_ID PERSON_ID --depth 4
.\atlas.exe person PROJECT_ID PERSON_ID
```

[Nástroj pro příkazový řádek](bin/atlas.dart) přijímá přes `query -` dotaz ve formátu JSON v kódování UTF-8 ze standardního vstupu. Výstup příkazu `person` obsahuje i šablonu návrhu. Příkaz `preview navrh.json` zkontroluje návrh nebo dávku až 25 změn bez zápisu. Teprve `apply navrh.json` uloží celou dávku v jedné transakci, pokud jsou všechny změny platné a souhlasí revize projektu. Podrobnosti najdete v [definicích příkazů](lib/agent_commands.dart).

</details>

<details>
<summary><strong>Sestavení ze zdrojů a spuštění testů</strong></summary>

Naklonujte repozitář nebo přes **Code → Download ZIP** stáhněte a rozbalte zdroje. Otevřete terminál ve složce se souborem [pubspec.yaml](pubspec.yaml). Projekt požaduje Dart `^3.13.0`. [Automatické sestavení pro macOS](.github/workflows/macos.yml) používá Flutter 3.47.9. Při prvním stažení závislostí potřebujete internet.

```sh
flutter doctor
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

| Systém | Potřebné nástroje | Spuštění |
| --- | --- | --- |
| Windows | Visual Studio se sadou nástrojů pro vývoj desktopových aplikací v C++ | `flutter run -d windows` |
| macOS | Mac s Xcodem a nástroji příkazového řádku | `flutter run -d macos` |
| Android | Android SDK, JDK 17 a emulátor nebo telefon s povoleným laděním USB | `flutter devices` a potom `flutter run -d ID` |

Pokud ve Windows narazíte na potíže s cestou nebo symbolickými odkazy, spusťte v PowerShellu [Stage-WindowsBuild.ps1](tool/Stage-WindowsBuild.ps1). Parametrem `-Destination` vyberte prázdnou složku mimo repozitář s cestou bez diakritiky. V této kopii spusťte příkazy Flutteru. Pokud už máte Atlas na telefonu, první sestavení pro Android raději vyzkoušejte v emulátoru. Integrační testy příkazového řádku očekávají rozbalený balíček pro Windows ve složce `release/2.0.0/Windows/`. Když soubor `agent/bin/atlas.exe` chybí, tyto testy se přeskočí.

</details>

<a name="get-cs"></a>

### Stažení a spuštění

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Rozbalte celý ZIP a spusťte `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Rozbalte ZIP a přetáhněte **Family Atlas.app** do složky Aplikace. Balíček má podpis ad hoc a neprošel notarizací u Applu.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Stáhněte APK do zařízení a otevřete ho pro instalaci.

> **Před aktualizací** zazálohujte každý projekt. Pokud ho chcete otevřít ve verzi 1.15.4 nebo starší, uložte si ve verzi 2.0.0 úplnou zálohu `.atlas`. Při uložení ve starší verzi se ztratí výběr portrétů a jejich výřezy. Původní fotografie zůstanou v přílohách.

Vydaný program si můžete zdarma stáhnout, nainstalovat a používat pro osobní i pracovní účely včetně komerční práce. Povolení nezahrnuje úpravy ani další šíření programu. Ostatní práva zůstávají vyhrazena. Pro součásti třetích stran platí jejich vlastní licence.

[Oznámení k součástem třetích stran](NOTICE) · [↑ English](#guide-en) · [↑ Česky](#guide-cs)

---

jiriproucil <j.proucil@gmail.com>

# Family Atlas / Rodinný atlas

[English](#guide-en) · [Česky](#guide-cs) · [JPml.blog](https://jpml.blog/rodinny-atlas/)

<a name="guide-en"></a>

## English

Start with a family photograph. Name the people you recognize and connect them in a family tree. When you find an entry in a parish register, add a citation and use the research log to keep track of questions you still need to answer.

<!-- jpml-release-en -->
### What's new in 2.0.0

- The new fan chart shows up to ten generations of ancestors, with paternal and maternal line filters available in both views.
- You can set a portrait for each person and crop the same family photo differently for each relative.
- You can open relatives directly from a profile and add siblings even when their parents are unknown.
- Life events appear in chronological order with separate lists of citations and related files.
- The optional assistant now supports OpenAI, Anthropic Claude and compatible custom servers alongside Google Gemini.
- AI can extract people, events and relationships from images and PDF documents for you to review before saving.
<!-- /jpml-release-en -->

Family Atlas stores projects on your device. You can edit, browse and export a tree offline. To switch from Czech to English, open **Nastavení → Jazyk** and choose **English**. On narrow screens or with larger text, the **Language** and **Theme** menus appear below their labels when space is limited.

The tree logo appears above the menu, in **Settings → About** and on the **Licenses** screen. Its color adapts to the background. Open **About** to check the version or select **Licenses** to view third-party licenses. When space is limited, **Licenses** appears below the version number. On Android, the app icon also supports themed icons on compatible devices.

For step-by-step instructions, open **Settings → About → Feature guide**. The guide is available in English and Czech, even offline or without an open project. Its eight chapters cover everything from creating your first tree to backing up a project. On a wide screen, select a chapter on the left. On a narrow screen, tap a chapter to expand it.

Use **Search the guide** to find topics across all chapters. Press **Ctrl+F** on Windows or **Cmd+F** on macOS to focus the search field and select any existing query. You can enter several words in any order and omit accents. Try “backup” or “surname”. Choose **Clear search** to return to the chapters you were reading. Use the arrow at the top left to return to **Settings**.

![The complete tree of the fictional Novotný family in Family Atlas](assets/en/tree.png)

*The sample project shows all 17 people. Choose **By surname** to follow just the Novotný family name.*

If you edit a record while the surname filter is active, the view adjusts to keep all matching people visible if they previously fit on screen. If you have zoomed in, the tree keeps the card you were reading in place at the same zoom level as long as it still matches the filter.

### Download and run

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Extract the entire ZIP and run `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Extract the ZIP and move **Family Atlas.app** to Applications. This build is signed ad hoc and has not been notarized by Apple.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Download the APK to your device and open it to install the app.

Save a full project backup before updating.

Before opening this project in version 1.15.4 or earlier, save a full `.atlas` backup in version 2.0.0. Saving in an older version clears portrait selections and crops. The original photos remain attached.

You may download, install and use the released program free of charge for personal and professional purposes, including commercial work. This permission excludes modification and redistribution. All other rights are reserved. Third-party components retain their own licenses.

### Build and run the app

1. On GitHub, choose **Code → Download ZIP** and extract the archive. Open a terminal in the folder containing `pubspec.yaml`.
2. Install [Flutter](https://docs.flutter.dev/get-started/install) and the tools for your platform listed below. The first build needs an internet connection to download dependencies.
3. Run `flutter doctor` and resolve any issues it reports for your chosen platform. Run `flutter pub get`, then use the command in the last column.

| Platform | What you need | Build and run |
| --- | --- | --- |
| Windows | Visual Studio with the **Desktop development with C++** workload | `flutter run -d windows` |
| macOS | A Mac with Xcode and its command line tools | `flutter run -d macos` |
| Android | Android Studio with the Android SDK, JDK 17 and a running emulator or a phone with USB debugging enabled | Run `flutter devices`, then replace `ID` in `flutter run -d ID` with the device identifier. |

If Flutter reports `Building with plugins requires symlink support` on Windows, enable Developer Mode in Windows Settings and repeat the command.

If Family Atlas is already on your phone, try your first build in an emulator. Save a full project backup outside the device before changing an existing installation.

### Create your first tree and save a PDF

1. On first launch, explore the fictional Novotný family. To start your own tree, open **Projects** and select **+** next to **Local projects**. Name the project and select **Save**.
2. In **Family tree**, select **Add person**. Enter a given name or surname. If you only know the year of birth, enter the year. Save the record.
3. Open the person's profile in **People**. Under **Family**, choose **Add parent**, **Add partner**, **Add sibling** or **Add child**. Hover over an icon or long press it on a phone to see its name. Select someone already in the tree or choose **Create a person**. You can add a sibling without knowing their parents. Select **Use siblings’ parents** only when you have evidence that they share those parents. Linking existing siblings preserves their recorded parents. Adding a person also leaves a sibling’s existing family with unnamed parents intact, including an adoptive family.
4. Return to **Family tree** and select **Whole tree**. To print a copy, select **Save whole tree as PDF** and choose where to save the file. On Android phones, both commands are under **Tree options**. The PDF includes everyone on one page even when a filter is active. It always shows initials above each name, including for people with portraits.

On an Android phone, once the tree contains at least one person, tap the sliders icon to open **Tree options**. Switch between **Tree** and **Fan** here. On a computer, use the toolbar above the chart.

Choose **Fan** to explore the ancestors of the selected person. If nobody is selected, Atlas starts with the person who has the most known generations of ancestors. The first ring shows parents and the next shows grandparents. Select an ancestor to move them to the center, then select the center to open their profile. A shared ancestor can appear in more than one branch, but the count includes each person only once.

When at least one ancestor is visible, use **Ancestor generations** at the bottom left to set a limit of one to ten generations. In a narrow window, look for the layers icon. The initial limit is five on a computer and two on an Android phone. A **+** beside the count means there are more generations to explore. Zoom in to read names in crowded outer rings.

In either view, **Paternal line** follows fathers and **Maternal line** follows mothers. Both filters use the recorded sex of each parent and include adoptive parents. Select the active filter again to clear it. The unfiltered fan also shows parents whose sex is unknown.

To change the starting person in the fan or a direct line, select the name beside the person count on a computer. On an Android phone, open **Tree options → Starting person**, which replaces **Person branch**. You can also use **Find person**. Selecting a surname returns you to the tree filtered by surname. Use the back arrow to return to a previous view.

In the regular tree, open **Tree options** on your phone. Choose **Person branch** and select a person, or choose **By surname**, select the surnames and tap **Show**. The menu shows how many people match your selection. Choose **Whole tree** to clear the filter or use **Dim deceased** to make living relatives stand out without moving the view.

Once the project has at least two people, choose **Link a family** to connect existing parents and children. On a computer, use the family icon next to the PDF button in the header. You can also link relatives in **People**. On an Android phone, open **Tree options → Link a family** or select **Tree options → Relationship path** to see how two people are related. Tap the text in the header to open **Projects**. Use **Menu** to reach other sections. Android’s Back gesture closes the open menu without leaving the selected branch. The compact layout stays in place when you turn the phone sideways.

![The family tree focused on Anežka Králová, her parents, partners and descendants](assets/en/branch.png)

*Choose **Person branch** to focus on one person and their relatives. For Anežka Králová, 11 of the 17 people remain in view. To see how two people are connected, open a profile, select **Relationship path** and choose the other person.*

If one person is the other’s parent and they also share a parent, **Relationship path** shows both relationships. This can happen through adoption.

To open a profile, select the **i** at the top right of a tree card or the person in the center of the fan. You can also right-click or long press a card or fan segment and choose **Person details**. The arrows at the top left of an expandable tree card let you open or collapse a branch.

Under **Family**, select a relative’s name to open their profile. **Back** takes you through the profiles one at a time. From the first profile, it returns you to your place in the chart or list. **Close** returns there directly. Expand **Relationship details and editing** to inspect or edit family links.

Already have a tree in another app? Choose **Projects → Import GEDCOM or GEDZIP** and select a `.ged`, `.gdz`, `.gedzip` or `.gdz.zip` file. Atlas reads GEDCOM 5.5.1 and 7.x in UTF-8. GEDZIP archives may contain up to 1 GiB of uncompressed data. In **Transfer preview**, check the record counts and warnings about missing attachments or unsupported data. Choose **Create new project** to open the imported tree separately.

If a GEDCOM file marks a child's link to a family as disproven, Family Atlas warns you and leaves that link out of the tree, even if it appears elsewhere in the file. If the child also has separate links to each parent, Atlas keeps those links separate when you reopen the project so the disproven family link is not recreated.

After importing, open **Research log** and look for **Disproven family link**. You can review the people involved, the recorded relationship types and notes from all occurrences of the link, even when only one occurrence marks it as disproven.

If you see **Could not read the entire file.** during import or when adding an attachment, select a complete copy of the file and try again.

### Link one photo to several people

Open the first person's profile and choose **Photos and documents → Upload file**. On a wide profile, this section appears below the shorter column. On a narrow profile, scroll to the bottom. On the next person's profile, select **Choose from Sources** and find the same photo. On a phone, you can also select **Take a photo** directly from a profile.

To give each relative a portrait from the same group photo, select the initials with the camera symbol. Pick an image under **Photos on this profile**, use **Choose from Sources** or choose **Upload photo**. Portraits support JPG, PNG, GIF, WebP and BMP. On a phone, you can also choose **Take a photo**.

Use the slider to zoom up to five times and drag the photo to center the face in the circle. Choose **Reset crop** to start over or **Save** to display the portrait on the profile and above the name in the tree. Repeat for each relative. The original photo stays intact. Select the portrait to **Adjust crop** or **Show initials** without removing the attachment.

<p align="center">
  <img src="assets/en/profile.png" alt="František Novotný’s profile listing his parents, partner and children" width="36%">
  <img src="assets/en/photo.png" alt="The sample family illustration in the attachment viewer" width="36%">
</p>

*In the compact layout, open the illustration from František Novotný’s profile and zoom in to see him with Anežka and Karel. The family is fictional.*

### Trace a fact back to its source

- Open **Sources → Catalogue → Add source** and enter the name of the parish register. Open the saved source, choose **Add citation** and record the page number and entry.
- In **Life events** on a profile, choose **Link citation** beside the relevant event. Events appear in date order without changing their saved order. An undated birth appears first, and other undated life events appear before death and burial.
- Select the book to expand the event’s citations or the paperclip to see files from those citations and their sources. The numbers show how many items each list contains. Both lists can stay open. Select a filename and use the arrows to browse the event’s attachments. **Source file** identifies a document belonging to the whole source. A file attached only to the person stays in **Photos and documents**.
- If you are unsure how to read a name, choose **Research log → New entry** and set the status to **To verify**. Attachments stay with the entry. You can also find them in **All files**. Open an entry to access **Edit entry** and **Delete entry**. On narrow screens with larger text, these controls may appear on separate lines.

### Read or translate records with AI

In **Settings → Optional assistant → AI provider**, choose Google Gemini, OpenAI (ChatGPT), Anthropic Claude or a custom server compatible with OpenAI. Each cloud service requires internet access and its own API key. API charges may apply. Use **Choose model** to enter a model name. For a custom server compatible with OpenAI Chat Completions, enter a trusted HTTPS base URL including the API path. Omit credentials and query parameters. HTTP is also allowed for a server running on the same device. Atlas adds the chat endpoint automatically.

Use **Set or replace API key** to save the key in secure storage on this device. Each provider and each custom server address uses a separate key. Skip this step if your server requires no key. Select **Test connection** to check model access without sending a record. A custom server must list the selected model. Use **Remove key** to delete the current key.

1. Open a project and choose **Sources → Catalogue → Read a document with AI**. In a narrow window, look for the scanner icon. You can also start from **Settings → Optional assistant** or **File options** for a supported document in **Sources → Files**.
2. Choose a JPEG, PNG, WebP or PDF up to 14 MiB from your device or Sources. On a phone, you can also choose **Take a photo**. Claude limits images to 7.5 MB. Check that both the model and server support the format. For a long register, prepare a file containing just the relevant pages.
3. Check the provider and model, then use **View document** to inspect every page. **Send document** sends the entire selected file, including all pages and metadata. Your tree stays on this device. Choose **Cancel** to leave without sending the file. Once analysis starts, **Stop waiting** closes the progress dialog.
4. In **Review document**, check the source title or use **Choose source** to select an existing source. Atlas compares people locally and suggests up to four profiles, showing matches and conflicts. Check names, birth surnames, dates and places. Select a suggestion or choose **Find person**, **New person** or **Skip**. Select at least one person and use each existing profile only once.
5. Use **View original** to verify names, page references, excerpts and events, including those already checked. Use the pencil icons to correct extracted details. For existing profiles, review **Fill missing names and sex**. Check uncertain events individually.
6. Under **Family relationships**, select both people before checking a relationship. Use **Edit relationship** to correct the relationship type, change who the parent is or enter a marriage date. If you change a profile selection, confirm its relationships again.
7. Choose **Preview changes** and check for possible duplicates, conflicting facts and skipped entries. Atlas can refine a recorded birth or death year with an exact date in the same year. Choose **Back to review** to make corrections. **Save changes** links the document to the source and selected profiles and adds citations to accepted events. If the project changed during review, reopen the document with the updated tree.

With a project open, choose **Translate selected record** under **Optional assistant** and paste the transcription. Check the provider, model and selected text before choosing **Send**. Compare the translation with the original, correct any mistakes and choose **Save for review** to keep both versions in the research log. If the response is incomplete, try a shorter passage.

### Back up, transfer or exchange data

GEDCOM and GEDZIP exports preserve explicit confirmation of a marriage alongside its date, including dates written in words. You can also export sources without titles and events without a recorded place.

A GEDCOM file contains references to attachments. To include the files from Sources, choose **GEDZIP 7 with attachments**. The limit is 1 GiB of uncompressed data. Atlas records portrait selections and crops in custom GEDCOM extensions that other apps may ignore. Use a full `.atlas` backup to preserve portraits, their original photos and the research log together.

Choose a destination outside the Atlas database for exported files. If a save fails because storage is full, free up space and try again.

Atlas cannot open or back up a project, or restore a backup, if a required list of people, families, sources, citations, research log entries or attachments is missing. It also stops a save if duplicate attachment records in damaged storage could cause files to be lost. If you encounter either problem, use **Projects → Restore from backup** to restore a complete, undamaged backup as a separate project.

| Goal | What to choose in Projects |
| --- | --- |
| Move a complete project, including the research log and attachments | Select **Back up current project**. Copy the `.atlas` file to the other device and choose **Restore from backup**. This creates a separate copy. Changes do not sync automatically between devices. |
| Continue in another genealogy app | Choose **Export family tree → GEDCOM**. Pick 7 or 5.5.1 to match the receiving app. |
| Include files from Sources | Choose **Export family tree → GEDZIP 7 with attachments**. Only an `.atlas` backup includes the research log and its attachments. |

---

<a name="guide-cs"></a>

## Česky

Začněte jednou rodinnou fotografií. Ke každému, koho na ní poznáte, přidejte jméno a propojte příbuzné v rodokmenu. Když později najdete zápis v matrice, můžete k němu připojit citaci a do badatelského deníku si poznamenat, co zbývá ověřit.

<!-- jpml-release-cs -->
### Co je nového ve verzi 2.0.0

- Nový vějíř zobrazuje až deset generací předků a v obou zobrazeních můžete sledovat otcovskou nebo mateřskou linii.
- Každé osobě můžete nastavit portrét a ze společné rodinné fotografie vybrat pro každou z nich jiný výřez.
- Z karty osoby můžete přejít přímo na karty příbuzných a přidat sourozence i bez znalosti rodičů.
- Životní události se zobrazují chronologicky a u každé můžete samostatně rozbalit citace a související přílohy.
- Volitelná asistence nově podporuje vedle Google Gemini také OpenAI, Anthropic Claude a kompatibilní vlastní servery.
- AI dokáže z obrázků a dokumentů PDF vyčíst osoby, události a rodinné vazby, které před uložením sami zkontrolujete.
<!-- /jpml-release-cs -->

Rodinný atlas ukládá projekty do zařízení. Rodokmen můžete upravovat, procházet i exportovat bez internetu. Jazyk rozhraní přepnete v **Nastavení → Jazyk**. Na úzké obrazovce nebo při zvětšeném písmu se nabídky **Jazyk** a **Vzhled** při nedostatku místa zobrazí pod svými popisky.

Logo stromu najdete nad nabídkou, v části **Nastavení → O aplikaci** a na obrazovce **Licence**. Jeho barva se přizpůsobuje pozadí. V části **O aplikaci** si můžete ověřit číslo verze a tlačítkem **Licence** zobrazit licence součástí třetích stran. Při nedostatku místa se tlačítko **Licence** zobrazí pod číslem verze. Na podporovaných zařízeních s Androidem se ikona aplikace může přizpůsobit také barevnému motivu systému.

Podrobné postupy najdete v části **Nastavení → O aplikaci → Popis funkcí**. Nápověda je dostupná česky i anglicky a funguje i bez internetu nebo otevřeného projektu. V osmi kapitolách vás provede od založení prvního rodokmenu až po zálohování projektu. Na široké obrazovce vyberte kapitolu v seznamu vlevo. Na úzké obrazovce ji rozbalte klepnutím na její název.

V poli **Hledat v nápovědě** můžete prohledávat všechny kapitoly najednou. Klávesovou zkratkou **Ctrl+F** ve Windows nebo **Cmd+F** na Macu přejdete do vyhledávacího pole a označíte dosavadní dotaz. Můžete zadat více slov v libovolném pořadí i bez diakritiky. Zkuste třeba „zaloha“ nebo „prijmeni“. Volbou **Vymazat hledání** se vrátíte k rozečteným kapitolám. Šipkou vlevo nahoře se vrátíte do **Nastavení**.

![Rodinný atlas s celým rodokmenem fiktivní rodiny Novotných](assets/cs/tree.png)

*V ukázkovém projektu uvidíte všech 17 osob. Pomocí volby **Podle příjmení** můžete sledovat třeba jen Novotné.*

Pokud jste před úpravou záznamu viděli všechny osoby odpovídající filtru příjmení, Atlas upraví zobrazení tak, aby se i po změně všechny výsledky vešly na obrazovku. Pokud jste si rodokmen přiblížili, zachová se přiblížení i poloha právě prohlížené karty, pokud nadále odpovídá filtru.

### Stažení a spuštění

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Rozbalte celý ZIP a spusťte `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Rozbalte ZIP a přetáhněte **Family Atlas.app** do složky Aplikace. Balíček má podpis ad hoc a neprošel notarizací u Applu.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Stáhněte APK do zařízení a otevřete ho pro instalaci.

Před aktualizací vytvořte úplnou zálohu projektu.

Před otevřením projektu ve verzi 1.15.4 nebo starší si ve verzi 2.0.0 uložte úplnou zálohu `.atlas`. Při uložení ve starší verzi se ztratí výběr portrétů a jejich výřezy. Původní fotografie zůstanou v přílohách.

Vydaný program si můžete zdarma stáhnout, nainstalovat a používat pro osobní i pracovní účely včetně komerční práce. Povolení nezahrnuje úpravy ani další šíření programu. Ostatní práva zůstávají vyhrazena. Pro součásti třetích stran platí jejich vlastní licence.

### Sestavení a první spuštění

1. Na GitHubu vyberte **Code → Download ZIP** a archiv rozbalte. Otevřete terminál ve složce se souborem `pubspec.yaml`.
2. Nainstalujte [Flutter](https://docs.flutter.dev/get-started/install) a připravte nástroje pro svůj systém podle tabulky. Při prvním sestavení potřebujete připojení ke stažení závislostí.
3. Spusťte `flutter doctor` a vyřešte případné potíže u vybrané platformy. Potom spusťte `flutter pub get` a příkaz z posledního sloupce.

| Platforma | Co připravit | Sestavení a spuštění |
| --- | --- | --- |
| Windows | Visual Studio se sadou nástrojů pro vývoj desktopových aplikací v C++ | `flutter run -d windows` |
| macOS | Mac s Xcodem a nástroji příkazového řádku | `flutter run -d macos` |
| Android | Android Studio s Android SDK, JDK 17 a spuštěný emulátor nebo telefon s povoleným laděním USB | Spusťte `flutter devices`, poté v příkazu `flutter run -d ID` nahraďte `ID` identifikátorem zařízení. |

Pokud Flutter ve Windows ohlásí `Building with plugins requires symlink support`, zapněte v nastavení Windows režim pro vývojáře a spusťte příkaz znovu.

Pokud už v telefonu Atlas používáte, vyzkoušejte první sestavení raději v emulátoru. Před změnou instalace si uložte úplnou zálohu projektu mimo zařízení.

### První rodokmen a PDF

1. Po prvním spuštění si můžete prohlédnout fiktivní rodinu Novotných. Pro vlastní rodokmen otevřete **Projekty** a u nadpisu **Místní projekty** stiskněte **+**. Zadejte název a zvolte **Uložit**.
2. V části **Rodokmen** zvolte **Přidat osobu**. Vyplňte jméno nebo příjmení. Pokud z data narození znáte jen rok, zadejte rok. Záznam uložte.
3. V části **Osoby** otevřete kartu uložené osoby. V části **Rodina** zvolte **Přidat rodiče**, **Přidat partnera**, **Přidat sourozence** nebo **Přidat dítě**. Název ikony zobrazíte najetím myší nebo podržením na telefonu. Vyberte člověka z rodokmenu nebo zvolte **Založit novou osobu**. Sourozence můžete přidat i bez znalosti rodičů. Volbu **Převzít rodiče sourozenců** použijte jen tehdy, máte-li společné rodiče doložené. Při propojení existujících sourozenců zůstanou jejich rodiče zachováni. Pokud už má sourozenec zaznamenanou rodinu s neznámými jmény rodičů, například adoptivní rodinu, Atlas mu automaticky nepřiřadí rodiče nově přidávané osoby.
4. Vraťte se do **Rodokmenu** a zvolte **Celý strom**. Pro tisk zvolte **Uložit celý rodokmen jako PDF** a vyberte umístění souboru. Na telefonu s Androidem najdete obě volby v nabídce **Možnosti rodokmenu**. Do PDF se uloží všechny osoby na jedné stránce i při zapnutém filtru. Nad jmény jsou v PDF vždy iniciály, a to i u osob s portrétem.

Jakmile máte v rodokmenu alespoň jednu osobu, klepněte na telefonu s Androidem na ikonu posuvníků. Otevřou se **Možnosti rodokmenu**. Tady přepnete mezi zobrazeními **Strom** a **Vějíř**. Na počítači je přepínač na liště nad rodokmenem.

Volbou **Vějíř** zobrazíte předky vybrané osoby. Pokud jste nikoho nevybrali, Atlas začne u člověka s největším počtem známých generací předků. V prvním prstenci jsou rodiče, v dalším prarodiče. Klepnutím na předka ho přesunete do středu, klepnutím na střed otevřete jeho kartu. Společný předek se může objevit ve více větvích, ale do počtu osob se započítá jen jednou.

Pokud je ve vějíři alespoň jeden předek, volbou **Generace předků** vlevo dole nastavíte rozsah od jedné do deseti generací. V úzkém okně hledejte ikonu vrstev. Na počítači se zpočátku zobrazí nejvýše pět generací, na telefonu s Androidem dvě. Znaménko **+** u počtu generací upozorňuje na další známé předky. Pokud jsou jména ve vnějších prstencích příliš drobná, vějíř přibližte.

V obou zobrazeních sleduje **Otcovská linie** otce a jejich otce, **Mateřská linie** matky a jejich matky. Atlas se řídí zapsaným pohlavím rodičů a zahrnuje i osvojení. Opětovným klepnutím na aktivní filtr ho vypnete. Ve vějíři bez filtru uvidíte také rodiče s neuvedeným pohlavím.

Výchozí osobu ve vějíři nebo v přímé linii změníte na počítači klepnutím na jméno vedle počtu osob. Na telefonu s Androidem otevřete **Možnosti rodokmenu → Výchozí osoba**. Tato volba nahrazuje **Větev osoby**. Můžete použít také lupu **Najít osobu**. Výběrem příjmení přejdete do stromu s filtrem příjmení. Šipkou zpět se vrátíte k předchozímu zobrazení.

V běžném stromu otevřete na telefonu **Možnosti rodokmenu**. Zvolte **Větev osoby** a vyberte člověka, nebo zvolte **Podle příjmení**, označte příjmení a klepněte na **Zobrazit**. V nabídce uvidíte počet osob odpovídajících výběru. Volbou **Celý strom** filtr zrušíte. Přepínačem **Ztlumit zemřelé** zvýrazníte žijící příbuzné, aniž se změní poloha rodokmenu.

Jakmile máte v projektu alespoň dvě osoby, můžete přes **Propojit rodinu** spojit již zadané rodiče a děti. Na počítači najdete ikonu rodiny v záhlaví vedle tlačítka pro uložení PDF. Rodinu můžete propojit také v části **Osoby**. Na telefonu s Androidem otevřete **Možnosti rodokmenu → Propojit rodinu** nebo zjistěte příbuznost dvou lidí přes **Možnosti rodokmenu → Příbuzenská cesta**. Klepnutím na text v záhlaví otevřete **Projekty**. Do ostatních částí se dostanete přes **Nabídku**. Gestem Zpět v Androidu zavřete otevřenou nabídku a zůstanete ve vybrané větvi. Kompaktní rozložení se zachová i po otočení telefonu na šířku.

![Rodokmen zaměřený na Anežku Královou, její rodiče, partnery a potomky](assets/cs/branch.png)

*Volba **Větev osoby** zúží strom na příbuzné vybrané osoby. U Anežky Králové zůstane v záběru 11 ze 17 lidí. Na kartě osoby zvolte **Příbuzenská cesta** a vyberte druhého člověka. Atlas ukáže, jak jsou propojeni.*

Pokud je jedna osoba rodičem druhé a zároveň mají společného rodiče, **Příbuzenská cesta** zobrazí oba vztahy. Taková situace může nastat například při adopci.

Kartu osoby otevřete klepnutím na **i** vpravo nahoře na kartičce ve stromu nebo na osobu uprostřed vějíře. Můžete také podržet kartičku či výseč vějíře nebo na ni kliknout pravým tlačítkem a vybrat **Karta osoby**. Šipkami vlevo nahoře na kartičce můžete dostupnou větev rozbalit nebo sbalit.

V části **Rodina** klepněte na jméno příbuzného a otevře se jeho karta. Šipkou **Zpět** se vracíte po jednotlivých kartách. Z první karty se vrátíte na původní místo v rodokmenu nebo seznamu osob. Křížkem **Zavřít** se tam vrátíte rovnou. Pro kontrolu nebo změnu vztahů rozbalte **Podrobnosti a úpravy vazeb**.

Máte už rodokmen v jiném programu? V části **Projekty → Importovat GEDCOM nebo GEDZIP** vyberte soubor `.ged`, `.gdz`, `.gedzip` nebo `.gdz.zip`. Atlas čte GEDCOM 5.5.1 a 7.x v kódování UTF-8. Rozbalený obsah archivu GEDZIP může mít nejvýše 1 GiB. V okně **Náhled přenosu** zkontrolujte počty záznamů a případná upozornění na chybějící přílohy nebo nepřevedené údaje. Volbou **Vytvořit nový projekt** otevřete rodokmen samostatně.

Pokud je v souboru GEDCOM vazba dítěte na rodinu označena jako vyvrácená, Atlas vás upozorní a vazbu do rodokmenu nezařadí, ani když se v souboru objeví opakovaně. Pokud má dítě zároveň samostatnou vazbu na každého z rodičů, Atlas tyto vazby ponechá oddělené i při opětovném otevření projektu, aby se vyvrácená vazba na rodinu znovu nevytvořila.

Po importu otevřete **Badatelský deník** a vyhledejte zápis **Vyvrácená vazba na rodinu**. Najdete v něm dotčené osoby, zaznamenané typy vztahu a poznámky ze všech výskytů vazby, i když byla jako vyvrácená označena jen u jednoho z nich.

Pokud se při importu nebo přidávání přílohy zobrazí hlášení **Soubor nelze celý přečíst.**, vyberte úplnou kopii souboru a zkuste to znovu.

### Jedna fotografie u více lidí

Na kartě první osoby přejděte k části **Fotografie a dokumenty → Nahrát soubor**. Na široké kartě ji najdete pod kratším ze dvou sloupců, na úzké kartě úplně dole. U další osoby použijte **Vybrat z Pramenů** a vyhledejte stejný snímek. Na telefonu můžete také použít **Vyfotit** a pořídit snímek přímo z karty osoby.

Chcete-li ze společné fotografie vytvořit portrét každého příbuzného, klepněte na iniciály s ikonou fotoaparátu. Vyberte snímek v části **Fotografie na kartě**, použijte **Vybrat z Pramenů** nebo zvolte **Nahrát fotografii**. Pro portréty můžete použít obrázky JPG, PNG, GIF, WebP a BMP. Na telefonu je dostupná také volba **Vyfotit**.

Posuvníkem můžete fotografii až pětkrát přiblížit. Přetažením umístěte obličej doprostřed kruhu. Volbou **Obnovit výřez** začnete znovu. Po volbě **Uložit** se portrét zobrazí na kartě osoby i nad jménem ve stromu. Pro každého příbuzného můžete uložit jiný výřez. Původní fotografie zůstane celá. Klepnutím na portrét můžete zvolit **Upravit výřez** nebo **Zobrazit iniciály**. Fotografie přitom zůstane na kartě.

<p align="center">
  <img src="assets/cs/profile.png" alt="Karta Františka Novotného s rodiči, partnerkou a dětmi" width="36%">
  <img src="assets/cs/photo.png" alt="Ukázková rodinná ilustrace otevřená v prohlížeči příloh" width="36%">
</p>

*Na úzké obrazovce můžete z karty Františka Novotného otevřít a přiblížit ilustraci, na které je s Anežkou a Karlem. Celá rodina je smyšlená.*

### Jak dohledat původ údaje

- V **Pramenech** otevřete **Katalog → Přidat pramen** a zapište název matriky. U uloženého pramene zvolte **Přidat citaci** a doplňte například číslo stránky a konkrétní zápis.
- Na kartě osoby v části **Životní události** zvolte u příslušné události **Připojit citaci**. Události se zobrazují podle známých dat, uložené pořadí se nemění. Narození bez data je na začátku, ostatní nedatované životní události najdete před úmrtím a pohřbem.
- Klepnutím na knížku rozbalíte citace události, sponkou zobrazíte soubory z těchto citací a jejich pramenů. Čísla udávají počet položek. Oba seznamy můžete nechat otevřené současně. Klepnutím na název souboru ho otevřete a šipkami můžete procházet přílohy události. Označení **Soubor celého pramene** znamená, že doklad patří například k celé matrice. Soubor přiřazený pouze osobě zůstane v části **Fotografie a dokumenty**.
- Pokud si nejste jistí přečteným jménem, otevřete **Badatelský deník → Nový zápis** a zvolte stav **K ověření**. Přílohy deníku zůstávají u daného zápisu. Najdete je i v části **Všechny soubory**. Po otevření zápisu můžete zvolit **Upravit zápis** nebo **Odstranit záznam**. Na úzké obrazovce se zvětšeným písmem se tato tlačítka mohou zobrazit pod sebou.

### Čtení a překlad zápisů pomocí AI

V nabídce **Nastavení → Volitelná asistence → Poskytovatel AI** vyberte Google Gemini, OpenAI (ChatGPT), Anthropic Claude nebo vlastní server kompatibilní s OpenAI. Pro každou cloudovou službu potřebujete internet a vlastní API klíč. Použití API může být zpoplatněné. Přes **Vybrat model** zadejte název modelu. U vlastního serveru kompatibilního s OpenAI Chat Completions vyplňte také důvěryhodnou základní adresu HTTPS včetně cesty API. Vynechte přihlašovací údaje a parametry dotazu. Pro server běžící na stejném zařízení můžete použít i HTTP. Atlas sám doplní cestu pro odesílání zpráv.

Volbou **Vložit nebo změnit API klíč** uložíte klíč do chráněného úložiště zařízení. Každý poskytovatel i každá adresa vlastního serveru má samostatný klíč. Pokud vlastní server klíč nevyžaduje, tento krok přeskočte. Volbou **Otestovat připojení** ověříte přístup k modelu bez odeslání zápisu. Vlastní server musí vybraný model uvádět v seznamu dostupných modelů. Aktuální klíč smažete volbou **Odebrat klíč**.

1. Otevřete projekt a zvolte **Prameny → Katalog → Přečíst doklad pomocí AI**. V úzkém okně hledejte ikonu skeneru. Stejnou volbu najdete v části **Nastavení → Volitelná asistence** nebo v nabídce **Možnosti souboru** u podporovaného dokladu v části **Prameny → Soubory**.
2. Vyberte ze zařízení nebo z Pramenů soubor JPEG, PNG, WebP nebo PDF do 14 MiB. Na telefonu můžete také zvolit **Vyfotit**. U služby Claude mohou mít obrázky nejvýše 7,5 MB. Ověřte, že formát podporuje model i server. U dlouhé matriky si připravte soubor pouze s potřebnými stranami.
3. Zkontrolujte poskytovatele a model. Přes **Zobrazit doklad** si prohlédněte všechny strany. Volbou **Odeslat doklad** předáte poskytovateli celý vybraný soubor včetně všech stran a metadat. Rodokmen zůstává v zařízení. Volbou **Zrušit** odejdete bez odeslání souboru. Po zahájení čtení můžete průběhové okno zavřít volbou **Přestat čekat**.
4. V okně **Kontrola dokladu** ověřte název pramene nebo přes **Vybrat pramen** použijte stávající pramen. Atlas porovná osoby přímo v zařízení a nabídne až čtyři možné shody s vysvětlením shodných i rozporných údajů. Porovnejte jména, rodná příjmení, data a místa. Vyberte navrženou kartu nebo zvolte **Najít osobu**, **Nová osoba** či **Vynechat**. Vyberte alespoň jednu osobu a každou existující kartu použijte jen jednou.
5. Přes **Zobrazit originál** ověřte jména, čísla stran, úryvky i předem zaškrtnuté události. Ikonou tužky můžete přečtené údaje opravit. U stávajících osob zkontrolujte volbu **Doplnit chybějící údaje o jménu a pohlaví**. Nejisté události posuďte jednotlivě.
6. V části **Rodinné vazby** zaškrtněte vztah až po výběru obou osob. Přes **Upravit vazbu** můžete opravit druh vztahu, změnit, kdo je rodič, nebo zadat datum sňatku. Pokud změníte výběr osoby, potvrďte její vazby znovu.
7. Zvolte **Náhled změn** a projděte upozornění na možné duplicity, rozporné údaje a vynechané záznamy. Atlas může upřesnit rok narození nebo úmrtí úplným datem ze stejného roku. Pro opravy zvolte **Zpět ke kontrole**. Volbou **Uložit změny** připojíte doklad k prameni a vybraným kartám a doplníte citace k přijatým událostem. Pokud se projekt během kontroly změnil, otevřete doklad znovu nad aktuálním rodokmenem.

V otevřeném projektu zvolte v části **Volitelná asistence** možnost **Přeložit vybraný zápis** a vložte přepis. Před volbou **Odeslat** zkontrolujte poskytovatele, model a vybraný text. Překlad porovnejte s originálem, opravte případné chyby a přes **Uložit k ověření** uložte obě znění do badatelského deníku. Pokud je odpověď neúplná, zkuste kratší úryvek.

### Záloha, přenos a výměna dat

Při exportu do GEDCOM a GEDZIP se spolu s datem sňatku zachová i výslovné potvrzení, že se sňatek uskutečnil. Platí to i pro slovně zapsané datum. Exportovat můžete také prameny bez názvu a události bez uvedeného místa.

Soubor GEDCOM obsahuje odkazy na přílohy. Chcete-li přibalit také soubory z Pramenů, zvolte **GEDZIP 7 s přílohami**. Limit je 1 GiB rozbaleného obsahu. Výběr portrétů a jejich výřezy ukládá Atlas do vlastních rozšíření GEDCOM, která jiné programy nemusí přečíst. Pro zachování portrétů, původních fotografií i badatelského deníku použijte úplnou zálohu `.atlas`.

Exportované soubory ukládejte mimo databázi Atlasu. Pokud se uložení nezdaří kvůli nedostatku místa, uvolněte místo v úložišti a zkuste to znovu.

Pokud chybí povinný seznam osob, rodin, pramenů, citací, zápisů v deníku nebo příloh, Atlas projekt neotevře ani nezazálohuje a takovou zálohu neobnoví. Ukládání zastaví také tehdy, když by kvůli duplicitním záznamům příloh v poškozeném úložišti mohlo dojít ke ztrátě souborů. V obou případech můžete přes **Projekty → Obnovit ze zálohy** obnovit úplnou a nepoškozenou zálohu jako samostatný projekt.

| Co chcete udělat | Co zvolit v části Projekty |
| --- | --- |
| Přenést celý projekt včetně deníku a příloh | **Zálohovat aktuální projekt**. Přeneste soubor `.atlas` a na druhém zařízení zvolte **Obnovit ze zálohy**. Vznikne samostatná kopie. Změny mezi zařízeními se automaticky nesynchronizují. |
| Pokračovat v jiném genealogickém programu | **Exportovat rodokmen → GEDCOM**. Vyberte formát 7 nebo 5.5.1 podle cílové aplikace. |
| Přibalit soubory z Pramenů | **Exportovat rodokmen → GEDZIP 7 s přílohami**. Badatelský deník a jeho přílohy přenese pouze záloha `.atlas`. |

[↑ English](#guide-en) · [↑ Česky](#guide-cs)

---

jiriproucil <j.proucil@gmail.com>

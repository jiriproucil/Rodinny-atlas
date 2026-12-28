# Family Atlas / Rodinný atlas

[English](#guide-en) · [Česky](#guide-cs) · [JPml.blog](https://jpml.blog/rodinny-atlas/)

<a name="guide-en"></a>

## English

Start with a family photograph. Name the people you recognize and connect them in a family tree. When you find an entry in a parish register, add a citation and use the research log to keep track of questions you still need to answer.

<!-- jpml-release-en -->
### What's new in 1.15.2

- On Android phones, a compact toolbar gives the tree more room and groups filters, relationship tools and PDF export under Tree options.
- Search text now stays in place when the on-screen keyboard opens or closes in landscape mode.
- GEDCOM imports now leave disproven family links out of the tree and record them in the research log for review.
- GEDCOM and GEDZIP exports now preserve marriage confirmation even when a date is recorded and accept untitled sources and events without a place.
- Adding a sibling now preserves an existing adoptive family even when the parents are unnamed.
- The app now rejects incomplete file copies before importing a project or saving an attachment.
<!-- /jpml-release-en -->

Family Atlas stores projects on your device. You can edit, browse and export a tree offline. To switch from Czech to English, open **Nastavení → Jazyk** and choose **English**. On narrow screens or with larger text, the **Language** and **Theme** menus appear below their labels when space is limited.

![The complete tree of the fictional Novotný family in Family Atlas](assets/en/tree.png)

*The sample project shows all 17 people. Choose **By surname** to follow just the Novotný family name.*

### Download and run

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Extract the entire ZIP and run `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Extract the ZIP and move **Family Atlas.app** to Applications. This build is signed ad hoc and has not been notarized by Apple.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Download the APK to your device and open it to install the app.

Save a full project backup before updating.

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
3. Open the person's profile in **People** and choose **Add parent**, **Add partner** or **Add child**. If both people are already in the project, choose **Link a family**. When adding a new person, you can select a sibling without assigning the new person's parents to that sibling if the sibling already has a recorded family with unnamed parents, including an adoptive family.
4. Return to **Family tree** and select **Whole tree**. To print a copy, select **Save whole tree as PDF** and choose where to save the file. On Android phones, both commands are under **Tree options**. The PDF includes the whole tree even when a filter is active.

On an Android phone, once the tree contains at least one person, tap the sliders icon to open **Tree options**. Choose **Person branch** and select a person, or choose **By surname**, select the surnames and tap **Show**. The menu shows how many people match your selection. Choose **Whole tree** to clear the filter or use **Dim deceased** to make living relatives stand out without moving the view.

With at least two people in the project, open **Tree options → Link a family** to connect them or **Tree options → Relationship path** to see how they are related. Tap the project name to open **Projects**. Use **Menu** to reach other sections. Android’s Back gesture closes the open menu without leaving the selected branch. The compact layout stays in place when you turn the phone sideways.

![The family tree focused on Anežka Králová, her parents, partners and descendants](assets/en/branch.png)

*Choose **Person branch** to focus on one person and their relatives. For Anežka Králová, 11 of the 17 people remain in view. To see how two people are connected, open a profile, select **Relationship path** and choose the other person.*

Already have a tree in another app? Choose **Projects → Import GEDCOM or GEDZIP**, select the file and review the import summary before confirming.

If a GEDCOM file marks a child's link to a family as disproven, Family Atlas warns you and leaves that link out of the tree, even if it appears elsewhere in the file. After importing, open **Research log** and look for **Disproven family link** to review the people involved and any notes about the link.

If you see **Could not read the entire file.** during import or when adding an attachment, select a complete copy of the file and try again.

### Link one photo to several people

Open the first person's profile and choose **Photos and documents → Upload file**. On the next person's profile, select **Choose from Sources** and find the same photo. On a phone, you can also select **Take a photo** directly from a profile.

<p align="center">
  <img src="assets/en/profile.png" alt="František Novotný’s profile listing his parents, partner and children" width="36%">
  <img src="assets/en/photo.png" alt="The sample family illustration in the attachment viewer" width="36%">
</p>

*In the compact layout, open the illustration from František Novotný’s profile and zoom in to see him with Anežka and Karel. The family is fictional.*

### Trace a fact back to its source

- Open **Sources → Catalogue → Add source** and enter the name of the parish register. Open the saved source, choose **Add citation** and record the page number and entry.
- If you are unsure how to read a name, choose **Research log → New entry** and set the status to **To verify**. Attachments stay with the entry. You can also find them in **All files**. Open an entry to access **Edit entry** and **Delete entry**. On narrow screens with larger text, these controls may appear on separate lines.

**Optional record translation** requires an internet connection and your own Google Gemini API key. Under **Settings → Optional assistant**, select **Set or replace API key**, then **Translate selected record**. Review and confirm the selected text before sending it to Google. Compare the suggested translation with the original and save it to the research log for review.

### Back up, transfer or exchange data

GEDCOM and GEDZIP exports preserve explicit confirmation of a marriage alongside its date, including dates written in words. You can also export sources without titles and events without a recorded place.

Choose a destination outside the Atlas database for exported files. If a save fails because storage is full, free up space and try again.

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
### Co je nového ve verzi 1.15.2

- Na telefonech s Androidem má rodokmen více místa a filtry, nástroje pro práci s příbuzenskými vazbami i export do PDF najdete v nabídce Možnosti rodokmenu.
- Při zobrazení nebo skrytí klávesnice v režimu na šířku se nyní zachová hledaný text.
- Při importu GEDCOM se vyvrácené rodinné vazby nyní vynechají z rodokmenu a zapíšou do badatelského deníku k ověření.
- Export do GEDCOM a GEDZIP nyní zachová potvrzení sňatku i při uvedeném datu a zvládne také prameny bez názvu a události bez místa.
- Při přidání sourozence se nyní zachová původní adoptivní rodina i v případě, že jména rodičů nejsou známá.
- Aplikace nyní odmítne neúplně načtené soubory ještě před importem projektu nebo uložením přílohy.
<!-- /jpml-release-cs -->

Rodinný atlas ukládá projekty do zařízení. Rodokmen můžete upravovat, procházet i exportovat bez internetu. Jazyk rozhraní přepnete v **Nastavení → Jazyk**. Na úzké obrazovce nebo při zvětšeném písmu se nabídky **Jazyk** a **Vzhled** při nedostatku místa zobrazí pod svými popisky.

![Rodinný atlas s celým rodokmenem fiktivní rodiny Novotných](assets/cs/tree.png)

*V ukázkovém projektu uvidíte všech 17 osob. Pomocí volby **Podle příjmení** můžete sledovat třeba jen Novotné.*

### Stažení a spuštění

- [Windows x64](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Windows-x64.zip) · Rozbalte celý ZIP a spusťte `family_atlas.exe`.
- [macOS](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-macOS.zip) · Rozbalte ZIP a přetáhněte **Family Atlas.app** do složky Aplikace. Balíček má podpis ad hoc a neprošel notarizací u Applu.
- [Android](https://github.com/jiriproucil/Rodinny-atlas/releases/latest/download/Family-Atlas-Android.apk) · Stáhněte APK do zařízení a otevřete ho pro instalaci.

Před aktualizací vytvořte úplnou zálohu projektu.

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
3. V části **Osoby** otevřete kartu uložené osoby a zvolte **Přidat rodiče**, **Přidat partnera** nebo **Přidat dítě**. Pokud už jsou oba lidé v projektu, spojte je přes **Propojit rodinu**. Při přidávání nové osoby můžete v části **Rodiče a sourozenci** zvolit **Přidat sourozence**. Pokud už má sourozenec zaznamenanou rodinu s neznámými jmény rodičů, například adoptivní rodinu, Atlas mu automaticky nepřiřadí rodiče nově přidávané osoby.
4. Vraťte se do **Rodokmenu** a zvolte **Celý rodokmen**. Pro tisk zvolte **Uložit celý rodokmen jako PDF** a vyberte umístění souboru. Na telefonu s Androidem najdete obě volby v nabídce **Možnosti rodokmenu**. Do PDF se uloží celý rodokmen i při zapnutém filtru.

Jakmile máte v rodokmenu alespoň jednu osobu, klepněte na telefonu s Androidem na ikonu posuvníků. Otevřou se **Možnosti rodokmenu**. Zvolte **Větev osoby** a vyberte člověka, nebo zvolte **Podle příjmení**, označte příjmení a klepněte na **Zobrazit**. V nabídce uvidíte počet osob odpovídajících výběru. Volbou **Celý rodokmen** filtr zrušíte. Přepínačem **Ztlumit zemřelé** zvýrazníte žijící příbuzné, aniž se změní poloha rodokmenu.

Pokud máte v projektu alespoň dvě osoby, můžete je spojit přes **Možnosti rodokmenu → Propojit rodinu** nebo zjistit jejich příbuznost přes **Možnosti rodokmenu → Příbuzenská cesta**. Klepnutím na název projektu otevřete **Projekty**. Do ostatních částí se dostanete přes **Nabídku**. Gestem Zpět v Androidu zavřete otevřenou nabídku a zůstanete ve vybrané větvi. Kompaktní rozložení se zachová i po otočení telefonu na šířku.

![Rodokmen zaměřený na Anežku Královou, její rodiče, partnery a potomky](assets/cs/branch.png)

*Volba **Větev osoby** zúží strom na příbuzné vybrané osoby. U Anežky Králové zůstane v záběru 11 ze 17 lidí. Na kartě osoby zvolte **Příbuzenská cesta** a vyberte druhého člověka. Atlas ukáže, jak jsou propojeni.*

Máte už rodokmen v jiném programu? V části **Projekty → Importovat GEDCOM nebo GEDZIP** vyberte soubor a před potvrzením zkontrolujte přehled načtených údajů.

Pokud je v souboru GEDCOM vazba dítěte na rodinu označena jako vyvrácená, Atlas vás upozorní a vazbu do rodokmenu nezařadí, ani když se v souboru objeví opakovaně. Po importu otevřete **Badatelský deník** a vyhledejte zápis **Vyvrácená vazba na rodinu**. Najdete v něm dotčené osoby a případné poznámky k vazbě.

Pokud se při importu nebo přidávání přílohy zobrazí hlášení **Soubor nelze celý přečíst.**, vyberte úplnou kopii souboru a zkuste to znovu.

### Jedna fotografie u více lidí

Na kartě první osoby přejděte k části **Fotografie a dokumenty → Nahrát soubor**. U další osoby použijte **Vybrat z Pramenů** a vyhledejte stejný snímek. Na telefonu můžete také použít **Vyfotit** a pořídit snímek přímo z karty osoby.

<p align="center">
  <img src="assets/cs/profile.png" alt="Karta Františka Novotného s rodiči, partnerkou a dětmi" width="36%">
  <img src="assets/cs/photo.png" alt="Ukázková rodinná ilustrace otevřená v prohlížeči příloh" width="36%">
</p>

*Na úzké obrazovce můžete z karty Františka Novotného otevřít a přiblížit ilustraci, na které je s Anežkou a Karlem. Celá rodina je smyšlená.*

### Jak dohledat původ údaje

- V **Pramenech** otevřete **Katalog → Přidat pramen** a zapište název matriky. U uloženého pramene zvolte **Přidat citaci** a doplňte například číslo stránky a konkrétní zápis.
- Pokud si nejste jistí přečteným jménem, otevřete **Badatelský deník → Nový zápis** a zvolte stav **K ověření**. Přílohy deníku zůstávají u daného zápisu. Najdete je i v části **Všechny soubory**. Po otevření zápisu můžete zvolit **Upravit zápis** nebo **Odstranit záznam**. Na úzké obrazovce se zvětšeným písmem se tato tlačítka mohou zobrazit pod sebou.

**Volitelný překlad zápisu** vyžaduje internet a vlastní API klíč Google Gemini. V části **Nastavení → Volitelná asistence** zvolte **Vložit nebo změnit API klíč** a potom **Přeložit vybraný zápis**. Před odesláním do Googlu zkontrolujte vybraný text a potvrďte ho. Návrh můžete porovnat s originálem a uložit do deníku k ověření.

### Záloha, přenos a výměna dat

Při exportu do GEDCOM a GEDZIP se spolu s datem sňatku zachová i výslovné potvrzení, že se sňatek uskutečnil. Platí to i pro slovně zapsané datum. Exportovat můžete také prameny bez názvu a události bez uvedeného místa.

Exportované soubory ukládejte mimo databázi Atlasu. Pokud se uložení nezdaří kvůli nedostatku místa, uvolněte místo v úložišti a zkuste to znovu.

| Co chcete udělat | Co zvolit v části Projekty |
| --- | --- |
| Přenést celý projekt včetně deníku a příloh | **Zálohovat aktuální projekt**. Přeneste soubor `.atlas` a na druhém zařízení zvolte **Obnovit ze zálohy**. Vznikne samostatná kopie. Změny mezi zařízeními se automaticky nesynchronizují. |
| Pokračovat v jiném genealogickém programu | **Exportovat rodokmen → GEDCOM**. Vyberte formát 7 nebo 5.5.1 podle cílové aplikace. |
| Přibalit soubory z Pramenů | **Exportovat rodokmen → GEDZIP 7 s přílohami**. Badatelský deník a jeho přílohy přenese pouze záloha `.atlas`. |

[↑ English](#guide-en) · [↑ Česky](#guide-cs)

---

jiriproucil <j.proucil@gmail.com>

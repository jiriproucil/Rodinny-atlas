part of 'feature_guide.dart';

const _projectTopics = <_Topic>[
  _Topic(
    'Založení a otevření projektu',
    'Create or open a project',
    'Každý projekt má vlastní rodokmen, prameny a deník. U nadpisu Místní projekty klepněte na +, zadejte třeba „Rodina Novotných“ a zvolte Uložit. Mezi projekty přepnete klepnutím na jejich název v seznamu.',
    'Each project has its own family tree, sources and research log. Tap + next to Local projects, enter a name such as “The Smith family” and choose Save. To switch projects, tap a name in the list.',
  ),
  _Topic(
    'Přejmenování a smazání projektu',
    'Rename or delete a project',
    'U otevřeného projektu klepněte na tužku, upravte název a zvolte Uložit. Před smazáním si vytvořte zálohu a otevřete jiný projekt. U původního projektu klepněte na koš a zkontrolujte název. Volbou Smazat ze zařízení trvale odstraníte celý projekt včetně příloh.',
    'Tap the pencil next to the open project, edit its name and choose Save. Before deleting a project, back it up and open a different one. Tap the trash icon next to the original project and check its name. Choosing Delete permanently removes the entire project and its attachments from this device.',
  ),
  _Topic(
    'Když projekt nejde otevřít',
    'If a project won’t open',
    'V seznamu Místní projekty si přečtěte zprávu pod názvem projektu. U dočasně uzamčeného projektu chvíli počkejte a klepněte na něj znovu. U nepodporované verze zkuste novější Atlas. Pokud je soubor poškozený, ponechte ho na místě a použijte Obnovit ze zálohy.',
    'Read the message below the project name in Local projects. If the project is temporarily locked, wait a moment and tap it again. For an unsupported version, try a newer version of Family Atlas. If the file is damaged, keep it in place and choose Restore from backup.',
  ),
  _Topic(
    'Úplná záloha',
    'Full backup',
    'Otevřete projekt a zvolte Zálohovat aktuální projekt. Soubor .atlas obsahuje rodokmen, prameny, citace, badatelský deník i všechny přílohy. Kopii uložte například na externí disk. Rozbalená databáze může mít až 10 GiB a během zálohování potřebujete volné místo na dočasné soubory.',
    'Open the project and choose Back up current project. The .atlas file includes the tree, sources, citations, research log and all attachments. Keep a copy on an external drive, for example. The uncompressed database can be up to 10 GiB, and you’ll need free space for temporary files during backup.',
  ),
  _Topic(
    'Obnova a přenos na jiné zařízení',
    'Restore or move to another device',
    'Na cílovém zařízení zvolte Obnovit ze zálohy a vyberte soubor .atlas. V okně Náhled přenosu zkontrolujte název a počty osob a příloh, potom zvolte Vytvořit nový projekt. Původní projekt zůstane beze změny. Obě kopie můžete upravovat samostatně a změny se mezi nimi automaticky nepřenášejí.',
    'On the destination device, choose Restore from backup and select the .atlas file. In Transfer preview, check the project name and the counts of people and attachments, then choose Create new project. Your original project stays intact. The two copies are independent and edits do not sync automatically.',
  ),
  _Topic(
    'Importovat GEDCOM nebo GEDZIP',
    'Import GEDCOM or GEDZIP',
    'Zvolte Importovat GEDCOM nebo GEDZIP a vyberte soubor .ged, .gdz, .gedzip nebo .gdz.zip. Atlas čte GEDCOM 5.5.1 a 7.x v kódování UTF-8. Rozbalený obsah GEDZIP může mít nejvýše 1 GiB. V okně Náhled přenosu si projděte počty záznamů a případná upozornění na chybějící přílohy nebo nepřevedené údaje. Volbou Vytvořit nový projekt otevřete rodokmen samostatně.',
    'Choose Import GEDCOM or GEDZIP and select a .ged, .gdz, .gedzip or .gdz.zip file. Family Atlas reads GEDCOM 5.5.1 and 7.x in UTF-8. The uncompressed contents of a GEDZIP file must fit within 1 GiB. In Transfer preview, check the record counts and any warnings about missing files or fields that couldn’t be imported. Choose Create new project to open the tree as a separate project.',
  ),
  _Topic(
    'Fotografie a další soubory k importu',
    'Photos and other files for import',
    'Soubor .ged může odkazovat například na fotografie uložené zvlášť. V okně Odkazy na externí přílohy zvolte Vybrat odpovídající soubory a označte je. Pokud mají dvě fotografie stejný název, Atlas vám nabídne výběr. Když soubory nemáte, zvolte Pokračovat bez příloh.',
    'A .ged file may refer to photos stored separately. In External media references, choose Select matching files and select the photos. If two photos have the same name, Family Atlas lets you choose which one to use. If you don’t have the files, choose Continue without attachments.',
  ),
  _Topic(
    'Nativní projekt Strom',
    'Native Strom project',
    'Zvolte Nativní projekt Strom a otevřete soubor .json ve formátu Strom JSON v11 nebo Strom Showcase s vloženým rodokmenem GEDCOM. V náhledu porovnejte počet osob a rodin s původním projektem a projděte případná upozornění. Pak zvolte Vytvořit nový projekt.',
    'Choose Native Strom project and open a .json file in Strom JSON v11 format or a Strom Showcase file with an embedded GEDCOM tree. Compare the person and family counts in the preview with the original project and review any warnings. Then choose Create new project.',
  ),
  _Topic(
    'Přenos do jiného genealogického programu',
    'Transfer to another genealogy app',
    'Zvolte Exportovat rodokmen a podle možností cílového programu vyberte GEDCOM 7 (.ged) nebo GEDCOM 5.5.1 (.ged). Soubor .ged obsahuje odkazy na přílohy. Chcete-li přibalit i soubory z Pramenů, zvolte GEDZIP 7 s přílohami. Limit je 1 GiB rozbaleného obsahu.\n\nVýběr portrétu a jeho výřez ukládá Atlas do vlastních rozšíření GEDCOM, která jiné programy nemusí přečíst. Badatelský deník a jeho přílohy přenese pouze úplná záloha .atlas.',
    'Choose Export family tree and select GEDCOM 7 (.ged) or GEDCOM 5.5.1 (.ged) to match the receiving app. A .ged file contains references to attachments. To include the files from Sources, choose GEDZIP 7 with attachments. The limit is 1 GiB of uncompressed data.\n\nAtlas stores portrait selections and crops in custom GEDCOM extensions that other apps may ignore. Only a full .atlas backup includes the research log and its attachments.',
  ),
  _Topic(
    'Celý rodokmen do PDF',
    'Save the whole tree as a PDF',
    'Jakmile v projektu máte alespoň jednu osobu, zvolte Exportovat rodokmen a potom PDF · celý rodokmen. Atlas vykreslí všechny osoby a jejich vazby na jednu stránku, i když si právě prohlížíte jen jednu větev. Před sdílením s příbuznými si uložené PDF prohlédněte.',
    'Once the project has at least one person, choose Export family tree and then PDF · whole tree. Family Atlas draws everyone and their relationships on one page, even if you’re viewing just one branch. Check the saved PDF before sharing it with relatives.',
  ),
  _Topic(
    'Místní agent v příkazovém řádku Windows',
    'Local agent on the Windows command line',
    'Pro pokročilé uživatele obsahuje balíček pro Windows nástroj atlas.exe ve složce agent/bin. V této složce spusťte v PowerShellu příkaz .\\atlas.exe --help a projděte si možnosti vyhledávání osob, příbuzných a pramenů. Příkaz .\\atlas.exe preview navrh.json zkontroluje návrh nebo balíček až 25 změn bez zápisu. Teprve .\\atlas.exe apply navrh.json uloží všechny změny společně, pokud jsou platné a projekt se mezitím nezměnil.',
    'For advanced users, the Windows package includes atlas.exe in the agent/bin folder. Open PowerShell in that folder and run .\\atlas.exe --help to see how to look up people, relatives and sources. Run .\\atlas.exe preview proposal.json to check one proposal or a batch of up to 25 changes without saving. The command .\\atlas.exe apply proposal.json saves all changes together if they’re valid and the project hasn’t changed in the meantime.',
  ),
];

part of 'feature_guide.dart';

const _sourceTopics = <_Topic>[
  _Topic(
    'Založení pramene',
    'Adding a source',
    'Na kartě Katalog zvolte Přidat pramen a pojmenujte ho třeba „Matrika narozených 1880–1900“. Do pole Archiv napište, kde je kniha uložená. Pokud znáte její evidenční kód, rozbalte Další údaje, doplňte signaturu a zvolte Uložit.',
    'In Catalogue, choose Add source and give it a title such as “Birth register 1880–1900”. In Archive, enter the name of the institution that holds the book. If you know the reference code, expand More details, enter the code and choose Save.',
  ),
  _Topic(
    'Hledání a úpravy v katalogu',
    'Finding and editing sources',
    'Do pole Hledat v katalogu napište část názvu, jméno autora nebo signaturu. Atlas hledá i v přepisech, poznámkách a odkazech u citací a v názvech a popisech připojených souborů. Rozbalte nalezený pramen a zvolte Upravit pramen.',
    'In Search catalogue, enter part of a title, an author’s name or a reference code. Atlas also searches citation transcriptions, notes and links, as well as the names and descriptions of attached files. Expand the matching source and choose Edit source.',
  ),
  _Topic(
    'Citace konkrétního zápisu',
    'Citing a specific record',
    'Jednu matriku můžete použít pro několik osob. Rozbalte ji v katalogu, zvolte Přidat citaci a uveďte třeba „snímek 42, zápis 7“. Do pole Přepis opište původní text, do pole Poznámka přidejte vlastní postřeh a případně doplňte Odkaz. Uloženou citaci upravíte výběrem jejího řádku.',
    'One register can hold records for several people. Expand it in the catalogue, choose Add citation and enter a location such as “image 42, entry 7”. Use Transcription for the original wording, Note for your observations and Link for the web address. Select a saved citation to edit it.',
  ),
  _Topic(
    'Jak doložit životní událost',
    'Adding evidence to a life event',
    'Na kartě osoby najděte v části Životní události například narození. U události zvolte Připojit citaci a vyhledejte uloženou citaci podle názvu pramene nebo čísla snímku. Chybnou vazbu zrušíte ve stejné nabídce volbou Odebrat odkaz. Citace zůstane v katalogu.',
    'On a profile, find the event you want to document under Life events, such as a birth. Choose Link citation and find the saved citation by source title or image number. To correct a mistaken link, choose Unlink in the same list. The citation stays in the catalogue.',
  ),
  _Topic(
    'Soubory u pramene a u citace',
    'Files for a source or a citation',
    'Při zakládání nebo úpravě pramene přidejte třeba titulní list přes Nahrát soubor nebo Vybrat uložený. Po výběru osob zvolte Použít a uložte celý pramen. Snímek konkrétního zápisu připojte přímo u citace sponkou Připojit přílohu. Pokud už snímek máte uložený, zvolte Vybrat z Pramenů.',
    'When adding or editing a source, use Upload file or Choose existing to attach a title page, for example. After selecting people, choose Apply and save the source. For a scan of a specific entry, use the Attach file paperclip beside its citation. If the scan is already in your collection, select Choose from Sources.',
  ),
  _Topic(
    'Odpojení souboru a odstranění záznamu',
    'Unlinking a file or deleting a record',
    'Pro odebrání samotné vazby použijte Odpojit od pramene nebo u citace Odebrat přílohu. Volba Odstranit citaci smaže i odkazy na tuto citaci u událostí. Volba Odstranit pramen smaže také všechny jeho citace a jejich odkazy. Soubory zůstanou v části Soubory i u přiřazených osob.',
    'Use Unlink from source or Remove attachment to remove just the file link. Delete citation also removes links to that citation from events. Delete source removes all its citations and their event links. The files remain in Files and on linked profiles.',
  ),
  _Topic(
    'Fotografie a dokumenty u osoby',
    'Photos and documents on a profile',
    'Na kartě osoby přejděte do části Fotografie a dokumenty. Zvolte Nahrát soubor, na mobilu můžete také použít Vyfotit. Pokud už máte fotografii v projektu, použijte Vybrat z Pramenů. Při opětovném nahrání stejného souboru vám Atlas nabídne úpravu jeho přiřazení.',
    'Open Photos and documents on the person’s profile. Select Upload file or use Take a photo on mobile. If the photo is already in the project, use Choose from Sources. Uploading the same file again lets you update its existing links.',
  ),
  _Topic(
    'Jedna fotografie u více osob',
    'Linking a photo to several people',
    'U skupinové fotografie zvolte Přiřadit osoby a doplňte společný popis, třeba „Svatba v roce 1932“. V poli Jméno, rok nebo rodiště postupně vyhledejte a zaškrtněte všechny osoby na snímku. Pomocí filtru Vybrané zkontrolujte seznam a zvolte Uložit.',
    'Choose Link people beside a group photo and add a shared description such as “Wedding in 1932”. Use Name, year or birthplace to find and tick each person in the picture. Use Selected to review the list and choose Save.',
  ),
  _Topic(
    'Jak najít nepřiřazené soubory',
    'Finding unassigned files',
    'Na kartě Soubory můžete přes Přidat soubor uložit snímek i předtím, než zjistíte, kdo na něm je. Filtr Nepřiřazené zobrazí soubory bez vazby na osobu, pramen i citaci. Další filtry jsou Všechny, U osob a U pramenů. Hledat můžete podle názvu souboru, popisu, osoby nebo pramene.',
    'In Files, use Add file to save a photo even before you know who is in it. Unassigned files shows items with no links to people, sources or citations. The other filters are All, People and Sources and citations. You can search by file name, description, person or source.',
  ),
  _Topic(
    'Odebrání z karty a trvalé smazání',
    'Removing a profile link or deleting a file',
    'Volba Odebrat z karty osoby ponechá soubor v Pramenech i u ostatních osob. Pro trvalé smazání otevřete na kartě Soubory nabídku Možnosti souboru, zvolte Smazat z projektu a před potvrzením zkontrolujte počty vazeb. Stejný účinek má zaškrtnutí Smazat z celého projektu při mazání z náhledu na kartě osoby. Originál v zařízení a samostatné přílohy deníku zůstanou zachované.',
    'Remove from profile keeps the file in Sources and on other profiles. To delete it permanently, open File options in Files, select Delete from project and check the link counts before confirming. Ticking Delete from entire project when removing a file from a profile preview has the same effect. The original on your device and separate research log attachments stay intact.',
  ),
];

const _logTopics = <_Topic>[
  _Topic(
    'Nová otázka k pátrání',
    'Starting a research question',
    'Zvolte Nový zápis a do pole Název nebo otázka napište třeba „Kde se narodila Anna Nová?“. Atlas předvyplní dnešní datum hledání, které můžete změnit. Uveďte, koho se pátrání týká, a poznamenejte si matriku, prohlédnuté roky, strany a výsledek. Do pole Poznámky si můžete napsat další krok.',
    'Choose New entry and enter a question such as “Where was Anna born?” in Title or research question. Search date defaults to today and you can change it. Enter the research subject and record the register, years and pages you checked and what you found. Use Notes for your next step.',
  ),
  _Topic(
    'Uzavření a obnovení pátrání',
    'Closing and reopening an enquiry',
    'Zápis s výsledkem K ověření najdete na kartě Rozpracované. Rozbalte ho, zvolte Upravit zápis a v poli Výsledek hledání vyberte Ověřeno nebo Bez nálezu. Po uložení se přesunete na kartu Uzavřené. Když se objeví nová stopa, změňte výsledek zpět na K ověření.',
    'Entries marked To verify appear in In progress. Expand an entry, select Edit entry and change Research status to Verified or No match. Saving takes you to Closed. If a new lead turns up, change the status back to To verify.',
  ),
  _Topic(
    'Hledání v dřívějších zápisech',
    'Finding earlier research',
    'Do pole Hledat v deníku zadejte příjmení, místo, datum nebo název přílohy. Hledání zahrnuje i předmět pátrání, výsledky a poznámky. Počty u obou karet ukazují, kde máte shody. Zápis rozbalte a podle potřeby označte a zkopírujte část textu.',
    'In Search research log, enter a surname, place, date or attachment name. The search also covers the subject, findings and notes. The counts on both tabs show where you have matches. Expand an entry to select and copy a passage.',
  ),
  _Topic(
    'Přílohy uložené jen u zápisu',
    'Attachments kept with an entry',
    'Ve formuláři zápisu zvolte Nahrát soubor nebo na mobilu Vyfotit a zápis uložte. Přílohy uvidíte v deníku a v přehledu Všechny soubory, v Pramenech ani na kartách osob se neobjeví. Jednotlivou přílohu odeberete při úpravě křížkem Odebrat soubor. Volba Odstranit záznam smaže i jeho přílohy, proto si potřebné soubory předem uložte přes Uložit kopii.',
    'In the entry form, select Upload file or use Take a photo on mobile, then save the entry. These attachments appear in the research log and All files and stay separate from Sources and profiles. To remove an individual attachment, edit the entry and select the Remove file cross. Delete entry also deletes its attachments, so use Save a copy first for any files you want to keep.',
  ),
];

const _fileTopics = <_Topic>[
  _Topic(
    'Kde se soubor používá',
    'Where a file is used',
    'Přehled spojuje soubory z Pramenů i přílohy z deníku. U každé položky vidíte dostupnou velikost a údaje o tom, kam patří. Fotografii přiřazenou více osobám najdete na jednom řádku se jmény. U přílohy deníku se podívejte na název zápisu, předmět pátrání a datum.',
    'This list brings together files from Sources and attachments from the research log. Each row shows the size when available and where the file is used. A photo linked to several people appears once with their names. For a research attachment, look for the entry title, subject and date.',
  ),
  _Topic(
    'Hledání podle více slov',
    'Searching with several words',
    'Do pole Hledat v souborech zkuste napsat „novak svatba“. Slova mohou být v různém pořadí, třeba jedno ve jménu osoby a druhé v popisu fotografie. Atlas hledá v názvech a údajích u souborů bez ohledu na velikost písmen a českou diakritiku. Křížkem Vymazat hledání odstraníte zadaný text.',
    'Try typing “novak wedding” in Search files. Words can appear in any order, with one in a person’s name and another in a photo description. Atlas searches file names and details regardless of letter case or Czech accents. Select Clear search to remove the search text.',
  ),
  _Topic(
    'Umístění a typ souboru',
    'Location and file type',
    'V nabídce Umístění vyberte třeba Deník, U osob nebo U pramenů a citací. Výběr Prameny → Soubory zahrnuje i nepřiřazené soubory. V nabídce Typ souboru můžete výběr omezit na Obrázky, PDF, Texty nebo Ostatní. Pro celý seznam vymažte hledání a zvolte Všechna umístění a Všechny typy.',
    'Use Location to select Research log, People or Sources and citations, for example. Sources → Files also includes unassigned files. Use File type to narrow the results to Images, PDF, Text files or Other. To restore the full list, clear the search and select All locations and All types.',
  ),
  _Topic(
    'Řazení podle názvu nebo velikosti',
    'Sorting by name or size',
    'V nabídce Řazení zvolte Název A–Z nebo Název Z–A. Chcete-li najít objemné skeny, nastavte Největší první, pro opačné pořadí zvolte Nejmenší první. Na úzké obrazovce otevřete řazení ikonou se třemi různě dlouhými čarami.',
    'Open Sort by and choose Name A–Z or Name Z–A. Use Largest first to find large scans or Smallest first to reverse the order. On narrow screens, open the sort menu using the icon with three lines of different lengths.',
  ),
  _Topic(
    'Procházení a zvětšení snímků',
    'Browsing and enlarging images',
    'Vyberte soubor a v náhledu přecházejte mezi výsledky tlačítky Předchozí příloha a Další příloha nebo šipkami vlevo a vpravo na klávesnici. Pro čtení drobného písma použijte Přiblížit a zvětšený obrázek posuňte tažením. Tlačítkem Oddálit se vrátíte k menšímu měřítku. Náhled podporuje obrázky JPG, JPEG, PNG, GIF, WebP a BMP.',
    'Select a file and browse the results with Previous attachment and Next attachment or the left and right arrow keys. Use Zoom in to read small handwriting and drag the enlarged image to move around. Use Zoom out to reduce the magnification. You can preview JPG, JPEG, PNG, GIF, WebP and BMP images.',
  ),
  _Topic(
    'Čtení PDF, textů a souborů Markdown',
    'Reading PDF, text and Markdown files',
    'V PDF můžete listovat posouváním a u delšího dokumentu sledovat číslo stránky. V souborech TXT, MD a Markdown lze zvětšit písmo, označit text a zkopírovat ho. Webové odkazy v dokumentu Markdown můžete otevřít v prohlížeči. U PDF a TXT předá volba Otevřít v aplikaci dočasnou kopii externímu programu.',
    'Scroll through a PDF and check the page number in a longer document. In TXT, MD and Markdown files you can enlarge the text, select a passage and copy it. Web links in Markdown can open in your browser. For PDF and TXT files, Open in app sends a temporary copy to an external reader.',
  ),
  _Topic(
    'Uložení vlastní kopie',
    'Saving your own copy',
    'U souboru zvolte Uložit kopii a vyberte cílovou složku. Pokud Atlas pro daný formát nemá náhled, nabídne po otevření souboru uložení přímo nebo tlačítkem „Uložit jako…“. Změny v uložené kopii neovlivní přílohu v projektu.',
    'Select Save a copy beside the file and choose a destination. If Atlas has no preview for that format, opening the file takes you straight to the save dialog or offers a Save as… button. Editing the saved copy leaves the project attachment unchanged.',
  ),
];

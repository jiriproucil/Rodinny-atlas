part of 'feature_guide.dart';

const _startTopics = <_Topic>[
  _Topic(
    'Od ukázky k vlastní rodině',
    'From the sample to your own family',
    'Na rodině Novotných si můžete vyzkoušet, jak strom funguje. Pro vlastní rodinu otevřete Projekty, u nadpisu Místní projekty stiskněte + a uložte název. Pokud už máte rodokmen v jiném programu, v Projektech najdete i import.',
    'Explore the fictional family to see how the tree works. To start your own, open Projects, select + next to Local projects and save a name. If you have a tree in another app, look for the import options in Projects.',
  ),
  _Topic(
    'První tři osoby',
    'Your first three people',
    'V Rodokmenu zvolte Přidat osobu a začněte třeba u sebe. Stačí jméno nebo příjmení. V části Osoby otevřete svoji kartu a přes Přidat rodiče postupně doplňte oba rodiče. V Rodokmenu pak uvidíte, jak jste propojeni.',
    'In Family tree, choose Add person and start with yourself. A given name or surname is enough. Open your profile in People and use Add parent for each of your parents. Return to Family tree to see the connections.',
  ),
  _Topic(
    'Kam patří fotografie, doklady a poznámky',
    'Where to keep photos, records and notes',
    'Rodinnou fotografii připojte na kartě osoby. Knihu, ve které jste našli zápis, založte v Pramenech a konkrétní stránku uveďte v citaci. Co teprve potřebujete ověřit, si poznamenejte do Badatelského deníku.',
    'Attach a family photo to a person’s profile. Add the register you consulted in Sources and record the page in a citation. Keep questions you still need to answer in the Research log.',
  ),
  _Topic(
    'Kde jsou moje data',
    'Where your data lives',
    'Po uložení zůstávají záznamy v projektu na tomto zařízení. Pracovat můžete i bez internetu. Před výměnou zařízení nebo odinstalováním uložte přes Projekty → Zálohovat aktuální projekt soubor .atlas mimo zařízení. Každý projekt zálohujte zvlášť.',
    'Saved records stay in the project on this device. You can work offline. Before switching devices or uninstalling, use Projects → Back up current project and keep the .atlas file somewhere else. Back up each project separately.',
  ),
  _Topic(
    'Jak rychle něco najít',
    'Finding your way around',
    'Na malé obrazovce otevřete hlavní nabídku tlačítkem vlevo nahoře. Na počítači použijte Ctrl+F, na Macu Cmd+F. V rodokmenu tak najdete osobu, ve Všech souborech přílohu a tady v nápovědě popis funkce. V nápovědě můžete hledat i více slov bez diakritiky.',
    'On a small screen, use the menu button at the top left. On a computer, press Ctrl+F or Cmd+F on a Mac. This finds a person in the tree, an attachment in All files or a topic in this guide. Here you can search for several words at once and omit accents.',
  ),
];

const _treeTopics = <_Topic>[
  _Topic(
    'Celý strom a větev osoby',
    'Whole tree and person branch',
    'Celý strom zahrnuje i dosud nepropojené osoby. Klepněte na jméno ve stromu a uvidíte větev daného člověka s jeho nejbližší rodinou, předky a potomky. Volbou Celý strom se vrátíte ke všem osobám.',
    'Whole tree includes people who are not connected yet. Select a name in the tree to see that person’s branch with close family, ancestors and descendants. Choose Whole tree to see everyone again.',
  ),
  _Topic(
    'Strom a vějíř předků',
    'Tree and ancestor fan chart',
    'Mezi zobrazeními Strom a Vějíř přepnete na liště nad rodokmenem nebo na telefonu s Androidem v nabídce Možnosti rodokmenu. Ve středu vějíře je vybraná osoba. Pokud jste nikoho nevybrali, Atlas začne u člověka, u kterého znáte nejvíce generací předků. V prvním prstenci jsou rodiče, v dalším prarodiče. Klepnutím na předka ho přesunete do středu. Klepnutím na osobu uprostřed otevřete její kartu.',
    'Switch between Tree and Fan on the toolbar above the chart or in Tree options on an Android phone. The selected person appears in the center of the fan. If you haven’t selected anyone, Family Atlas starts with the person with the most known generations of ancestors. The first ring shows parents and the next shows grandparents. Select an ancestor to move them to the center. Select the person in the center to open their profile.',
  ),
  _Topic(
    'Počet generací ve vějíři',
    'Generations in the fan chart',
    'Tlačítkem Generace předků vlevo dole ve vějíři nastavíte, kolik generací zobrazit. Můžete vybrat jednu až deset. V úzkém okně hledejte ikonu vrstev s počtem zobrazených generací. Tlačítko se objeví, jen když vějíř zobrazuje alespoň jednoho předka. U hustého vějíře přibližte vnější prstence, aby se ukázala i jména vzdálených předků. Na počítači se zpočátku zobrazí nejvýše pět generací, na telefonu s Androidem dvě. Znaménko + u počtu generací znamená, že v rodokmenu jsou i vzdálenější předci. K nim se dostanete také přesunutím některého předka do středu.',
    'Choose Ancestor generations at the bottom left of the fan to set a limit of one to ten generations. In a narrow window, look for the layers icon with the number of generations shown. This button appears only when the fan shows at least one ancestor. In a crowded fan, zoom in on the outer rings to see the names of distant ancestors. The default limit is five on a computer and two on an Android phone. A + beside the count means there are more generations to explore. You can also move an ancestor to the center to see earlier generations.',
  ),
  _Topic(
    'Otcovská a mateřská linie',
    'Paternal and maternal lines',
    'Vyberte výchozí osobu. Na počítači jsou obě tlačítka na liště nad stromem i vějířem. Otcovská linie ukáže otce vybrané osoby, jeho otce a tak dál. Mateřská linie ukáže matku, její matku a tak dál. Atlas se řídí zapsaným pohlavím rodičů a zahrnuje i osvojení. Rodiče s neuvedeným pohlavím uvidíte ve vějíři po vypnutí filtru. Opětovným klepnutím na aktivní tlačítko filtr vypnete.',
    'Choose a starting person. On a computer, both buttons are on the toolbar above the tree or fan. Paternal line follows the person’s father, his father and so on. Maternal line follows the person’s mother, her mother and so on. Atlas uses each parent’s recorded sex and includes adoptive parents. To see parents with no sex recorded, clear the filter in the fan. Select the active button again to clear the filter.',
  ),
  _Topic(
    'Možnosti rodokmenu na telefonu',
    'Tree options on a phone',
    'Na telefonu s Androidem klepněte po přidání první osoby na ikonu posuvníků. V nabídce Možnosti rodokmenu přepnete mezi stromem a vějířem, nastavíte filtry, propojíte rodinu nebo uložíte PDF. Ve vějíři a při sledování otcovské či mateřské linie se volba Větev osoby změní na Výchozí osoba. Klepnutím na text v záhlaví otevřete Projekty.',
    'After adding your first person on an Android phone, tap the sliders icon. In Tree options, switch between Tree and Fan, set filters, link a family or save a PDF. In the fan or while following a paternal or maternal line, Person branch changes to Starting person. Tap the text in the header to open Projects.',
  ),
  _Topic(
    'Najít osobu a otevřít její kartu',
    'Find a person and open their profile',
    'Přes lupu Najít osobu vyhledejte jméno a vyberte správného člověka. Vybraný člověk se stane výchozí osobou v aktuálním zobrazení. Ve stromu klepněte na „i“ na kartičce, ve vějíři na osobu uprostřed. Podržením nebo kliknutím pravým tlačítkem na kartičku či výseč vějíře otevřete nabídku. Zvolte Karta osoby nebo přidejte rodiče, partnera či dítě.',
    'Use the Find person magnifying glass to look up a name and select the right person. They become the starting person in the current view. In the tree, select the “i” on the card. In the fan, select the person in the center. You can also long press or right-click a card or fan segment and choose Person details or add a parent, partner or child.',
  ),
  _Topic(
    'Rozbalení a sbalení větve',
    'Expanding and collapsing branches',
    'Chcete-li například vidět i předky partnera, použijte na jeho kartičce Rozbalit předky a potomky. Volbou Sbalit větev další část stromu opět skryjete. Šipka Zpět vrací předchozí pohled i přiblížení. Uložené údaje se tím nemění.',
    'To see a partner’s ancestors as well, choose Expand ancestors and descendants on their card. Select Collapse branch to hide the extra relatives. The Back arrow restores your previous view and zoom. This leaves saved records unchanged.',
  ),
  _Topic(
    'Podle příjmení',
    'By surname',
    'Do pole Hledat příjmení napište třeba „novak“, zaškrtněte Novák i Nováková a zvolte Zobrazit. Atlas porovnává příjmení i rodné příjmení. Poměr u výběru udává počet zobrazených osob z celého projektu. Výběrem příjmení přejdete z vějíře nebo přímé linie do stromu s vybranými příjmeními. Filtr zrušíte volbou Celý strom.',
    'In Search surnames, type part of a name, select one or more spellings and choose Show. Family Atlas checks both surname and birth surname. The numbers show how many people are visible out of the project total. Choosing a surname while viewing the fan or following a direct line returns you to the tree filtered by surname. Choose Whole tree to clear the filter.',
  ),
  _Topic(
    'Přiblížení, posun a přehled stromu',
    'Zoom, pan and tree overview',
    'Tažením posouvejte strom. Měřítko změníte kolečkem myši, dvěma prsty nebo tlačítky + a − vpravo dole. Tlačítko Přizpůsobit obrazovce vměstná aktuální výběr do okna. V malém přehledu vlevo dole můžete klepnutím nebo tažením přeskočit na vzdálenou větev.',
    'Drag the tree to move around. Zoom with the mouse wheel, two fingers or the + and − buttons at the bottom right. Fit to screen fits the current selection in the window. Tap or drag in the small overview at the bottom left to jump to a distant branch.',
  ),
  _Topic(
    'Spojnice a ztlumení zemřelých',
    'Family lines and dimming deceased people',
    'V celém rodokmenu najeďte myší na kartičku. Zvýrazní se spojnice rodin, ve kterých je člověk rodičem nebo dítětem. Volba Ztlumit zemřelé ponechá jejich karty na místě, ale sníží jejich výraznost. Snáz tak najdete žijící příbuzné.',
    'In the whole tree, hover over a card to highlight the lines of families where that person is a parent or child. Turn on Dim deceased to fade the cards of people recorded as deceased and make living relatives easier to spot.',
  ),
  _Topic(
    'Jak jsou dva lidé příbuzní',
    'How two people are related',
    'V nabídce Příbuzenská cesta vyberte první a druhou osobu. Atlas vypíše nejkratší cestu po uložených vazbách a u sourozenců také společné rodiče. Z karty osoby stačí vybrat druhého člověka. Pokud cesta chybí a vztah znáte, zvolte Propojit tyto osoby.',
    'Choose Relationship path and pick two people. Family Atlas lists the shortest path through recorded relationships and shows shared parents for siblings. From a profile, just choose the second person. If there is no path and you know the relationship, choose Link these people.',
  ),
  _Topic(
    'Propojit rodinu',
    'Link a family',
    'Pokud už mají příbuzní vlastní karty, zvolte Propojit rodinu a vyberte rodiče a děti. Na počítači najdete ikonu v záhlaví vedle tlačítka pro uložení PDF, na telefonu s Androidem v nabídce Možnosti rodokmenu. Rodinu můžete propojit také v části Osoby. Volby Propojit rodinu a Příbuzenská cesta jsou dostupné od dvou osob v projektu.',
    'When relatives already have profiles, choose Link a family and select the parents and children. On a computer, look for the icon next to the PDF button in the header. On an Android phone, open Tree options. You can also link a family in People. Both Link a family and Relationship path become available once the project has two people.',
  ),
  _Topic(
    'Tisk a uložení celého rodokmenu jako PDF',
    'Printing and saving the whole tree as a PDF',
    'V záhlaví stromu zvolte Uložit celý rodokmen jako PDF a vyberte místo uložení. PDF obsahuje všechny osoby na jedné stránce i při zapnutém filtru. Nad jmény jsou v PDF vždy iniciály. Pro tisk otevřete soubor v prohlížeči PDF a nastavte měřítko podle velikosti papíru.',
    'Choose Save whole tree as PDF in the tree header and pick a destination. The PDF includes everyone on one page, even when a filter is active. The PDF always shows initials above each name. To print it, open the file in a PDF viewer and adjust the scale to your paper size.',
  ),
];

const _settingsTopics = <_Topic>[
  _Topic(
    'Jazyk a vzhled',
    'Language and theme',
    'V části Prostředí zvolte v nabídce Jazyk češtinu nebo angličtinu. Jména a vlastní zápisy zůstanou v původním znění. V nabídce Vzhled vyberte Světlý, Tmavý nebo Podle systému, pokud se má Atlas řídit nastavením zařízení.',
    'Under Appearance, use Language to switch between Czech and English. Names and your own notes keep their original wording. Under Theme, choose Light, Dark or System to follow your device settings.',
  ),
  _Topic(
    'Volitelná asistence a poskytovatel AI',
    'Optional assistant and AI provider',
    'V Nastavení v části Volitelná asistence zvolte Poskytovatel AI. Vyberte Google Gemini, OpenAI (ChatGPT), Anthropic Claude nebo vlastní server kompatibilní s OpenAI. Pro každou cloudovou službu potřebujete internet a vlastní API klíč. Použití API může být zpoplatněné.',
    'In Settings, choose AI provider under Optional assistant. Choose Google Gemini, OpenAI (ChatGPT), Anthropic Claude or a custom server compatible with OpenAI. Each cloud service requires internet access and its own API key. API charges may apply.',
  ),
  _Topic(
    'Model, API klíč a připojení',
    'Model, API key and connection',
    'Přes Vybrat model zadejte název modelu a u vlastního serveru také adresu API. Ověřte, že model i server podporují váš typ souboru. Volba Vložit nebo změnit API klíč uloží klíč do chráněného úložiště zařízení. Pokud vlastní server klíč nevyžaduje, tento krok přeskočte. Zvolte Otestovat připojení. Klíč můžete později smazat přes Odebrat klíč.',
    'Use Choose model to enter the model name and, for a custom server, the API base URL. Check that the model and server support your file type. Set or replace API key stores the key securely on this device. Skip this step if your custom server needs no key. Select Test connection. You can delete the key later with Remove key.',
  ),
  _Topic(
    'Přeložit vybraný zápis',
    'Translate selected record',
    'V otevřeném projektu zvolte Přeložit vybraný zápis a vložte přepis, třeba latinskou větu z matriky. Před volbou Odeslat zkontrolujte poskytovatele a text. Překlad porovnejte s originálem a opravte. Volba Uložit k ověření uloží obě znění do Badatelského deníku.',
    'With a project open, choose Translate selected record and paste a transcription, such as a Latin sentence from a register. Check the provider and text before choosing Send. Compare the translation with the original and make corrections. Save for review keeps both versions in the Research log.',
  ),
  _Topic(
    'Přečíst doklad pomocí AI',
    'Read a document with AI',
    'Otevřete projekt a v Pramenech na kartě Katalog zvolte Přečíst doklad pomocí AI. V úzkém okně hledejte ikonu skeneru. Stejnou volbu najdete v Nastavení → Volitelná asistence a u podporovaných souborů v Pramenech na kartě Soubory pod Možnosti souboru.\n\nVyberte soubor ze zařízení nebo z Pramenů. Na mobilu můžete také zvolit Vyfotit. Limit pro JPEG, PNG, WebP a PDF je 14 MiB. U služby Claude mohou mít obrázky nejvýše 7,5 MB. Přes Zobrazit doklad zkontrolujte všechny strany. Volbou Odeslat doklad předáte poskytovateli celý soubor včetně všech stran a metadat. Rodokmen zůstává v zařízení.',
    'Open a project and choose Read a document with AI in Sources → Catalogue. Look for the scanner icon in a narrow window. You can also use Settings → Optional assistant or open File options for a supported document in Sources → Files.\n\nPick a file from your device or from Sources. On mobile, you can also choose Take a photo. The limit for JPEG, PNG, WebP and PDF is 14 MiB. Claude limits images to 7.5 MB. Use View document to check all pages before choosing Send document. The provider receives the entire file, including all pages and metadata. Your tree stays on this device.',
  ),
  _Topic(
    'Kontrola dokladu a uložení změn',
    'Review document and save changes',
    'Atlas porovná osoby s rodokmenem v zařízení. V okně Kontrola dokladu ověřte název nového pramene nebo přes Vybrat pramen použijte stávající. U každého jména vyberte navrženou kartu nebo zvolte Najít osobu, Nová osoba či Vynechat.\n\nPřes Zobrazit originál ověřte i předem zaškrtnuté události. U stávající osoby zkontrolujte volbu Doplnit chybějící údaje o jménu a pohlaví.\n\nDole v části Rodinné vazby zaškrtněte vztah až po výběru obou osob. Přes Upravit vazbu můžete změnit, kdo je rodič. Po změně výběru osoby potvrďte její vazby znovu. Přes Náhled změn projděte i případná upozornění. Teprve volbou Uložit změny zapíšete výběr a doklad do projektu.',
    'Atlas matches people against your tree on this device. In Review document, check the new source title or select Choose source to use an existing source. For each name, select a suggested profile or choose Find person, New person or Skip.\n\nUse View original to verify events, including those already ticked. For an existing profile, check the Fill missing names and sex option.\n\nSelect both people before ticking their relationship under Family relationships. Use Edit relationship to change who the parent is. If you change a profile selection, select its relationships again. Choose Preview changes and read any warnings. Atlas saves your selection and the document to the project only when you choose Save changes.',
  ),
  _Topic(
    'O aplikaci, verze a licence',
    'About, version and licenses',
    'V části O aplikaci najdete číslo verze, autora a tlačítko Licence s podmínkami použitých součástí. Popis funkcí otevře tuto nápovědu i bez připojení k internetu. Šipkou vlevo nahoře se vrátíte do Nastavení.',
    'About shows the version, author and a Licenses button for the components used by the app. Feature guide opens this help even when you’re offline. Use the arrow at the top left to return to Settings.',
  ),
];

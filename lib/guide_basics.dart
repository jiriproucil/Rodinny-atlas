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
    'Celý rodokmen a větev osoby',
    'Whole tree and person branch',
    'Celý rodokmen zahrnuje i dosud nepropojené osoby. Klepněte na jméno ve stromu a uvidíte větev daného člověka s jeho nejbližší rodinou, předky a potomky. Volbou Celý rodokmen se vrátíte ke všem osobám.',
    'Whole tree includes people who are not connected yet. Select a name in the tree to see that person’s branch with close family, ancestors and descendants. Choose Whole tree to see everyone again.',
  ),
  _Topic(
    'Možnosti rodokmenu na telefonu',
    'Tree options on a phone',
    'Na telefonu s Androidem klepněte po přidání první osoby na ikonu posuvníků. V nabídce Možnosti rodokmenu najdete výběr větve, filtr příjmení, práci s vazbami i uložení PDF. Klepnutím na název projektu otevřete Projekty.',
    'After adding your first person on an Android phone, tap the sliders icon. Tree options lets you choose a branch, filter by surname, work with relationships and save a PDF. Tap the project name to open Projects.',
  ),
  _Topic(
    'Najít osobu a otevřít její kartu',
    'Find a person and open their profile',
    'Přes lupu Najít osobu vyhledejte jméno a vyberte správného člověka. Strom se zaměří na jeho větev. Ikonou „i“ na kartičce otevřete podrobnosti. Podržením kartičky nebo kliknutím pravým tlačítkem vyvoláte také nabídku pro přidání rodiče, partnera nebo dítěte.',
    'Use the Find person magnifying glass to look up a name and select the right person. The tree focuses on their branch. Select the “i” on the card to see their profile. A long press or right-click also gives you shortcuts to add a parent, partner or child.',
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
    'Do pole Hledat příjmení napište třeba „novak“, zaškrtněte Novák i Nováková a zvolte Zobrazit. Atlas porovnává příjmení i rodné příjmení. Poměr u výběru udává počet zobrazených osob z celého projektu. Filtr zrušíte volbou Celý rodokmen.',
    'In Search surnames, type part of a name, select one or more spellings and choose Show. Family Atlas checks both surname and birth surname. The numbers show how many people are visible out of the project total. Choose Whole tree to clear the filter.',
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
    'Když už mají příbuzní vlastní karty, přes Propojit rodinu vyberte rodiče a děti. Ušetříte si opakované zadávání stejných osob. Tato volba i Příbuzenská cesta jsou dostupné od dvou osob v projektu.',
    'When relatives already have profiles, choose Link a family to select parents and children. This saves you from entering the same people again. Both this option and Relationship path become available once the project has two people.',
  ),
  _Topic(
    'Tisk a uložení celého rodokmenu jako PDF',
    'Printing and saving the whole tree as a PDF',
    'V záhlaví stromu zvolte Uložit celý rodokmen jako PDF a vyberte místo uložení. PDF obsahuje všechny osoby na jedné stránce i při zapnutém filtru. Pro tisk otevřete soubor v prohlížeči PDF a nastavte měřítko podle velikosti papíru.',
    'Choose Save whole tree as PDF in the tree header and pick a destination. The PDF includes everyone on one page, even when a filter is active. To print it, open the file in a PDF viewer and adjust the scale to your paper size.',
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
    'Volitelná asistence Google Gemini',
    'Optional Google Gemini assistant',
    'Pro překlad zápisů potřebujete internet a vlastní API klíč. Přes Vložit nebo změnit API klíč ho uložte do chráněného úložiště zařízení. Přes Vybrat model můžete zadat název modelu. Použijte Otestovat připojení nebo později Odebrat klíč, pokud už překlady nechcete používat.',
    'To translate records, you need an internet connection and your own API key. Use Set or replace API key to save it in secure storage on the device. Choose model lets you enter a model name. Use Test connection to check access or Remove key when you no longer need translations.',
  ),
  _Topic(
    'Přeložit vybraný zápis',
    'Translate selected record',
    'V otevřeném projektu zvolte Přeložit vybraný zápis a vložte přepis, třeba latinskou větu z matriky. Před volbou Odeslat zkontrolujte, co posíláte do Google Gemini. Překlad do jazyka rozhraní porovnejte s originálem a opravte. Volba Uložit k ověření uloží obě znění do Badatelského deníku.',
    'With a project open, choose Translate selected record and paste a transcription, such as a Latin sentence from a register. Review the text going to Google Gemini before choosing Send. Compare the translation in your interface language with the original and make corrections. Save for review keeps both versions in the Research log.',
  ),
  _Topic(
    'O aplikaci, verze a licence',
    'About, version and licenses',
    'V části O aplikaci najdete číslo verze, autora a tlačítko Licence s podmínkami použitých součástí. Popis funkcí otevře tuto nápovědu i bez připojení k internetu. Šipkou vlevo nahoře se vrátíte do Nastavení.',
    'About shows the version, author and a Licenses button for the components used by the app. Feature guide opens this help even when you’re offline. Use the arrow at the top left to return to Settings.',
  ),
];

part of 'feature_guide.dart';

const _peopleTopics = <_Topic>[
  _Topic(
    'Hledání v seznamu osob',
    'Finding someone in People',
    'V části Osoby zadejte do vyhledávacího pole část jména, příjmení nebo rodného příjmení. Například „novak“ najde i Annu Dvořákovou, rozenou Novákovou. U jmenovců porovnejte roky života a místo narození. Výběrem jména otevřete kartu osoby.',
    'In People, enter part of a given name, surname or birth surname in the search box. For example, “novak” will also find Anna Dvořáková if her birth surname was Nováková. If several people share a name, compare their dates and birthplaces. Select a name to open the profile.',
  ),
  _Topic(
    'Vytvoření a úprava karty osoby',
    'Creating and editing a profile',
    'Zvolte Přidat osobu, vyplňte alespoň jméno nebo příjmení a stiskněte Uložit. V okně Možná shoda potvrďte samostatnou osobu jen tehdy, když jde skutečně o někoho jiného. Na kartě najdete základní údaje, rodinu a životní události. Přes Upravit můžete kdykoli doplnit rodné příjmení nebo zapsat rodinnou historku do pole Poznámka nebo vzpomínka.',
    'Choose Add person, enter at least a given name or surname and select Save. If Possible duplicate appears, confirm a separate entry only if this is a different person. The profile shows personal details, family members and life events. Choose Edit to add a birth surname or record a family story in Note or memory.',
  ),
  _Topic(
    'Kopírování karty a zadání pro AI',
    'Copying a card or a prompt for AI',
    'Volba Kopírovat kartu uloží údaje do systémové schránky ve formátu JSON. Přes Kopírovat pro AI a následně Zkopírovat přidáte i zadání pro zpracování dokladu. Atlas nic neodesílá, ale ve schránce mohou být citlivé poznámky, údaje o příbuzných, prameny a názvy příloh. Než zadání vložíte do místního chatu a přidáte doklad, zvažte, které údaje chcete sdílet.',
    'Copy card puts the profile on the system clipboard as JSON. Choose Copy for AI and confirm with Copy to include instructions for reviewing a document. Atlas sends nothing, but the clipboard may contain sensitive notes, family details, sources and attachment names. Consider what you want to share before pasting the prompt into a local chat and adding your evidence.',
  ),
  _Topic(
    'Kontrola a uložení návrhu změny',
    'Reviewing and saving a proposed change',
    'Z odpovědi zkopírujte jeden návrh ve formátu JSON a na stejné kartě zvolte Vložit návrh změn. V okně Náhled změny porovnejte událost a citaci s dokladem. Při rozporu může návrh obsahovat zápis do badatelského deníku k ověření. Změna se do projektu zapíše až po volbě Uložit změnu.',
    'Copy one JSON proposal from the reply and choose Paste proposed changes on the same profile. In Review change, check the event and citation against the document. If the evidence conflicts, the proposal may contain a research log entry to verify. Atlas updates the project only when you choose Save change.',
  ),
  _Topic(
    'Přibližná data a úmrtí bez data',
    'Approximate dates and deaths with no known date',
    'Pokud znáte jen přibližný rok narození, zapište třeba „kolem roku 1880“. Víte-li o úmrtí, ale neznáte datum, zaškrtněte Zemřel/a a datum nechte prázdné. Když políčko nejde změnit, zkontrolujte na kartě v části Životní události také záznamy o úmrtí a pohřbu.',
    'If you only know an approximate birth year, enter something like “around 1880”. If you know the person died but have no date, select Deceased and leave the date blank. If the checkbox is locked, check the death and burial records under Life events on the profile.',
  ),
  _Topic(
    'Zápis životní události',
    'Recording a life event',
    'Na kartě osoby stiskněte plus u nadpisu Životní události a vyberte druh události. U volby Povolání můžete do pole Hodnota napsat „mlynář“, do pole Datum nebo období rok 1910 a do pole Místo název obce. Pro vlastní druh záznamu vyberte Událost a vyplňte Druh nebo označení události. Nakonec zvolte Uložit.',
    'Select the plus sign next to Life events on the profile and choose an event type. For Occupation, you might enter “miller” in Value, “1910” in Date or period and the village name in Place. For a custom entry, choose Event and fill in Event classification. Select Save.',
  ),
  _Topic(
    'Oprava události a připojení citace',
    'Correcting an event and linking a citation',
    'Otevřete událost, opravte například místo křtu a zvolte Uložit. Přes Připojit citaci vyberte připravenou citaci z matriky. Chybný odkaz zrušíte ve stejné nabídce volbou Odebrat odkaz. Tlačítko Odstranit událost po potvrzení smaže celý záznam události.',
    'Open the event, correct the place of baptism, for example, and select Save. Use Link citation to choose an existing citation from a parish register. Unlink in the same menu removes the reference. Delete event removes the entire event after confirmation.',
  ),
  _Topic(
    'Rodiče a sourozenci nové osoby',
    'Parents and siblings of a new person',
    'Při zakládání osoby rozbalte Rodiče a sourozenci. Přes Přidat rodiče vyberte existující osobu nebo zvolte Zadat nového rodiče. Nový rodič se do projektu uloží až spolu s hlavní osobou. Pokud přes Přidat sourozence vyberete například sestru, použijte nabízenou volbu Převzít rodiče sourozenců jen tehdy, když mají oba stejné uvedené rodiče.',
    'When creating a person, expand Parents and siblings. Choose Add parent and select someone already in the project or choose Enter a new parent. The new parent is saved when you save the main profile. If you select a sister through Add sibling, choose Use siblings’ parents only if both people share the listed parents.',
  ),
  _Topic(
    'Přidání příbuzného z karty',
    'Adding a relative from a profile',
    'Na kartě můžete zvolit Přidat rodiče, Přidat partnera nebo Přidat dítě. Například na kartě matky zvolte Přidat dítě a vyhledejte syna. Pokud ještě nemá vlastní kartu, zvolte Založit novou osobu. U vazby mezi rodičem a dítětem vyberte biologický vztah, osvojení, pěstounství nebo jiný vztah.',
    'On a profile, you can choose Add parent, Add partner or Add child. For example, open the mother’s profile, choose Add child and look up her son. If he has no profile yet, choose Create a person. For a parent and child, select biological, adoptive, foster or other.',
  ),
  _Topic(
    'Propojení více dětí s rodiči',
    'Linking several children to their parents',
    'Pokud už všichni mají vlastní kartu, v části Osoby zvolte Propojit rodinu. Vyberte rodiče a podle potřeby doplňte partnera. Předvyplněného partnera můžete odebrat volbou Použít jen jednoho rodiče. Zaškrtněte děti, nastavte Typ nových vazeb a před uložením zkontrolujte počet dětí na tlačítku.',
    'If everyone already has a profile, choose Link a family in People. Select a parent and add a partner if needed. If Atlas has filled in a partner, you can remove the selection with Use one parent only. Select the children, set New child relationships and check the number of children on the save button.',
  ),
  _Topic(
    'Výběr správné rodiny',
    'Choosing the right family',
    'Pokud má rodič děti z více svazků, v okně „Do které rodiny?“ vyberte rodinu podle jmen a data sňatku. Když máte doložený vztah jen k jednomu rodiči, zvolte Samostatná rodičovská vazba. Můžete tak zaznamenat matku dítěte, aniž byste jejího pozdějšího manžela uvedli jako otce.',
    'If a parent has children from several relationships, use the names and marriage date to select the right family in the “Which family?” dialog. If you only have evidence for one parent, choose Separate parent family. For example, you can record the child’s mother without listing her later husband as the father.',
  ),
  _Topic(
    'Úprava rodinných vazeb',
    'Editing family relationships',
    'Na kartě zvolte Upravit, rozbalte Rodinné vazby a vyberte například Sourozenci. Zaškrtněte nebo odškrtněte jména, potvrďte výběr tlačítkem Hotovo a celý formulář tlačítkem Uložit. U sourozenců označených Přes rodiče vychází vazba ze společného rodiče, takže případnou chybu opravte v části Rodiče. Pokud má být někdo zároveň sourozencem i rodičem téže osoby, potvrďte obě vazby jen podle dokladů.',
    'Choose Edit on the profile, expand Family relationships and select a group such as Siblings. Select or clear names, choose Done and then Save on the form. For siblings marked Through parents, correct the shared parent in Parents. If someone appears as both a sibling and a parent of the same person, confirm both roles only if the evidence supports them.',
  ),
  _Topic(
    'Datum sňatku a typ rodičovství',
    'Marriage dates and relationship types',
    'Na kartě rozbalte Podrobnosti a úpravy vazeb a u příslušné rodiny zvolte Upravit vazbu. U páru přes Datum sňatku doplňte nebo opravte datum a zvolte Uložit. Na kartě dítěte můžete přes Změnit typ rodičovství opravit například biologický vztah na osvojení. Změna platí pro vztah dítěte ke všem rodičům v této rodině.',
    'Expand Relationship details and editing on the profile and select Edit relationship beside the family. For a couple, choose Marriage date, enter or correct the date and select Save. On a child’s profile, choose Change relationship type to correct a biological link to an adoptive one, for example. This changes the child’s relationship to every parent in that family.',
  ),
  _Topic(
    'Odebrání vazby nebo odstranění osoby',
    'Removing a relationship or deleting a person',
    'Pokud jste dítě přiřadili k nesprávné rodině, na jeho kartě rozbalte Podrobnosti a úpravy vazeb. U dané rodiny zvolte Upravit vazbu a poté Odebrat dítě z této rodiny. Karta dítěte zůstane v projektu a můžete ji propojit se správnou rodinou. Volbu Odstranit osobu potvrďte tlačítkem Odstranit jen tehdy, když chcete z projektu smazat údaje této osoby i všechny její rodinné vazby.',
    'If you linked a child to the wrong family, expand Relationship details and editing on the child’s profile. Choose Edit relationship beside that family and then Unlink child from this family. The child’s profile stays in the project, ready to link to the correct family. Choose Delete person and confirm with Delete only if you want to remove the person’s details and all their family links from the project.',
  ),
];

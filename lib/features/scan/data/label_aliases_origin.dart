/// Extra label words per origin key (ISO alpha-2), beyond the app's own EN/IT
/// labels: ES, PT, FR, DE names and common variants. Folded on load.
const Map<String, List<String>> originAliases = {
  'AU': ['Australien', 'Australie', 'Austrália'],
  'BO': ['Bolívia', 'Bolivie', 'Bolivien'],
  'BR': ['Brasil', 'Brésil', 'Brasilien', 'Brasile'],
  'CD': [
    'DR Congo', 'DRC', 'D.R. Congo', 'RD Congo', 'Congo', 'Congo Kinshasa', //
    'Democratic Republic of Congo', 'Democratic Republic of the Congo',
    'República Democrática del Congo', 'República Democrática do Congo',
    'République Démocratique du Congo', 'Demokratische Republik Kongo',
    'Kongo', 'Repubblica Democratica del Congo',
  ],
  'CI': [
    'Ivory Coast', "Côte d'Ivoire", 'Cote dIvoire', 'Costa de Marfil', //
    'Costa do Marfim', 'Elfenbeinküste', "Costa d'Avorio",
  ],
  'CM': ['Camerún', 'Camarões', 'Cameroun', 'Kamerun'],
  'CN': ['Chine', 'Cina'],
  'CO': ['Kolumbien', 'Colômbia', 'Colombie'],
  'CU': ['Kuba'],
  'DO': [
    'República Dominicana', 'République Dominicaine', 'Dominican Rep', //
    'Dominikanische Republik', 'Repubblica Dominicana', 'Rep Dominicana',
  ],
  'EC': ['Equador', 'Équateur'],
  'ET': ['Etiopía', 'Etiópia', 'Éthiopie', 'Äthiopien', 'Ethiopian'],
  'HT': ['Haití', 'Haïti'],
  'ID': ['Indonésia', 'Indonésie', 'Indonesien', 'Sumatra'],
  'IN': ['Índia', 'Inde', 'Indien'],
  'JM': ['Jamaïque', 'Jamaika'],
  'KE': ['Kenia', 'Quênia'],
  'LA': ['Lao PDR'],
  'MG': ['Madagaskar'],
  'MM': ['Birmania', 'Birmânia', 'Birmanie', 'Burma', 'Birma'],
  'MW': ['Malaui'],
  'MX': ['México', 'Mexiko', 'Mexique', 'Messico'],
  'NP': ['Népal'],
  'PA': ['Panamá'],
  'PE': ['Perú', 'Pérou'],
  'PG': [
    'PNG', 'Papua Nueva Guinea', 'Papua Nova Guiné', //
    'Papouasie-Nouvelle-Guinée', 'Papua-Neuguinea', 'Papua Nuova Guinea',
  ],
  'PH': ['Filipinas', 'Philippinen', 'Filippine'],
  'PR': ['Porto Rico'],
  'RW': ['Ruanda'],
  'SV': ['Salvador'],
  'TH': ['Tailandia', 'Tailândia', 'Thaïlande'],
  'TL': [
    'East Timor',
    'Timor Leste',
    'Timor Oriental',
    'Osttimor',
    'Timor Est',
  ],
  'TW': ['Taiwán', 'Taïwan'],
  'TZ': ['Tanzânia', 'Tanzanie'],
  'UG': ['Ouganda'],
  'US': [
    'USA', 'U.S.A.', 'United States of America', 'EEUU', 'EE.UU.', //
    'Estados Unidos', 'États-Unis', 'Vereinigte Staaten', 'Stati Uniti',
    'Hawaii', 'Hawaï',
  ],
  'VN': ['Viet Nam', 'Vietnã'],
  'YE': ['Iémen', 'Jemen', 'Yémen'],
  'ZM': ['Zâmbia', 'Zambie', 'Sambia'],
  'ZW': ['Zimbabue', 'Zimbábue', 'Simbabwe'],
};

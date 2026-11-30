/// Extra label words per origin key (ISO alpha-2), beyond the app's own EN/IT
/// labels: ES, PT, FR, DE names and common variants. Folded on load.
const Map<String, List<String>> originAliases = {
  'AU': ['Australien', 'Australie', 'Austrália', 'Australian'],
  'BO': ['Bolívia', 'Bolivie', 'Bolivien'],
  'BR': [
    'Brasil', 'Brésil', 'Brasilien', 'Brasile', 'Brazilian', 'Brasileiro', //
    'Brasileño', 'Brasiliano', 'Brésilien', 'Brasilianisch',
  ],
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
  'CM': ['Camerún', 'Camarões', 'Cameroun', 'Kamerun', 'Camerun'],
  'CN': ['Chine', 'Cina'],
  'CO': [
    'Kolumbien', 'Colômbia', 'Colombie', 'Colombian', 'Colombiano', //
    'Colombiana', 'Colombien', 'Kolumbianisch',
  ],
  'CU': ['Kuba'],
  'DO': [
    'República Dominicana', 'République Dominicaine', 'Dominican Rep', //
    'Dominikanische Republik', 'Repubblica Dominicana', 'Rep Dominicana',
  ],
  'EC': ['Equador', 'Équateur'],
  'ET': [
    'Etiopía', 'Etiópia', 'Éthiopie', 'Äthiopien', 'Ethiopian', 'Etiope', //
    'Etíope', 'Éthiopien', 'Äthiopisch', 'Etiopia',
  ],
  'GT': ['Guatemalan', 'Guatemalteco', 'Guatémaltèque', 'Guatemaltekisch'],
  'HN': ['Honduran', 'Hondureño', 'Hondurenho'],
  'HT': ['Haití', 'Haïti'],
  'ID': ['Indonésia', 'Indonésie', 'Indonesien', 'Sumatra', 'Indonesian'],
  'IN': ['Índia', 'Inde', 'Indien', 'Indian'],
  'JM': ['Jamaïque', 'Jamaika'],
  'KE': ['Kenia', 'Quênia', 'Kenyan', 'Keniano', 'Kényan', 'Kenianisch'],
  'LA': ['Lao PDR'],
  'MG': ['Madagaskar'],
  'MM': ['Birmania', 'Birmânia', 'Birmanie', 'Burma', 'Birma'],
  'MW': ['Malaui'],
  'MX': ['México', 'Mexiko', 'Mexique', 'Messico', 'Mexican', 'Mexicano'],
  'NI': ['Nicaraguan', 'Nicaragüense', 'Nicaraguense'],
  'NP': ['Népal'],
  'PA': ['Panamá', 'Panamanian'],
  'PE': ['Perú', 'Pérou', 'Peruvian', 'Peruano', 'Peruviano', 'Péruvien'],
  'PG': [
    'PNG', 'Papua Nueva Guinea', 'Papua Nova Guiné', //
    'Papouasie-Nouvelle-Guinée', 'Papua-Neuguinea', 'Papua Nuova Guinea',
  ],
  'PH': ['Filipinas', 'Philippinen', 'Filippine'],
  'PR': ['Porto Rico'],
  'RW': ['Ruanda', 'Rwandan'],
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
  'TZ': ['Tanzânia', 'Tanzanie', 'Tansania', 'Tanzanian'],
  'UG': ['Ouganda', 'Ugandan'],
  'US': [
    'USA', 'U.S.A.', 'United States of America', 'EEUU', 'EE.UU.', //
    'Estados Unidos', 'États-Unis', 'Vereinigte Staaten', 'Stati Uniti',
    'Hawaii', 'Hawaï', 'Estados Unidos de América', 'Kona',
  ],
  'VN': ['Viet Nam', 'Vietnã'],
  'YE': ['Iémen', 'Jemen', 'Yémen', 'Yemeni'],
  'ZM': ['Zâmbia', 'Zambie', 'Sambia'],
  'ZW': ['Zimbabue', 'Zimbábue', 'Simbabwe'],
};

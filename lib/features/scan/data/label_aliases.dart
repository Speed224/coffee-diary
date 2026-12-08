import '../../../core/catalog/catalog_kind.dart';
import 'label_aliases_flavor.dart';
import 'label_aliases_origin.dart';

/// Extra label words per built-in key, beyond the app's own EN/IT labels
/// (ADR-0024). Every key must be a built-in key of its kind (tested).
const Map<CatalogKind, Map<String, List<String>>> labelAliases = {
  CatalogKind.origin: originAliases,
  CatalogKind.process: _processAliases,
  CatalogKind.roastLevel: _roastAliases,
  CatalogKind.variety: _varietyAliases,
  CatalogKind.flavor: flavorAliases,
  CatalogKind.species: _speciesAliases,
};

const Map<String, List<String>> _speciesAliases = {
  'arabica': ['coffea arabica', '100% arabica', 'arabica pura'],
  'robusta': ['coffea canephora', 'canephora', 'conilon'],
  'liberica': ['coffea liberica'],
  'excelsa': ['coffea excelsa', 'coffea liberica var dewevrei'],
};

const Map<String, List<String>> _processAliases = {
  'washed': [
    'fully washed', 'wet process', 'washed process', 'lavado', 'lavada', //
    'lavado completo', 'lavato', 'lavé', 'lavée', 'lavado total',
    'gewaschen', 'nassaufbereitung', 'lavagem', 'wet processed', //
    'beneficio húmedo',
    'beneficio lavado',
    'processo lavado',
    'traité par voie humide',
    'voie humide', 'lavé complet', 'gewaschener', 'wet-processed',
  ],
  'natural': [
    'dry process', 'dry processed', 'natural process', 'naturel', //
    'naturale', 'sun dried', 'sundried', 'seco', 'secco', 'naturell',
    'trocken', 'natural seco', 'processo natural', 'proceso natural', //
    'beneficio natural',
    'procedimento natural',
    'voie sèche',
    'trocken aufbereitet',
    'trockenaufbereitung', 'naturale essiccato', 'secco al sole',
  ],
  'honey': [
    'honey process', 'red honey', 'yellow honey', 'black honey', //
    'white honey', 'golden honey', 'miel', 'mel', 'honig', 'honey processed', //
    'proceso honey', 'miel negra', 'miel roja', 'miel amarilla', 'mel vermelho',
    'mel amarelo', 'mel preto', 'honey rojo', 'honey amarillo', 'honey negro',
    'honigprozess', 'honig aufbereitet',
  ],
  'pulpedNatural': [
    'pulped natural', 'pulp natural', 'cereja descascado', //
    'cereja descascada', 'cereza despulpada', 'despulpado', 'semi washed',
    'semi lavato', 'semi lavado',
  ],
  'wetHulled': [
    'wet hulled', 'giling basah', 'semi washed sumatra', 'nass geschält', //
    'humide écossé',
  ],
  'anaerobic': [
    'anaerobico', 'anaeróbico', 'anaerobio', 'anaérobie', 'anaerob', //
    'anaerobic fermentation', 'fermentazione anaerobica',
    'fermentación anaeróbica', 'fermentação anaeróbica', 'natural anaerobic',
    'anaerobic natural', 'washed anaerobic', 'anaerobic washed',
    'anaerobic honey', 'honey anaerobic', 'natural anaerobico',
    'anaerobico naturale', 'lavato anaerobico',
  ],
  'carbonicMaceration': [
    'maceración carbónica', 'macerazione carbonica', 'maceração carbônica', //
    'maceração carbonica', 'macération carbonique', 'karbonische mazeration',
    'carbonic', 'carbonic maceration process',
  ],
};

const Map<String, List<String>> _roastAliases = {
  'light': [
    'claro', 'ligero', 'leve', 'clair', 'claire', 'hell', 'helle', //
    'light roast',
    'lightly roasted',
    'tostatura chiara',
    'tostatura leggera',
    'torréfaction légère',
    'légère',
    'léger',
    'leichte röstung',
    'sehr hell', //
    'tueste claro', 'tueste ligero', 'torra clara', 'torra leve',
    'torréfaction claire', 'helle röstung', 'nordic roast', 'cinnamon roast',
    'blonde roast', 'filter roast', 'hell geröstet',
  ],
  'mediumLight': [
    'medio claro', 'media clara', 'medio chiara', 'mittelhell', //
    'medium light roast', 'medium-light roast', 'tostatura medio chiara', //
    'tueste medio claro', 'torra média clara', 'torra media clara',
    'torréfaction moyenne claire', 'mittelhelle röstung',
  ],
  'medium': [
    'medio', 'media', 'médio', 'moyenne', 'moyen', 'mittel', 'mittlere', //
    'medium roast', 'tostatura media', 'tueste medio', 'torra média', //
    'torra media', 'torréfaction moyenne', 'mittlere röstung', 'city roast',
    'medium geröstet',
  ],
  'mediumDark': [
    'medio oscuro', 'medio escuro', 'media escura', 'mitteldunkel', //
    'medium dark roast', 'medium-dark roast', 'tostatura medio scura', //
    'tueste medio oscuro', 'torra média escura', 'torra media escura',
    'torréfaction moyenne foncée', 'mitteldunkle röstung', 'full city',
    'full city roast', 'vienna roast',
  ],
  'dark': [
    'oscuro', 'escuro', 'escura', 'oscura', 'foncé', 'foncée', 'dunkel', //
    'dunkle',
    'dark roast', 'darkly roasted', 'tostatura scura', 'tueste oscuro', //
    'torra escura', 'torréfaction foncée', 'dunkle röstung', 'french roast',
    'italian roast',
    'tostatura italiana',
    'dunkel geröstet',
    'tueste italiano',
    'tueste francés',
    'torra italiana',
    'torra francesa',
    'torréfaction italienne',
    'italienische röstung',
    'französische röstung',
    'tostatura francese',
    'chiaro',
    'scuro',
    'tostato scuro',
    'tostato chiaro',
  ],
};

const Map<String, List<String>> _varietyAliases = {
  'bourbon': [
    'borbone', 'bourbon classique', //
    'borbón', 'borbon', 'red bourbon', 'bourbon rouge', 'bourbon rojo', //
    'bourbon vermelho', 'bourbon rosso', 'roter bourbon',
  ],
  'typica': ['típica', 'tipica', 'tipico', 'typique'],
  'catuai': [
    'catuaí',
    'catuai amarelo',
    'catuai vermelho',
    'catuai rojo',
    'catuai amarillo',
    'yellow catuai',
    'red catuai',
  ],
  'maragogipe': [
    'maragogype',
    'maragógipe',
    'maragogype',
    'elefante',
    'elephant bean',
  ],
  'gesha': ['geisha', 'geshas', 'gesha village', 'panama geisha'],
  'sl28': ['sl-28', 'sl 28'],
  'sl34': ['sl-34', 'sl 34'],
  'ruiru11': ['ruiru 11'],
  'ethiopianLandrace': [
    'heirloom', 'ethiopian heirloom', 'ethiopia heirloom', 'landrace', //
    'heirloom varieties',
    'varietà autoctone',
    'variedades locales',
    'variedades heirloom',
    'variedades nativas',
    'variedades locais',
    'variétés locales',
    'variétés autochtones',
    'lokale sorten',
    'einheimische sorten',
    'ethiopian native',
    'native varieties',
    'local varieties', 'landraces', 'heirlooms', 'varietà locali',
  ],
  'yellowBourbon': [
    'bourbon amarelo', 'bourbon amarillo', 'bourbon jaune', //
    'gelber bourbon', 'bourbon giallo', 'yellow bourbon',
  ],
  'pinkBourbon': [
    'bourbon rosado',
    'bourbon rosa',
    'bourbon rose',
    'rosa bourbon',
    'rosé bourbon',
  ],
  'villaSarchi': ['villa sarchi', 'villasarchi'],
  'wushWush': ['wush wush', 'wushwush'],
  'laurina': ['bourbon pointu', 'pointed bourbon'],
  'robusta': ['kaffee robusta', 'canephora', 'conilon', 'coffea canephora'],
  'liberica': ['coffea liberica'],
  'colombia': ['variedad colombia', 'variedade colombia'],
  'mundoNovo': ['mundo novo'],
  'sarchimor': ['sarchimor'],
};

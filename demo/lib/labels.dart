/// What some verbs add to a verb in -ip before them, where they are helpers:
/// يىغلاپ كەتتى is "burst out crying", not "cried and left".
const helperVerbs = {
  'كەت': 'it happened suddenly or completely',
  'قال': 'it ended up that way',
  'بول': 'it was finished',
  'تۇر': 'it goes on, or is just for now',
  'باق': 'trying it out',
  'كۆر': 'trying it out',
  'چىق': 'it was done right through',
  'يۈر': 'it goes on and on',
  'ئولتۇر': 'it is going on',
  'بەر': 'it is done for someone',
  'كەل': 'it has gone on up to now',
  'قوي': 'it was done and left that way',
  'ئال': 'it is done for oneself',
};

/// Plain-English names for the grammar tags the dictionary returns.
const tagLabels = {
  '1sg': 'I',
  '2sg': 'you',
  '2sg-polite': 'you (polite)',
  '2sg-honorific': 'you (honorific)',
  '3': 'he, she, it, they',
  '1pl': 'we',
  '2pl': 'you (plural)',
  'past': 'past',
  'present-future': 'present or future',
  'past-perfect': 'has done',
  'pluperfect': 'had done',
  'past-habitual': 'used to',
  'progressive': 'doing now',
  'conditional': 'if',
  'imperative': 'command',
  'intention': 'intends to',
  'desire': 'wants to',
  'ability': 'can',
  'negative': 'not',
  'question': 'question',
  'passive': 'passive',
  'causative': 'makes someone do it',
  'reciprocal': 'together, each other',
  'participle': 'who, which',
  'verbal-noun': 'the act of doing',
  'infinitive': 'to do',
  'agent-noun': 'the one who does',
  'converb': 'linked to the next verb',
  'and-then': 'and then',
  'no-sooner': 'hardly, no sooner',
  'or-not': 'or not',
  'repeated': 'said twice: many, each, or again and again',
  'and-such': 'and such, and the like',
  'reported': 'apparently',
  'plural': 'plural',
  'accusative': 'object (-ni)',
  'genitive': 'of (-ning)',
  'dative': 'to (-gha)',
  'locative': 'in, at (-da)',
  'ablative': 'from (-din)',
  'attributive': 'the one that is',
  'my': 'my',
  'your': 'your',
  'your-polite': 'your (polite)',
  'your-plural': 'your (plural)',
  'our': 'our',
  'his-her-its-their': 'his, her, its, their',
  'without': 'without',
  'having-or-being': 'having, or being',
  'comparative': 'more',
  'also-or-question': 'also, or a question',
  'diminutive': 'nicely, rather',
  'name-ending': 'friendly or respectful name ending',
  'what-about-or-please': 'what about?, or please',
  'surely': 'surely, after all',
  'emphasis': 'emphasis, or and so',
  'future-possible': 'may do, will do',
  'old-form': 'older form',
  'old-spelling': 'older or loose spelling',
};

String labelFor(String tag) => tagLabels[tag] ?? tag.replaceAll('-', ' ');

const scripts = {
  'arabic': 'Arabic',
  'latin': 'Latin (ULY)',
  'yengi': 'Yëngi Yéziq',
  'turkish': 'Turkish-style',
  'cyrillic': 'Cyrillic',
  'ipa': 'IPA',
};

/// The rows of the verb table; [verbLabel] puts the word's own meaning in them.
const verbTable = {
  'I [past]': ['past', '1sg'],
  'you [past] (polite)': ['past', '2sg-polite'],
  'we [past]': ['past', '1pl'],
  'they [past]': ['past', '3'],
  'I did not [base]': ['negative', 'past', '1sg'],
  'I [base], will [base]': ['present-future', '1sg'],
  'he or she [present], will [base]': ['present-future', '3'],
  'do you [base]~? (polite)': ['present-future', 'question', '2sg-polite'],
  'he or she is [ing]': ['progressive', 'present-future', '3'],
  'he or she does not [base]': ['negative', 'present-future', '3'],
  'I cannot [base]': ['ability', 'negative', 'present-future', '1sg'],
  'he or she used to [base]': ['past-habitual', '3'],
  'he or she has [perfect]': ['past-perfect', '3'],
  'apparently he or she [past]': ['past', 'reported', '3'],
  'if we [base]': ['conditional', '1pl'],
  'I intend to [base]': ['intention', '1sg'],
  "let's [base]": ['imperative', '1pl'],
  'please [base]': ['imperative', '2sg-polite'],
  'please do not [base]': ['negative', 'imperative', '2sg-polite'],
  '[ing] (noun)': ['verbal-noun'],
};

/// The tenses that can be seen whole: the name, what "I" would say with and without a
/// "not", for [verbLabel], and the tags before and after the one for "not".
const List<(String, String, String, List<String>, List<String>)> wholeTenses = [
  ('Past', 'I [past]', 'I did not [base]', [], ['past']),
  (
    'Present, future',
    'I [base], will [base]',
    'I do not [base], will not [base]',
    [],
    ['present-future']
  ),
  (
    'Right now',
    'I am [ing]',
    'I am not [ing]',
    [],
    ['progressive', 'present-future']
  ),
  (
    'Was doing',
    'I was [ing]',
    'I was not [ing]',
    [],
    ['progressive', 'past-habitual']
  ),
  (
    'Used to',
    'I used to [base]',
    'I did not use to [base]',
    [],
    ['past-habitual']
  ),
  (
    'Has done',
    'I have [perfect]',
    'I have not [perfect]',
    [],
    ['past-perfect']
  ),
  ('If', 'if I [base]', 'if I do not [base]', [], ['conditional']),
  ('Can', 'I can [base]', 'I cannot [base]', ['ability'], ['present-future']),
];

/// Who does it, by the tag of the ending.
const persons = {
  '1sg': 'I',
  '2sg': 'you (to a friend or child)',
  '2sg-polite': 'you (polite)',
  '3': 'he, she, it, they',
  '1pl': 'we',
  '2pl': 'you (to several people)',
};

/// Who has the thing, by the tag of the ending: the name of the choice, and the word
/// that stands before the noun.
const owners = {
  '': ('no owner', 'the'),
  'my': ('my', 'my'),
  'your': ('your (a friend’s)', 'your'),
  'your-polite': ('your (polite)', 'your'),
  'his-her-its-their': ('his, her, their', 'his or her'),
  'our': ('our', 'our'),
  'your-plural': ('your (several people’s)', 'your'),
};

/// The cases, by the tag of the ending, with "the" where the owner goes.
const cases = {
  '': 'the …',
  'accusative': 'the … (object)',
  'genitive': 'of the …',
  'dative': 'to the …',
  'locative': 'in, at the …',
  'ablative': 'from the …',
};

/// The rows of the noun table; [nounLabel] puts the word's own meaning in them.
const nounTable = {
  'plural': ['plural'],
  'the … (object)': ['accusative'],
  'of the …': ['genitive'],
  'to the …': ['dative'],
  'in, at the …': ['locative'],
  'from the …': ['ablative'],
  'my …': ['my'],
  'your …': ['your'],
  'his, her, its …': ['his-her-its-their'],
  'our …': ['our'],
  'to my …': ['my', 'dative'],
  'our … (plural)': ['plural', 'our'],
  'from their … (plural)': ['plural', 'his-her-its-their', 'ablative'],
  'without any …': ['without'],
};

/// The kinds of word that can be listed, by the name the dictionary has for them.
const wordKinds = {
  '': 'All words',
  'verb': 'Verbs',
  'noun': 'Nouns',
  'adjective': 'Adjectives',
  'adverb': 'Adverbs',
  'name': 'Names',
  'pronoun': 'Pronouns',
  'numeral': 'Numbers',
  'determiner': 'Determiners',
  'postposition': 'Postpositions',
  'conjunction': 'Conjunctions',
  'interjection': 'Interjections',
  'particle': 'Particles',
};

/// The letters a word can begin with, in the order of the Uyghur alphabet.
const firstLetters = [
  'ئا', 'ئە', 'ب', 'پ', 'ت', 'ج', 'چ', 'خ', 'د', 'ر', 'ز', 'ژ', 'س', 'ش', 'غ',
  'ف', //
  'ق', 'ك', 'گ', 'ل', 'م', 'ن', 'ھ', 'ئو', 'ئۇ', 'ئۆ', 'ئۈ', 'ۋ', 'ئې', 'ئى',
  'ي',
];
